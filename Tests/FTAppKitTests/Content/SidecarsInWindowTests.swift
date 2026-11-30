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

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor @Suite struct SidecarsInWindowTests {
        /// A folder "Shoot" of pictures with sidecars of both forms, a RAW and JPEG pair sharing one, a sidecar of no
        /// picture and a document; with the app's file operations.
        private func open() async throws -> WritingWindow {
            let harness = try ExplorerHarness.windowless()
            let shoot = harness.folder.appending("Shoot")
            try FileManager.default.createDirectory(at: shoot, withIntermediateDirectories: true)
            for name in [
                "IMG_0001.JPG", "IMG_0001.xmp", "IMG_0002.JPG", "IMG_0002.JPG.xmp", "IMG_0003.ARW", "IMG_0003.JPG",
                "IMG_0003.xmp", "IMG_0004.JPG", "orphan.xmp", "notes.txt",
            ] {
                try "x".write(to: shoot.appendingPathComponent(name), atomically: true, encoding: .utf8)
            }
            let window = try await WritingWindow.open(shoot.path, in: harness)
            #expect(await waitUntil { window.tab.content.entries.count == 10 })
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
            #expect(await waitUntil { window.tab.content.entries.count == 7 })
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
            #expect(bar.sidecarsOffered && bar.previewOptions.headings.last == "Sidecar Files")
            #expect(bar.previewOptions.checkedTitles.last == "Show as Files")
            #expect(bar.status.stringValue == "10 items")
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
            #expect(bar.status.stringValue == "7 items · 4 with sidecars")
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
                #expect(bar.status.stringValue == "10 items", "\(view)")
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
            #expect(bar.sidecarMode == .fold && bar.sidecarsOffered && !bar.previewOptions.isHidden)
            #expect(bar.status.stringValue == "7 items · 4 with sidecars")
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
            func steps() -> [String] { tab.viewableFiles(of: tab.activePane).map { NodePath.basename($0) }.sorted() }
            #expect(steps() == Self.folded)
            await show(tab, .viewAsDetails, .details)
            #expect(steps().count == 10 && Set(steps()).isSuperset(of: Self.sidecars))
            await show(tab, .viewAsPreviewGrid, .previewGrid)
            #expect(steps() == Self.folded)
            await window.close()
        }

        // The mark is drawn on the picture in Previews, at its bottom right; the Icons view shows the sidecars as items
        // and marks nothing.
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

        // Search results show sidecars as files: the choice waits.
        @Test func theChoiceWaitsOverSearchResults() {
            let context = CommandAvailabilityContext(isSearchMode: true)
            #expect(!CommandAvailability.canRun(.sidecarsFolded, context))
            #expect(!CommandAvailability.canRun(.sidecarsAsFiles, context))
            #expect(CommandAvailability.canRun(.sidecarsFolded, CommandAvailabilityContext()))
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
        // two names, it leaves the sidecar as it is.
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
            let apart = BatchRenameRequest(items: [
                .init(sourcePath: path(window, "Trip_0003.ARW"), destinationName: "A.ARW", isFolder: false),
                .init(sourcePath: path(window, "Trip_0003.JPG"), destinationName: "B.JPG", isFolder: false),
            ])
            _ = await tab.writeActions?.batchRename(apart)
            #expect(await waitUntil { window.exists("A.ARW") && window.exists("B.JPG") })
            #expect(window.exists("Trip_0003.xmp"))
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
    }
}
