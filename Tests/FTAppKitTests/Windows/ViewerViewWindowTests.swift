// The Viewer view: a sixth way of showing a folder, the selection's lead large over a filmstrip that is the list. One
// selection, the pane's, in every layout; the commands act on it as in any view; Back and Forward go between folders.
import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct ViewerViewWindowTests {
        /// The item called `name` in the harness's folder, as the tab names the folder.
        private func real(_ harness: ExplorerHarness, _ name: String = "") -> String {
            guard let resolved = realpath(harness.folder.path, nil) else { return harness.folder.path + "/" + name }
            defer { free(resolved) }
            let folder = String(cString: resolved)
            return name.isEmpty ? folder : folder + "/" + name
        }

        /// A tab on the harness's folder: its folders Alpha, Beta and Gamma and note.txt, with five pictures p1 to p5
        /// and a text t.txt, read, in Icons. The list is Alpha, Beta, Gamma, note.txt, p1.jpg … p5.jpg, t.txt.
        private func opened(_ harness: ExplorerHarness) async throws -> MainWindowController {
            let folder = harness.folder
            let colors: [TestPictures.Color] = [.blue, .green, .red, .grey, .blue]
            for (index, color) in colors.enumerated() {
                try TestPictures.writeJPEG(
                    width: 60, height: 40, color: color, to: folder.appending("p\(index + 1).jpg"))
            }
            try "words\n".write(to: folder.appending("t.txt"), atomically: true, encoding: .utf8)
            let tab = try await harness.open()
            tab.perform(.refreshOrApplySearchSort)
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: real(harness, "t.txt")) != nil })
            tab.perform(.viewAsIcons)
            return tab
        }

        private func names(_ paths: [String]) -> [String] { paths.map(NodePath.basename) }

        private func viewer(_ tab: MainWindowController) throws -> TextViewerController {
            try #require(tab.viewerInView)
        }

        /// The places of the strip the window shows for `names`, by its list.
        private func place(_ name: String, _ harness: ExplorerHarness, _ tab: MainWindowController) throws -> Int {
            try #require(tab.activePane.content.position(of: real(harness, name)))
        }

        // MARK: Going in and out

        // Space shows the selection in the Viewer view, the lead large; the view before is the one Esc's last step and
        // the ✕ go back to, the selection kept, the lead the file last shown. Nothing is a step of Back.
        @Test func spaceEntersTheViewerAndEscGoesBackToTheViewBefore() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            let history = pane.navigationHistory
            pane.content.select(paths: [real(harness, "p2.jpg")])
            #expect(tab.viewFile())
            #expect(tab.shownViewMode == .viewer && pane.content.mode == .viewer)
            #expect(pane.viewBeforeViewer == .icons)
            let viewer = try viewer(tab)
            #expect(!viewer.follows && viewer.path == real(harness, "p2.jpg"))
            #expect(pane.navigationHistory == history, "no step of Back")
            #expect(tab.stepFile(by: 1, beeps: false))
            #expect(await waitUntil { viewer.path == real(harness, "p3.jpg") })
            #expect(pane.content.selection.paths == [real(harness, "p3.jpg")])
            #expect(await tab.closeViewer(in: pane))
            #expect(tab.shownViewMode == .icons && pane.viewer == nil)
            #expect(pane.content.selection.paths == [real(harness, "p3.jpg")])
            #expect(pane.navigationHistory == history)
        }

        // View ▸ as Viewer (⌘6) with nothing selected selects the first file, folders passed over; a folder of
        // folders alone shows nothing large, and its strip the folders.
        @Test func asViewerWithNothingSelectedShowsTheFirstFile() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            pane.content.select(paths: [])
            #expect(tab.canPerform(.viewAsViewer))
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { pane.content.selection.paths == [real(harness, "note.txt")] })
            #expect(await waitUntil { viewer.path == real(harness, "note.txt") })
            let checked = ApplicationMenu.itemStates(tab.menuState, window: .init(explorerFocused: true))
                .first { $0.id == AppCommand.viewAsViewer.rawValue }?.checked
            #expect(checked == true)

            tab.go(to: real(harness, "Alpha"))
            #expect(await waitUntil { samePath(pane.shownFolderPath, real(harness, "Alpha")) })
            #expect(tab.shownViewMode == .viewer, "going to another folder keeps the Viewer view")

            // A folder of folders alone: nothing large, the Viewer's own words for it, the strip its folders.
            try FileManager.default.createDirectory(
                atPath: real(harness, "Beta/Inner"), withIntermediateDirectories: true)
            tab.go(to: real(harness, "Beta"))
            #expect(await waitUntil { pane.content.listedEntry(at: real(harness, "Beta/Inner")) != nil })
            let inBeta = try self.viewer(tab)
            #expect(await waitUntil { inBeta.path == nil && inBeta.messageTitle == "No Files Here" })
        }

        // Another view from the Viewer keeps the selection, and its edits not saved are asked about first.
        @Test func anotherViewKeepsTheSelection() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "p1.jpg"), real(harness, "p4.jpg")])
            tab.perform(.viewAsViewer)
            #expect(tab.shownViewMode == .viewer)
            tab.perform(.viewAsDetails)
            #expect(tab.shownViewMode == .details && pane.viewer == nil)
            #expect(Set(names(pane.content.selection.paths)) == ["p1.jpg", "p4.jpg"])
        }

        // MARK: The strip is the list

        // The strip shows every item of the list, folders too, in its order: a new order reorders it, and the bar
        // counts the files.
        @Test func theStripIsTheListInItsOrder() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "p1.jpg")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(viewer.filmstrip.items.map(\.path) == pane.content.entryPaths)
            #expect(viewer.filmstrip.items.count == 10)
            #expect(viewer.filmstrip.current == (try place("p1.jpg", harness, tab)))
            #expect(viewer.position.map { $0.index == 1 && $0.count == 7 } == true, "note.txt first of seven files")
            #expect(tab.canPerform(.sortByName) && tab.canPerform(.toggleFoldersFirst))
            tab.perform(.sortByName)
            // Z to A, the folders still first: t.txt now comes before note.txt.
            #expect(
                await waitUntil {
                    let paths = pane.content.entryPaths
                    return (paths.firstIndex(of: real(harness, "t.txt")) ?? .max)
                        < (paths.firstIndex(of: real(harness, "note.txt")) ?? 0)
                })
            #expect(await waitUntil { viewer.filmstrip.items.map(\.path) == pane.content.entryPaths })
            #expect(viewer.path == real(harness, "p1.jpg"), "the selection kept")
            #expect(viewer.filmstrip.current == (try place("p1.jpg", harness, tab)))
        }

        // MARK: Stepping

        // → and ← select the next and previous file alone, folders passed over, and stop at the ends.
        @Test func arrowsStepOverFoldersAndStopAtTheEnds() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "Gamma")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.shownCard == .folder })
            #expect(tab.stepFile(by: 1, beeps: false))
            #expect(pane.content.selection.paths == [real(harness, "note.txt")])
            #expect(!tab.stepFile(by: -1, beeps: false), "no file before the first, the folders passed over")
            #expect(tab.stepFile(by: 1, toEnd: true, beeps: false))
            #expect(pane.content.selection.paths == [real(harness, "t.txt")])
            #expect(!tab.canStepFile(by: 1))
            #expect(tab.stepFile(by: -1, toEnd: true, beeps: false))
            #expect(pane.content.selection.paths == [real(harness, "note.txt")])
        }

        // With several selected, → and ← move the lead among the selected files, the selection kept, and the bar
        // says "2 of 3 selected".
        @Test func severalSelectedStepAmongThemselves() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            let chosen = ["Alpha", "p1.jpg", "p3.jpg", "t.txt"].map { real(harness, $0) }
            pane.content.select(paths: chosen)
            #expect(tab.viewFile())
            let viewer = try viewer(tab)
            #expect(viewer.path == real(harness, "t.txt"), "the lead, the last selected, shows")
            #expect(viewer.positionIsOfSelection && viewer.position.map { $0.index == 2 && $0.count == 3 } == true)
            #expect(viewer.filmstrip.members.count == 3, "the rest of the selection ringed")
            #expect(!tab.stepFile(by: 1, beeps: false), "the last selected file")
            #expect(tab.stepFile(by: -1, beeps: false))
            #expect(
                pane.content.selection.paths == chosen && pane.content.selection.leadPath == real(harness, "p3.jpg"))
            #expect(tab.stepFile(by: -1, beeps: false))
            #expect(pane.content.selection.leadPath == real(harness, "p1.jpg"))
            #expect(!tab.stepFile(by: -1, beeps: false), "the folder among them passed over")
        }

        // MARK: The filmstrip

        // Clicks in the strip select as a list's do: a plain click one item alone, ⌘ adds or takes out, ⇧ the run from
        // the anchor; the strip never takes the keyboard.
        @Test func stripClicksSelectAsAListsDo() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "p1.jpg")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            tab.filmstripChose(try place("p3.jpg", harness, tab), click: .plain, in: pane)
            #expect(pane.content.selection.paths == [real(harness, "p3.jpg")])
            #expect(await waitUntil { viewer.path == real(harness, "p3.jpg") })
            tab.filmstripChose(try place("p5.jpg", harness, tab), click: .toggle, in: pane)
            #expect(names(pane.content.selection.paths) == ["p3.jpg", "p5.jpg"])
            #expect(pane.content.selection.leadPath == real(harness, "p5.jpg"))
            tab.filmstripChose(try place("p1.jpg", harness, tab), click: .extend, in: pane)
            #expect(names(pane.content.selection.paths) == ["p1.jpg", "p2.jpg", "p3.jpg", "p4.jpg", "p5.jpg"])
            tab.filmstripChose(try place("p3.jpg", harness, tab), click: .toggle, in: pane)
            #expect(names(pane.content.selection.paths) == ["p1.jpg", "p2.jpg", "p4.jpg", "p5.jpg"])
            #expect(tab.window?.firstResponder !== viewer.filmstrip)
        }

        // A folder selected shows its card; Open, Return or a double-click in the strip go into it, the pane staying in
        // the Viewer view on its first file.
        @Test func aFolderShowsItsCardAndOpensInTheViewer() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try "inside\n".write(to: harness.folder.appending("Beta/in.txt"), atomically: true, encoding: .utf8)
            let tab = try await opened(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "p1.jpg")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            tab.filmstripChose(try place("Beta", harness, tab), click: .plain, in: pane)
            #expect(await waitUntil { viewer.shownCard == .folder })
            #expect(viewer.card.shownText.name == "Beta" && viewer.card.shownText.button == "Open")
            let items = try FileManager.default.contentsOfDirectory(atPath: real(harness, "Beta"))
                .filter { !$0.hasPrefix(".") }.count
            #expect(viewer.card.shownText.extra == (items == 1 ? "1 item" : "\(items) items"))
            // The second click lands on the strip as it has glided since: the folder the first click chose opens.
            tab.filmstripOpened(try place("Gamma", harness, tab), in: pane)
            #expect(await waitUntil { samePath(pane.shownFolderPath, real(harness, "Beta")) })
            #expect(tab.shownViewMode == .viewer)
            let inside = try #require(tab.viewerInView)
            #expect(await waitUntil { inside.path.map(NodePath.basename) == "in.txt" })
            // Back is a folder step, to the folder before, the Viewer view kept.
            tab.goBack(nil)
            #expect(await waitUntil { samePath(pane.shownFolderPath, real(harness)) })
            #expect(tab.shownViewMode == .viewer)
        }

        // In Compare a click in the strip on what can't be the candidate (a folder, a text, the select) selects it
        // alone, which ends Compare, as in Survey.
        @Test func aClickInCompareOnWhatCantBeTheCandidateEndsIt() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "p1.jpg")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.showsPicture })
            tab.perform(.compare)
            #expect(await waitUntil { viewer.isComparing })
            tab.filmstripChose(try place("t.txt", harness, tab), click: .plain, in: pane)
            #expect(await waitUntil { !viewer.isComparing && viewer.path == real(harness, "t.txt") })
            #expect(pane.content.selection.paths == [real(harness, "t.txt")])
        }

        // ⇧→ begun on a folder's card goes on through the files, Survey showing at two pictures, and on: the run is
        // the folder's, so the next ⇧→ adds the next picture.
        @Test func shiftArrowFromAFolderKeepsGrowingSurvey() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "Gamma")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.shownCard == .folder })
            // To note.txt, then p1, each shown before the next step; then p2 over p1, which shows Survey.
            for name in ["note.txt", "p1.jpg"] {
                #expect(tab.extendViewerSelection(forward: true, in: pane))
                #expect(await waitUntil { viewer.path == real(harness, name) && viewer.file != nil })
            }
            #expect(await waitUntil { viewer.showsPicture })
            #expect(tab.extendViewerSelection(forward: true, in: pane))
            #expect(await waitUntil { viewer.isSurveying })
            #expect(tab.extendViewerSelection(forward: true, in: pane))
            let paths = Set(pane.content.selection.paths.map(NodePath.basename))
            #expect(paths.isSuperset(of: ["p1.jpg", "p2.jpg", "p3.jpg"]), "\(paths)")
            #expect(await waitUntil { viewer.pictures.survey?.paths.count == 3 })
        }

        // Move to Other Pane over a file with edits not saved in the Viewer view asks about them first: Cancel moves
        // nothing.
        @Test func movingAFileWithEditsAsksFirst() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            try harness.keepWriteOperations()
            let pane = tab.activePane
            let text = real(harness, "t.txt")
            pane.content.select(paths: [text])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.isText })
            viewer.setEditing(true)
            viewer.textView.insertText("more ", replacementRange: NSRange(location: 0, length: 0))
            tab.sendToOtherPane([text], copying: false)
            // With one pane there is nowhere to send it, so nothing is asked; with two, it is asked first.
            #expect(tab.frontAlert == nil)
            let other = tab.openSecondPane(at: real(harness, "Alpha"), reopening: false)
            #expect(await waitUntil { other.loaded && !other.isNavigating })
            tab.activate(pane)
            tab.sendToOtherPane([text], copying: false)
            #expect(await waitUntil { tab.frontAlert != nil })
            try #require(tab.frontAlert?.buttons.first { $0.title == "Cancel" }).performClick(nil)
            #expect(await waitUntil { tab.frontAlert == nil })
            #expect(FileManager.default.fileExists(atPath: text) && viewer.isDirty)
        }

        // MARK: Commands act on the selection

        // Move to Trash moves the selection to the Trash, as in any view, and the file after them shows.
        @Test func moveToTrashTakesTheSelectionAndTheNextFileShows() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            try harness.keepWriteOperations()
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "p2.jpg"), real(harness, "p3.jpg")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(tab.canPerform(.trashSelection))
            tab.perform(.trashSelection)
            #expect(
                await waitUntil {
                    !FileManager.default.fileExists(atPath: real(harness, "p2.jpg"))
                        && !FileManager.default.fileExists(atPath: real(harness, "p3.jpg"))
                })
            #expect(await waitUntil { pane.content.selection.paths == [real(harness, "p4.jpg")] })
            #expect(await waitUntil { viewer.path == real(harness, "p4.jpg") })
            #expect(tab.shownViewMode == .viewer)
        }

        // Copy and Paste act on the selection and paste into the folder the Viewer shows, which selects what came in.
        @Test func pasteGoesIntoTheFolderShown() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            try harness.keepWriteOperations()
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "t.txt")])
            tab.perform(.viewAsViewer)
            #expect(tab.clipboardSourcePaths == [real(harness, "t.txt")])
            tab.perform(.copySelection)
            tab.go(to: real(harness, "Gamma"))
            #expect(await waitUntil { samePath(pane.shownFolderPath, real(harness, "Gamma")) })
            #expect(tab.canPerform(.pasteSelection))
            tab.perform(.pasteSelection)
            let pasted = real(harness, "Gamma/t.txt")
            #expect(await waitUntil { FileManager.default.fileExists(atPath: pasted) })
            #expect(await waitUntil { pane.content.selection.paths == [pasted] })
            #expect(await waitUntil { tab.viewerInView?.path == pasted })
        }

        // What the Viewer hasn't is dimmed: Open in Viewer, the groups, the List's columns, the preview views' own;
        // the order, Folders First, Hidden Files, the filters and the folder's view work; the size commands zoom.
        @Test func theMenusDimWhatTheViewerHasnt() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            tab.activePane.content.select(paths: [real(harness, "p1.jpg")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            for command in [
                AppCommand.viewFile, .groupByName, .groupByKind, .reverseGroupOrder, .showModifiedColumn,
                .togglePreviewLayout, .previewCaptionName,
            ] {
                #expect(!tab.canPerform(command), "\(command)")
            }
            for command in [
                AppCommand.sortByName, .sortBySize, .toggleFoldersFirst, .toggleHiddenFiles, .toggleFilterBar,
                .rememberFolderView, .viewAsIcons, .viewAsDetails, .increaseSize, .trashSelection, .copySelection,
                .renameSelection, .duplicateSelection, .editTags, .newFolder, .revealInFolder,
                .openSelectionInOtherPane,
            ] {
                #expect(tab.canPerform(command), "\(command)")
            }
            // Reveal in Folder: the view before, the item selected.
            tab.perform(.revealInFolder)
            #expect(await waitUntil { tab.shownViewMode == .icons })
            #expect(tab.activePane.content.selection.paths == [real(harness, "p1.jpg")])
        }

        // New Folder in the Viewer view makes the folder, selects it (its card shows) and asks for its name in the Rename
        // dialog, there being no row to type it in; nothing is left half renamed.
        @Test func newFolderIsNamedInTheDialog() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            try harness.keepWriteOperations()
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "p2.jpg")])
            tab.perform(.viewAsViewer)
            #expect(await waitUntil { tab.viewerInView?.path == real(harness, "p2.jpg") })
            tab.perform(.newFolder)
            #expect(await waitUntil { tab.frontAlert != nil })
            #expect(tab.frontAlert?.titleLabel.stringValue.hasPrefix("Rename") == true)
            #expect(pane.content.inlineRename == nil, "no rename in a row the Viewer doesn't show")
            #expect(FileManager.default.fileExists(atPath: real(harness, "untitled folder")))
            try #require(tab.frontAlert?.buttons.first { $0.title == "Cancel" }).performClick(nil)
            #expect(await waitUntil { tab.frontAlert == nil })
        }

        // New Folder over a text being edited makes the folder and names it, the selection staying on the text: no
        // question about the edits, which nothing took away, stacked with the Rename dialog.
        @Test func newFolderOverEditsKeepsTheFileSelected() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            try harness.keepWriteOperations()
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "t.txt")])
            tab.perform(.viewAsViewer)
            #expect(await waitUntil { tab.viewerInView?.isText == true })
            let viewer = try #require(tab.viewerInView)
            viewer.setEditing(true)
            viewer.textView.insertText("more ", replacementRange: NSRange(location: 0, length: 0))
            #expect(viewer.isDirty)
            // As the strip's right-click New Folder does: the keyboard in the text keeps the list's keys from it.
            let actions = try #require(tab.writeActions)
            let folder = tab.shownFolderPath
            Task { _ = await actions.newFolder(in: folder, selectInTree: false) }
            #expect(await waitUntil { tab.frontAlert != nil })
            #expect(tab.frontAlert?.titleLabel.stringValue.hasPrefix("Rename") == true)
            #expect(FileManager.default.fileExists(atPath: real(harness, "untitled folder")))
            try #require(tab.frontAlert?.buttons.first { $0.title == "Cancel" }).performClick(nil)
            #expect(await waitUntil { tab.frontAlert == nil })
            #expect(pane.content.selection.paths == [real(harness, "t.txt")])
            #expect(viewer.isDirty && tab.viewerInView === viewer)
        }

        // Select All selects every file the strip shows, the file shown leading; Deselect All keeps it alone; Invert
        // Selection the rest.
        @Test func selectAllDeselectAndInvertInTheViewer() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "p2.jpg")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            tab.focusPane(pane)
            tab.perform(.editSelectAll)
            #expect(
                names(pane.content.selection.paths) == [
                    "note.txt", "p1.jpg", "p2.jpg", "p3.jpg", "p4.jpg", "p5.jpg", "t.txt",
                ])
            #expect(pane.content.selection.leadPath == real(harness, "p2.jpg"))
            tab.perform(.deselectAll)
            #expect(pane.content.selection.paths == [real(harness, "p2.jpg")])
            tab.perform(.invertSelection)
            #expect(!pane.content.selection.paths.contains(real(harness, "p2.jpg")))
            #expect(pane.content.selection.paths.count == 9)
            #expect(await waitUntil { viewer.path == real(harness, "note.txt") }, "the first file of them leads")
        }

        // MARK: Compare and Survey are layouts of the selection

        // C from one picture compares it with the next: the selection is the two, the candidate leading; → steps the
        // candidate through the folder's pictures, the selection following; Esc shows the candidate alone, the
        // selection kept. Move to Trash takes the candidate alone.
        @Test func compareFromOnePictureSelectsTheTwo() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            try harness.keepWriteOperations()
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "p1.jpg")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            #expect(viewer.runPictureCommand(.viewerCompare))
            #expect(await waitUntil { viewer.isComparing })
            #expect(viewer.path == real(harness, "p1.jpg") && viewer.comparePath == real(harness, "p2.jpg"))
            #expect(names(pane.content.selection.paths) == ["p1.jpg", "p2.jpg"])
            #expect(pane.content.selection.leadPath == real(harness, "p2.jpg"))
            #expect(tab.stepFile(by: 1, beeps: false))
            #expect(await waitUntil { viewer.comparePath == real(harness, "p3.jpg") })
            #expect(names(pane.content.selection.paths) == ["p1.jpg", "p3.jpg"])
            // The keys and the menus act on the candidate alone.
            #expect(tab.selectedPaths == [real(harness, "p3.jpg")])
            tab.perform(.trashSelection)
            #expect(await waitUntil { !FileManager.default.fileExists(atPath: real(harness, "p3.jpg")) })
            #expect(FileManager.default.fileExists(atPath: real(harness, "p1.jpg")))
            // The next picture takes the candidate's place.
            #expect(await waitUntil { viewer.isComparing && viewer.comparePath == real(harness, "p4.jpg") })
            viewer.endCompare()
            #expect(await waitUntil { !viewer.isComparing && viewer.path == real(harness, "p4.jpg") })
            #expect(names(pane.content.selection.paths) == ["p1.jpg", "p4.jpg"])
        }

        // A write's end that lets go of Compare's candidate before the folder is read again (the order a fast write
        // and a slow read give): the next picture takes its place at once, the candidate still listed meanwhile.
        @Test func compareStepsOnFromACandidateLetGoBeforeTheRead() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "p1.jpg")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            #expect(viewer.runPictureCommand(.viewerCompare))
            #expect(await waitUntil { viewer.isComparing && viewer.comparePath == real(harness, "p2.jpg") })
            pane.content.dropFromSelection([real(harness, "p2.jpg")])
            #expect(pane.content.listedEntry(at: real(harness, "p2.jpg")) != nil, "still listed")
            #expect(viewer.isComparing && viewer.comparePath == real(harness, "p3.jpg"))
            #expect(names(pane.content.selection.paths) == ["p1.jpg", "p3.jpg"])
            #expect(pane.content.selection.leadPath == real(harness, "p3.jpg"))
        }

        // Compare's candidate moved by File Trail to another folder leaves Compare as one moved to the Trash does: it
        // isn't followed there, and the next picture takes its place; a rename in the folder is followed.
        @Test func aCandidateMovedElsewhereLeavesCompare() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "p1.jpg")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            #expect(viewer.runPictureCommand(.viewerCompare))
            #expect(await waitUntil { viewer.isComparing && viewer.comparePath == real(harness, "p2.jpg") })
            tab.viewersFollow([PathMove(from: real(harness, "p2.jpg"), to: real(harness, "Alpha/p2.jpg"))])
            #expect(viewer.comparePath == real(harness, "p2.jpg"), "not followed out of the folder")
            #expect(names(pane.content.selection.paths) == ["p1.jpg", "p2.jpg"])
            pane.content.dropFromSelection([real(harness, "p2.jpg")])
            #expect(viewer.isComparing && viewer.comparePath == real(harness, "p3.jpg"))
            tab.viewersFollow([PathMove(from: real(harness, "p3.jpg"), to: real(harness, "p3 renamed.jpg"))])
            #expect(viewer.comparePath == real(harness, "p3 renamed.jpg"), "a rename in the folder is followed")
        }

        // The file shown let go of by a write (Move to Trash) before the folder is read again: the next file is
        // selected, never the one going, still listed meanwhile.
        @Test func aFileLetGoOfBeforeTheReadGivesWayToTheNext() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "p2.jpg")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.path == real(harness, "p2.jpg") })
            pane.content.dropFromSelection([real(harness, "p2.jpg")])
            #expect(await waitUntil { pane.content.selection.paths == [real(harness, "p3.jpg")] })
            #expect(pane.content.listedEntry(at: real(harness, "p2.jpg")) != nil, "still listed")
            #expect(await waitUntil { viewer.path == real(harness, "p3.jpg") })
        }

        // With three pictures or more selected, Compare's candidate steps among them alone, the selection kept.
        @Test func compareAmongThreeSelectedStaysAmongThem() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            let chosen = ["p1.jpg", "p3.jpg", "p5.jpg"].map { real(harness, $0) }
            pane.content.select(paths: chosen)
            tab.perform(.compare)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.isComparing })
            #expect(viewer.path == chosen[0] && viewer.comparePath == chosen[1])
            #expect(tab.stepFile(by: 1, beeps: false))
            #expect(await waitUntil { viewer.comparePath == chosen[2] })
            #expect(pane.content.selection.paths == chosen)
            #expect(!tab.stepFile(by: 1, beeps: false), "the last selected picture")
        }

        // Survey shows the selected pictures, the lead active; the arrows move the lead; ⌫ takes a picture out of the
        // selection, nothing done to its file; Esc shows the lead alone, the selection kept.
        @Test func surveyShowsTheSelectedPictures() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            let chosen = ["p1.jpg", "p2.jpg", "p3.jpg", "t.txt"].map { real(harness, $0) }
            pane.content.select(paths: chosen)
            tab.perform(.survey)
            #expect(tab.shownViewMode == .viewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.isSurveying })
            #expect(names(viewer.pictures.survey?.paths ?? []) == ["p1.jpg", "p2.jpg", "p3.jpg"])
            viewer.activateSurvey(2)
            #expect(pane.content.selection.leadPath == real(harness, "p3.jpg"))
            #expect(tab.selectedPaths == [real(harness, "p3.jpg")], "the keys act on the active picture")
            viewer.takeOutOfSurvey()
            #expect(names(pane.content.selection.paths) == ["p1.jpg", "p2.jpg", "t.txt"])
            #expect(FileManager.default.fileExists(atPath: real(harness, "p3.jpg")))
            #expect(await waitUntil { viewer.pictures.survey?.paths.count == 2 })
            viewer.endSurvey()
            #expect(!viewer.isSurveying && viewer.pictures.survey == nil)
            #expect(names(pane.content.selection.paths) == ["p1.jpg", "p2.jpg", "t.txt"])
        }

        // Survey begun in the Viewer while a text leads the selection shows the pictures on the stage at once, its active
        // picture the file under it and the lead; a text with edits not saved is asked about first, Cancel keeping it.
        @Test func surveyOverATextShowsThePictures() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            let text = real(harness, "t.txt")
            let chosen = ["p1.jpg", "p2.jpg", "p3.jpg", "t.txt"].map { real(harness, $0) }
            pane.content.select(paths: [text])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.isText })
            pane.content.selectionChanged(ContentSelection(paths: chosen, anchorPath: chosen[0], leadPath: text))
            #expect(viewer.path == text && viewer.isText)
            viewer.setEditing(true)
            viewer.textView.insertText("more ", replacementRange: NSRange(location: 0, length: 0))
            #expect(viewer.isDirty)
            tab.perform(.survey)
            #expect(await waitUntil { tab.frontAlert != nil })
            try #require(tab.frontAlert?.buttons.first { $0.title == "Cancel" }).performClick(nil)
            #expect(await waitUntil { tab.frontAlert == nil })
            #expect(viewer.pictures.survey == nil && viewer.path == text && viewer.isDirty)
            tab.perform(.survey)
            #expect(await waitUntil { tab.frontAlert != nil })
            try #require(tab.frontAlert?.buttons.first { $0.title == "Don\u{2019}t Save" }).performClick(nil)
            #expect(await waitUntil { viewer.isSurveying })
            #expect(viewer.shownBodyIsPicture && !viewer.pictures.stage.isHidden, "the pictures show, not the text")
            #expect(viewer.path == real(harness, "p1.jpg"))
            #expect(pane.content.selection.leadPath == real(harness, "p1.jpg"))
            #expect(names(viewer.pictures.survey?.paths ?? []) == ["p1.jpg", "p2.jpg", "p3.jpg"])
            #expect(pane.content.selection.paths == chosen, "the selection kept")
            // Read, the picture under Survey keeps it showing.
            #expect(await waitUntil { viewer.file?.path == real(harness, "p1.jpg") })
            #expect(viewer.isSurveying && viewer.shownBodyIsPicture)
        }

        // ⌘↑ and ⌘↓ in a text being read are the text's, to its top and its end, as in any text: not Enclosing Folder
        // and Open (the owner, 2026-12-04). Over a picture they stay the window's.
        @Test func commandArrowsInTextBeingReadScrollIt() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let long = (1...400).map { "line \($0)" }.joined(separator: "\n")
            try long.write(to: harness.folder.appending("t.txt"), atomically: true, encoding: .utf8)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "t.txt")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.isText && viewer.textView.string.hasPrefix("line 1") })
            let window = try #require(tab.window)
            window.makeFirstResponder(viewer.textView)
            func commandArrow(up: Bool) throws -> NSEvent {
                let key = String(UnicodeScalar(UInt16(up ? NSUpArrowFunctionKey : NSDownArrowFunctionKey))!)
                return try #require(
                    NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: [.command, .function, .numericPad],
                        timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: key,
                        charactersIgnoringModifiers: key, isARepeat: false, keyCode: up ? 126 : 125))
            }
            #expect(tab.textFieldKeepsKey(try commandArrow(up: true)))
            #expect(window.performKeyEquivalent(with: try commandArrow(up: false)))
            #expect(await waitUntil { viewer.scrollView.contentView.bounds.origin.y > 0 }, "at its end")
            #expect(window.performKeyEquivalent(with: try commandArrow(up: true)))
            #expect(await waitUntil { viewer.scrollView.contentView.bounds.origin.y <= 0 }, "at its top")
            #expect(pane.folderPath == real(harness) && tab.shownViewMode == .viewer)
            // Over a picture, the keys are the window's.
            pane.content.select(paths: [real(harness, "p1.jpg")])
            #expect(await waitUntil { viewer.shownBodyIsPicture })
            window.makeFirstResponder(viewer.keyboardView)
            #expect(!tab.textFieldKeepsKey(try commandArrow(up: true)))
        }

        // ⇧→ over a card (an archive's) extends the selection to the next file, as a list's ⇧ and an arrow do; over
        // ⇧→ over a card (an archive's) extends the selection to the next file, as a list's ⇧ and an arrow do, and ⇧←
        // takes it back, the run the list's from the card; over text the keys are the text's.
        @Test func shiftArrowExtendsOverACard() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try Data([0x50, 0x4B, 0x05, 0x06] + [UInt8](repeating: 0, count: 18)).write(
                to: harness.folder.appending("o.zip"))
            let tab = try await opened(harness)
            let pane = tab.activePane
            #expect(await waitUntil { pane.content.listedEntry(at: real(harness, "o.zip")) != nil })
            pane.content.select(paths: [real(harness, "o.zip")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.shownCard != nil })
            #expect(viewer.runPictureCommand(.viewerExtendSurveyRight))
            #expect(names(pane.content.selection.paths) == ["o.zip", "p1.jpg"])
            #expect(await waitUntil { viewer.shownBodyIsPicture })
            #expect(viewer.runPictureCommand(.viewerExtendSurveyLeft))
            #expect(names(pane.content.selection.paths) == ["o.zip"])
            pane.content.select(paths: [real(harness, "note.txt")])
            #expect(await waitUntil { viewer.isText })
            #expect(!viewer.pictureCommandApplies(.viewerExtendSurveyRight), "over text the keys are the text's")
        }

        // Two pictures selected compare from the Viewer view whatever shows, a text leading too, as from a list.
        @Test func twoPicturesSelectedCompareOverAText() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            let text = real(harness, "t.txt")
            pane.content.select(paths: [text])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.isText })
            let chosen = ["p1.jpg", "p2.jpg", "t.txt"].map { real(harness, $0) }
            pane.content.selectionChanged(ContentSelection(paths: chosen, anchorPath: chosen[0], leadPath: text))
            #expect(tab.canPerform(.compare))
            tab.perform(.compare)
            #expect(await waitUntil { viewer.isComparing })
            #expect(viewer.path == real(harness, "p1.jpg") && viewer.comparePath == real(harness, "p2.jpg"))
        }

        // Compare begun over a text with edits not saved asks about them first: Cancel keeps the text and its edits;
        // Don't Save begins Compare.
        @Test func compareOverATextWithEditsAsksFirst() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            let text = real(harness, "t.txt")
            pane.content.select(paths: [text])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.isText })
            let chosen = ["p1.jpg", "p2.jpg", "t.txt"].map { real(harness, $0) }
            pane.content.selectionChanged(ContentSelection(paths: chosen, anchorPath: chosen[0], leadPath: text))
            viewer.setEditing(true)
            viewer.textView.insertText("more ", replacementRange: NSRange(location: 0, length: 0))
            #expect(viewer.isDirty)
            tab.perform(.compare)
            #expect(await waitUntil { tab.frontAlert != nil })
            #expect(viewer.path == text && !viewer.isComparing, "the text stays while it asks")
            try #require(tab.frontAlert?.buttons.first { $0.title == "Cancel" }).performClick(nil)
            #expect(await waitUntil { tab.frontAlert == nil })
            #expect(viewer.path == text && viewer.isDirty && !viewer.isComparing)
            tab.perform(.compare)
            #expect(await waitUntil { tab.frontAlert != nil })
            try #require(tab.frontAlert?.buttons.first { $0.title == "Don\u{2019}t Save" }).performClick(nil)
            #expect(await waitUntil { viewer.isComparing })
            #expect(viewer.path == real(harness, "p1.jpg") && viewer.comparePath == real(harness, "p2.jpg"))
        }

        // MARK: Edits

        // Going to another folder over a text with edits not saved asks about them first; after Don't Save the pane
        // stays in the Viewer view, a view of the folder it went to, as it does without edits.
        @Test func goingElsewhereWithEditsStaysInTheViewer() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            try "inside\n".write(to: harness.folder.appending("Alpha/a.txt"), atomically: true, encoding: .utf8)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "t.txt")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.isText })
            viewer.setEditing(true)
            viewer.textView.insertText("more ", replacementRange: NSRange(location: 0, length: 0))
            #expect(viewer.isDirty)
            let going = Task { await pane.attemptNavigation(to: real(harness, "Alpha"), cause: .command) }
            #expect(await waitUntil { tab.frontAlert != nil })
            try #require(tab.frontAlert?.buttons.first { $0.title == "Don\u{2019}t Save" }).performClick(nil)
            _ = await going.value
            #expect(await waitUntil { pane.folderPath == real(harness, "Alpha") })
            #expect(tab.shownViewMode == .viewer && pane.content.mode == .viewer)
            #expect(await waitUntil { tab.viewerInView?.path == real(harness, "Alpha/a.txt") })
        }

        // A search started over a text with edits not saved in the Viewer view asks about them before its results take
        // the folder's place: Cancel puts the results away, the Viewer and the edits kept; Don't Save shows them.
        @Test func aSearchAsksAboutEditsBeforeItsResultsShow() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let engine = FakeSearchEngine()
            tab.search.session.engine = engine
            tab.search.session.timers = ManualTimers()
            engine.finds = { _ in (["note.txt"], false, false) }
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "t.txt")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.isText })
            viewer.setEditing(true)
            viewer.textView.insertText("more ", replacementRange: NSRange(location: 0, length: 0))
            tab.search.session.submit("note")
            #expect(await waitUntil { tab.frontAlert != nil })
            #expect(pane.content.mode == .viewer && tab.viewerInView === viewer, "the Viewer stays while it asks")
            try #require(tab.frontAlert?.buttons.first { $0.title == "Cancel" }).performClick(nil)
            #expect(await waitUntil { !tab.search.session.isSearchMode })
            #expect(pane.content.mode == .viewer && viewer.isDirty)
            tab.search.session.submit("note")
            #expect(await waitUntil { tab.frontAlert != nil })
            try #require(tab.frontAlert?.buttons.first { $0.title == "Don\u{2019}t Save" }).performClick(nil)
            #expect(await waitUntil { pane.searchStore?.showsResults == true })
        }

        // The search field taking the keyboard where a search was put away, over a text with edits not saved in the
        // Viewer view: the viewer has the keyboard back and the edits are asked about before the results come back;
        // Cancel leaves the results put away and the keyboard in the viewer.
        @Test func theFieldTakingTheKeyboardAsksBeforeTheCachedSearchComesBack() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let engine = FakeSearchEngine()
            tab.search.session.engine = engine
            tab.search.session.timers = ManualTimers()
            engine.finds = { _ in (["note.txt"], false, false) }
            let pane = tab.activePane
            tab.search.session.submit("note")
            #expect(await waitUntil { pane.searchStore?.showsResults == true })
            tab.search.session.hideResults()
            #expect(await waitUntil { pane.searchStore?.showsResults == false })
            #expect(tab.search.session.cachedSearchComesBackFromField)
            pane.content.select(paths: [real(harness, "t.txt")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.isText })
            viewer.setEditing(true)
            viewer.textView.insertText("more ", replacementRange: NSRange(location: 0, length: 0))
            let field = try #require(tab.searchField)
            tab.window?.makeFirstResponder(field)
            #expect(await waitUntil { tab.frontAlert != nil })
            #expect(pane.searchStore?.showsResults == false && field.currentEditor() == nil)
            try #require(tab.frontAlert?.buttons.first { $0.title == "Cancel" }).performClick(nil)
            #expect(await waitUntil { tab.frontAlert == nil })
            #expect(pane.searchStore?.showsResults == false && field.currentEditor() == nil)
            #expect(tab.viewerInView === viewer && viewer.isDirty && pane.content.mode == .viewer)
        }

        // A press on the sidebar's empty space over a text with edits not saved asks before the folder is let go of:
        // Cancel keeps the folder, the edits and the tree's row as they were.
        @Test func theSidebarLettingGoOfTheFolderAsksFirst() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            let folder = pane.folderPath
            pane.content.select(paths: [real(harness, "t.txt")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.isText })
            viewer.setEditing(true)
            viewer.textView.insertText("more ", replacementRange: NSRange(location: 0, length: 0))
            let model = tab.sidebarController.model
            let row = model.selected
            let current = model.currentPath
            model.clearSelection()
            #expect(await waitUntil { tab.frontAlert != nil })
            #expect(pane.folderPath == folder, "the folder stays while it asks")
            try #require(tab.frontAlert?.buttons.first { $0.title == "Cancel" }).performClick(nil)
            #expect(await waitUntil { tab.frontAlert == nil })
            #expect(pane.folderPath == folder && !pane.folderLetGo)
            #expect(await waitUntil { model.currentPath == current })
            #expect(model.selected == row)
            #expect(tab.viewerInView === viewer && viewer.isDirty)
        }

        // The search field's ✕ over results shown in the Viewer view with edits not saved asks first: Cancel keeps the
        // results, the search and the edits.
        @Test func clearingTheSearchAsksAboutEditsFirst() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let engine = FakeSearchEngine()
            tab.search.session.engine = engine
            tab.search.session.timers = ManualTimers()
            engine.finds = { _ in (["t.txt"], false, false) }
            let pane = tab.activePane
            tab.search.session.submit("t.txt")
            #expect(await waitUntil { pane.searchStore?.showsResults == true })
            let text = try #require(pane.content.entries.first { $0.name == "t.txt" })
            pane.content.select(paths: [text.path])
            #expect(tab.viewFile())
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.isText })
            viewer.setEditing(true)
            viewer.textView.insertText("more ", replacementRange: NSRange(location: 0, length: 0))
            let field = try #require(tab.searchField)
            field.onClear()
            #expect(await waitUntil { tab.frontAlert != nil })
            try #require(tab.frontAlert?.buttons.first { $0.title == "Cancel" }).performClick(nil)
            #expect(await waitUntil { tab.frontAlert == nil })
            #expect(tab.search.session.isSearchMode && pane.searchStore?.showsResults == true)
            #expect(tab.viewerInView === viewer && viewer.isDirty)
        }

        // A folder's view taking the Viewer view away (Revert, to the Icons it keeps) over a text with edits not saved
        // asks about them first: Cancel keeps the Viewer view as a passing look over Icons, nothing written; leaving it
        // asks again.
        @Test func aFolderViewAsksAboutEditsBeforeItTakesTheViewerAway() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            pane.rememberFolderView()
            pane.content.select(paths: [real(harness, "t.txt")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.isText })
            #expect(pane.folderView?.hasUnsavedChanges == true)
            viewer.setEditing(true)
            viewer.textView.insertText("more ", replacementRange: NSRange(location: 0, length: 0))
            pane.revertFolderView()
            #expect(await waitUntil { tab.frontAlert != nil })
            #expect(pane.content.mode == .viewer, "the Viewer stays while it asks")
            try #require(tab.frontAlert?.buttons.first { $0.title == "Cancel" }).performClick(nil)
            #expect(await waitUntil { pane.viewerIsPassing })
            #expect(pane.content.mode == .viewer && viewer.isDirty)
            #expect(pane.folderView?.hasUnsavedChanges == false, "reverted, nothing written on Cancel")
            // Leaving the look asks again; Don't Save shows the folder's view.
            let leaving = Task { await tab.closeViewer(in: pane) }
            #expect(await waitUntil { tab.frontAlert != nil })
            try #require(tab.frontAlert?.buttons.first { $0.title == "Don\u{2019}t Save" }).performClick(nil)
            #expect(await leaving.value)
            #expect(await waitUntil { pane.content.mode == .icons })
            #expect(tab.viewerInView == nil)
        }

        // A text with edits not saved is asked about before the selection moves off it: Cancel selects it again; Don't
        // Save moves on.
        @Test func editsAreAskedAboutBeforeTheSelectionMoves() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "t.txt")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.isText })
            viewer.setEditing(true)
            viewer.textView.insertText("more ", replacementRange: NSRange(location: 0, length: 0))
            #expect(viewer.isDirty)
            #expect(tab.stepFile(by: -1, beeps: false))
            #expect(await waitUntil { tab.frontAlert != nil })
            try #require(tab.frontAlert?.buttons.first { $0.title == "Cancel" }).performClick(nil)
            #expect(await waitUntil { tab.frontAlert == nil })
            #expect(viewer.path == real(harness, "t.txt") && viewer.isDirty)
            #expect(pane.content.selection.paths == [real(harness, "t.txt")])
            #expect(tab.stepFile(by: -1, beeps: false))
            #expect(await waitUntil { tab.frontAlert != nil })
            try #require(tab.frontAlert?.buttons.first { $0.title == "Don\u{2019}t Save" }).performClick(nil)
            #expect(await waitUntil { viewer.path == real(harness, "p5.jpg") })
            #expect(pane.content.selection.paths == [real(harness, "p5.jpg")])
        }
    }
}
