// Sidecar files shown as files or folded into their pictures in the Previews view: the views, the viewer's steps, the
// mark, the status bar's toggle and View ▸ Sidecar Files, kept as the pane's, a folder's view's and a tab view's, and
// every write carrying a picture's sidecars while the Previews view folds them
import AppKit
import FTFileSystem
import FTFoundation
import FTOperations
import FTTestSupport
import Foundation
import Testing
import os

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor @Suite(.restoresWindowSeams) struct SidecarsInWindowTests {
        /// A folder "Shoot" of pictures with sidecars of both forms, a RAW and JPEG pair sharing one, a sidecar of no
        /// picture and a document, and `extra` files; with the app's file operations.
        private func open(extra: [String] = []) async throws -> WritingWindow {
            let harness = try ExplorerHarness.windowless()
            let shoot = harness.folder.appending("Shoot")
            try FileManager.default.createDirectory(at: shoot, withIntermediateDirectories: true)
            for name in [
                "IMG_0001.JPG", "IMG_0001.xmp", "IMG_0002.JPG", "IMG_0002.JPG.xmp", "IMG_0003.ARW", "IMG_0003.JPG",
                "IMG_0003.xmp", "IMG_0004.JPG", "orphan.xmp", "notes.txt",
            ] + extra {
                try "x".write(to: shoot.appendingPathComponent(name), atomically: true, encoding: .utf8)
            }
            let window = try await WritingWindow.open(shoot.path, in: harness)
            #expect(await waitUntil { window.tab.content.entries.count == 10 + extra.count })
            return window
        }

        private func names(_ tab: MainWindowController) -> [String] { tab.content.entries.map(\.name).sorted() }

        private static let sidecars: Set<String> = ["IMG_0001.xmp", "IMG_0002.JPG.xmp", "IMG_0003.xmp"]

        private static let folded = [
            "IMG_0001.JPG", "IMG_0002.JPG", "IMG_0003.ARW", "IMG_0003.JPG", "IMG_0004.JPG", "notes.txt", "orphan.xmp",
        ]

        private func checked(_ tab: MainWindowController, _ command: AppCommand) -> Bool? {
            ApplicationMenu.itemStates(tab.menuState, window: .init(explorerFocused: true))
                .first { $0.id == command.rawValue }?.checked
        }

        private func show(_ tab: MainWindowController, _ view: AppCommand, _ mode: ExplorerViewMode) async {
            tab.perform(view)
            #expect(await waitUntil { tab.content.mode == mode })
        }

        /// The Previews view, its sidecars folded.
        private func fold(_ window: WritingWindow) async {
            await show(window.tab, .viewAsPreviewGrid, .previewGrid)
            window.tab.perform(.sidecarsFolded)
            #expect(await waitUntil { !window.tab.content.entries.contains { Self.sidecars.contains($0.name) } })
        }

        /// The same listing, not read again: the same array the folder's read gave.
        private func sameListing(_ left: [DirectoryEntry], _ right: [DirectoryEntry]) -> Bool {
            left.count == right.count
                && left.withUnsafeBufferPointer { kept in
                    right.withUnsafeBufferPointer { kept.baseAddress == $0.baseAddress }
                }
        }

        // Show as Files at first: every sidecar is an item, the status bar offers the choice in Previews only, and the
        // menu checks it.
        @Test func sidecarsShowAsFilesAtFirst() async throws {
            let window = try await open()
            let tab = window.tab
            #expect(tab.preferences.previewSidecars.grid == .files)
            await show(tab, .viewAsPreviewGrid, .previewGrid)
            #expect(Set(names(tab)).isSuperset(of: Self.sidecars))
            #expect(checked(tab, .sidecarsAsFiles) == true && checked(tab, .sidecarsFolded) == false)
            let bar = tab.content.contentShell.pathBarRow
            #expect(bar.previewOptions.headings.last == "Sidecar Files")
            #expect(bar.previewOptions.checkedTitles.last == "Show as Files")
            #expect(bar.statusLine.text == "10 items")
            #expect(
                tab.content.sidecarMark(for: DiskPath(window.folder.appendingPathComponent("IMG_0001.JPG").path)) == nil
            )
            // The other views have no toggle.
            await show(tab, .viewAsDetails, .details)
            #expect(bar.previewOptions.isHidden)
            await window.close()
        }

        // Folded in Previews, the sidecars leave it and the viewer's steps; the orphan stays; the pictures carry the
        // mark, and the status bar counts them. The other views show every sidecar as a file, the pane's choice kept,
        // without reading the folder again; back in Previews they fold again.
        // Each preview view has its own choice: folded in Preview Grid, they show as files in Preview Rows, and fold
        // again back in Grid; Switch Preview Grid and Rows goes between the two, and does nothing in another view.
        @Test func eachPreviewViewFoldsSidecarsOnItsOwn() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            #expect(names(tab) == Self.folded)
            tab.perform(.togglePreviewLayout)
            #expect(await waitUntil { tab.content.mode == .previewRows && tab.content.entries.count == 10 })
            #expect(tab.content.columnState.previewSidecars == PreviewSidecars(grid: .fold, rows: .files))
            #expect(checked(tab, .sidecarsAsFiles) == true)
            tab.perform(.togglePreviewLayout)
            #expect(await waitUntil { tab.content.mode == .previewGrid && tab.content.entries.count == 7 })
            await show(tab, .viewAsIcons, .icons)
            tab.perform(.togglePreviewLayout)
            #expect(tab.content.mode == .icons)
            await window.close()
        }

        @Test func onlyThePreviewsViewFoldsAndTheOthersShowSidecarsAsFiles() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            let bar = tab.content.contentShell.pathBarRow
            #expect(names(tab) == Self.folded)
            #expect(bar.statusLine.text == "7 items · 4 with sidecars")
            #expect(checked(tab, .sidecarsFolded) == true && checked(tab, .sidecarsAsFiles) == false)
            #expect(bar.previewOptions.checkedTitles.last == "Fold into Pictures" && !bar.previewOptions.isHidden)
            #expect(!tab.menuState.disabledCommands.contains(.sidecarsFolded))
            let read = tab.content.listedWhole
            func mark(_ name: String) -> String? {
                tab.content.sidecarMark(for: DiskPath(window.folder.appendingPathComponent(name).path))
            }
            #expect(mark("IMG_0001.JPG") == "XMP" && mark("IMG_0002.JPG") == "XMP")
            #expect(mark("IMG_0003.ARW") == "XMP" && mark("IMG_0003.JPG") == "XMP")
            #expect(mark("IMG_0004.JPG") == nil && mark("notes.txt") == nil && mark("orphan.xmp") == nil)
            let views: [(AppCommand, ExplorerViewMode)] = [
                (.viewAsIcons, .icons), (.viewAsList, .list), (.viewAsDetails, .details),
            ]
            for (view, mode) in views {
                await show(tab, view, mode)
                #expect(names(tab).count == 10 && Set(names(tab)).isSuperset(of: Self.sidecars), "\(view)")
                #expect(tab.content.columnState.previewSidecars.grid == .fold, "\(view)")
                #expect(bar.previewOptions.isHidden, "\(view)")
                #expect(bar.statusLine.text == "10 items", "\(view)")
                #expect(mark("IMG_0001.JPG") == nil, "\(view)")
                // View ▸ Sidecar Files is dimmed, as View ▸ Captions and Switch Preview Grid and Rows are, and still
                // checks the pane's choice.
                #expect(
                    Set(tab.menuState.disabledCommands).isSuperset(of: [.sidecarsFolded, .sidecarsAsFiles]), "\(view)")
                #expect(tab.menuState.disabledCommands.contains(.togglePreviewLayout), "\(view)")
                #expect(checked(tab, .sidecarsFolded) == true, "\(view)")
                #expect(sameListing(tab.content.listedWhole, read), "\(view)")
            }
            await show(tab, .viewAsPreviewGrid, .previewGrid)
            #expect(names(tab) == Self.folded)
            #expect(bar.sidecarMode == .fold && !bar.previewOptions.isHidden)
            #expect(bar.statusLine.text == "7 items · 4 with sidecars")
            #expect(sameListing(tab.content.listedWhole, read))
            // Back to files from the status bar's menu: they come back.
            try bar.previewOptions.choose("Show as Files")
            #expect(await waitUntil { tab.content.entries.count == 10 })
            #expect(tab.preferences.previewSidecars.grid == .files)
            #expect(mark("IMG_0001.JPG") == nil)
            await window.close()
        }

        // A sidecar selected in the List leaves the selection as Previews folds it away; its picture stays selected.
        @Test func aSidecarSelectedElsewhereLeavesTheSelectionInPreviews() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            await show(tab, .viewAsDetails, .details)
            window.select(["IMG_0001.JPG", "IMG_0001.xmp"])
            #expect(tab.content.selection.paths.count == 2)
            await show(tab, .viewAsPreviewGrid, .previewGrid)
            #expect(tab.content.selection.paths.map { NodePath.basename($0) } == ["IMG_0001.JPG"])
            await window.close()
        }

        // The viewer steps through the files the pane shows: without the sidecars from Previews folded, with them from
        // the List, whatever the pane's choice.
        @Test func theViewerStepsOverSidecarsOnlyFromPreviewsFolded() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            func steps() -> [String] {
                tab.viewerStrip(of: tab.activePane).files.map { NodePath.basename($0) }.sorted()
            }
            #expect(steps() == Self.folded)
            await show(tab, .viewAsDetails, .details)
            #expect(steps().count == 10 && Set(steps()).isSuperset(of: Self.sidecars))
            await show(tab, .viewAsPreviewGrid, .previewGrid)
            #expect(steps() == Self.folded)
            await window.close()
        }

        // The mark is drawn with the picture in Previews, after its name under it; the Icons view shows the sidecars as
        // items and marks nothing.
        @Test func theMarkIsDrawnOnThePictureInPreviews() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            let probe = GridProbe(tab: tab)
            #expect(await waitUntil { probe.pane is PreviewsViewController })
            window.harness.layout(tab)
            probe.layout()
            let item = try #require(probe.previewItems["IMG_0001.JPG"])
            #expect(!item.sidecarMark.isHidden && item.sidecarMark.stringValue == "XMP")
            #expect(item.sidecarMark.frame.minX >= item.caption.frame.minX + item.caption.nameFrame.maxX)
            #expect(probe.previewItems["IMG_0004.JPG"]?.sidecarMark.isHidden == true)
            await show(tab, .viewAsIcons, .icons)
            #expect(await waitUntil { probe.pane is IconViewController && !(probe.pane is PreviewsViewController) })
            window.harness.layout(tab)
            probe.layout()
            #expect(probe.iconItems["IMG_0001.xmp"] != nil)
            #expect(
                tab.content.sidecarMark(for: DiskPath(window.folder.appendingPathComponent("IMG_0001.JPG").path)) == nil
            )
            await window.close()
        }

        // The choice is the pane's: the other pane keeps its own, a new tab takes it, and it comes back at launch.
        @Test func theChoiceIsThePanesAndIsKept() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            #expect(tab.activePane.viewSizes?.previewSidecars.grid == .fold)
            let other = tab.openSecondPane(at: window.folder.path)
            #expect(await waitUntil { other.content.loadState == .loaded && !other.content.listedWhole.isEmpty })
            // A pane opened from another takes its settings.
            #expect(other.content.columnState.previewSidecars.grid == .fold)
            tab.activePane.content.sidecarModeChanged(.files)
            #expect(tab.activePane.viewSizes?.previewSidecars.grid == .files)
            #expect(other.content.columnState.previewSidecars.grid == .fold)
            other.setMode(.previewGrid)
            #expect(await waitUntil { other.content.entries.count == 7 })
            await window.close()
        }

        @Test func theChoiceComesBackAtLaunch() async throws {
            let window = try await open()
            await fold(window)
            window.tab.group?.saveSession()
            window.harness.store.flush()
            let again = try ExplorerHarness(onScreen: false, startingAgainOn: window.harness.folder)
            again.windows.home = window.harness.windows.home
            let restored = try await again.openWhatWasKept()
            #expect(await waitUntil { restored.content.loadState == .loaded && !restored.content.listedWhole.isEmpty })
            #expect(restored.content.columnState.previewSidecars.grid == .fold)
            #expect(restored.content.mode == .previewGrid)
            #expect(await waitUntil { restored.content.entries.count == 7 })
            for each in again.windows.allTabs { each.window?.close() }
            await settle()
            await window.close()
        }

        // A folder's view that keeps the size keeps the choice with the Previews view's layout and captions: changed on
        // screen until Update, saved with it, and shown again in that folder alone.
        @Test func aFoldersViewKeepsTheChoiceWithTheSize() async throws {
            let window = try await open()
            let tab = window.tab
            let pane = tab.activePane
            await show(tab, .viewAsPreviewGrid, .previewGrid)
            tab.perform(.rememberFolderView)
            let shoot = pane.folderPath
            #expect(pane.folderViews.views.own(shoot)?.keeps.size?.previewSidecars.grid == .files)
            tab.perform(.sidecarsFolded)
            #expect(await waitUntil { tab.content.entries.count == 7 })
            #expect(pane.shownFolderView?.unsaved == [.size])
            // The pane and the app carry nothing of it.
            #expect(pane.viewSizes?.previewSidecars.grid != .fold && tab.preferences.previewSidecars.grid == .files)
            tab.perform(.updateFolderView)
            #expect(pane.folderViews.views.own(shoot)?.keeps.size?.previewSidecars.grid == .fold)
            #expect(pane.shownFolderView?.hasUnsavedChanges == false)
            // Elsewhere the pane's own choice shows; back in the folder, its view's.
            await tab.navigate(to: NodePath.dirname(shoot))
            #expect(await waitUntil { !tab.isNavigating })
            #expect(tab.content.columnState.previewSidecars.grid == .files)
            await tab.navigate(to: shoot)
            #expect(await waitUntil { !tab.isNavigating && tab.content.entries.count == 7 })
            #expect(tab.content.columnState.previewSidecars.grid == .fold && tab.content.mode == .previewGrid)
            await window.close()
        }

        // Folded before the folder keeps its own view: the view takes the choice, and the pane and the app go back to
        // what they had as the pane came in.
        @Test func aViewRememberedWhileFoldedTakesTheChoice() async throws {
            let window = try await open()
            let tab = window.tab
            let pane = tab.activePane
            await fold(window)
            #expect(tab.preferences.previewSidecars.grid == .fold)
            tab.perform(.rememberFolderView)
            #expect(pane.folderViews.views.own(pane.folderPath)?.keeps.size?.previewSidecars.grid == .fold)
            #expect(tab.preferences.previewSidecars.grid == .files)
            #expect(tab.content.columnState.previewSidecars.grid == .fold && tab.content.entries.count == 7)
            await window.close()
        }

        // A tab view keeps the choice with the Previews view's size: Tab View Options starts from what the pane shows,
        // and applied, the tab view's choice is the pane's.
        @Test func aTabViewKeepsTheChoiceWithThePreviewsSize() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            let draft = TabViewDraft(tab: tab.tabViewState, columnWidth: tab.workspace.paneColumnWidth)
            #expect(draft.active.values.size?.previewSidecars.grid == .fold)
            var pane = draft.active
            pane.keep(.previewGrid, true)
            #expect(pane.keeps.sizes?.previewGrid?.sidecars == .fold)
            var icons = draft.active
            icons.keep(.icons, true)
            #expect(icons.keeps.sizes?.previewGrid == nil)
            tab.content.sidecarModeChanged(.files)
            #expect(await waitUntil { tab.content.entries.count == 10 })
            tab.updatePreferences {
                $0.tabViews = [TabView(id: "s", name: "Shoot", keeps: TabViewKeeps(pane: pane.keeps))]
            }
            tab.applyTabView(id: "s")
            #expect(
                await waitUntil {
                    tab.content.columnState.previewSidecars.grid == .fold && tab.content.entries.count == 7
                })
            #expect(tab.activePane.viewSizes?.previewSidecars.grid == .fold)
            await window.close()
        }

        // Search results have a choice of their own: it can be made over them, in a preview view.
        @Test func theChoiceIsMadeOverSearchResultsToo() {
            var context = CommandAvailabilityContext(isSearchMode: true)
            #expect(CommandAvailability.canRun(.sidecarsFolded, context))
            #expect(CommandAvailability.canRun(.sidecarsAsFiles, context))
            context.previewsShown = false
            #expect(!CommandAvailability.canRun(.sidecarsFolded, context))
        }

        /// Searches the folder for `text` from the field, with the app's own walk, and waits for it to end.
        private func search(_ text: String, in tab: MainWindowController, waitingToEnd: Bool = true) async throws {
            let field = try #require(tab.searchField)
            field.stringValue = text
            tab.search.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))
            if waitingToEnd {
                #expect(await waitUntil(timeout: .seconds(30)) { tab.content.searchDisplay?.isRunning == false })
            } else {
                #expect(await waitUntil(timeout: .seconds(30)) { tab.content.searchDisplay != nil })
            }
        }

        // Search results have a choice of their own, Show as Files at first whatever the folder's: folded, each picture
        // found takes its sidecars, those the search matched and those the walk found beside it; the folder keeps its
        // own choice, and the pane keeps the results' with its settings. A Move to Trash from folded results takes a
        // picture's sidecar along.
        @Test func searchResultsFoldWithAChoiceOfTheirOwn() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            try await search("JPG", in: tab)
            if tab.content.mode != .previewGrid { await show(tab, .viewAsPreviewGrid, .previewGrid) }
            let asFiles = ["IMG_0001.JPG", "IMG_0002.JPG", "IMG_0002.JPG.xmp", "IMG_0003.JPG", "IMG_0004.JPG"]
            #expect(await waitUntil { names(tab) == asFiles }, "\(names(tab))")
            #expect(checked(tab, .sidecarsAsFiles) == true && tab.canPerform(.sidecarsFolded))
            #expect(tab.content.sidecarMark(for: DiskPath(path(window, "IMG_0001.JPG"))) == nil)

            tab.perform(.sidecarsFolded)
            let folded = ["IMG_0001.JPG", "IMG_0002.JPG", "IMG_0003.JPG", "IMG_0004.JPG"]
            #expect(await waitUntil { names(tab) == folded }, "\(names(tab))")
            #expect(checked(tab, .sidecarsFolded) == true)
            func sidecars(_ name: String) -> [String] {
                tab.content.sidecarFiles(for: DiskPath(path(window, name))).map(\.name)
            }
            // Matched by the search, or found by the walk beside its picture; the one a RAW not found shares too.
            #expect(sidecars("IMG_0002.JPG") == ["IMG_0002.JPG.xmp"])
            #expect(sidecars("IMG_0001.JPG") == ["IMG_0001.xmp"])
            #expect(sidecars("IMG_0003.JPG") == ["IMG_0003.xmp"])
            #expect(tab.content.sidecarMark(for: DiskPath(path(window, "IMG_0001.JPG"))) == "XMP")
            tab.content.select(paths: [])
            #expect(tab.content.contentShell.pathBarRow.statusLine.text == "4 results · 3 with sidecars")
            #expect(tab.activePane.viewSizes?.searchPreviewSidecars.grid == .fold)
            #expect(tab.activePane.viewSizes?.previewSidecars.grid == .fold)
            // A filter typed over them finds among what shows: the folded sidecar that matches stays folded.
            tab.content.setSearchFilter("IMG_0002")
            #expect(await waitUntil { names(tab) == ["IMG_0002.JPG"] }, "\(names(tab))")
            tab.content.setSearchFilter("")
            #expect(await waitUntil { names(tab) == folded })
            // Dragged from the results, a picture takes its own sidecar whole, and one it shares with a RAW out of
            // sight is copied.
            let own = TabDragDrop.draggedSidecars(of: [path(window, "IMG_0001.JPG")], foldedIn: tab.activePane)
            #expect(own.carried == [path(window, "IMG_0001.xmp")])
            #expect(own.movedWhole == [DiskPath(path(window, "IMG_0001.xmp"))])
            let shared = TabDragDrop.draggedSidecars(of: [path(window, "IMG_0003.JPG")], foldedIn: tab.activePane)
            #expect(shared.carried == [path(window, "IMG_0003.xmp")] && shared.movedWhole.isEmpty)

            // Trashed from the results, the picture takes its sidecar.
            tab.content.select(paths: [path(window, "IMG_0001.JPG")])
            tab.perform(.trashSelection)
            #expect(
                await waitUntil(timeout: .seconds(30)) {
                    !FileManager.default.fileExists(atPath: path(window, "IMG_0001.JPG"))
                        && !FileManager.default.fileExists(atPath: path(window, "IMG_0001.xmp")) && !tab.isWriteLocked
                })
            #expect(FileManager.default.fileExists(atPath: path(window, "IMG_0002.JPG.xmp")))
            // The sidecar the JPEG shares with its RAW, which the search didn't find, stays with the RAW.
            tab.content.select(paths: [path(window, "IMG_0003.JPG")])
            tab.perform(.trashSelection)
            #expect(
                await waitUntil(timeout: .seconds(30)) {
                    !FileManager.default.fileExists(atPath: path(window, "IMG_0003.JPG")) && !tab.isWriteLocked
                })
            #expect(FileManager.default.fileExists(atPath: path(window, "IMG_0003.xmp")))

            // The folder comes back folded as it was; shown as files there, the results stay folded.
            tab.search.session.clearCommittedSearch()
            #expect(await waitUntil { tab.content.searchDisplay == nil })
            tab.perform(.sidecarsAsFiles)
            #expect(await waitUntil { tab.content.entries.contains { $0.name == "IMG_0002.JPG.xmp" } })
            #expect(tab.activePane.viewSizes?.previewSidecars.grid == .files)
            #expect(tab.activePane.viewSizes?.searchPreviewSidecars.grid == .fold)
            await window.close()
        }

        // Shown as files, the results carry no sidecar into a write: a picture trashed from them leaves its sidecar.
        @Test func searchResultsShownAsFilesCarryNoSidecars() async throws {
            let window = try await open()
            let tab = window.tab
            try await search("IMG_0004", in: tab)
            try await search("IMG_0001.JPG", in: tab)
            #expect(await waitUntil { names(tab) == ["IMG_0001.JPG"] })
            tab.content.select(paths: [path(window, "IMG_0001.JPG")])
            tab.perform(.trashSelection)
            #expect(
                await waitUntil(timeout: .seconds(30)) {
                    !FileManager.default.fileExists(atPath: path(window, "IMG_0001.JPG")) && !tab.isWriteLocked
                })
            #expect(FileManager.default.fileExists(atPath: path(window, "IMG_0001.xmp")))
            await window.close()
        }

        /// Narrows the results on screen to `text` by typing it, and waits for them to be `names`.
        private func narrow(
            to text: String, _ names: [String], in tab: MainWindowController
        ) async throws {
            let field = try #require(tab.searchField)
            field.stringValue = text
            tab.search.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))
            #expect(await waitUntil(timeout: .seconds(30)) { self.names(tab) == names }, "\(self.names(tab))")
            #expect(tab.search.session.committedQuery == text)
        }

        /// The results' own choice folded, in the Previews view.
        private func foldResults(_ tab: MainWindowController) async {
            if tab.content.mode != .previewGrid { await show(tab, .viewAsPreviewGrid, .previewGrid) }
            tab.perform(.sidecarsFolded)
            #expect(await waitUntil { tab.content.foldsSidecars })
        }

        // Typing narrows the results shown, but what the walk found and the text left out is still beside them: the
        // sidecar a RAW shares with its JPEG stays shared when the text keeps the RAW alone, or the JPEG alone. Moved
        // to the Trash or deleted, the picture shown leaves it for the other; moved, it takes a copy.
        @Test func resultsNarrowedByTypingKeepASharedSidecarShared() async throws {
            let window = try await open()
            let tab = window.tab
            // The pictures are found, the sidecar beside them; then both found, the sidecar among them.
            for (query, conditions) in [("IMG kind:image", " kind:image"), ("IMG_0003", "")] {
                try await search(query, in: tab)
                await foldResults(tab)
                let raw = path(window, "IMG_0003.ARW")
                let jpeg = path(window, "IMG_0003.JPG")
                for (text, shown) in [
                    ("IMG_0003.a" + conditions, raw), ("IMG_0003.j" + conditions, jpeg),
                ] {
                    let name = NodePath.basename(shown)
                    try await narrow(to: text, [name], in: tab)
                    #expect(await waitUntil { tab.content.sidecarMark(for: DiskPath(shown)) == "XMP" }, "\(text)")
                    #expect(tab.content.sidecarFiles(for: DiskPath(shown)).map(\.name) == ["IMG_0003.xmp"])
                    // Neither Move to Trash nor Delete Immediately takes it; a move copies it.
                    #expect(tab.sidecarsCarried(with: [shown], onlyWhenAllGo: true).isEmpty, "\(text)")
                    let moved = tab.sidecarsCarriedByMove([shown])
                    #expect(moved.moved.isEmpty && moved.copied == [path(window, "IMG_0003.xmp")], "\(text)")
                }
            }
            // Trashed from narrowed results, the RAW leaves the sidecar with the JPEG.
            try await narrow(to: "IMG_0003.a", ["IMG_0003.ARW"], in: tab)
            #expect(await waitUntil { tab.content.sidecarMark(for: DiskPath(path(window, "IMG_0003.ARW"))) == "XMP" })
            tab.content.select(paths: [path(window, "IMG_0003.ARW")])
            tab.perform(.trashSelection)
            #expect(await waitUntil(timeout: .seconds(30)) { !window.exists("IMG_0003.ARW") && !tab.isWriteLocked })
            #expect(window.exists("IMG_0003.xmp") && window.exists("IMG_0003.JPG"))
            await window.close()
        }

        // A walk that stopped before it listed a folder to its end (here at its limit of results) pairs nothing there:
        // a sidecar it saw may be shared with a picture it hadn't reached, so the pictures found carry none.
        @Test func aFolderTheWalkDidNotListWholePairsNothing() async throws {
            let window = try await open()
            let tab = window.tab
            tab.search.session.engine = WalkEngine(WalkSearchRuntime(threads: 1, limit: 2))
            try await search("kind:image", in: tab)
            #expect(tab.search.session.truncated)
            await foldResults(tab)
            #expect(await waitUntil { names(tab).count == 2 }, "\(names(tab))")
            #expect(tab.search.session.sidecarFolders.isEmpty)
            for entry in tab.content.entries {
                #expect(tab.content.sidecarMark(for: DiskPath(entry.path)) == nil, "\(entry.name)")
                #expect(tab.sidecarsCarried(with: [entry.path], onlyWhenAllGo: false).isEmpty, "\(entry.name)")
            }
            // Searched to its end, the same folder pairs its sidecars.
            tab.search.session.engine = WalkEngine(WalkSearchRuntime())
            tab.search.session.rerun()
            #expect(await waitUntil(timeout: .seconds(30)) { tab.content.searchDisplay?.isRunning == false })
            #expect(await waitUntil { tab.content.sidecarMark(for: DiskPath(path(window, "IMG_0001.JPG"))) == "XMP" })
            await window.close()
        }

        // A picture renamed from folded results with a name another picture of the folder shares: the sidecar its new
        // name could belong to is paired again only once the folder has been listed again, and then as it is there,
        // shared with the picture the results didn't know of. A picture renamed alone keeps its mark.
        @Test func aRenameFromResultsPairsTheFolderAgainAsItIsNow() async throws {
            let window = try await open(extra: ["Trip.ARW"])
            let tab = window.tab
            try await search("IMG_0001", in: tab)
            await foldResults(tab)
            #expect(await waitUntil { names(tab) == ["IMG_0001.JPG"] }, "\(names(tab))")
            #expect(tab.content.sidecarMark(for: DiskPath(path(window, "IMG_0001.JPG"))) == "XMP")
            let actions = try #require(tab.writeActions)
            _ = await actions.rename(path(window, "IMG_0001.JPG"), to: "Trip.JPG")
            #expect(await waitUntil { window.exists("Trip.JPG") && window.exists("Trip.xmp") && !tab.isWriteLocked })
            let trip = path(window, "Trip.JPG")
            #expect(await waitUntil { names(tab) == ["Trip.JPG"] }, "\(names(tab))")
            // Listed again, the folder shows the sidecar shared with the RAW that was there already.
            #expect(
                await waitUntil {
                    tab.search.session.sidecarFolders.unpairedKeys(
                        in: DiskPath(window.folder.path), caseSensitive: false)
                        == nil
                })
            #expect(await waitUntil { tab.content.sidecarMark(for: DiskPath(trip)) == "XMP" })
            #expect(tab.sidecarsCarried(with: [trip], onlyWhenAllGo: true).isEmpty)
            #expect(tab.sidecarsCarried(with: [trip], onlyWhenAllGo: false).map(\.path) == [path(window, "Trip.xmp")])
            await window.close()
        }

        // A sidecar that comes with a later poll, its folder listed whole only then, draws its picture's row again
        // and has its facts read with it (a RAW's stars and turn), as a folder read again does.
        @Test func aSidecarThatComesLaterReadsItsPicturesFactsAgain() async throws {
            let window = try await open()
            let tab = window.tab
            let raw = path(window, "IMG_0003.ARW")
            let reads = OSAllocatedUnfairLock(initialState: 0)
            PreviewsViewController.readFactsForTests = { read in
                if read == raw { reads.withLock { $0 += 1 } }
                return .facts(PreviewFacts(width: 3, height: 2))
            }
            defer { PreviewsViewController.readFactsForTests = nil }
            let engine = ScriptedEngine()
            engine.items = [raw]
            tab.search.session.engine = engine
            try await search("IMG_0003.ARW", in: tab, waitingToEnd: false)
            await foldResults(tab)
            #expect(await waitUntil { names(tab) == ["IMG_0003.ARW"] }, "\(names(tab))")
            #expect(await waitUntil { reads.withLock { $0 } == 1 })
            #expect(tab.content.sidecarMark(for: DiskPath(raw)) == nil)
            // The walk lists the folder to its end now, with the sidecar the RAW shares with its JPEG.
            engine.companions = [path(window, "IMG_0003.xmp"), path(window, "IMG_0003.JPG")]
            engine.folders = [window.folder.path]
            engine.done = true
            #expect(await waitUntil { tab.content.sidecarMark(for: DiskPath(raw)) == "XMP" })
            #expect(await waitUntil { reads.withLock { $0 } == 2 }, "\(reads.withLock { $0 })")
            await window.close()
        }

        // A picture shown in the other pane's viewer, which follows this pane's list while that pane shows another
        // folder: its sidecar changed on disk, found by this pane's folder read again, makes that viewer show it anew.
        @Test func aViewerInTheOtherPaneFollowsASidecarChanged() async throws {
            let window = try await open()
            let tab = window.tab
            let picture = path(window, "IMG_0001.JPG")
            try TestPictures.writeJPEG(width: 30, height: 20, color: .red, to: URL(fileURLWithPath: picture))
            let other = window.harness.folder.appending("Other")
            try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
            try "note".write(to: other.appendingPathComponent("note.txt"), atomically: true, encoding: .utf8)
            _ = tab.openSecondPane(at: other.path)
            tab.focusPane(tab.panes[0])
            tab.openFileInOtherPane(other.appendingPathComponent("note.txt").path)
            #expect(await waitUntil { tab.panes.count == 2 && tab.panes[1].viewer != nil })
            tab.focusPane(tab.panes[0])
            tab.openFileInOtherPane(picture)
            let viewer = try #require(tab.panes[1].viewer)
            #expect(await waitUntil { viewer.path.map(DiskPath.init) == DiskPath(picture) })
            #expect(!samePath(tab.panes[1].folderPath, tab.panes[0].folderPath))
            let reads = OSAllocatedUnfairLock(initialState: 0)
            let read = viewer.readFile
            viewer.readFile = { path in
                if DiskPath(path) == DiskPath(picture) { reads.withLock { $0 += 1 } }
                return await read(path)
            }
            let sidecar = URL(fileURLWithPath: path(window, "IMG_0001.xmp"))
            try Data(
                """
                <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
                <rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/" xmp:Rating="5"/>
                </rdf:RDF></x:xmpmeta>
                """.utf8
            ).write(to: sidecar)
            tab.services.directoryService.cache.clear()
            window.harness.windows.folderChanged(
                windowID: tab.windowID, FolderChange(path: tab.panes[0].folderPath, changedPaths: [sidecar.path]))
            #expect(await waitUntil { reads.withLock { $0 } >= 1 })
            await window.close()
        }

        // MARK: Writes

        private func path(_ window: WritingWindow, _ name: String) -> String {
            window.folder.appendingPathComponent(name).path
        }

        // Move to Trash takes the picture's sidecar, and one Undo puts both back.
        @Test func trashCarriesTheSidecarAndOneUndoPutsBothBack() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            window.select(["IMG_0001.JPG"])
            tab.perform(.trashSelection)
            #expect(await waitUntil { !window.exists("IMG_0001.JPG") && !window.exists("IMG_0001.xmp") })
            #expect(await waitUntil { !tab.isWriteLocked })
            tab.perform(.undo)
            #expect(await waitUntil { window.exists("IMG_0001.JPG") && window.exists("IMG_0001.xmp") })
            await window.close()
        }

        // A sidecar a RAW and its JPEG share goes to the Trash only with the last of them.
        @Test func aSharedSidecarGoesOnlyWithTheLastOfItsPictures() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            window.select(["IMG_0003.JPG"])
            tab.perform(.trashSelection)
            #expect(await waitUntil { !window.exists("IMG_0003.JPG") })
            #expect(await waitUntil { !tab.isWriteLocked })
            #expect(window.exists("IMG_0003.xmp") && window.exists("IMG_0003.ARW"))
            #expect(await waitUntil { tab.content.entries.count == 6 })
            window.select(["IMG_0003.ARW"])
            tab.perform(.trashSelection)
            #expect(await waitUntil { !window.exists("IMG_0003.ARW") && !window.exists("IMG_0003.xmp") })
            await window.close()
        }

        // A shared sidecar that says it is the RAW's (`photoshop:SidecarForExtension`, as Lightroom writes it) is the
        // RAW's alone once its contents are read after the folder shows: the JPEG loses its mark, and the sidecar goes
        // to the Trash with the RAW, the JPEG staying.
        @Test func aSharedSidecarThatNamesTheRAWIsTheRAWsAlone() async throws {
            let window = try await open()
            let tab = window.tab
            let sidecar = URL(fileURLWithPath: tab.folderPath).appendingPathComponent("IMG_0003.xmp")
            try Data(
                """
                <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
                <rdf:Description rdf:about="" xmlns:photoshop="http://ns.adobe.com/photoshop/1.0/"
                 photoshop:SidecarForExtension="ARW"/></rdf:RDF></x:xmpmeta>
                """.utf8
            ).write(to: sidecar)
            tab.services.directoryService.cache.clear()
            window.harness.windows.folderChanged(
                windowID: tab.windowID, FolderChange(path: tab.folderPath, changedPaths: [sidecar.path]))
            await fold(window)
            let jpeg = DiskPath(tab.folderPath).appending("IMG_0003.JPG")
            let raw = DiskPath(tab.folderPath).appending("IMG_0003.ARW")
            #expect(await waitUntil { tab.content.sidecarMark(for: jpeg) == nil })
            #expect(tab.content.sidecarMark(for: raw) == "XMP")
            window.select(["IMG_0003.ARW"])
            tab.perform(.trashSelection)
            #expect(await waitUntil { !window.exists("IMG_0003.ARW") && !window.exists("IMG_0003.xmp") })
            #expect(window.exists("IMG_0003.JPG"))
            await window.close()
        }

        // The folder shown says which of its pictures have an XMP sidecar by name, so the others' turns aren't looked for
        // beside them on disk; a sidecar added comes with the folder read again.
        @Test func theFolderShownSaysWhichPicturesHaveAnXMPSidecar() async throws {
            let window = try await open()
            let tab = window.tab
            let folder = DiskPath(tab.folderPath)
            #expect(ListedXMPSidecars.hasSidecar(folder.appending("IMG_0003.ARW").string) == true)
            #expect(ListedXMPSidecars.hasSidecar(folder.appending("IMG_0002.JPG").string) == true)
            #expect(ListedXMPSidecars.hasSidecar(folder.appending("IMG_0004.JPG").string) == false)
            let sidecar = URL(fileURLWithPath: tab.folderPath).appendingPathComponent("IMG_0004.xmp")
            try "x".write(to: sidecar, atomically: true, encoding: .utf8)
            tab.services.directoryService.cache.clear()
            window.harness.windows.folderChanged(
                windowID: tab.windowID, FolderChange(path: tab.folderPath, changedPaths: [sidecar.path]))
            #expect(await waitUntil { ListedXMPSidecars.hasSidecar(folder.appending("IMG_0004.JPG").string) == true })
            // A pane that shows no folder any more says nothing of the one it showed: a RAW there is looked beside.
            tab.content.showNoFolder()
            #expect(ListedXMPSidecars.hasSidecar(folder.appending("IMG_0001.JPG").string) == nil)
            await window.close()
        }

        // A shared sidecar rewritten while it is being read, the folder read again meanwhile: the read, made for the
        // listing before, is followed by one of the sidecar as it is now, which narrows it.
        @Test func aSidecarRewrittenWhileItIsReadIsReadAgain() async throws {
            let window = try await open()
            let tab = window.tab
            @MainActor final class Gate { var held = true }
            let gate = Gate()
            tab.content.sidecarsReadWaits = {
                while gate.held { try? await Task.sleep(for: .milliseconds(5)) }
            }
            // Into Preview Grid: the shared IMG_0003.xmp of the listing as it is is read, and held.
            await fold(window)
            let sidecar = URL(fileURLWithPath: tab.folderPath).appendingPathComponent("IMG_0003.xmp")
            let text = Data(
                """
                <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
                <rdf:Description rdf:about="" xmlns:photoshop="http://ns.adobe.com/photoshop/1.0/"
                 photoshop:SidecarForExtension="ARW"/></rdf:RDF></x:xmpmeta>
                """.utf8)
            try text.write(to: sidecar)
            tab.services.directoryService.cache.clear()
            window.harness.windows.folderChanged(
                windowID: tab.windowID, FolderChange(path: tab.folderPath, changedPaths: [sidecar.path]))
            #expect(
                await waitUntil {
                    tab.content.listedWhole.first { $0.name == "IMG_0003.xmp" }?.sizeBytes == Int64(text.count)
                })
            tab.content.sidecarsReadWaits = nil
            gate.held = false
            let jpeg = DiskPath(tab.folderPath).appending("IMG_0003.JPG")
            let raw = DiskPath(tab.folderPath).appending("IMG_0003.ARW")
            #expect(await waitUntil { tab.content.sidecarMark(for: jpeg) == nil })
            #expect(tab.content.sidecarMark(for: raw) == "XMP")
            await window.close()
        }

        // What a shared sidecar said it is for, read once, narrows it at once wherever the pairing is made again: in
        // search results, folded, and in the folder once they end, with no reading of it in between.
        @Test func aNarrowedSidecarStaysNarrowedThroughASearch() async throws {
            let window = try await open()
            let tab = window.tab
            let sidecar = URL(fileURLWithPath: tab.folderPath).appendingPathComponent("IMG_0003.xmp")
            try Data(
                """
                <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
                <rdf:Description rdf:about="" xmlns:photoshop="http://ns.adobe.com/photoshop/1.0/"
                 photoshop:SidecarForExtension="ARW"/></rdf:RDF></x:xmpmeta>
                """.utf8
            ).write(to: sidecar)
            tab.services.directoryService.cache.clear()
            window.harness.windows.folderChanged(
                windowID: tab.windowID, FolderChange(path: tab.folderPath, changedPaths: [sidecar.path]))
            await fold(window)
            let jpeg = DiskPath(tab.folderPath).appending("IMG_0003.JPG")
            let raw = DiskPath(tab.folderPath).appending("IMG_0003.ARW")
            #expect(await waitUntil { tab.content.sidecarMark(for: jpeg) == nil })
            try await search("IMG_0003", in: tab)
            if tab.content.mode != .previewGrid { await show(tab, .viewAsPreviewGrid, .previewGrid) }
            tab.perform(.sidecarsFolded)
            #expect(await waitUntil { tab.content.sidecarMark(for: raw) == "XMP" })
            #expect(tab.content.sidecarMark(for: jpeg) == nil)
            tab.search.session.clearCommittedSearch()
            #expect(await waitUntil { tab.content.searchDisplay == nil })
            #expect(tab.content.sidecarMark(for: jpeg) == nil && tab.content.sidecarMark(for: raw) == "XMP")
            await window.close()
        }

        // A shared sidecar that is a link has no time and size to tell a change by: what it said it is for narrows it
        // while the search runs, and the search run again reads it again, following what it says now.
        @Test func aLinkedSidecarIsReadAgainWhenTheSearchRunsAgain() async throws {
            let window = try await open()
            let tab = window.tab
            let shoot = URL(fileURLWithPath: tab.folderPath)
            let target = shoot.deletingLastPathComponent().appendingPathComponent("edits.dat")
            func says(_ ext: String) throws {
                try Data(
                    """
                    <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
                    <rdf:Description rdf:about="" xmlns:photoshop="http://ns.adobe.com/photoshop/1.0/"
                     photoshop:SidecarForExtension="\(ext)"/></rdf:RDF></x:xmpmeta>
                    """.utf8
                ).write(to: target)
            }
            try says("ARW")
            let sidecar = shoot.appendingPathComponent("IMG_0003.xmp")
            try FileManager.default.removeItem(at: sidecar)
            try FileManager.default.createSymbolicLink(at: sidecar, withDestinationURL: target)
            try await search("IMG_0003", in: tab)
            if tab.content.mode != .previewGrid { await show(tab, .viewAsPreviewGrid, .previewGrid) }
            tab.perform(.sidecarsFolded)
            let jpeg = DiskPath(tab.folderPath).appending("IMG_0003.JPG")
            let raw = DiskPath(tab.folderPath).appending("IMG_0003.ARW")
            #expect(
                await waitUntil {
                    tab.content.sidecarMark(for: raw) == "XMP" && tab.content.sidecarMark(for: jpeg) == nil
                })
            try says("JPG")
            tab.search.session.rerun()
            #expect(
                await waitUntil(timeout: .seconds(30)) {
                    tab.content.sidecarMark(for: jpeg) == "XMP" && tab.content.sidecarMark(for: raw) == nil
                })
            await window.close()
        }

        // Rename gives the sidecars the picture's new name, each in its own form, in one step of Undo.
        @Test func renameRenamesTheSidecarsInOneUndo() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            // The rename field goes where the caption is drawn: the Previews view is laid out first.
            window.harness.layout(tab)
            let picture = path(window, "IMG_0002.JPG")
            tab.content.select(paths: [picture])
            tab.content.beginRename(path: picture)
            tab.content.renameSubmitted("Trip.JPG")
            #expect(await waitUntil { window.exists("Trip.JPG") && window.exists("Trip.JPG.xmp") })
            #expect(!window.exists("IMG_0002.JPG.xmp"))
            #expect(await waitUntil { !tab.isWriteLocked })
            let other = path(window, "IMG_0001.JPG")
            tab.content.select(paths: [other])
            tab.content.beginRename(path: other)
            tab.content.renameSubmitted("Beach.jpg")
            #expect(await waitUntil { window.exists("Beach.jpg") && window.exists("Beach.xmp") })
            #expect(await waitUntil { !tab.isWriteLocked })
            tab.perform(.undo)
            #expect(await waitUntil { window.exists("IMG_0001.JPG") && window.exists("IMG_0001.xmp") })
            #expect(!window.exists("Beach.jpg") && !window.exists("Beach.xmp"))
            await window.close()
        }

        // The Rename sheet takes a sidecar a RAW and its JPEG share along when both are renamed to one new name; given
        // two names, each takes one: the last the sidecar itself, the other a copy.
        @Test func theRenameSheetTakesASharedSidecarWhenItsPicturesGoTogether() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            let request = BatchRenameRequest(items: [
                .init(sourcePath: path(window, "IMG_0003.ARW"), destinationName: "Trip_0003.ARW", isFolder: false),
                .init(sourcePath: path(window, "IMG_0003.JPG"), destinationName: "Trip_0003.JPG", isFolder: false),
            ])
            _ = await tab.writeActions?.batchRename(request)
            #expect(await waitUntil { window.exists("Trip_0003.ARW") && window.exists("Trip_0003.xmp") })
            #expect(!window.exists("IMG_0003.xmp"))
            #expect(await waitUntil { !tab.isWriteLocked })
            // The pane lists the new names, and the sidecar as theirs, before a request is made of them: a Rename sheet
            // takes its items from what the list shows, which a request made here by hand would otherwise run ahead of.
            #expect(
                await waitUntil {
                    tab.content.sidecarFiles(for: DiskPath(path(window, "Trip_0003.ARW"))).map(\.name)
                        == ["Trip_0003.xmp"]
                })
            let apart = BatchRenameRequest(items: [
                .init(sourcePath: path(window, "Trip_0003.ARW"), destinationName: "A.ARW", isFolder: false),
                .init(sourcePath: path(window, "Trip_0003.JPG"), destinationName: "B.JPG", isFolder: false),
            ])
            _ = await tab.writeActions?.batchRename(apart)
            #expect(await waitUntil { window.exists("A.ARW") && window.exists("B.JPG") })
            #expect(await waitUntil { window.exists("A.xmp") && window.exists("B.xmp") })
            #expect(!window.exists("Trip_0003.xmp"))
            await window.close()
        }

        // The Rename sheet opened from Previews folded, as a person opens it: the pictures selected, Rename, Add Text,
        // the Rename button. Each picture's sidecars take its new name; a picture with none is renamed alone.
        @Test func theRenameSheetOpenedFromPreviewsRenamesTheSidecars() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            window.select(["IMG_0001.JPG", "IMG_0002.JPG", "IMG_0004.JPG"])
            tab.perform(.renameSelection)
            #expect(await waitUntil { tab.batchRenameSheet.map { !$0.model.checking } ?? false })
            let sheet = try #require(tab.batchRenameSheet)
            tab.window?.contentView?.layoutSubtreeIfNeeded()
            sheet.modeControl.choose(.add)
            batchRenameType(sheet.addTextField, "-old")
            sheet.renameButton.perform()
            #expect(await waitUntil { window.exists("IMG_0001-old.JPG") && window.exists("IMG_0004-old.JPG") })
            #expect(await waitUntil { !tab.isWriteLocked })
            #expect(window.exists("IMG_0001-old.xmp") && !window.exists("IMG_0001.xmp"))
            #expect(window.exists("IMG_0002-old.JPG.xmp") && !window.exists("IMG_0002.JPG.xmp"))
            await window.close()
        }

        // With no pane folding sidecars, a write's paths aren't grouped at all: thousands from many folders cost
        // nothing here (grouping each against every folder seen took seconds).
        @Test func manyPathsFromManyFoldersCostNothingWhileNothingFolds() async throws {
            let window = try await open()
            let paths = (0..<20_000).map { "/Library/f\($0 % 2_000)/item\($0).jpg" }
            let (carried, seconds) = CPUTime.measureThread {
                window.tab.sidecarsCarried(with: paths, onlyWhenAllGo: false)
            }
            #expect(carried.isEmpty && seconds < 0.2, "\(seconds)")
            // Folding in this tab, they are grouped in one pass.
            await fold(window)
            let folded = CPUTime.measureThread { window.tab.sidecarsCarried(with: paths, onlyWhenAllGo: false) }
            #expect(folded.value.isEmpty && folded.seconds < 0.5, "\(folded.seconds)")
            await window.close()
        }

        // A name a sidecar would take is taken: the rename is refused as a rename of one item is, and nothing moves.
        @Test func aNameTakenByASidecarsNewNameRefusesTheRename() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            let picture = path(window, "IMG_0001.JPG")
            let outcome = await tab.writeActions?.rename(picture, to: "orphan.JPG")
            #expect(outcome == .error(message: "An item named \u{201C}orphan.xmp\u{201D} already exists."))
            #expect(window.exists("IMG_0001.JPG") && window.exists("IMG_0001.xmp") && !window.exists("orphan.JPG"))
            await window.close()
        }

        // A link that leads nowhere at a sidecar's new name takes the name as any item does: the rename is refused
        // before anything is renamed. The picture's own name in other capitals is its own.
        @Test func aBrokenLinkAtASidecarsNewNameRefusesTheRename() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            try FileManager.default.createSymbolicLink(
                atPath: path(window, "Trip.xmp"), withDestinationPath: path(window, "gone.xmp"))
            let picture = path(window, "IMG_0001.JPG")
            let outcome = await tab.writeActions?.rename(picture, to: "Trip.JPG")
            #expect(outcome == .error(message: "An item named \u{201C}Trip.xmp\u{201D} already exists."))
            #expect(window.exists("IMG_0001.JPG") && window.exists("IMG_0001.xmp") && !window.exists("Trip.JPG"))
            let folder = NodePath.dirname(picture)
            #expect(!WindowWriteActions.nameIsTaken("img_0001.jpg", in: folder, byOtherThan: "IMG_0001.JPG"))
            #expect(WindowWriteActions.nameIsTaken("IMG_0002.JPG", in: folder, byOtherThan: "IMG_0001.JPG"))
            #expect(WindowWriteActions.nameIsTaken("IMG_0001.JPG", in: folder, byOtherThan: ""))
            #expect(!WindowWriteActions.nameIsTaken("free.JPG", in: folder, byOtherThan: "IMG_0001.JPG"))
            await window.close()
        }

        // Copy, Move and Duplicate take the sidecars along.
        @Test func copyMoveAndDuplicateCarryTheSidecars() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            let alpha = window.harness.folder.appending("Alpha").path
            let beta = window.harness.folder.appending("Beta").path
            let actions = try #require(tab.writeActions)
            _ = await actions.copyTo([path(window, "IMG_0001.JPG")], destination: alpha)
            #expect(await waitUntil { FileManager.default.fileExists(atPath: alpha + "/IMG_0001.xmp") })
            #expect(FileManager.default.fileExists(atPath: alpha + "/IMG_0001.JPG"))
            #expect(await waitUntil { !tab.isWriteLocked })
            _ = await actions.moveTo([path(window, "IMG_0002.JPG")], destination: beta)
            #expect(await waitUntil { FileManager.default.fileExists(atPath: beta + "/IMG_0002.JPG.xmp") })
            #expect(!window.exists("IMG_0002.JPG") && !window.exists("IMG_0002.JPG.xmp"))
            #expect(await waitUntil { !tab.isWriteLocked })
            window.select(["IMG_0001.JPG"])
            tab.perform(.duplicateSelection)
            #expect(await waitUntil { window.exists("IMG_0001 copy.JPG") && window.exists("IMG_0001 copy.xmp") })
            await window.close()
        }

        // A move of one picture of a pair takes a copy of the sidecar they share, so the one left keeps it, and one
        // Undo takes the copy away; both moved, the sidecar goes with them.
        @Test func aMoveOfOneOfAPairTakesACopyOfTheSharedSidecar() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            let beta = window.harness.folder.appending("Beta").path
            func inBeta(_ name: String) -> Bool { FileManager.default.fileExists(atPath: beta + "/" + name) }
            let actions = try #require(tab.writeActions)
            _ = await actions.moveTo([path(window, "IMG_0003.JPG")], destination: beta)
            #expect(await waitUntil { inBeta("IMG_0003.JPG") && inBeta("IMG_0003.xmp") })
            #expect(await waitUntil { !tab.isWriteLocked })
            #expect(!window.exists("IMG_0003.JPG") && window.exists("IMG_0003.ARW") && window.exists("IMG_0003.xmp"))
            tab.perform(.undo)
            #expect(await waitUntil { window.exists("IMG_0003.JPG") && !inBeta("IMG_0003.xmp") })
            #expect(await waitUntil { !tab.isWriteLocked })
            #expect(window.exists("IMG_0003.xmp") && !inBeta("IMG_0003.JPG"))
            #expect(await waitUntil { tab.content.entries.count == 7 })
            _ = await actions.moveTo([path(window, "IMG_0003.ARW"), path(window, "IMG_0003.JPG")], destination: beta)
            #expect(await waitUntil { inBeta("IMG_0003.ARW") && inBeta("IMG_0003.JPG") && inBeta("IMG_0003.xmp") })
            #expect(await waitUntil { !window.exists("IMG_0003.xmp") })
            await window.close()
        }

        // How a copy or move takes the sidecars folded into its pictures: a copy copies them, a move moves those that
        // go wholly with the pictures moved and copies one a picture left behind shares, but not into its own folder.
        @Test func aMoveCopiesTheSidecarsAPictureLeftBehindShares() {
            let jpeg = "/S/IMG_1.JPG"
            let own = "/S/IMG_1.xmp"
            let pair = "/S/IMG_3.JPG"
            let shared = "/S/IMG_3.xmp"
            let copied = WindowWriteActions.withCarriedSidecars(
                mode: .copy, sources: [jpeg], cutSources: nil, carried: [own, shared], movedWhole: [], destination: "/D"
            )
            #expect(copied.mode == .copy && copied.sources == [jpeg, own, shared] && copied.cutSources == nil)
            let moved = WindowWriteActions.withCarriedSidecars(
                mode: .cut, sources: [jpeg], cutSources: nil, carried: [own], movedWhole: [DiskPath(own)],
                destination: "/D")
            #expect(moved.mode == .cut && moved.sources == [jpeg, own] && moved.cutSources == nil)
            let parted = WindowWriteActions.withCarriedSidecars(
                mode: .cut, sources: [jpeg, pair], cutSources: nil, carried: [own, shared], movedWhole: [DiskPath(own)],
                destination: "/D")
            #expect(parted.mode == .copy && parted.sources == [jpeg, pair, own, shared])
            #expect(parted.cutSources == [jpeg, pair, own])
            let home = WindowWriteActions.withCarriedSidecars(
                mode: .cut, sources: [pair], cutSources: nil, carried: [shared], movedWhole: [], destination: "/S")
            #expect(home.mode == .copy && home.sources == [pair] && home.cutSources == [pair])
        }

        // Renaming a RAW alone gives it a copy, under its new name, of the sidecar it shares with its JPEG, which keeps
        // the sidecar; one Undo takes the copy away. A new name that leaves the sidecar's as it is copies nothing.
        @Test func renamingOneOfAPairCopiesTheSharedSidecar() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            let actions = try #require(tab.writeActions)
            _ = await actions.rename(path(window, "IMG_0003.ARW"), to: "Trip.ARW")
            #expect(await waitUntil { window.exists("Trip.ARW") && window.exists("Trip.xmp") })
            #expect(await waitUntil { !tab.isWriteLocked })
            #expect(window.exists("IMG_0003.xmp") && window.exists("IMG_0003.JPG") && !window.exists("IMG_0003.ARW"))
            tab.perform(.undo)
            #expect(await waitUntil { window.exists("IMG_0003.ARW") && !window.exists("Trip.xmp") })
            #expect(await waitUntil { !tab.isWriteLocked })
            #expect(window.exists("IMG_0003.xmp") && !window.exists("Trip.ARW"))
            #expect(await waitUntil { tab.content.entries.count == 7 })
            _ = await actions.rename(path(window, "IMG_0003.JPG"), to: "IMG_0003.jpeg")
            #expect(await waitUntil { window.exists("IMG_0003.jpeg") })
            #expect(await waitUntil { !tab.isWriteLocked })
            let sidecars = try FileManager.default.contentsOfDirectory(atPath: window.folder.path)
                .filter { $0.hasSuffix(".xmp") }.sorted()
            #expect(sidecars == ["IMG_0001.xmp", "IMG_0002.JPG.xmp", "IMG_0003.xmp", "orphan.xmp"])
            await window.close()
        }

        // On a disk that ignores case, changing only the case of one picture of a pair renames it alone: the sidecar
        // still matches it, so no copy is made.
        @Test func aCaseOnlyRenameOfOneOfAPairCopiesNothing() async throws {
            let window = try await open()
            let tab = window.tab
            guard try NativeFS.isCaseSensitive(window.folder.path) != true else { return }
            await fold(window)
            let outcome = await tab.writeActions?.rename(path(window, "IMG_0003.ARW"), to: "img_0003.ARW")
            #expect(
                outcome.map { if case .queued = $0 { true } else { false } } == true, "\(String(describing: outcome))")
            #expect(await waitUntil { !tab.isWriteLocked })
            let names = try FileManager.default.contentsOfDirectory(atPath: window.folder.path)
            #expect(names.contains("img_0003.ARW") && names.contains("IMG_0003.xmp"))
            #expect(!names.contains("img_0003.xmp"))
            await window.close()
        }

        // Cut of one picture of a pair, pasted into its own folder, does nothing, as a paste of what is already there
        // does: the sidecar to be copied isn't copied beside itself.
        @Test func aCutOfOneOfAPairPastedIntoItsOwnFolderDoesNothing() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            window.select(["IMG_0003.JPG"])
            tab.perform(.cutSelection)
            #expect(mode(tab, "IMG_0003.xmp") == .copy)
            let before = try FileManager.default.contentsOfDirectory(atPath: window.folder.path).sorted()
            let outcome = await tab.writeActions?.pasteFromClipboard(into: window.folder.path)
            #expect(outcome == .cancelled)
            #expect(await waitUntil { !tab.isWriteLocked })
            #expect(try FileManager.default.contentsOfDirectory(atPath: window.folder.path).sorted() == before)
            await window.close()
        }

        // The sidecars a paste leaves out with a picture of theirs left where it is: those to be copied into that very
        // folder, named after the picture, told from the names alone.
        @Test func aSidecarToBeCopiedBesideAPictureLeftInPlaceIsLeftOut() {
            #expect(
                WindowWriteActions.sidecarsBeside(
                    ["/S/IMG_3.JPG"], copied: ["/S/IMG_3.xmp", "/S/IMG_1.xmp", "/T/IMG_3.xmp"], in: "/S")
                    == ["/S/IMG_3.xmp"])
            #expect(WindowWriteActions.sidecarsBeside([], copied: ["/S/IMG_3.xmp"], in: "/S").isEmpty)
            // The RAW copied beside the JPEG left in place takes a copy of the sidecar: it goes.
            #expect(
                WindowWriteActions.sidecarsBeside(
                    ["/S/IMG_3.JPG"], copied: ["/S/IMG_3.ARW", "/S/IMG_3.xmp"], in: "/S"
                ).isEmpty)
        }

        // A name a copy would take is taken: the rename is refused, and nothing moves.
        @Test func aNameTakenByACopyRefusesTheRename() async throws {
            let window = try await open(extra: ["Trip.xmp"])
            let tab = window.tab
            await fold(window)
            let outcome = await tab.writeActions?.rename(path(window, "IMG_0003.ARW"), to: "Trip.ARW")
            #expect(outcome == .error(message: "An item named \u{201C}Trip.xmp\u{201D} already exists."))
            #expect(window.exists("IMG_0003.ARW") && !window.exists("Trip.ARW"))
            await window.close()
        }

        // New Folder with Selection of one picture of a pair copies the sidecar they share in, and the other keeps it.
        @Test func newFolderWithOneOfAPairTakesACopyOfTheSharedSidecar() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            let actions = try #require(tab.writeActions)
            _ = await actions.newFolderWithSelection([path(window, "IMG_0003.JPG")], in: tab.folderPath)
            #expect(await waitUntil { !window.exists("IMG_0003.JPG") })
            #expect(await waitUntil { !tab.isWriteLocked })
            let made = try FileManager.default.contentsOfDirectory(atPath: window.folder.path).filter {
                window.exists($0 + "/IMG_0003.JPG")
            }
            #expect(made.count == 1 && made.allSatisfy { window.exists($0 + "/IMG_0003.xmp") })
            #expect(window.exists("IMG_0003.xmp") && window.exists("IMG_0003.ARW"))
            await window.close()
        }

        // Shown as files, nothing is carried, and a sidecar selected is acted on alone.
        @Test func asFilesNothingIsCarried() async throws {
            let window = try await open()
            let tab = window.tab
            window.select(["IMG_0001.JPG"])
            tab.perform(.trashSelection)
            #expect(await waitUntil { !window.exists("IMG_0001.JPG") })
            #expect(await waitUntil { !tab.isWriteLocked })
            #expect(window.exists("IMG_0001.xmp"))
            #expect(await waitUntil { tab.content.entries.count == 9 })
            window.select(["IMG_0002.JPG.xmp"])
            tab.perform(.trashSelection)
            #expect(await waitUntil { !window.exists("IMG_0002.JPG.xmp") })
            #expect(window.exists("IMG_0002.JPG"))
            await window.close()
        }

        // The pane's choice is to fold, but it shows the List: a write from it carries nothing, as the files it acts on
        // are those it shows.
        @Test func aWriteFromAnotherViewCarriesNothing() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            await show(tab, .viewAsDetails, .details)
            let alpha = window.harness.folder.appending("Alpha").path
            let actions = try #require(tab.writeActions)
            _ = await actions.copyTo([path(window, "IMG_0001.JPG")], destination: alpha)
            #expect(await waitUntil { FileManager.default.fileExists(atPath: alpha + "/IMG_0001.JPG") })
            #expect(await waitUntil { !tab.isWriteLocked })
            #expect(!FileManager.default.fileExists(atPath: alpha + "/IMG_0001.xmp"))
            window.select(["IMG_0003.ARW", "IMG_0003.JPG"])
            tab.perform(.trashSelection)
            #expect(await waitUntil { !window.exists("IMG_0003.ARW") && !window.exists("IMG_0003.JPG") })
            #expect(await waitUntil { !tab.isWriteLocked })
            #expect(window.exists("IMG_0003.xmp"))
            await window.close()
        }

        // Two panes on one folder: the pane the command comes from decides. From a List beside a Preview Grid that folds,
        // the picture goes alone; from the Grid, beside the List, its sidecar goes with it.
        @Test func thePaneTheCommandComesFromDecides() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            let grid = tab.activePane
            let list = tab.openSecondPane(at: grid.content.folderPath)
            tab.activate(list)
            await show(tab, .viewAsDetails, .details)
            #expect(await waitUntil { list.content.entries.count == 10 })
            #expect(grid.content.foldsSidecars && !list.content.foldsSidecars)
            window.select(["IMG_0001.JPG"])
            tab.perform(.trashSelection)
            #expect(await waitUntil { !window.exists("IMG_0001.JPG") })
            #expect(await waitUntil { !tab.isWriteLocked })
            #expect(window.exists("IMG_0001.xmp"))
            tab.activate(grid)
            window.select(["IMG_0002.JPG"])
            tab.perform(.trashSelection)
            #expect(await waitUntil { !window.exists("IMG_0002.JPG") && !window.exists("IMG_0002.JPG.xmp") })
            await window.close()
        }

        // MARK: The clipboard

        /// The names on the clipboard, sorted.
        private func onClipboard(_ tab: MainWindowController) -> [String] {
            tab.services.clipboard.contents.sourcePaths.map(NodePath.basename).sorted()
        }

        private func mode(_ tab: MainWindowController, _ name: String) -> ClipboardMode? {
            tab.services.clipboard.contents.picks.first { NodePath.basename($0.path) == name }?.mode
        }

        /// The right-click menu's Copy Instead of Moving (or Move Instead of Copying) on one item.
        private func switchMode(_ window: WritingWindow, _ name: String) {
            let path = path(window, name)
            window.tab.contextMenuClipboardAction(
                .switchClipboardMode,
                ContextMenuSubject(surface: .content, scope: .selection, paths: [path], targetPath: path, entries: []))
        }

        // Copy and Cut put a picture's sidecars on with it, and a paste takes them along.
        @Test func copyAndCutTakeTheSidecarsAndAPasteTakesThemAlong() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            window.select(["IMG_0001.JPG"])
            tab.perform(.copySelection)
            #expect(onClipboard(tab) == ["IMG_0001.JPG", "IMG_0001.xmp"])
            window.select(["IMG_0002.JPG"])
            tab.perform(.cutSelection)
            #expect(onClipboard(tab) == ["IMG_0002.JPG", "IMG_0002.JPG.xmp"])
            let alpha = window.harness.folder.appending("Alpha").path
            _ = await tab.writeActions?.pasteFromClipboard(into: alpha)
            #expect(await waitUntil { FileManager.default.fileExists(atPath: alpha + "/IMG_0002.JPG.xmp") })
            #expect(await waitUntil { !window.exists("IMG_0002.JPG") && !window.exists("IMG_0002.JPG.xmp") })
            await window.close()
        }

        // Add to Copied Items and Add to Cut Items bring a picture's sidecars, as Copy and Cut do.
        @Test func theAddsBringTheSidecars() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            window.select(["IMG_0001.JPG"])
            tab.perform(.addToCopied)
            #expect(onClipboard(tab) == ["IMG_0001.JPG", "IMG_0001.xmp"])
            window.select(["IMG_0002.JPG"])
            tab.perform(.addToCut)
            #expect(onClipboard(tab) == ["IMG_0001.JPG", "IMG_0001.xmp", "IMG_0002.JPG", "IMG_0002.JPG.xmp"])
            #expect(mode(tab, "IMG_0002.JPG.xmp") == .cut && mode(tab, "IMG_0001.xmp") == .copy)
            await window.close()
        }

        // A sidecar a RAW and its JPEG share, on the clipboard with the RAW to be copied: adding the JPEG to be moved
        // leaves it to be copied with the RAW.
        @Test func anAddLeavesASharedSidecarWithThePictureThatHasIt() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            window.select(["IMG_0003.ARW"])
            tab.perform(.copySelection)
            #expect(onClipboard(tab) == ["IMG_0003.ARW", "IMG_0003.xmp"])
            window.select(["IMG_0003.JPG"])
            tab.perform(.addToCut)
            #expect(onClipboard(tab) == ["IMG_0003.ARW", "IMG_0003.JPG", "IMG_0003.xmp"])
            #expect(mode(tab, "IMG_0003.JPG") == .cut && mode(tab, "IMG_0003.xmp") == .copy)
            await window.close()
        }

        // Remove from Clipboard takes a picture's sidecars off with it, but a shared one only with the last of its
        // pictures.
        @Test func removeFromClipboardTakesTheSidecarsOffWithTheLastOfTheirPictures() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            window.select(["IMG_0001.JPG", "IMG_0003.ARW", "IMG_0003.JPG"])
            tab.perform(.copySelection)
            #expect(
                onClipboard(tab) == ["IMG_0001.JPG", "IMG_0001.xmp", "IMG_0003.ARW", "IMG_0003.JPG", "IMG_0003.xmp"])
            window.select(["IMG_0003.JPG"])
            tab.perform(.removeFromClipboard)
            #expect(onClipboard(tab) == ["IMG_0001.JPG", "IMG_0001.xmp", "IMG_0003.ARW", "IMG_0003.xmp"])
            window.select(["IMG_0003.ARW"])
            tab.perform(.removeFromClipboard)
            #expect(onClipboard(tab) == ["IMG_0001.JPG", "IMG_0001.xmp"])
            window.select(["IMG_0001.JPG"])
            tab.perform(.removeFromClipboard)
            #expect(onClipboard(tab).isEmpty)
            await window.close()
        }

        // Copy Instead of Moving switches a picture's sidecars with it; a shared one is moved only while every picture of
        // it is, so it is copied once either is.
        @Test func copyInsteadOfMovingSwitchesTheSidecars() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            window.select(["IMG_0001.JPG", "IMG_0003.ARW", "IMG_0003.JPG"])
            tab.perform(.cutSelection)
            switchMode(window, "IMG_0001.JPG")
            #expect(mode(tab, "IMG_0001.JPG") == .copy && mode(tab, "IMG_0001.xmp") == .copy)
            #expect(mode(tab, "IMG_0003.xmp") == .cut)
            switchMode(window, "IMG_0003.JPG")
            #expect(mode(tab, "IMG_0003.JPG") == .copy && mode(tab, "IMG_0003.xmp") == .copy)
            switchMode(window, "IMG_0003.ARW")
            #expect(mode(tab, "IMG_0003.ARW") == .copy && mode(tab, "IMG_0003.xmp") == .copy)
            // Both to be moved again: so is the sidecar.
            switchMode(window, "IMG_0003.JPG")
            #expect(mode(tab, "IMG_0003.xmp") == .copy)
            switchMode(window, "IMG_0003.ARW")
            #expect(mode(tab, "IMG_0003.ARW") == .cut && mode(tab, "IMG_0003.xmp") == .cut)
            await window.close()
        }

        // Cut of one picture of a pair puts the sidecar they share on to be copied, so the one left keeps it; with the
        // other added to be moved, it is moved; with that one taken off again, copied. Pasted, the picture moves and
        // the sidecar is copied.
        @Test func aCutOfOneOfAPairCopiesTheSharedSidecar() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            window.select(["IMG_0003.JPG"])
            tab.perform(.cutSelection)
            #expect(onClipboard(tab) == ["IMG_0003.JPG", "IMG_0003.xmp"])
            #expect(mode(tab, "IMG_0003.JPG") == .cut && mode(tab, "IMG_0003.xmp") == .copy)
            window.select(["IMG_0003.ARW"])
            tab.perform(.addToCut)
            #expect(mode(tab, "IMG_0003.ARW") == .cut && mode(tab, "IMG_0003.xmp") == .cut)
            tab.perform(.removeFromClipboard)
            #expect(onClipboard(tab) == ["IMG_0003.JPG", "IMG_0003.xmp"])
            #expect(mode(tab, "IMG_0003.xmp") == .copy)
            let alpha = window.harness.folder.appending("Alpha").path
            _ = await tab.writeActions?.pasteFromClipboard(into: alpha)
            #expect(await waitUntil { FileManager.default.fileExists(atPath: alpha + "/IMG_0003.xmp") })
            #expect(await waitUntil { !window.exists("IMG_0003.JPG") })
            #expect(FileManager.default.fileExists(atPath: alpha + "/IMG_0003.JPG"))
            #expect(window.exists("IMG_0003.xmp") && window.exists("IMG_0003.ARW"))
            await window.close()
        }

        // Where sidecars show as files, the clipboard's commands take the items alone: at first, and in Preview Rows
        // while only Preview Grid folds.
        @Test func asFilesTheClipboardsCommandsTakeTheItemsAlone() async throws {
            let window = try await open()
            let tab = window.tab
            window.select(["IMG_0001.JPG"])
            tab.perform(.addToCopied)
            #expect(onClipboard(tab) == ["IMG_0001.JPG"])
            await fold(window)
            await show(tab, .viewAsPreviewRows, .previewRows)
            #expect(await waitUntil { tab.content.entries.count == 10 })
            window.select(["IMG_0002.JPG"])
            tab.perform(.addToCopied)
            tab.perform(.copySelection)
            #expect(onClipboard(tab) == ["IMG_0002.JPG"])
            await window.close()
        }

        // A sidecar taken off the clipboard on its own (its list shows sidecars as items) stays off when the clipboard
        // is pasted, though the pane still folds it into its picture.
        @Test func aSidecarTakenOffTheClipboardStaysOffWhenPasted() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            window.select(["IMG_0001.JPG"])
            tab.perform(.copySelection)
            let clipboard = tab.services.clipboard
            let sidecar = try #require(clipboard.contents.sourcePaths.first { $0.hasSuffix("/IMG_0001.xmp") })
            clipboard.set(
                ClipboardRules.removeItem(clipboard.contents, sidecar), follows: clipboard.contents.capturedAt,
                from: tab.windowID)
            let alpha = window.harness.folder.appending("Alpha").path
            _ = await tab.writeActions?.pasteFromClipboard(into: alpha)
            #expect(await waitUntil { FileManager.default.fileExists(atPath: alpha + "/IMG_0001.JPG") })
            #expect(await waitUntil { !tab.isWriteLocked })
            #expect(!FileManager.default.fileExists(atPath: alpha + "/IMG_0001.xmp"))
            await window.close()
        }

        // MARK: Other writes

        // New Folder with Selection and Compress take the sidecars along.
        @Test func newFolderWithSelectionAndCompressCarryTheSidecars() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            let actions = try #require(tab.writeActions)
            _ = await actions.newFolderWithSelection([path(window, "IMG_0001.JPG")], in: tab.folderPath)
            #expect(await waitUntil { !window.exists("IMG_0001.JPG") && !window.exists("IMG_0001.xmp") })
            #expect(await waitUntil { !tab.isWriteLocked })
            let made = try FileManager.default.contentsOfDirectory(atPath: window.folder.path).filter {
                window.exists($0 + "/IMG_0001.JPG")
            }
            #expect(made.count == 1 && made.allSatisfy { window.exists($0 + "/IMG_0001.xmp") })
            // Two items make "Archive.zip"; the picture alone would make "IMG_0002.JPG.zip".
            _ = await actions.compress([path(window, "IMG_0002.JPG")])
            #expect(await waitUntil { window.exists("Archive.zip") })
            #expect(!window.exists("IMG_0002.JPG.zip"))
            await window.close()
        }

        // Save as Template keeps the file chosen alone: New File lists each file in the Templates folder as one.
        @Test func saveAsTemplateTakesThePictureAlone() async throws {
            let window = try await open()
            let tab = window.tab
            let home = try TemporaryDirectory(prefix: "filetrail-templates")
            let templates = home.path + "/Templates"
            MainWindowController.templatesFolderPath = templates
            await fold(window)
            tab.saveAsTemplate([path(window, "IMG_0001.JPG")])
            #expect(await waitUntil { FileManager.default.fileExists(atPath: templates + "/IMG_0001.JPG") })
            #expect(await waitUntil { !tab.isWriteLocked })
            #expect(!FileManager.default.fileExists(atPath: templates + "/IMG_0001.xmp"))
            await window.close()
        }

        // A drop takes the sidecars only from the app's own drag, from this window or another; a drag from another app
        // (Finder) is the items it names.
        @Test func onlyTheAppsOwnDragTakesTheSidecars() {
            let items = [DragItem(path: "/Shoot/IMG_0001.JPG", kind: .file)]
            func session(_ surface: DragSourceSurface, _ items: [DragItem]) -> DragSession {
                DragSession(sourceSurface: surface, sourceItems: items, leadPath: items[0].path, leadKind: .file)
            }
            let dropped = session(.external, items)
            #expect(TabDragDrop.carriesSidecars(session(.content, items), own: nil))
            #expect(!TabDragDrop.carriesSidecars(dropped, own: nil))
            #expect(TabDragDrop.carriesSidecars(dropped, own: session(.content, items)))
            #expect(
                !TabDragDrop.carriesSidecars(
                    dropped, own: session(.content, [DragItem(path: "/Shoot/IMG_0002.JPG", kind: .file)])))
        }

        // The app's own drag takes the sidecars the pane it came from folds, whatever the window dropped on shows: from
        // a Preview Grid that folds, a picture's sidecar goes with it, beside a List of the same folder; from the List,
        // or from a pane showing another folder, none.
        @Test func aDragTakesTheSidecarsOfThePaneItCameFrom() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            let grid = tab.activePane
            let list = tab.openSecondPane(at: grid.content.folderPath)
            tab.activate(list)
            await show(tab, .viewAsDetails, .details)
            #expect(await waitUntil { list.content.entries.count == 10 })
            let pictures = [path(window, "IMG_0001.JPG"), path(window, "IMG_0003.ARW")]
            #expect(
                TabDragDrop.sidecars(of: pictures, foldedIn: grid).map(NodePath.basename).sorted() == [
                    "IMG_0001.xmp", "IMG_0003.xmp",
                ])
            #expect(TabDragDrop.sidecars(of: pictures, foldedIn: list).isEmpty)
            // A move of the JPEG alone copies the sidecar it shares with the RAW; of both, moves it.
            let jpeg = TabDragDrop.draggedSidecars(of: [path(window, "IMG_0003.JPG")], foldedIn: grid)
            #expect(jpeg.carried.map(NodePath.basename) == ["IMG_0003.xmp"] && jpeg.movedWhole.isEmpty)
            let pair = TabDragDrop.draggedSidecars(
                of: [path(window, "IMG_0003.ARW"), path(window, "IMG_0003.JPG")], foldedIn: grid)
            #expect(pair.movedWhole == [DiskPath(path(window, "IMG_0003.xmp"))])
            let elsewhere = ["/Elsewhere/IMG_0001.JPG"]
            #expect(TabDragDrop.sidecars(of: elsewhere, foldedIn: grid).isEmpty)
            await window.close()
        }

        // A drag out of the app (to Finder, the Dock's Trash, any app) puts on the pasteboard, after the pictures, the
        // sidecars folded into them that go wholly with them: a sidecar a picture left behind shares stays off it, as
        // another app can't copy it in place of a move. Shown as files, the pictures go alone.
        @Test func aDragOutOfTheAppCarriesTheSidecarsThatGoWhole() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            let grid = tab.activePane
            func out(_ names: [String]) -> [String] {
                TabDragDrop.sidecarsOut(of: names.map { path(window, $0) }, foldedIn: grid).map(NodePath.basename)
            }
            #expect(out(["IMG_0001.JPG", "IMG_0002.JPG"]) == ["IMG_0001.xmp", "IMG_0002.JPG.xmp"])
            #expect(out(["IMG_0003.JPG"]).isEmpty)
            #expect(out(["IMG_0003.JPG", "IMG_0003.ARW"]) == ["IMG_0003.xmp"])
            #expect(out(["IMG_0004.JPG", "notes.txt"]).isEmpty)
            tab.perform(.sidecarsAsFiles)
            #expect(await waitUntil { !tab.content.foldsSidecars })
            #expect(out(["IMG_0001.JPG"]).isEmpty)
            await window.close()
        }

        // Dropped on another window of the app, its own drag is read from the pasteboard with those sidecars after its
        // items: it is still the app's own drag, its items are the pictures dragged, and the drop takes the sidecars
        // from the pane they came from, so none is taken twice. The app's drag dropped on its own window is its items
        // as they are.
        @Test func theAppsOwnDragReadBackLeavesTheSidecarsItPutOnThePasteboard() {
            func session(_ surface: DragSourceSurface, _ paths: [String]) -> DragSession {
                DragSession(
                    sourceSurface: surface, sourceItems: paths.map { DragItem(path: $0, kind: .file) },
                    leadPath: paths[0], leadKind: .file)
            }
            let pictures = ["/Shoot/A.JPG", "/Shoot/B.JPG", "/Shoot/C.JPG"]
            let sidecars = ["/Shoot/A.xmp", "/Shoot/B.xmp"]
            let own = session(.content, pictures)
            let read = session(.external, pictures + sidecars)
            #expect(TabDragDrop.carriesSidecars(read, own: own, onPasteboard: sidecars))
            #expect(!TabDragDrop.carriesSidecars(read, own: own))
            #expect(TabDragDrop.draggedItems(read, onPasteboard: sidecars).facts.sourcePaths == pictures)
            #expect(TabDragDrop.draggedItems(read, onPasteboard: sidecars).leadPath == "/Shoot/A.JPG")
            // The drag on its own window: nothing is taken off its items.
            #expect(TabDragDrop.draggedItems(own, onPasteboard: sidecars).facts.sourcePaths == pictures)
            // Finder's drag of the same pictures alone takes none.
            #expect(!TabDragDrop.carriesSidecars(session(.external, pictures), own: own, onPasteboard: sidecars))
        }

        // MARK: The Rename sheet

        /// The sheet's rows as "old > new", a sidecar's set in under its picture's.
        private func rows(_ sheet: BatchRenameSheetView) -> [String] {
            sheet.preview.rows.map { ($0.isSidecar ? "  " : "") + $0.oldName + " > " + ($0.newName ?? "-") }
        }

        /// The sheet opened on `names` from Previews folded, once its checks are back.
        private func renameSheet(_ window: WritingWindow, _ names: [String]) async throws -> BatchRenameSheetView {
            await fold(window)
            window.select(names)
            window.tab.perform(.renameSelection)
            #expect(await waitUntil { window.tab.batchRenameSheet.map { !$0.model.checking } ?? false })
            return try #require(window.tab.batchRenameSheet)
        }

        // Each picture's sidecars are listed under it with the names they take, and the rename asks for them.
        @Test func theRenameSheetListsEachPicturesSidecarsUnderIt() async throws {
            let window = try await open()
            let sheet = try await renameSheet(
                window, ["IMG_0001.JPG", "IMG_0002.JPG", "IMG_0003.ARW", "IMG_0003.JPG", "IMG_0004.JPG"])
            sheet.modeControl.choose(.add)
            batchRenameType(sheet.addTextField, "-old")
            let expected = [
                "IMG_0001.JPG > IMG_0001-old.JPG", "  IMG_0001.xmp > IMG_0001-old.xmp",
                "IMG_0002.JPG > IMG_0002-old.JPG", "  IMG_0002.JPG.xmp > IMG_0002-old.JPG.xmp",
                "IMG_0003.ARW > IMG_0003-old.ARW", "IMG_0003.JPG > IMG_0003-old.JPG",
                "  IMG_0003.xmp > IMG_0003-old.xmp", "IMG_0004.JPG > IMG_0004-old.JPG",
            ]
            #expect(await waitUntil { rows(sheet) == expected }, "\(rows(sheet))")
            let changed = sheet.preview.rows.first { $0.oldName == "IMG_0002.JPG.xmp" }?.segments
            #expect(
                changed == [
                    NameSegment(text: "IMG_0002", changed: false), NameSegment(text: "-old", changed: true),
                    NameSegment(text: ".JPG", changed: false), NameSegment(text: ".xmp", changed: false),
                ])
            #expect(
                sheet.model.request?.items.map { NodePath.basename($0.sourcePath) }.sorted() == [
                    "IMG_0001.JPG", "IMG_0001.xmp", "IMG_0002.JPG", "IMG_0002.JPG.xmp", "IMG_0003.ARW", "IMG_0003.JPG",
                    "IMG_0003.xmp", "IMG_0004.JPG",
                ])
            #expect(sheet.model.sidecarRenameCount == 3)
            sheet.renameButton.perform()
            #expect(await waitUntil { window.exists("IMG_0003-old.xmp") && window.exists("IMG_0002-old.JPG.xmp") })
            await window.close()
        }

        // A sidecar a RAW and its JPEG share, given two names by a numbered format: each picture takes one, listed under
        // it, the last the sidecar itself and the other a copy, which says who keeps the sidecar.
        @Test func theRenameSheetGivesEachPictureOfASharedSidecarGivenTwoNamesOne() async throws {
            let window = try await open()
            let sheet = try await renameSheet(window, ["IMG_0003.ARW", "IMG_0003.JPG"])
            sheet.modeControl.choose(.format)
            let expected = [
                "IMG_0003.ARW > File 1.ARW", "  IMG_0003.xmp > File 1.xmp", "IMG_0003.JPG > File 2.JPG",
                "  IMG_0003.xmp > File 2.xmp",
            ]
            #expect(await waitUntil { rows(sheet) == expected }, "\(rows(sheet))")
            #expect(sheet.preview.rows[1].note?.text == "A copy: \u{201C}File 2.JPG\u{201D} keeps the sidecar")
            #expect(sheet.preview.rows[3].note == nil)
            let request = try #require(sheet.model.request)
            #expect(
                request.items.filter { $0.sourcePath.hasSuffix("/IMG_0003.xmp") }.map(\.destinationName) == [
                    "File 2.xmp"
                ])
            #expect(request.copies.map(\.destinationName) == ["File 1.xmp"])
            #expect(sheet.model.sidecarRenameCount == 2)
            sheet.renameButton.perform()
            #expect(await waitUntil { window.exists("File 1.xmp") && window.exists("File 2.xmp") })
            #expect(await waitUntil { !window.tab.isWriteLocked })
            #expect(!window.exists("IMG_0003.xmp"))
            // One Undo puts it all back, the copy gone.
            window.tab.perform(.undo)
            #expect(await waitUntil { window.exists("IMG_0003.xmp") && window.exists("IMG_0003.ARW") })
            #expect(await waitUntil { !window.exists("File 1.xmp") && !window.exists("File 2.xmp") })
            await window.close()
        }

        // A RAW renamed in the sheet without the JPEG it shares a sidecar with: the RAW takes a copy under its new
        // name, the JPEG keeps the sidecar, and one Undo takes the copy away.
        @Test func theRenameSheetCopiesASidecarAPictureOutsideItKeeps() async throws {
            let window = try await open()
            let sheet = try await renameSheet(window, ["IMG_0003.ARW", "IMG_0004.JPG"])
            sheet.modeControl.choose(.add)
            batchRenameType(sheet.addTextField, "-old")
            let expected = [
                "IMG_0003.ARW > IMG_0003-old.ARW", "  IMG_0003.xmp > IMG_0003-old.xmp",
                "IMG_0004.JPG > IMG_0004-old.JPG",
            ]
            #expect(await waitUntil { rows(sheet) == expected }, "\(rows(sheet))")
            #expect(sheet.preview.rows[1].note?.text == "A copy: \u{201C}IMG_0003.JPG\u{201D} keeps the sidecar")
            #expect(sheet.model.request?.copies.map(\.destinationName) == ["IMG_0003-old.xmp"])
            sheet.renameButton.perform()
            #expect(await waitUntil { window.exists("IMG_0003-old.ARW") && window.exists("IMG_0003-old.xmp") })
            #expect(await waitUntil { !window.tab.isWriteLocked })
            #expect(window.exists("IMG_0003.xmp") && window.exists("IMG_0003.JPG"))
            window.tab.perform(.undo)
            #expect(await waitUntil { window.exists("IMG_0003.ARW") && !window.exists("IMG_0003-old.xmp") })
            #expect(window.exists("IMG_0003.xmp"))
            await window.close()
        }

        // Two pictures renamed in the sheet giving a sidecar a third keeps one new name: the copy is asked for once, for
        // both of them, so it stays while either is renamed (should the last one's rename fail, the first still needs
        // it).
        @Test func aCopyTwoPicturesGiveOneNameIsForBoth() async throws {
            let window = try await open(extra: ["IMG_0003.HEIC"])
            let sheet = try await renameSheet(window, ["IMG_0003.ARW", "IMG_0003.JPG"])
            sheet.modeControl.choose(.add)
            batchRenameType(sheet.addTextField, "-old")
            let expected = [
                "IMG_0003.ARW > IMG_0003-old.ARW", "IMG_0003.JPG > IMG_0003-old.JPG",
                "  IMG_0003.xmp > IMG_0003-old.xmp",
            ]
            #expect(await waitUntil { rows(sheet) == expected }, "\(rows(sheet))")
            #expect(sheet.preview.rows[2].note?.text == "A copy: \u{201C}IMG_0003.HEIC\u{201D} keeps the sidecar")
            let request = try #require(sheet.model.request)
            #expect(request.copies.map(\.destinationName) == ["IMG_0003-old.xmp"])
            #expect(
                request.copies.map { $0.picturePaths.map(NodePath.basename) } == [["IMG_0003.ARW", "IMG_0003.JPG"]])
            await window.close()
        }

        // A copy's new name taken in the folder gives its picture a number, and the copy the same, as a sidecar's own
        // does.
        @Test func aCopysTakenNameNumbersItsPicture() async throws {
            let window = try await open(extra: ["IMG_0003-old.xmp"])
            // Two items: Rename on one renames it in place.
            let sheet = try await renameSheet(window, ["IMG_0003.ARW", "IMG_0004.JPG"])
            sheet.modeControl.choose(.add)
            batchRenameType(sheet.addTextField, "-old")
            let expected = [
                "IMG_0003.ARW > IMG_0003-old 2.ARW", "  IMG_0003.xmp > IMG_0003-old 2.xmp",
                "IMG_0004.JPG > IMG_0004-old.JPG",
            ]
            #expect(await waitUntil { rows(sheet) == expected }, "\(rows(sheet))")
            #expect(sheet.preview.rows[0].note?.text == "A sidecar\u{2019}s new name is taken: a number is added")
            sheet.onCancel()
            await window.close()
        }

        // A RAW and its JPEG renamed alike, the new name of the sidecar they share taken: both are numbered, and the
        // sidecar with them; skipped, both stay as they are with it, and nothing says their names differ.
        @Test func aSharedSidecarsTakenNameNumbersBothItsPictures() async throws {
            let window = try await open(extra: ["Trip_0003.xmp"])
            let sheet = try await renameSheet(window, ["IMG_0003.ARW", "IMG_0003.JPG"])
            sheet.model.setSettings(BatchRenameSettings(mode: .replace, find: "IMG", replaceWith: "Trip"))
            let numbered = [
                "IMG_0003.ARW > Trip_0003 2.ARW", "IMG_0003.JPG > Trip_0003 2.JPG", "  IMG_0003.xmp > Trip_0003 2.xmp",
            ]
            #expect(await waitUntil { rows(sheet) == numbered }, "\(rows(sheet))")
            #expect(sheet.preview.rows[0].note?.text == "A sidecar\u{2019}s new name is taken: a number is added")
            #expect(sheet.model.sidecarRenameCount == 1)
            sheet.model.setSettings(
                BatchRenameSettings(mode: .replace, find: "IMG", replaceWith: "Trip", onConflict: .skip))
            #expect(await waitUntil { sheet.model.request == nil })
            let shared = try #require(sheet.preview.rows.last)
            #expect(shared.oldName == "IMG_0003.xmp")
            #expect(shared.note?.text.hasPrefix("A copy") != true)
            sheet.model.setSettings(BatchRenameSettings(mode: .replace, find: "IMG", replaceWith: "Trip"))
            #expect(await waitUntil { rows(sheet) == numbered })
            sheet.renameButton.perform()
            #expect(await waitUntil { window.exists("Trip_0003 2.xmp") && window.exists("Trip_0003 2.ARW") })
            #expect(window.exists("Trip_0003 2.JPG") && !window.exists("IMG_0003.xmp"))
            await window.close()
        }

        // A sidecar whose name the rename leaves as it is (only its picture's extension changes) shows no change, and
        // isn't asked for or counted; one in the picture's whole name's form changes with it.
        @Test func aSidecarWhoseNameStaysIsNotRenamed() async throws {
            let window = try await open()
            let sheet = try await renameSheet(window, ["IMG_0001.JPG", "IMG_0002.JPG"])
            sheet.model.setSettings(
                BatchRenameSettings(mode: .replace, find: "JPG", replaceWith: "jpg", applyTo: .extensionPart))
            #expect(await waitUntil { rows(sheet).first == "IMG_0001.JPG > IMG_0001.jpg" }, "\(rows(sheet))")
            #expect(
                rows(sheet) == [
                    "IMG_0001.JPG > IMG_0001.jpg", "  IMG_0001.xmp > -",
                    "IMG_0002.JPG > IMG_0002.jpg", "  IMG_0002.JPG.xmp > IMG_0002.jpg.xmp",
                ])
            #expect(sheet.model.sidecarRenameCount == 1)
            #expect(sheet.model.request?.items.contains { $0.sourcePath.hasSuffix("/IMG_0001.xmp") } == false)
            sheet.onCancel()
            await window.close()
        }

        // A sidecar's new name another item has gives the picture a number, and its sidecar the same, said on its row.
        @Test func theRenameSheetSaysASidecarsNameIsTaken() async throws {
            let window = try await open(extra: ["IMG_0001-old.xmp"])
            let sheet = try await renameSheet(window, ["IMG_0001.JPG", "IMG_0004.JPG"])
            sheet.modeControl.choose(.add)
            batchRenameType(sheet.addTextField, "-old")
            #expect(await waitUntil { sheet.preview.rows.count == 3 })
            let picture = sheet.preview.rows[0]
            let sidecar = sheet.preview.rows[1]
            // Numbered at first, as the sheet numbers a name taken.
            #expect(picture.newName == "IMG_0001-old 2.JPG" && sidecar.newName == "IMG_0001-old 2.xmp")
            #expect(picture.note?.text == "A sidecar\u{2019}s new name is taken: a number is added")
            sheet.onCancel()
            await window.close()
        }
    }
}

