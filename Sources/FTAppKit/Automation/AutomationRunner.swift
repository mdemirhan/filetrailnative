#if DEBUG
    import AppKit
    import FTFileSystem
    import FTFoundation

    /// `FileTrail --automation <scenario.json> --out <dir> [--elements <elements.json>]`: runs a capture
    /// scenario, waiting for each step to settle, writes `<out>/report.json`, and quits.
    @MainActor
    final class AutomationRunner {
        struct Options: Equatable, Sendable {
            var scenario: URL
            var out: URL
            /// `tools/capture/elements.json`; by default the one found beside the scenario.
            var elements: URL?
        }

        /// The `--automation`, `--out` and `--elements` values, or nil when automation wasn't asked for. A relative path
        /// is taken from `currentDirectory`, the folder the report goes in when `--out` isn't given; the app has
        /// already stopped where that is `/` (`AppDelegate.launchPathProblem`).
        nonisolated static func options(
            from arguments: [String], currentDirectory: String = FileManager.default.currentDirectoryPath
        ) -> Options? {
            func value(after flag: String) -> String? {
                guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else {
                    return nil
                }
                return arguments[index + 1]
            }
            guard let scenario = value(after: "--automation") else { return nil }
            let out = value(after: "--out") ?? currentDirectory
            func url(_ path: String) -> URL {
                let whole =
                    LaunchContext.launchFlagPath(path, currentDirectory: currentDirectory)
                    ?? (path as NSString).expandingTildeInPath
                return DiskPath(whole).fileURL()
            }
            return Options(scenario: url(scenario), out: url(out), elements: value(after: "--elements").map(url))
        }

        /// Seconds a step may take before the run moves on without it.
        static let stepTimeout: Double = 30

        let options: Options
        private let controller: () -> MainWindowController?
        private let report: ReportBox
        private(set) var scenario: Scenario?
        private(set) var elements: AutomationElements?
        /// The window steps act on: the front explorer window until a step picks another.
        weak var current: NSWindow?
        private let watchdog = DispatchQueue(label: "filetrail.automation.watchdog")
        private var hardTimer: DispatchSourceTimer?
        /// Seconds a step may hold the main thread before the process gives up (injectable for tests).
        var hardTimeout = stepTimeout + 5
        /// Ends the process when the main thread has hung (injectable for tests).
        var exitProcess: @Sendable (Int32) -> Void = { exit($0) }

        init(options: Options, controller: @escaping () -> MainWindowController?) {
            self.options = options
            self.controller = controller
            let name = options.scenario.deletingPathExtension().lastPathComponent
            report = ReportBox(
                AutomationReport(scenario: name), file: options.out.appendingPathComponent("report.json"))
        }

        /// Reads the scenario before the window opens, so the window can open on its first folder.
        func load() -> Scenario? {
            do {
                try FileManager.default.createDirectory(at: options.out, withIntermediateDirectories: true)
                let parsed = try Scenario.parse(Data(contentsOf: options.scenario))
                scenario = parsed
                report.update { $0.scenario = parsed.name }
                if let file = options.elements ?? AutomationElements.locate(near: options.scenario) {
                    elements = try AutomationElements.load(file)
                }
                return parsed
            } catch {
                report.update { $0.error = "could not read the scenario: \(error)" }
                return nil
            }
        }

        /// The folder of the first `open` step, for the window to start on, as the scenario spells it.
        var startFolder: String? {
            guard let scenario else { return nil }
            for case .open(let path) in scenario.steps { return scenario.resolve(path) }
            return nil
        }

        /// The window steps act on.
        var currentWindow: NSWindow? {
            if let current, let shown = Self.tabInFront(of: current) { return shown }
            return controller()?.window
        }

        /// With native tabs each tab is a window of its own: a step that changed tabs (a menu item, a command, a
        /// key) leaves the window picked before behind, and the steps after it act on the tab now in front.
        static func tabInFront(of window: NSWindow) -> NSWindow? {
            if let selected = window.tabGroup?.selectedWindow, selected.isVisible { return selected }
            return window.isVisible ? window : nil
        }

        /// The explorer window steps act on, when the current window is one.
        var currentController: MainWindowController? {
            guard let window = currentWindow else { return controller() }
            return window.windowController as? MainWindowController
        }

        func run() async {
            defer { finish() }
            AppMenuPresenter.isPlayingScenario = true
            guard let scenario else { return }
            // The window is key with the app in front, as a user's is, or the captures show the inactive look and the
            // first click only brings the window forward.
            AutomationFocus.activate()
            currentWindow?.makeKeyAndOrderFront(nil)
            await settle()
            if !NSApp.isActive {
                FileHandle.standardError.write(Data("automation: the app did not come to the front\n".utf8))
            }
            let seeded = await seedPreferences()
            for (offset, step) in scenario.steps.enumerated() {
                let started = ContinuousClock.now
                StallLog.mark("step", ["i": offset + 1, "kind": step.kind])
                armHardWatchdog(index: offset + 1, step: step)
                let outcome: Outcome
                if let done = seeded[offset] {
                    outcome = done
                } else {
                    outcome = await runWithTimeout(step)
                }
                hardTimer?.cancel()
                let elapsed = Int((ContinuousClock.now - started).milliseconds)
                report.update {
                    $0.steps.append(
                        .init(
                            index: offset + 1, step: step.kind, status: outcome.status, message: outcome.message,
                            milliseconds: elapsed, unfocused: outcome.unfocused))
                }
                report.write()
            }
        }

        private func finish() {
            report.write()
            let current = report.current
            FileHandle.standardError.write(
                Data(
                    "automation \(current.scenario): \(current.steps.count) steps, \(current.unsupportedCount) unsupported, \(current.failedCount) failed\n"
                        .utf8))
            // Not from inside this task or a main-queue block: terminate waits in a nested event loop for the quit
            // coordinator's reply, a main-actor task that cannot run while the main queue is busy with this call.
            RunLoop.main.perform(inModes: [.common]) { MainActor.assumeIsolated { NSApp.terminate(nil) } }
        }

        // MARK: Watchdogs

        private final class Once {
            private(set) var done = false
            func claim() -> Bool {
                defer { done = true }
                return !done
            }
        }

        /// Runs a step, settles, and gives up on it after `stepTimeout` (the step's task is left behind).
        private func runWithTimeout(_ step: Scenario.Step) async -> Outcome {
            await withCheckedContinuation { (continuation: CheckedContinuation<Outcome, Never>) in
                let once = Once()
                Task { @MainActor in
                    let outcome = await self.perform(step)
                    await self.settle()
                    if once.claim() { continuation.resume(returning: outcome) }
                }
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(Self.stepTimeout))
                    if once.claim() {
                        continuation.resume(
                            returning: Outcome(.timeout, "did not finish within \(Int(Self.stepTimeout)) s"))
                    }
                }
            }
        }

        /// If the main thread itself hangs, a background timer writes the report and ends the process.
        func armHardWatchdog(index: Int, step: Scenario.Step) {
            hardTimer?.cancel()
            let timer = DispatchSource.makeTimerSource(queue: watchdog)
            let report = report
            let kind = step.kind
            let timeout = hardTimeout
            let exitProcess = exitProcess
            timer.schedule(deadline: .now() + timeout)
            // Non-isolated, spelled out: it runs on the watchdog's queue, and a closure formed here would be taken as the
            // main actor's and trap there, the very moment it has something to report.
            timer.setEventHandler { @Sendable in
                report.update {
                    $0.steps.append(
                        .init(
                            index: index, step: kind, status: .timeout, message: "the main thread stopped responding",
                            milliseconds: Int(timeout * 1000)))
                    $0.error = "stopped at step \(index): main thread hung"
                }
                report.write()
                exitProcess(3)
            }
            timer.resume()
            hardTimer = timer
        }

        // MARK: Settling

        /// Waits until the windows stop changing: navigation done, rows loaded, run loop idle.
        func settle() async {
            let deadline = ContinuousClock.now + .seconds(5)
            var last = fingerprint()
            var stable = 0
            while stable < 3, ContinuousClock.now < deadline {
                try? await Task.sleep(for: .milliseconds(40))
                let current = fingerprint()
                // The details of the rows on screen are part of what a step waits for.
                if current == last, currentController?.content.isReadingDetails != true {
                    stable += 1
                } else {
                    stable = 0
                    last = current
                }
            }
            guard let window = currentWindow else { return }
            window.contentView?.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
        }

        private func fingerprint() -> [String] {
            let visible = NSApp.windows.filter(\.isVisible)
            var parts = ["\(visible.count)", "\(visible.map(\.windowNumber))"]
            guard let window = currentWindow else { return parts }
            let table = Views.folderTable(in: window)
            let collection = Views.first(NSCollectionView.self, in: window.contentView)
            parts += [
                currentController?.folderPath ?? "", window.title, "\(window.attachedSheet != nil)",
                String(describing: window.firstResponder.map(ObjectIdentifier.init)),
                "\(table?.numberOfRows ?? -1)", "\(table?.selectedRowIndexes.map { $0 } ?? [])",
                "\(collection?.numberOfItems(inSection: 0) ?? -1)", Views.statusText(in: window) ?? "",
                "\(window.contentView?.frame.size ?? .zero)",
            ]
            return parts
        }

        // MARK: Steps

        struct Outcome {
            var status: AutomationReport.Status
            var message: String?
            /// A snapshot taken with the window not in focus.
            var unfocused: Bool?

            init(_ status: AutomationReport.Status, _ message: String? = nil) {
                self.status = status
                self.message = message
            }
        }

        /// Why a step couldn't find what it acts on.
        struct Failure: Error {
            let message: String
            init(_ message: String) { self.message = message }
        }

        func perform(_ step: Scenario.Step) async -> Outcome {
            guard let window = currentWindow else { return Outcome(.failed, "no window") }
            switch step {
            case .window(let width, let height):
                window.setContentSize(NSSize(width: width, height: height))
                if let screen = window.screen ?? NSScreen.main,
                    !screen.visibleFrame.contains(window.frame)
                {
                    window.center()
                }
                return Outcome(.ok)
            case .maximize:
                if !window.isZoomed { window.zoom(nil) }
                return window.isZoomed ? Outcome(.ok) : Outcome(.failed, "the window didn't zoom")
            case .prefs(let prefs):
                return AutomationPrefs.apply(
                    prefs, context: .init(controller: currentController, window: window, prefs: prefs))
            case .open(let path):
                guard let controller = currentController else { return Outcome(.failed, "no explorer window") }
                guard let asWritten = scenario?.resolve(path) else { return Outcome(.failed, "no scenario") }
                guard FileManager.default.fileExists(atPath: asWritten) else {
                    return Outcome(.failed, "no folder at \(asWritten)")
                }
                // The folder as the disk spells it, which is how the folder on screen is known: the one on screen
                // isn't opened again.
                let folder = await MainWindowController.typedPlaceAsOnDisk(asWritten)
                if samePath(folder, controller.folderPath) {
                    return Outcome(.ok)
                }
                let opened = await controller.navigate(to: folder)
                return opened ? Outcome(.ok) : Outcome(.failed, "could not open \(asWritten)")
            case .select(let names):
                return select(names, in: window)
            case .key(let key, let modifiers):
                return press(key, modifiers: modifiers, window: window)
            case .type(let text, let queued):
                return type(text, queued: queued, window: window)
            case .command(let id):
                guard let controller = currentController else { return Outcome(.failed, "no explorer window") }
                return AutomationCommands.run(id, controller: controller, window: window)
            case .wait(let milliseconds):
                try? await Task.sleep(for: .milliseconds(milliseconds))
                return Outcome(.ok)
            case .rootTree(let path):
                guard let sidebar = currentController?.sidebarController else {
                    return Outcome(.failed, "no folder tree")
                }
                sidebar.rootTree(at: path)
                try? await Task.sleep(for: .milliseconds(300))
                return Outcome(.ok)
            case .paneSplit(let share):
                guard let controller = currentController else { return Outcome(.failed, "no explorer window") }
                controller.workspace.setPaneSplit(share)
                controller.workspace.layoutSubtreeIfNeeded()
                return Outcome(.ok)
            case .windowShot(let name):
                if let failure = rootedElsewhere(window) { return Outcome(.failed, failure) }
                _ = await AutomationFocus.ensure(window)
                try? await Task.sleep(for: .milliseconds(300))
                return WindowShot.take(window, to: options.out.appendingPathComponent(name + ".png"))
            case .marqueeShot(let start, let end, let name):
                if let failure = rootedElsewhere(window) { return Outcome(.failed, failure) }
                _ = await AutomationFocus.ensure(window)
                return await marqueeShot(
                    start: start, end: end, file: options.out.appendingPathComponent(name + ".png"), window: window)
            case .snapshot(let name):
                let focused = await AutomationFocus.ensure(window)
                var outcome = snapshot(window, to: options.out.appendingPathComponent(name + ".png"))
                // A popover open over the window (the clipboard's list) is a window of its own: it is drawn beside.
                let popovers = NSApp.windows.filter {
                    $0 !== window && $0.isVisible && String(describing: Swift.type(of: $0)).contains("Popover")
                }
                for (index, popover) in popovers.enumerated() where outcome.status == .ok {
                    let suffix = popovers.count == 1 ? "" : "-\(index + 1)"
                    outcome = snapshot(popover, to: options.out.appendingPathComponent("\(name)-popover\(suffix).png"))
                }
                // The Info panel in a window of its own is drawn beside too.
                if outcome.status == .ok, let popOut = InfoPopOut.shared.window, popOut.isVisible {
                    outcome = snapshot(popOut, to: options.out.appendingPathComponent("\(name)-info.png"))
                }
                if !focused {
                    outcome.unfocused = true
                    outcome.message = outcome.message ?? AutomationFocus.whyUnfocused(window)
                }
                return outcome
            case .click(let ref, let button, let count, let modifiers, let hold):
                return await click(
                    ref, button: button, count: count, modifiers: modifiers, holdMilliseconds: hold, window: window)
            case .menu(let path):
                return AutomationMenus.choose(path, window: window)
            case .expectSheet(let name):
                return await expectSheet(name, window: window)
            case .newTab:
                return newTab(window: window)
            case .selectTab(let index):
                return selectTab(index, window: window)
            case .scroll(let distance, let milliseconds):
                return await scroll(by: distance, milliseconds: milliseconds, window: window)
            case .selectWindow(let index, let title):
                return await selectWindow(index: index, title: title)
            case .choose(let ref, let item):
                return choose(item, in: ref, window: window)
            case .scrollTree(let top):
                guard let sidebar = currentController?.sidebarController else {
                    return Outcome(.failed, "no folder tree")
                }
                sidebar.tree.scrollTop = top
                try? await Task.sleep(for: .milliseconds(100))
                return Outcome(.ok)
            case .wheelTree(let by):
                guard let sidebar = currentController?.sidebarController else {
                    return Outcome(.failed, "no folder tree")
                }
                return await wheelTree(by: by, sidebar: sidebar)
            case .clickTreeRow(let path, let part, let count, let more, let still):
                guard let sidebar = currentController?.sidebarController else {
                    return Outcome(.failed, "no folder tree")
                }
                return await clickTreeRow(
                    path.hasPrefix("/") ? path : "\(sidebar.model.homePath)/\(path)", part: part, count: count,
                    more: more, still: still, sidebar: sidebar,
                    window: window)
            case .picture(let action, let at, let to, let count, let item, let modifiers, let milliseconds, let ofShown):
                guard let viewer = currentController?.activePane.viewer else { return Outcome(.failed, "no viewer") }
                guard let flags = KeyEvents.modifiers(modifiers) else { return Outcome(.failed, "unknown modifier") }
                return await picture(
                    action, at: at, to: to, count: count, item: item, modifiers: flags, milliseconds: milliseconds,
                    ofShown: ofShown, viewer: viewer, window: window)
            case .viewerOpening(let name, let milliseconds):
                guard let controller = currentController else { return Outcome(.failed, "no explorer window") }
                return await ViewerOpeningProbe.run(
                    controller: controller, window: window, milliseconds: milliseconds,
                    file: options.out.appendingPathComponent(name + ".txt"))
            case .treeState:
                guard let sidebar = currentController?.sidebarController else {
                    return Outcome(.failed, "no folder tree")
                }
                let model = sidebar.model
                let presentation = model.shownPresentation
                var lines = [
                    "root \(model.rootPath)", "bar \(sidebar.optionsBar.rootButton.title)",
                    String(
                        format: "%@; scrolled %.0f of %.0f, view %.0f; selected row at %.0f",
                        model.holdsTidy ? "waiting to tidy" : "tidy", sidebar.tree.scrollTop,
                        sidebar.tree.contentHeight, sidebar.tree.visibleHeight,
                        model.currentItemID.flatMap { sidebar.tree.offsetInView(ofItem: $0) } ?? -1),
                ]
                // While filtered: the bar's text, mode and count; each row kept, a dimmed one with "·", the row the
                // keyboard is on with "[>]", and the folder on screen with "*"; favorites and places too.
                if model.isFiltering {
                    let bar = sidebar.filterBar.state
                    lines.append(
                        "filter \u{201C}\(bar.query)\u{201D} \(bar.mode.label) \(bar.shown) of \(bar.total)"
                            + (model.longFoldersWhole ? "; long folders whole" : ""))
                } else if model.longFoldersWhole {
                    lines.append("long folders whole")
                }
                for id in presentation.visibleItemIDs {
                    guard let item = presentation.items[id] else { continue }
                    let shortcut = item.kind == .favorite || item.kind == .location
                    guard item.kind == .filesystem || item.kind == .more || (model.isFiltering && shortcut) else {
                        continue
                    }
                    let indent = String(repeating: "  ", count: item.depth)
                    let mark =
                        item.kind == .more
                        ? "…" : shortcut ? "☆" : item.folded ? "⊟" : item.expanded ? "▾" : (item.canExpand ? "▸" : " ")
                    let trail = item.trail.map { " › " + $0.joined(separator: " › ") } ?? ""
                    let dimmed = item.isFilterContext ? "· " : ""
                    let keyRow = model.isFiltering && model.filterSelection == id ? " [>]" : ""
                    let onScreen = model.isFiltering ? model.selected == id : model.currentItemID == id
                    let selected = onScreen ? " *" : ""
                    lines.append("\(indent)\(mark) \(dimmed)\(item.label)\(trail)\(keyRow)\(selected)")
                }
                return Outcome(.ok, lines.joined(separator: "\n"))
            case .pointerOffTree:
                guard let sidebar = currentController?.sidebarController else {
                    return Outcome(.failed, "no folder tree")
                }
                return await pointerOffTree(sidebar: sidebar, window: window)
            }
        }

        private func select(_ names: [String], in window: NSWindow) -> Outcome {
            var missing = Set(names)
            if let tab = (window as? ExplorerTabWindow)?.explorerTab, let viewer = tab.viewerInView {
                // The Viewer view: the pane's selection, the last named leading, as a click and ⌘-clicks would.
                let content = tab.activePane.content
                let paths = content.entries.filter { missing.remove($0.name) != nil }.map(\.path)
                content.selectionChanged(.of(paths))
                window.makeFirstResponder(viewer.keyboardView)
            } else if let table = Views.folderTable(in: window) {
                let column = table.column(withIdentifier: .init("name"))
                guard column >= 0 else { return Outcome(.failed, "no Name column") }
                var rows = IndexSet()
                for row in 0..<table.numberOfRows {
                    let cell = table.view(atColumn: column, row: row, makeIfNecessary: true) as? DetailsCellView
                    if let name = cell?.bar.nameLabel.stringValue, missing.remove(name) != nil { rows.insert(row) }
                }
                table.selectRowIndexes(rows, byExtendingSelection: false)
                if let first = rows.first { table.scrollRowToVisible(first) }
                window.makeFirstResponder(table)
            } else if let collection = Views.first(NSCollectionView.self, in: window.contentView) as? ItemGridView,
                let pane = collection.pane
            {
                // By the pane's entries, whose names the items show: an item asked of the data source for a file off
                // screen is a view the collection never tracks, left drawn at its place when the items move.
                var paths = Set<IndexPath>()
                for (index, entry) in pane.entries.enumerated() where missing.remove(entry.name) != nil {
                    paths.insert(IndexPath(item: index, section: 0))
                }
                collection.selectionIndexPaths = paths
                window.makeFirstResponder(collection)
            } else {
                return Outcome(.failed, "no folder view")
            }
            return missing.isEmpty
                ? Outcome(.ok) : Outcome(.failed, "not found: " + missing.sorted().joined(separator: ", "))
        }

        /// The pop-up's item chosen and its action sent, as choosing it in the pop-up's menu does.
        private func choose(_ item: String, in ref: Scenario.ElementRef, window: NSWindow) -> Outcome {
            let match: ElementFinder.Match
            switch ElementFinder.find(ref, elements: elements, in: window) {
            case .failure(let failure): return Outcome(.failed, failure.message)
            case .success(let found): match = found
            }
            // The filter bar's menus are popovers: their values are chosen as a click on a row does.
            if let bar = match.view.superview as? ListFilterBarView, let chosen = bar.choose(item, in: match.view) {
                return chosen ? Outcome(.ok) : Outcome(.failed, "no \u{201C}\(item)\u{201D} in \(ref)")
            }
            guard let popup = match.view as? NSPopUpButton else { return Outcome(.failed, "\(ref) is no pop-up") }
            guard popup.isEnabled else { return Outcome(.failed, "\(ref) is dimmed") }
            // A menu made as it opens (the filter bar's) is made first, as opening it would.
            if let menu = popup.menu { menu.delegate?.menuNeedsUpdate?(menu) }
            // A pull-down's first item is its title, never chosen.
            let titles = popup.pullsDown ? Array(popup.itemTitles.dropFirst()) : popup.itemTitles
            guard let found = titles.firstIndex(of: item) else {
                return Outcome(.failed, "no \u{201C}\(item)\u{201D} in \(popup.itemTitles)")
            }
            let index = popup.pullsDown ? found + 1 : found
            // An item with an action of its own (a pull-down's) runs it, as a click on it does. The pop-up's cell gives
            // every item of a pop-up menu its own action, which only works while the menu is open: those are chosen
            // as the pop-up's.
            if let chosen = popup.item(at: index), let action = chosen.action, chosen.target !== popup.cell {
                NSApp.sendAction(action, to: chosen.target, from: chosen)
                return Outcome(.ok)
            }
            popup.selectItem(at: index)
            if let action = popup.action { NSApp.sendAction(action, to: popup.target, from: popup) }
            return Outcome(.ok)
        }

        func press(_ name: String, modifiers names: [String], window: NSWindow) -> Outcome {
            guard let key = KeyEvents.key(named: name) else { return Outcome(.unsupported, "unknown key \(name)") }
            guard let modifiers = KeyEvents.modifiers(names) else {
                return Outcome(.failed, "unknown modifier in \(names)")
            }
            let events = KeyEvents.events(key, modifiers: modifiers, window: window)
            guard let down = events.first else { return Outcome(.failed, "could not make the key event") }
            // Delivered to the window directly: a run started from a terminal may not make the app active.
            if modifiers.contains(.shift), !modifiers.intersection([.command, .control]).isEmpty,
                let bar = NSApp.mainMenu, let (menu, item) = AutomationMenus.item(forKey: down, in: bar),
                AutomationMenus.perform(item, in: menu, window: window).status == .ok
            {
                return Outcome(.ok)
            }
            if !modifiers.intersection([.command, .control]).isEmpty,
                KeyEvents.performKeyEquivalent(down, window: window, menu: NSApp.mainMenu)
            {
                return Outcome(.ok)
            }
            for event in events { window.sendEvent(event) }
            return Outcome(.ok)
        }

        private func type(_ text: String, queued: Bool, window: NSWindow) -> Outcome {
            let target = ElementFinder.windows(around: window).lazy.compactMap { $0.firstResponder as? NSTextView }
                .first
            if let editor = target {
                editor.insertText(text, replacementRange: editor.selectedRange())
                return Outcome(.ok)
            }
            // Nothing is being edited: the characters are key presses on whatever has the keyboard (the file list takes
            // them as a filter).
            var events: [NSEvent] = []
            for character in text {
                guard let key = KeyEvents.key(named: String(character)) else {
                    return Outcome(.unsupported, "no key for “\(character)”")
                }
                events += KeyEvents.events(key, modifiers: [], window: window)
            }
            guard queued else {
                for event in events { window.sendEvent(event) }
                return Outcome(.ok)
            }
            QueuedKeys.deliver(events.count, to: window)
            for event in events { NSApp.postEvent(event, atStart: false) }
            return Outcome(.ok)
        }

        /// Draws the window, title bar and toolbar included, at 2× whatever the screen.
        private func snapshot(_ window: NSWindow, to file: URL) -> Outcome {
            guard let frameView = window.contentView?.superview else { return Outcome(.failed, "no frame view") }
            window.displayIfNeeded()
            let bounds = frameView.bounds
            let bitmap: NSBitmapImageRep?
            if window.backingScaleFactor == 2 {
                bitmap = frameView.bitmapImageRepForCachingDisplay(in: bounds)
            } else {
                bitmap = NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: Int(bounds.width * 2), pixelsHigh: Int(bounds.height * 2),
                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
                bitmap?.size = bounds.size
            }
            guard let bitmap else { return Outcome(.failed, "could not make a bitmap") }
            frameView.cacheDisplay(in: bounds, to: bitmap)
            guard let data = bitmap.representation(using: .png, properties: [:]) else {
                return Outcome(.failed, "could not encode the PNG")
            }
            do {
                try data.write(to: file, options: .atomic)
                return Outcome(.ok)
            } catch {
                return Outcome(.failed, "could not write \(file.lastPathComponent): \(error.localizedDescription)")
            }
        }
    }

    /// Finding the window's views by kind.
    @MainActor
    enum Views {
        static func first<T: NSView>(_ type: T.Type, in view: NSView?, where accept: (T) -> Bool = { _ in true }) -> T?
        {
            guard let view, !view.isHidden else { return nil }
            if let match = view as? T, accept(match) { return match }
            for child in view.subviews {
                if let match = first(type, in: child, where: accept) { return match }
            }
            return nil
        }

        static func all<T: NSView>(_ type: T.Type, in view: NSView?) -> [T] {
            guard let view, !view.isHidden else { return [] }
            var found: [T] = []
            if let match = view as? T { found.append(match) }
            for child in view.subviews { found += all(type, in: child) }
            return found
        }

        /// The List view's table (the sidebar's outline is a table too).
        static func folderTable(in window: NSWindow) -> NSTableView? {
            first(NSTableView.self, in: window.contentView) { !($0 is NSOutlineView) }
        }

        /// The status text as the bar shows it, with Calculate size and the room left where they show.
        static func statusText(in window: NSWindow) -> String? {
            first(PathBarRowView.self, in: window.contentView)?.shownStatusText
        }
    }
#endif
