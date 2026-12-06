#if DEBUG
    import AppKit
    import FTFoundation

    extension AutomationRunner {
        // MARK: Mouse

        /// Where the top of each row of `list` in view is drawn, in the window: where its row view's layer is on screen
        /// now, a slide under way included, else where the tree lays the row out.
        func drawnRows(_ list: SidebarListView) -> [NameKeys.Exact: Double] {
            let outline = list.outline
            let range = outline.rows(in: list.scroll.contentView.bounds)
            let root = list.window?.contentView?.layer
            var drawn: [NameKeys.Exact: Double] = [:]
            for index in range.lowerBound..<range.upperBound {
                guard let item = list.item(at: index) else { continue }
                var top = Double(outline.convert(outline.rect(ofRow: index), to: nil).maxY)
                if let root, let shown = root.presentation(),
                    let model = outline.rowView(atRow: index, makeIfNecessary: false)?.layer
                {
                    // A layer not drawn yet has nothing on screen to say where it is.
                    guard let layer = model.presentation() else { continue }
                    // An animation added since the last frame isn't drawn yet: the row is drawn where it was, which
                    // its layer doesn't say until the frame is committed.
                    if !(model.animationKeys() ?? []).isEmpty,
                        CATransform3DEqualToTransform(layer.transform, model.transform),
                        layer.opacity == model.opacity
                    {
                        continue
                    }
                    let rect = layer.convert(layer.bounds, to: shown)
                    top = Double(root.isGeometryFlipped ? root.bounds.height - rect.minY : rect.maxY)
                }
                drawn[item.row.id] = top
            }
            return drawn
        }

        /// Clicks a row of the folder tree, as a hand does, and says how far the row clicked, and those above it, moved
        /// on screen, watched every frame until the tree settles: none should, the tree waiting to tidy. Rows gone from
        /// the tree are counted too: a click only adds rows. A "N more" row is clicked by its folder and index.
        func clickTreeRow(
            _ path: String, part: String, count: Int, more: Int?, still: Bool, sidebar: SidebarViewController,
            window: NSWindow
        ) async -> Outcome {
            let list = sidebar.tree
            var path = path
            // "<folder>@beforeMore": the row just above the folder's last "N more"; "<folder>@afterMore": just below its
            // first.
            // "@random:<n>": a row in full view picked by `n`, a folder's or a "N more", as a hand clicks about.
            if let range = path.range(of: "@random:"), let seed = UInt64(path[range.upperBound...]) {
                let ids = sidebar.model.treePresentation.visibleItemIDs.filter { id in
                    guard id.filesystemPath != nil || id.isMore, let index = list.index(ofItem: id) else {
                        return false
                    }
                    return list.isFullyVisible(index)
                }
                guard !ids.isEmpty else { return Outcome(.failed, "no row in view") }
                // A plain mix of the number: the same scenario clicks the same rows.
                var mixed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                mixed ^= mixed >> 33
                let id = ids[Int(mixed % UInt64(ids.count))]
                if case .more(let parent, let first) = id {
                    return await clickTreeRow(
                        parent, part: part, count: 1, more: first, still: still, sidebar: sidebar, window: window)
                }
                path = id.filesystemPath ?? path
            }
            if let at = path.range(of: "@") {
                let parent = String(path[..<at.lowerBound])
                let ids = sidebar.model.treePresentation.visibleItemIDs
                let mores = ids.indices.filter { if case .more(parent, _) = ids[$0] { true } else { false } }
                let pick = path.hasSuffix("@beforeMore") ? mores.last.map { $0 - 1 } : mores.first.map { $0 + 1 }
                guard let pick, ids.indices.contains(pick), let found = ids[pick].filesystemPath else {
                    return Outcome(.failed, "no row by the \"N more\" of \(parent)")
                }
                path = found
            }
            let id: TreeItemID = more.map { .more(parent: path, first: $0) } ?? .filesystem(path)
            guard let index = list.index(ofItem: id) else {
                return Outcome(.failed, "no row of \(id.rawValue) in the tree")
            }
            // Brought into view first, as a person scrolls to a row before clicking it.
            if !list.isFullyVisible(index) {
                list.reveal(index)
                try? await Task.sleep(for: .milliseconds(100))
            }
            // The row watched: the one clicked, or for a "N more", which gives way to its folders, the row above it.
            let watch = (more != nil ? list.item(at: index - 1)?.row.itemID : nil) ?? id
            func onScreen() -> Double? {
                guard let index = list.index(ofItem: watch), let item = list.item(at: index) else { return nil }
                return drawnRows(list)[item.row.id]
            }
            guard let before = list.offsetInView(ofItem: watch), let start = onScreen() else {
                return Outcome(.failed, "no row of \(path)")
            }
            // The rows in view down to the one watched, which stay where they are; every row the tree has, which stay.
            let watchedIndex = list.index(ofItem: watch) ?? index
            let above = drawnRows(list).filter { key, _ in
                (0...watchedIndex).contains { list.item(at: $0)?.row.id == key }
            }
            let rowsBefore = Set((0..<list.rowCount).compactMap { list.item(at: $0)?.row.id })
            let scrolledBefore = list.scrollTop
            let rowTopBefore = Double(list.frame(ofRow: list.index(ofItem: watch) ?? index).minY)
            let clickedRowID = list.item(at: index)?.row.id
            // Where the tree's own view and the label over it are: they move the rows with them.
            func frames() -> String {
                String(
                    format: "tree at %.1f, label %.1f, sections %.1f", list.frame.minY, sidebar.foldersHeaderHeightNow,
                    sidebar.sections.frame.height)
            }
            let framesBefore = frames()
            let rect = list.frame(ofRow: index)
            var point = NSPoint(x: rect.minX + 0.6 * rect.width, y: rect.minY + rect.height / 2)
            // On the folder's name, as a person clicks a row.
            if part == "row",
                let cell = list.outline.view(atColumn: 0, row: index, makeIfNecessary: false) as? SidebarItemCell,
                !cell.label.isHidden
            {
                point.x = list.outline.convert(MouseEvents.center(of: cell.label), from: nil).x
            }
            if part != "row",
                let cell = list.outline.view(atColumn: 0, row: index, makeIfNecessary: false) as? SidebarItemCell
            {
                guard let state = cell.state else { return Outcome(.failed, "no state on the row of \(path)") }
                let layout = DesignTokens.sidebar
                switch part {
                case "chevron":
                    point.x =
                        rect.minX + layout.rowMarginX + layout.contentLeading(depth: state.item.depth)
                        + layout.chevronBox / 2
                case "trail":
                    guard !cell.trail.isHidden else { return Outcome(.failed, "the row of \(path) has no trail") }
                    point = list.outline.convert(MouseEvents.center(of: cell.trail), from: nil)
                default:
                    return Outcome(.failed, "unknown part \(part)")
                }
            }
            let inWindow = list.outline.convert(point, to: nil)
            guard await MouseEvents.click(at: inWindow, in: window, count: count, modifiers: []) else {
                return Outcome(.failed, "the click on \(path) wasn't sent")
            }
            // The folder opens, the tree reads and redraws: watched on screen, every frame, until it settles, the row
            // watched and those above it.
            var worst = 0.0
            func watchFrame() {
                let drawn = drawnRows(list)
                for (key, was) in above { if let now = drawn[key] { worst = max(worst, abs(now - was)) } }
            }
            watchFrame()
            // The number of rows each time it changes.
            var counts = [list.rowCount]
            for _ in 0..<45 {
                try? await Task.sleep(for: .milliseconds(16))
                watchFrame()
                if counts.last != list.rowCount { counts.append(list.rowCount) }
            }
            let rowsAfter = Set((0..<list.rowCount).compactMap { list.item(at: $0)?.row.id })
            let lost = rowsBefore.subtracting(rowsAfter).subtracting([clickedRowID].compactMap { $0 })
            guard let after = list.offsetInView(ofItem: watch), let end = onScreen() else {
                return Outcome(still ? .failed : .ok, "the row of \(path) is gone from the tree")
            }
            let moved = after - before
            let message =
                String(
                    format:
                        "%@ moved %.1f pt in the tree, %.1f on screen, at worst %.1f (with the rows above); rows %@",
                    more.map { "\((path as NSString).lastPathComponent)'s \($0) more: the row above" }
                        ?? (path as NSString).lastPathComponent, moved, end - start, worst,
                    counts.map(String.init).joined(separator: "→"))
                + (lost.isEmpty
                    ? "" : "; \(lost.count) rows gone: " + lost.map(\.string).sorted().joined(separator: ", "))
                + (framesBefore == frames() ? "" : "; \(framesBefore) → \(frames())")
                + (abs(list.scrollTop - scrolledBefore) < 0.05
                    ? ""
                    : String(
                        format: "; scrolled %.1f → %.1f, the row's top in the tree %.1f → %.1f", scrolledBefore,
                        list.scrollTop, rowTopBefore,
                        list.index(ofItem: watch).map { Double(list.frame(ofRow: $0).minY) } ?? -1))
            return Outcome(still && (max(abs(moved), worst) > 0.5 || !lost.isEmpty) ? .failed : .ok, message)
        }

        /// Turns the wheel over the tree, as a trackpad does, by `by` points (down when positive): the event goes to the
        /// tree's scroll view, no real event is posted. Says how far the rows moved, which should be just that.
        func wheelTree(by: Double, sidebar: SidebarViewController) async -> Outcome {
            let list = sidebar.tree
            // A folder's row in the middle of the view.
            let bounds = list.scroll.contentView.bounds
            let middle = list.outline.row(at: NSPoint(x: bounds.midX, y: bounds.midY))
            let id = list.item(at: middle)?.row.itemID
            func onScreen() -> Double {
                guard let id, let index = list.index(ofItem: id) else { return 0 }
                return Double(list.outline.convert(list.outline.rect(ofRow: index), to: nil).maxY)
            }
            let before = onScreen()
            guard
                let cgEvent = CGEvent(
                    scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: Int32(-by), wheel2: 0,
                    wheel3: 0),
                let event = NSEvent(cgEvent: cgEvent)
            else { return Outcome(.failed, "no wheel event") }
            list.scroll.scrollWheel(with: event)
            try? await Task.sleep(for: .milliseconds(120))
            // Up the screen is up in window coordinates: rows going up move by +by there.
            let moved = onScreen() - before
            return Outcome(.ok, String(format: "rows moved %.1f for %.0f", moved, by))
        }

        /// The pointer leaves the tree for the file list: the tree tidies what the clicks left waiting. Says how far the
        /// selected row moved on screen, at worst while the rows slid and once they settled, which should be nothing
        /// where the tree can scroll for it, and how many rows the tree had before and after.
        func pointerOffTree(sidebar: SidebarViewController, window: NSWindow) async -> Outcome {
            let list = sidebar.tree
            let waited = sidebar.model.holdsTidy
            let selected = sidebar.model.currentItemID
            func onScreen() -> Double? {
                guard let selected, let index = list.index(ofItem: selected), let item = list.item(at: index) else {
                    return nil
                }
                return drawnRows(list)[item.row.id]
            }
            let start = onScreen()
            let rowsBefore = list.rowCount
            let content = currentController?.activePane.content.view ?? sidebar.view
            MouseEvents.movePointer(to: MouseEvents.center(of: content), in: window)
            // The tree is told as its tracking area tells it, whether or not it was there to be left.
            sidebar.sidebarList(list, pointerInside: false)
            var worst = 0.0
            // Where it is drawn, frame by frame, while the rows settle.
            var path: [Double] = []
            for _ in 0..<30 {
                try? await Task.sleep(for: .milliseconds(16))
                if let start, let now = onScreen() {
                    worst = max(worst, abs(now - start))
                    if path.last.map({ abs($0 - (now - start)) > 0.05 }) ?? true { path.append(now - start) }
                }
            }
            let end = zip([start].compactMap { $0 }, [onScreen()].compactMap { $0 }).map { $1 - $0 }.first
            return Outcome(
                .ok,
                String(
                    format: "%@; the selected row moved %@, at worst %.1f (drawn %@); rows %d→%d",
                    waited ? "tidied" : "nothing waited", end.map { String(format: "%.1f", $0) } ?? "out of view",
                    worst, path.map { String(format: "%.0f", $0) }.joined(separator: " "), rowsBefore, list.rowCount))
        }

        func click(
            _ ref: Scenario.ElementRef, button: Scenario.MouseButton, count: Int, modifiers names: [String],
            holdMilliseconds: Int = 0, window: NSWindow
        ) async -> Outcome {
            guard let modifiers = KeyEvents.modifiers(names) else {
                return Outcome(.failed, "unknown modifier in \(names)")
            }
            let match: ElementFinder.Match
            switch ElementFinder.find(ref, elements: elements, in: window) {
            case .failure(let failure): return Outcome(.failed, failure.message)
            case .success(let found): match = found
            }
            // A right click opens a native menu, whose tracking loop would hold the run: the menu is
            // found and not shown.
            // The app's own right-click menus (Back and Forward's history) are drawn in the window: the press is sent.
            if button == .right, let target = match.view.window,
                let pressed = target.contentView?.superview?.hitTest(MouseEvents.center(of: match.view)),
                pressed is ToolbarButton || pressed.superview is ToolbarButton,
                let event = MouseEvents.event(.rightMouseDown, at: MouseEvents.center(of: match.view), in: target)
            {
                target.sendEvent(event)
                return Outcome(.ok)
            }
            if button == .right { return contextMenu(match, ref: ref) }
            guard let target = match.view.window else { return Outcome(.failed, "\(ref) is in no window") }
            if holdMilliseconds > 0 {
                let done = await MouseEvents.press(
                    at: MouseEvents.center(of: match.view), in: target, holdMilliseconds: holdMilliseconds,
                    modifiers: modifiers)
                return done ? Outcome(.ok) : Outcome(.failed, "could not make the mouse events")
            }
            let done = await MouseEvents.click(
                at: MouseEvents.center(of: match.view), in: target, count: count, modifiers: modifiers)
            return done ? Outcome(.ok) : Outcome(.failed, "could not make the mouse events")
        }

        /// The menu a right click on the element would show: asked of the view under its center and the
        /// views above it, as AppKit asks. It is only found, since a native menu can't be drawn into the
        /// window's capture.
        private func contextMenu(_ match: ElementFinder.Match, ref: Scenario.ElementRef) -> Outcome {
            guard let window = match.view.window else { return Outcome(.failed, "\(ref) is in no window") }
            let point = MouseEvents.center(of: match.view)
            guard let event = MouseEvents.event(.rightMouseDown, at: point, in: window) else {
                return Outcome(.failed, "could not make the mouse event")
            }
            var view: NSView? = window.contentView?.superview?.hitTest(point) ?? match.view
            var menu: NSMenu?
            while let candidate = view, menu == nil {
                menu = candidate.menu(for: event)
                view = candidate.superview
            }
            guard let menu else { return Outcome(.unsupported, "no context menu on \(ref)") }
            menu.delegate?.menuNeedsUpdate?(menu)
            menu.delegate?.menuWillOpen?(menu)
            menu.delegate?.menuDidClose?(menu)
            let titles = menu.items.filter { !$0.isSeparatorItem && !$0.isHidden }.map(\.title)
            return Outcome(
                .partial, "menu found, not shown (a native menu isn't captured): \(titles.joined(separator: ", "))")
        }

        // MARK: The picture in the Viewer

        /// The mouse on the picture `viewer` shows alone, at shares of it as drawn (past 0 and 1 off its edges), or with
        /// `ofShown` of the part of it on screen, as a zoomed picture shows: a
        /// click, a drag (over `milliseconds`, a step a frame, where given), a press held `milliseconds`, or the menu
        /// a right-click would show (found, not shown), with `modifiers` held. The message says what Live Text has
        /// selected, Select Area's area and the pointer tool after.
        func picture(
            _ action: String, at: CGPoint, to: CGPoint?, count: Int, item: String? = nil,
            modifiers: NSEvent.ModifierFlags = [], milliseconds: Int = 0, ofShown: Bool = false,
            viewer: TextViewerController, window: NSWindow
        ) async -> Outcome {
            let slot = viewer.pictures.main
            let picture = slot.imageView
            let drawn = ofShown ? picture.pictureFrame : picture.pictureRect
            guard !drawn.isEmpty else { return Outcome(.failed, "no picture drawn") }
            // Shares from the picture's top left, in the image view, a scroll view, which runs down from its top.
            func windowPoint(_ share: CGPoint) -> NSPoint {
                picture.convert(
                    NSPoint(x: drawn.minX + share.x * drawn.width, y: drawn.minY + share.y * drawn.height), to: nil)
            }
            let start = windowPoint(at)
            let hit = window.contentView?.superview?.hitTest(start)
            var said =
                "at \(slot.panel.text.takesPress(at: slot.panel.text.convert(start, from: nil)) ? "text" : "no text"), "
                + "hit \(hit.map { String(describing: Swift.type(of: $0)) } ?? "nothing")"
            switch action {
            case "click":
                // A click on a date, an address, a number or a link opens its menu: listed and closed at once.
                PictureTextMenu.openedLast = []
                PictureTextMenu.removedLast = []
                PictureTextMenu.closesOnOpen = true
                defer { PictureTextMenu.closesOnOpen = false }
                guard await MouseEvents.click(at: start, in: window, count: count, modifiers: modifiers) else {
                    return Outcome(.failed, "could not make the mouse events")
                }
                if !PictureTextMenu.openedLast.isEmpty {
                    said += "; menu opened: " + PictureTextMenu.openedLast.joined(separator: ", ")
                    if !PictureTextMenu.removedLast.isEmpty {
                        said += "; taken out: " + PictureTextMenu.removedLast.joined(separator: ", ")
                    }
                }
            case "drag":
                guard let to else { return Outcome(.failed, "a drag needs \"to\"") }
                let made =
                    milliseconds > 0
                    ? await MouseEvents.drag(
                        from: start, to: windowPoint(to), in: window, modifiers: modifiers, milliseconds: milliseconds)
                    : await MouseEvents.drag(from: start, to: windowPoint(to), in: window, modifiers: modifiers)
                guard made else { return Outcome(.failed, "could not make the mouse events") }
            case "hold":
                guard
                    await MouseEvents.press(
                        at: start, in: window, holdMilliseconds: max(milliseconds, 400), modifiers: modifiers)
                else { return Outcome(.failed, "could not make the mouse events") }
            default:
                guard let event = MouseEvents.event(.rightMouseDown, at: start, in: window) else {
                    return Outcome(.failed, "could not make the mouse event")
                }
                var view: NSView? = window.contentView?.superview?.hitTest(start)
                var menu: NSMenu?
                PictureTextMenu.removedLast = []
                while let candidate = view, menu == nil {
                    menu = candidate.menu(for: event)
                    view = candidate.superview
                }
                if let menu {
                    menu.delegate?.menuNeedsUpdate?(menu)
                    said +=
                        "; menu: "
                        + menu.items.filter { !$0.isHidden }.map { item in
                            guard !item.isSeparatorItem else { return "—" }
                            let action = item.action.map(NSStringFromSelector) ?? "-"
                            let id = item.identifier?.rawValue ?? "-"
                            let object =
                                item.representedObject.map {
                                    String(describing: $0).replacingOccurrences(of: "\n", with: " ")
                                } ?? "-"
                            return
                                "\(item.title) {\(action) \(id) tag \(item.tag) \(object)\(item.view == nil ? "" : " view")}"
                        }.joined(separator: ", ")
                    if !PictureTextMenu.removedLast.isEmpty {
                        said += "; taken out: " + PictureTextMenu.removedLast.joined(separator: ", ")
                    }
                    if let item {
                        guard let index = menu.items.firstIndex(where: { $0.title == item }) else {
                            return Outcome(.failed, "no item \(item) in the menu")
                        }
                        menu.performActionForItem(at: index)
                        try? await Task.sleep(for: .milliseconds(1500))
                        said +=
                            "; chose \(item); windows: "
                            + NSApp.windows.filter(\.isVisible).map { String(describing: Swift.type(of: $0)) }
                            .joined(separator: ", ")
                    }
                } else {
                    said += "; no menu"
                }
            }
            try? await Task.sleep(for: .milliseconds(150))
            let text = slot.panel.text
            let selected = text.selectedText.replacingOccurrences(of: "\n", with: " / ")
            let area = slot.panel.area.area.map {
                "area \(Int($0.minX)),\(Int($0.minY)) \(PictureAreaGeometry.sizeText($0.size))"
            }
            return Outcome(
                .ok,
                "\(said)\(said.isEmpty ? "" : "; ")selected: \"\(selected)\"; \(area ?? "no area")"
                    + (area == nil ? "" : " [\(slot.panel.area.drawnReport)]") + "; pointer "
                    + "\(picture.pointerTool.rawValue); first responder "
                    + "\(window.firstResponder.map { String(describing: Swift.type(of: $0)) } ?? "none"); zoom "
                    + String(format: "%.2f", picture.scale) + "; fit \(picture.fit); scrollers "
                    + [picture.verticalScroller, picture.horizontalScroller].map { scroller in
                        scroller.map {
                            String(
                                format: "%@ alpha %.2f%@", $0.scrollerStyle == .overlay ? "overlay" : "legacy",
                                $0.alphaValue, $0.isHiddenOrHasHiddenAncestor ? " hidden" : "")
                        } ?? "none"
                    }.joined(separator: ", "))
        }

        // MARK: Dialogs

        /// Waits up to 5 s for the named sheet, alert or panel.
        func expectSheet(_ name: String, window: NSWindow) async -> Outcome {
            guard let identifier = elements?.identifiers[name] else {
                return Outcome(.failed, "unknown element \"\(name)\"")
            }
            let deadline = ContinuousClock.now + .seconds(5)
            repeat {
                if !ElementFinder.all(identifier: identifier, text: nil, in: window).isEmpty { return Outcome(.ok) }
                try? await Task.sleep(for: .milliseconds(50))
            } while ContinuousClock.now < deadline
            return Outcome(.failed, "no \(name) shown")
        }

        // MARK: Windows and tabs

        func newTab(window: NSWindow) -> Outcome {
            guard let controller = currentController else { return Outcome(.failed, "no explorer window") }
            let before = Set((window.tabbedWindows ?? [window]).map(ObjectIdentifier.init))
            controller.newWindowForTab(nil)
            let added = (window.tabbedWindows ?? []).first { !before.contains(ObjectIdentifier($0)) }
            guard let added else { return Outcome(.failed, "no tab was added") }
            current = added
            return Outcome(.ok)
        }

        func selectTab(_ index: Int, window: NSWindow) -> Outcome {
            let tabs = window.tabGroup?.windows ?? [window]
            guard tabs.indices.contains(index) else { return Outcome(.failed, "no tab \(index) of \(tabs.count)") }
            let tab = tabs[index]
            window.tabGroup?.selectedWindow = tab
            tab.makeKeyAndOrderFront(nil)
            Self.windowPicked(tab)
            current = tab
            return Outcome(.ok)
        }

        /// With the app in the background a window picked doesn't become key, so what follows the key window (the window
        /// in front, which the menu's commands go to, and the state the menu shows) would stay on the one before: it is
        /// told as it is when the window does become key.
        static func windowPicked(_ window: NSWindow) {
            guard !window.isKeyWindow else { return }
            NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
        }

        /// The `prefs` steps before the first step that needs the window, carried out before any of the steps, as if
        /// seeded before launch: the tree reveals the folder with them, at the size the window opens with. A `window`
        /// step among them comes after that, and leaves the tree where it stands. Answers what each did, by its step's
        /// index, for the run to report when it reaches that step.
        func seedPreferences() async -> [Int: Outcome] {
            guard let scenario else { return [:] }
            var outcomes: [Int: Outcome] = [:]
            seeding: for (offset, step) in scenario.steps.enumerated() {
                switch step {
                case .window: continue
                case .prefs:
                    outcomes[offset] = await perform(step)
                default: break seeding
                }
            }
            guard let sidebar = currentController?.sidebarController else { return outcomes }
            let deadline = ContinuousClock.now + .seconds(3)
            while !sidebar.selectedRowIsListed, ContinuousClock.now < deadline {
                try? await Task.sleep(for: .milliseconds(20))
            }
            return outcomes
        }

        /// By title, any window (Settings, an alert); by index, the explorer windows in the order they
        /// opened, each counted once with its tabs. A window still opening (Open in New Window shows it once its
        /// folder is read) is waited for up to 5 s.
        func selectWindow(index: Int?, title: String?) async -> Outcome {
            let deadline = ContinuousClock.now + .seconds(5)
            var outcome = pickWindow(index: index, title: title)
            while case .failure = outcome, ContinuousClock.now < deadline {
                try? await Task.sleep(for: .milliseconds(50))
                outcome = pickWindow(index: index, title: title)
            }
            switch outcome {
            case .failure(let failure): return Outcome(.failed, failure.message)
            case .success(let picked):
                picked.makeKeyAndOrderFront(nil)
                Self.windowPicked(picked)
                current = picked
                return Outcome(.ok)
            }
        }

        private func pickWindow(index: Int?, title: String?) -> Result<NSWindow, Failure> {
            let visible = NSApp.windows.filter(\.isVisible)
            var picked: NSWindow?
            if let title {
                picked = visible.first { $0.title == title }
                guard picked != nil else { return .failure(.init("no window titled “\(title)”")) }
            }
            guard let index else { return picked.map { .success($0) } ?? .failure(.init("no window picked")) }
            let explorers = Self.explorerWindows()
            guard explorers.indices.contains(index) else {
                return .failure(.init("no window \(index) of \(explorers.count)"))
            }
            if let picked, picked !== explorers[index] {
                return .failure(.init("window \(index) is not titled “\(title ?? "")”"))
            }
            return .success(explorers[index])
        }

        /// The explorer windows on screen in the order they opened, each counted once with its tabs (the tab in
        /// front stands for it). The tab groups are told apart by the tabs they hold: each window has a tab group
        /// object of its own until it is shown in a tab bar.
        static func explorerWindows() -> [NSWindow] {
            let tabs = NSApp.windows.filter { $0.isVisible && $0.windowController is MainWindowController }
            var groups: [[NSWindow]] = []
            for window in tabs {
                let members = window.tabbedWindows ?? [window]
                if groups.contains(where: { group in group.contains { members.contains($0) } }) { continue }
                groups.append(members)
            }
            return
                groups
                .map { members in
                    let front = members.first?.tabGroup?.selectedWindow
                    let shown = front.flatMap { selected in members.first { $0 === selected } } ?? members[0]
                    // The order the window opened in: its oldest tab's number.
                    return (shown, members.map(\.windowNumber).min() ?? shown.windowNumber)
                }
                .sorted { $0.1 < $1.1 }
                .map(\.0)
        }
    }

    extension AutomationRunner {
        /// Scrolls the folder's view by `distance` points over `milliseconds` and says how long the main thread took over
        /// each frame (`ScrollFrameTimes`).
        func scroll(by distance: Double, milliseconds: Int, window: NSWindow) async -> Outcome {
            guard let timed = await ScrollFrameTimes.measure(by: distance, milliseconds: milliseconds, window: window)
            else { return Outcome(.failed, "no folder view to scroll") }
            guard timed.count > 0 else { return Outcome(.failed, "the folder's view didn't move: it is at its end") }
            return Outcome(
                .ok,
                String(
                    format: "%d frames: median %.1f ms, slowest %.1f ms, %d over %.1f ms", timed.count, timed.medianMs,
                    timed.slowestMs, timed.lateCount, ScrollFrameTimes.frameMs))
        }
    }
#endif
