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

        // View ▸ as Viewer (⌘6) with nothing selected selects nothing, as no view's key does, and says so (the owner,
        // 2026-12-05); → selects the first item, a folder too (2026-12-06). A folder of folders alone says nothing is
        // selected, as any folder does, its strip the folders.
        @Test func asViewerWithNothingSelectedSaysSo() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            pane.content.select(paths: [])
            #expect(tab.canPerform(.viewAsViewer))
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.showsNothing && viewer.messageTitle == "No Selection" })
            #expect(pane.content.selection.isEmpty && viewer.path == nil)
            #expect(tab.stepFile(by: 1, beeps: false))
            #expect(await waitUntil { pane.content.selection.paths == [real(harness, "Alpha")] })
            #expect(await waitUntil { viewer.shownCard == .folder })
            let checked = ApplicationMenu.itemStates(tab.menuState, window: .init(explorerFocused: true))
                .first { $0.id == AppCommand.viewAsViewer.rawValue }?.checked
            #expect(checked == true)

            tab.go(to: real(harness, "Alpha"))
            #expect(await waitUntil { samePath(pane.shownFolderPath, real(harness, "Alpha")) })
            #expect(tab.shownViewMode == .viewer, "going to another folder keeps the Viewer view")

            // A folder of folders alone: nothing selected, as in any folder, the strip its folders.
            try FileManager.default.createDirectory(
                atPath: real(harness, "Beta/Inner"), withIntermediateDirectories: true)
            tab.go(to: real(harness, "Beta"))
            #expect(await waitUntil { pane.content.listedEntry(at: real(harness, "Beta/Inner")) != nil })
            let inBeta = try self.viewer(tab)
            #expect(await waitUntil { inBeta.path == nil && inBeta.messageTitle == "No Selection" })
        }

        // A filter nothing matches is said by the pane alone: the viewer's own words give way to it rather than being
        // drawn under them, and come back where the filter leaves a folder, which can be selected.
        @Test func aFilterNothingMatchesIsSaidOnceInTheViewer() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            pane.content.select(paths: [])
            pane.content.setFilter("zzz")
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { pane.content.container.stateView.kind == .noMatches(query: "zzz") })
            #expect(viewer.path == nil)
            #expect(viewer.messageTitle == nil, "the pane's words alone")

            pane.content.setFilter("Alpha")
            #expect(await waitUntil { pane.content.container.stateView.kind == .none })
            #expect(viewer.messageTitle == "No Selection", "a folder alone: the Viewer's own words again")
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
        // counts every item.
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
            #expect(viewer.position.map { $0.index == 4 && $0.count == 10 } == true, "p1.jpg fifth of ten items")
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

        // → and ← select the next and previous item alone, folders too, as a list's arrows do (the owner, 2026-12-06),
        // a folder showing its card, and stop at the ends; ⇧← runs the selection over a folder too.
        @Test func arrowsStopAtFoldersAndAtTheEnds() async throws {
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
            #expect(await waitUntil { viewer.path == real(harness, "note.txt") })
            #expect(tab.stepFile(by: -1, beeps: false), "back to the folder before")
            #expect(pane.content.selection.paths == [real(harness, "Gamma")])
            #expect(await waitUntil { viewer.shownCard == .folder })
            #expect(tab.stepFile(by: 1, toEnd: true, beeps: false))
            #expect(pane.content.selection.paths == [real(harness, "t.txt")])
            #expect(!tab.canStepFile(by: 1))
            #expect(tab.stepFile(by: -1, toEnd: true, beeps: false))
            #expect(pane.content.selection.paths == [real(harness, "Alpha")])
            #expect(!tab.canStepFile(by: -1))
            pane.content.select(paths: [real(harness, "note.txt")])
            #expect(await waitUntil { viewer.path == real(harness, "note.txt") })
            #expect(tab.extendViewerSelection(forward: false, in: pane))
            #expect(Set(names(pane.content.selection.paths)) == ["Gamma", "note.txt"])
        }

        // With several selected, they show together, and → and ← move the lead among every one of them, a folder too,
        // the selection kept, the bar saying "4 of 4 selected"; at either end they stop.
        @Test func severalSelectedStepAmongThemselves() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            let chosen = ["Alpha", "p1.jpg", "p3.jpg", "t.txt"].map { real(harness, $0) }
            pane.content.select(paths: chosen)
            #expect(tab.viewFile())
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.showsSeveral })
            #expect(viewer.path == real(harness, "t.txt"), "the lead, the last selected")
            #expect(viewer.positionIsOfSelection && viewer.position.map { $0.index == 3 && $0.count == 4 } == true)
            #expect(viewer.filmstrip.members.count == 3, "the rest of the selection ringed")
            #expect(!tab.stepFile(by: 1, beeps: false), "the last selected")
            for name in ["p3.jpg", "p1.jpg", "Alpha"] {
                #expect(tab.stepFile(by: -1, beeps: false))
                #expect(
                    pane.content.selection.paths == chosen && pane.content.selection.leadPath == real(harness, name))
            }
            #expect(!tab.stepFile(by: -1, beeps: false), "the first selected")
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
            // Nothing selected in the folder opened, as in every view: the Viewer says so, and → selects its first
            // item, its folder, then the file after it.
            #expect(await waitUntil { inside.showsNothing && inside.messageTitle == "No Selection" })
            #expect(tab.stepFile(by: 1, beeps: false))
            #expect(await waitUntil { inside.shownCard == .folder })
            #expect(tab.stepFile(by: 1, beeps: false))
            #expect(await waitUntil { inside.path.map(NodePath.basename) == "in.txt" })
            // Back is a folder step, to the folder before, the Viewer view kept.
            tab.goBack(nil)
            #expect(await waitUntil { samePath(pane.shownFolderPath, real(harness)) })
            #expect(tab.shownViewMode == .viewer)
        }

        // In Compare a click in the strip on what can't be the candidate (a folder, a text, the select) selects it
        // alone, which ends Compare, as a plain click in the strip does.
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

        // ⇧→ begun on a folder's card runs the selection over the files, as a list's ⇧ and an arrow do: from two items
        // the Viewer shows them together, the folder as its icon, and goes on growing.
        @Test func shiftArrowFromAFolderGrowsTheItemsShown() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "Gamma")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.shownCard == .folder })
            #expect(tab.extendViewerSelection(forward: true, in: pane))
            #expect(await waitUntil { viewer.showsSeveral })
            #expect(names(pane.content.selection.paths) == ["Gamma", "note.txt"])
            #expect(viewer.path == real(harness, "note.txt"), "the end that moves leads")
            for _ in 0..<3 { #expect(tab.extendViewerSelection(forward: true, in: pane)) }
            #expect(names(pane.content.selection.paths) == ["Gamma", "note.txt", "p1.jpg", "p2.jpg", "p3.jpg"])
            #expect(await waitUntil { viewer.pictures.pathsShown.count == 5 })
            #expect(viewer.pictures.severalPictures.count == 3 && viewer.pictures.tilesShown.count == 2)
            // Back the other way it shrinks, down to the card alone.
            for _ in 0..<4 { #expect(tab.extendViewerSelection(forward: false, in: pane)) }
            #expect(names(pane.content.selection.paths) == ["Gamma"])
            #expect(await waitUntil { !viewer.showsSeveral && viewer.shownCard == .folder })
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

        // Select All with two or more shown together selects every item the strip shows, folders too, the item leading
        // kept, and the Viewer shows them together; with nothing selected, every item too. Deselect All selects
        // nothing, as in a list, and the Viewer says so; Invert Selection the rest, then every item but the one
        // selected.
        @Test func selectAllDeselectAndInvertInTheViewer() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "p2.jpg"), real(harness, "t.txt")], leadingWithFirstListed: true)
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.showsSeveral })
            tab.focusPane(pane)
            #expect(tab.viewerSelectAll(in: pane) == .items && tab.canPerform(.editSelectAll))
            tab.perform(.editSelectAll)
            let everything = [
                "Alpha", "Beta", "Gamma", "note.txt", "p1.jpg", "p2.jpg", "p3.jpg", "p4.jpg", "p5.jpg", "t.txt",
            ]
            #expect(names(pane.content.selection.paths) == everything)
            #expect(pane.content.selection.leadPath == real(harness, "p2.jpg"))
            #expect(await waitUntil { viewer.showsSeveral && viewer.severalLead == real(harness, "p2.jpg") })
            tab.perform(.deselectAll)
            #expect(pane.content.selection.paths.isEmpty)
            #expect(await waitUntil { viewer.showsNothing })
            // Nothing selected: every item too.
            #expect(tab.viewerSelectAll(in: pane) == .items && tab.canPerform(.editSelectAll))
            tab.perform(.editSelectAll)
            #expect(names(pane.content.selection.paths) == everything)
            #expect(await waitUntil { viewer.showsSeveral })
            tab.perform(.deselectAll)
            #expect(await waitUntil { viewer.showsNothing })
            tab.perform(.invertSelection)
            #expect(pane.content.selection.paths.count == pane.content.entries.count)
            #expect(await waitUntil { viewer.showsSeveral })
            pane.content.select(paths: [real(harness, "p2.jpg")])
            #expect(await waitUntil { !viewer.showsSeveral && viewer.path == real(harness, "p2.jpg") })
            tab.perform(.invertSelection)
            #expect(!pane.content.selection.paths.contains(real(harness, "p2.jpg")))
            #expect(pane.content.selection.paths.count == everything.count - 1)
            #expect(
                await waitUntil { viewer.showsSeveral && !viewer.pictures.pathsShown.contains(real(harness, "p2.jpg")) }
            )
        }

        /// ⌘A as it is pressed, or held down, for the window's keys.
        private func commandA(repeating: Bool = false) throws -> NSEvent {
            try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: 0,
                    context: nil, characters: "a", charactersIgnoringModifiers: "a", isARepeat: repeating, keyCode: 0))
        }

        // One folder shown, its card: nothing to select, so Select All is dimmed, and its key, which the dimmed item
        // would keep and do nothing with, is the window's, which beeps and selects no item; a text shown alone selects
        // its own text, not the items, and its key is the menu's.
        @Test func selectAllOverAFoldersCardSelectsNothing() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            pane.content.select(paths: [real(harness, "Beta")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.shownCard == .folder })
            tab.focusPane(pane)
            #expect(tab.viewerSelectAll(in: pane) == ViewerSelectAll.nothing && !tab.canPerform(.editSelectAll))
            #expect(tab.menuState.disabledCommands.contains(.editSelectAll))
            #expect(!tab.selectAllInViewer(of: pane, beeps: false))
            #expect(try tab.keyOfDimmedItem(commandA()))
            // Held down, the window keeps taking it.
            #expect(try tab.keyOfDimmedItem(commandA(repeating: true)))
            tab.perform(.editSelectAll)
            #expect(pane.content.selection.paths == [real(harness, "Beta")])
            #expect(viewer.shownCard == .folder && !viewer.showsSeveral)
            pane.content.select(paths: [real(harness, "t.txt")])
            #expect(await waitUntil { viewer.path == real(harness, "t.txt") && viewer.textView.string == "words\n" })
            #expect(tab.viewerSelectAll(in: pane) == .text && tab.canPerform(.editSelectAll))
            #expect(try !tab.keyOfDimmedItem(commandA()))
            #expect(tab.selectAllInViewer(of: pane, beeps: false))
            #expect(viewer.textView.selectedRange() == NSRange(location: 0, length: 6))
            #expect(pane.content.selection.paths == [real(harness, "t.txt")])
            // A key held down selects once: its repeats select nothing again.
            viewer.textView.setSelectedRange(NSRange(location: 0, length: 0))
            let held = try commandA(repeating: true)
            let pressed = try commandA()
            tab.currentEvent = { held }
            tab.perform(.editSelectAll)
            #expect(viewer.textView.selectedRange().length == 0)
            tab.currentEvent = { pressed }
            tab.perform(.editSelectAll)
            #expect(viewer.textView.selectedRange() == NSRange(location: 0, length: 6))
        }

        // With two panes, Select All acts where the keyboard is: in the list of the other pane, its items, the Viewer's
        // pane left as it was; the menu's Select All isn't dimmed by what the Viewer shows there.
        @Test func selectAllActsInThePaneWithTheKeyboard() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let first = tab.activePane
            first.content.select(paths: [real(harness, "Beta")])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.shownCard == .folder })
            tab.perform(.toggleTwoPanes)
            let second = try #require(tab.panes.first { $0 !== first })
            #expect(await waitUntil { second.content.listedEntry(at: real(harness, "t.txt")) != nil })
            tab.focusPane(second)
            #expect(await waitUntil { tab.activePane === second })
            // A pane opened from another takes its view: this one goes to List.
            tab.perform(.viewAsList)
            #expect(await waitUntil { tab.viewerInView == nil })
            #expect(tab.viewerSelectAll(in: second) == nil && viewer.shownCard == .folder)
            #expect(tab.canPerform(.editSelectAll))
            tab.perform(.editSelectAll)
            #expect(second.content.selection.paths.count == second.content.entries.count)
            #expect(first.content.selection.paths == [real(harness, "Beta")])
            #expect(viewer.shownCard == .folder)
            // Back in the Viewer's pane: its card again has nothing to select.
            tab.focusPane(first)
            #expect(await waitUntil { tab.activePane === first })
            #expect(!tab.canPerform(.editSelectAll))
        }

        // MARK: Compare is a layout of the selection

        // C from one picture compares it with the next: the selection is the two, the candidate leading; → steps the
        // candidate through the folder's pictures, the selection following. The keys and the menus act on the
        // selection, the two, as everywhere (the owner, 2026-12-05). Compare ended, the two show together.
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
            #expect(names(tab.selectedPaths) == ["p1.jpg", "p3.jpg"])
            viewer.endCompare()
            #expect(await waitUntil { !viewer.isComparing && viewer.showsSeveral })
            #expect(names(viewer.pictures.pathsShown) == ["p1.jpg", "p3.jpg"])
            #expect(names(pane.content.selection.paths) == ["p1.jpg", "p3.jpg"])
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

        // Several selected show together in the Viewer, every kind (the owner, 2026-12-05): Space shows them, a
        // picture's place, a text's tile; the commands act on the whole selection; a click on a place moves the lead;
        // ⌫ takes the lead out of the selection, nothing done to its file; Esc goes back to the view before, the
        // selection kept.
        @Test func severalSelectedShowTogether() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            let chosen = ["p1.jpg", "p2.jpg", "p3.jpg", "t.txt"].map { real(harness, $0) }
            pane.content.selectionChanged(ContentSelection(paths: chosen, anchorPath: chosen[0], leadPath: chosen[0]))
            #expect(tab.viewFile())
            #expect(tab.shownViewMode == .viewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.showsSeveral })
            #expect(names(viewer.pictures.pathsShown) == ["p1.jpg", "p2.jpg", "p3.jpg", "t.txt"])
            #expect(viewer.pictures.tilesShown.map(\.path) == [chosen[3]])
            #expect(viewer.path == chosen[0] && viewer.file == nil, "no file read under them")
            #expect(tab.selectedPaths == chosen, "the commands act on the selection")
            viewer.onSeveralLead(chosen[2])
            #expect(pane.content.selection.leadPath == chosen[2] && viewer.path == chosen[2])
            #expect(pane.content.selection.paths == chosen)
            viewer.takeOutOfSeveral()
            #expect(names(pane.content.selection.paths) == ["p1.jpg", "p2.jpg", "t.txt"])
            #expect(FileManager.default.fileExists(atPath: chosen[2]))
            #expect(await waitUntil { viewer.pictures.pathsShown.count == 3 })
            #expect(await tab.closeViewer(in: pane))
            #expect(tab.shownViewMode == .icons)
            #expect(names(pane.content.selection.paths) == ["p1.jpg", "p2.jpg", "t.txt"])
        }

        // A text with edits not saved is asked about before several items take its place, even as it stays the lead;
        // Cancel keeps it, alone and selected; Don't Save shows the several, nothing of the text read under them.
        @Test func severalOverATextWithEditsAskFirst() async throws {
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
            viewer.setEditing(true)
            viewer.textView.insertText("more ", replacementRange: NSRange(location: 0, length: 0))
            #expect(viewer.isDirty)
            pane.content.selectionChanged(ContentSelection(paths: chosen, anchorPath: chosen[0], leadPath: text))
            #expect(await waitUntil { tab.frontAlert != nil })
            try #require(tab.frontAlert?.buttons.first { $0.title == "Cancel" }).performClick(nil)
            #expect(await waitUntil { tab.frontAlert == nil })
            #expect(!viewer.showsSeveral && viewer.path == text && viewer.isDirty)
            #expect(await waitUntil { pane.content.selection.paths == [text] })
            pane.content.selectionChanged(ContentSelection(paths: chosen, anchorPath: chosen[0], leadPath: text))
            #expect(await waitUntil { tab.frontAlert != nil })
            try #require(tab.frontAlert?.buttons.first { $0.title == "Don\u{2019}t Save" }).performClick(nil)
            #expect(await waitUntil { viewer.showsSeveral })
            #expect(viewer.shownBodyIsPicture && !viewer.pictures.stage.isHidden && !viewer.isDirty)
            #expect(viewer.path == text && viewer.file == nil)
            #expect(pane.content.selection.paths == chosen, "the selection kept")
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

        // ⇧→ over a card (an archive's) extends the selection to the next item, as a list's ⇧ and an arrow do, and ⇧←
        // takes it back, the run the list's from the card.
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
            #expect(viewer.runPictureCommand(.viewerExtendSelectionRight))
            #expect(names(pane.content.selection.paths) == ["o.zip", "p1.jpg"])
            #expect(await waitUntil { viewer.shownBodyIsPicture })
            #expect(viewer.runPictureCommand(.viewerExtendSelectionLeft))
            #expect(names(pane.content.selection.paths) == ["o.zip"])
        }

        // ⇧→ and ⇧← over text being read extend the selection, as ← and → step over every kind of file, with the
        // keyboard in the text too (2026-12-06; before, they selected text); text being edited keeps them.
        @Test func shiftArrowExtendsOverTextBeingRead() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await opened(harness)
            let pane = tab.activePane
            let note = real(harness, "note.txt")
            pane.content.select(paths: [note])
            tab.perform(.viewAsViewer)
            let viewer = try viewer(tab)
            #expect(await waitUntil { viewer.isText && viewer.path == note })
            let window = try #require(tab.window)
            window.makeFirstResponder(viewer.textView)
            #expect(viewer.textHasKeyboard && !viewer.textView.isEditable)
            func shiftArrow(right: Bool) throws -> NSEvent {
                let key = String(UnicodeScalar(UInt16(right ? NSRightArrowFunctionKey : NSLeftArrowFunctionKey))!)
                return try #require(
                    NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: [.shift, .function, .numericPad],
                        timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: key,
                        charactersIgnoringModifiers: key, isARepeat: false, keyCode: right ? 124 : 123))
            }
            #expect(viewer.pictureCommandApplies(.viewerExtendSelectionRight))
            #expect(tab.viewerPagesKey(try shiftArrow(right: true)))
            let after = try #require(pane.content.position(of: note)).advanced(by: 1)
            let next = try #require(pane.content.entries.indices.contains(after) ? pane.content.entries[after] : nil)
            #expect(Set(pane.content.selection.paths) == [note, next.path])
            #expect(viewer.textView.selectedRange().length == 0, "no text selected")
            #expect(tab.viewerPagesKey(try shiftArrow(right: false)))
            #expect(pane.content.selection.paths == [note])
            // Text being edited keeps them, to select in it.
            #expect(await waitUntil { viewer.isText && viewer.path == note })
            viewer.setEditing(true)
            #expect(await waitUntil { window.firstResponder === viewer.textView && viewer.textView.isEditable })
            #expect(!tab.viewerPagesKey(try shiftArrow(right: true)))
            #expect(pane.content.selection.paths == [note])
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
            // Nothing selected in the folder gone to, as in every view.
            #expect(await waitUntil { tab.viewerInView?.showsNothing == true })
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