/// A search engine of the app's own walk, with a runtime a test makes (one with a small limit of results).
@MainActor
private final class WalkEngine: SearchEngine {
    let runtime: WalkSearchRuntime

    init(_ runtime: WalkSearchRuntime) { self.runtime = runtime }

    func start(_ request: SearchRequest) throws -> String { runtime.startSearch(request).jobId }

    func update(jobID: String, cursor: Int) throws -> SearchUpdate {
        try runtime.getUpdate(jobId: jobID, cursor: cursor)
    }

    func update(jobID: String, cursor: Int, companionCursor: Int) throws -> SearchUpdate {
        try runtime.getUpdate(jobId: jobID, cursor: cursor, companionCursor: companionCursor)
    }

    func cancel(jobID: String) { runtime.cancelSearch(jobId: jobID) }
}

/// A search engine whose one job finds what a test gives it, poll by poll: its items, then what lies beside them and
/// the folders listed whole, and ends when told.
@MainActor
private final class ScriptedEngine: SearchEngine {
    var items: [String] = []
    var companions: [String] = []
    var folders: [String] = []
    var done = false

    private func item(_ path: String) -> SearchResultItem {
        SearchResults.item(
            rootPath: NodePath.dirname(path), path: path, name: NodePath.basename(path),
            parentPath: NodePath.dirname(path), isFolder: false, isHidden: false)
    }

    func start(_ request: SearchRequest) throws -> String { "scripted" }

    func update(jobID: String, cursor: Int) throws -> SearchUpdate {
        try update(jobID: jobID, cursor: cursor, companionCursor: 0)
    }

    func update(jobID: String, cursor: Int, companionCursor: Int) throws -> SearchUpdate {
        let settled = folders.isEmpty ? 0 : 1
        return SearchUpdate(
            jobId: jobID, status: done ? .complete : .running, items: items.dropFirst(cursor).map(item),
            nextCursor: items.count, done: done, truncated: false, error: nil,
            companions: companionCursor < settled ? companions.map(item) : [],
            foldersListedWhole: companionCursor < settled ? folders : [], nextCompanionCursor: settled,
            caseSensitive: false)
    }

    func cancel(jobID: String) {}
}
