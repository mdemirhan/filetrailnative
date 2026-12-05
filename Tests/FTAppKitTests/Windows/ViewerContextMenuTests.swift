import AppKit
import FTFoundation
import FTTestSupport
import Foundation
import PDFKit
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    /// The right-click menus of a file a pane shows: the filmstrip's is the list's for the file right-clicked, and the
    /// file shown has the list's items for the file itself, with a picture's turns, after a text's or a PDF's own.
    /// Each menu is made by the code that makes it, never opened, and an item is chosen by sending its action.
    @MainActor
    @Suite struct ViewerContextMenuTests {
        private func real(_ harness: ExplorerHarness, _ name: String) -> String {
            let path = harness.folder.path + "/" + name
            guard let resolved = realpath(path, nil) else { return path }
            defer { free(resolved) }
            return String(cString: resolved)
        }

        /// A tab on the harness's folder with three pictures beside its folders and note.txt, read.
        private func tabWithPictures(_ harness: ExplorerHarness) async throws -> MainWindowController {
            for name in ["a", "b", "c"] {
                try TestPictures.writeJPEG(
                    width: 200, height: 150, color: .blue, to: harness.folder.appending("\(name).jpg"))
            }
            let tab = try await harness.open()
            tab.perform(.refreshOrApplySearchSort)
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: real(harness, "c.jpg")) != nil })
            return tab
        }

        private func open(_ path: String, in tab: MainWindowController) throws -> TextViewerController {
            tab.activePane.content.select(paths: [path])
            tab.perform(.viewFile)
            return try #require(tab.activePane.viewer)
        }

        /// The rows as they show: a line is "-", the row of tag colors "tagColors", and the alternate (Always Open
        /// With) shows only while Option is held.
        private func rows(_ menu: NSMenu?) -> [String] {
            (menu?.items ?? []).filter { !$0.isAlternate }.map {
                $0.isSeparatorItem ? "-" : $0.view is TagColorsMenuRow ? "tagColors" : $0.title
            }
        }

        private func item(_ title: String, in menu: NSMenu?) throws -> NSMenuItem {
            try #require(menu?.items.first { $0.title == title }, "no \(title) in \(rows(menu))")
        }

        /// Chooses the item called `title`, as the menu would.
        private func choose(_ title: String, in menu: NSMenu?) throws {
            let chosen = try item(title, in: menu)
            let action = try #require(chosen.action)
            #expect(NSApp.sendAction(action, to: chosen.target, from: chosen))
        }

        /// A right-click at the middle of `view`, made and never sent.
        private func rightClick(on view: NSView) throws -> NSEvent {
            let point = view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
            return try #require(
                NSEvent.mouseEvent(
                    with: .rightMouseDown, location: point, modifierFlags: [], timestamp: 0,
                    windowNumber: view.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 1,
                    pressure: 1))
        }

        // A file right-clicked in the filmstrip is selected and shown first, as the list selects what it right-clicks,
        // and its menu is the list's for it: the same items in the same order, enabled alike, but Open in Viewer. Its
        // keys are those that act now: ⌘⌫ moves the file shown to the Trash, ⌘C copies the file shown, ⌘X cuts it. Its
        // items act on that file, Move to Trash going on to the next one.
        @Test func theFilmstripsMenuIsTheListsForTheFileRightClicked() async throws {
            PreparingSheet.isEnabled = false
            let harness = try ExplorerHarness.windowless()
            let writes = try harness.writeOperations()
            defer { withExtendedLifetime(writes) {} }
            let tab = try await tabWithPictures(harness)
            let (a, b, c) = (real(harness, "a.jpg"), real(harness, "b.jpg"), real(harness, "c.jpg"))
            let listed = try #require(tab.activePane.content.listedEntry(at: b))
            let listMenu = try #require(tab.contextMenus.contentMenu(for: [listed]))
            let viewer = try open(a, in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })

            // The strip is the list, its folders first: b.jpg's place is its place in the list.
            let place = try #require(tab.activePane.content.position(of: b))
            let menu = try #require(viewer.filmstrip.onMenu(place))
            #expect(viewer.path == b && tab.activePane.content.selection.paths == [b])
            let leftOut: Set = ["Open in Viewer"]
            #expect(rows(menu) == rows(listMenu).filter { !leftOut.contains($0) })
            listMenu.update()
            menu.update()
            func enabled(_ menu: NSMenu) -> [Bool] {
                menu.items.filter { !$0.isAlternate && !leftOut.contains($0.title) }.map(\.isEnabled)
            }
            #expect(enabled(menu) == enabled(listMenu))
            #expect(try item("Copy", in: listMenu).keyEquivalent == "c")
            #expect(try item("Copy", in: menu).keyEquivalent == "c")
            #expect(try item("Cut", in: menu).keyEquivalent == "x")
            #expect(try item("Move to Trash", in: menu).keyEquivalent.isEmpty == false)

            let pasteboard = NSPasteboard.withUniqueName()
            defer { pasteboard.releaseGlobally() }
            tab.contextMenus.pasteboard = pasteboard
            try choose("Copy Path", in: menu)
            #expect(pasteboard.string(forType: .string) == b)

            // Move to Trash on the file shown goes on to the next file, as ⌘⌫ does.
            try choose("Move to Trash", in: viewer.filmstrip.onMenu(place))
            #expect(await waitUntil { viewer.path == c })
            #expect(await waitUntil { !FileManager.default.fileExists(atPath: b) && !tab.isWriteLocked })
            #expect(tab.activePane.viewer === viewer && viewer.gone == nil)
            await harness.close()
        }

        // In the Viewer view a picture's menu is the list's for it, with the picture's turns above: Rotate Left and
        // Right, then the list's items in the list's order, but Open in Viewer; the keys shown are those that act on it
        // now. Copy puts the file on the app's clipboard, Rotate Right turns the picture
        // on screen.
        @Test func aPicturesMenuHasTheFilesItemsAndItsTurns() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try harness.keepWriteOperations()
            let tab = try await tabWithPictures(harness)
            let a = real(harness, "a.jpg")
            let listed = try #require(tab.activePane.content.listedEntry(at: a))
            let listMenu = try #require(tab.contextMenus.contentMenu(for: [listed]))
            let viewer = try open(a, in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            let menu = try #require(viewer.fileContextMenu())
            let leftOut: Set = ["Open in Viewer"]
            #expect(
                rows(menu) == ["Rotate Left", "Rotate Right", "-"] + rows(listMenu).filter { !leftOut.contains($0) })
            // A right-click on the picture, which has no menu of its own, comes to the viewer's body: the same menu.
            let body = try #require(
                sequence(first: viewer.imageView as NSView, next: \.superview).first { $0 is ViewerBodyView })
            #expect(rows(body.menu(for: try rightClick(on: viewer.imageView))) == rows(menu))
            #expect(try item("Copy", in: menu).keyEquivalent == "c")
            #expect(try item("Move to Trash", in: menu).keyEquivalent.isEmpty == false)
            #expect(try item("Rotate Right", in: menu).keyEquivalent == "r")
            #expect(!rows(menu).contains("Open in Viewer"))
            // Return is the file's in the Viewer, so Rename shows none; the strip's empty part has the list's background
            // menu.
            #expect(try item("Rename", in: menu).keyEquivalent != "\r")
            let background = rows(viewer.filmstrip.onBackgroundMenu())
            #expect(
                background == rows(tab.activePane.content.contextMenu(for: nil)) && background.contains("New Folder"))

            try choose("Copy", in: menu)
            #expect(tab.services.clipboard.contents.sourcePaths == [a])
            try choose("Rotate Right", in: menu)
            #expect(viewer.imageView.rotation == PictureRotation(quarters: 1))
        }

        // In the Viewer view, with several selected, the large area's menu is for the selection, as the list's is; in
        // Survey it is for the picture right-clicked alone.
        @Test func theLargeAreasMenuIsForTheSelection() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithPictures(harness)
            let (a, b) = (real(harness, "a.jpg"), real(harness, "b.jpg"))
            let content = tab.activePane.content
            let both = [a, b].compactMap { content.listedEntry(at: $0) }
            let listMenu = try #require(tab.contextMenus.contentMenu(for: both))
            content.select(paths: [a])
            tab.perform(.viewFile)
            let viewer = try #require(tab.viewerInView)
            content.selectionChanged(ContentSelection(paths: [a, b], anchorPath: a, leadPath: a))
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            let leftOut: Set = ["Open in Viewer"]
            let menu = try #require(viewer.fileContextMenu())
            #expect(Array(rows(menu).dropFirst(3)) == rows(listMenu).filter { !leftOut.contains($0) })
            tab.perform(.survey)
            #expect(await waitUntil { viewer.isSurveying })
            let one = try #require(content.listedEntry(at: viewer.surveyActivePath ?? ""))
            let oneMenu = try #require(tab.contextMenus.contentMenu(for: [one]))
            #expect(
                Array(rows(viewer.fileContextMenu()).dropFirst(3)) == rows(oneMenu).filter { !leftOut.contains($0) })
        }

        // The keys show beside an item only where they act on the same items: over Compare's select none, as they act
        // on the candidate, whose menu shows them; over the selection in Survey's strip none, as they act on the active
        // picture. After Return in Survey the large area's menu is for the picture shown alone, as the keys are.
        @Test func theKeysShownActOnTheMenusItems() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithPictures(harness)
            let (a, b, c) = (real(harness, "a.jpg"), real(harness, "b.jpg"), real(harness, "c.jpg"))
            let content = tab.activePane.content
            content.select(paths: [a])
            tab.perform(.viewFile)
            let viewer = try #require(tab.viewerInView)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            tab.perform(.compare)
            #expect(await waitUntil { viewer.isComparing && viewer.comparePath == b })
            let select = try #require(viewer.fileMenu(a, nil))
            let candidate = try #require(viewer.fileMenu(b, nil))
            for title in ["Move to Trash", "Copy", "Duplicate"] {
                #expect(try item(title, in: select).keyEquivalent.isEmpty, "\(title) over the select")
                #expect(try !item(title, in: candidate).keyEquivalent.isEmpty, "\(title) over the candidate")
            }

            tab.perform(.compare)
            #expect(await waitUntil { !viewer.isComparing })
            content.selectionChanged(ContentSelection(paths: [a, b, c], anchorPath: a, leadPath: a))
            tab.perform(.survey)
            #expect(await waitUntil { viewer.isSurveying })
            let place = try #require(content.position(of: a))
            let strip = try #require(viewer.filmstrip.onMenu(place))
            #expect(try item("Move to Trash", in: strip).keyEquivalent.isEmpty)

            let active = try #require(viewer.surveyActivePath)
            let returnKey = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                    characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
            #expect(viewer.surveyKey(returnKey))
            #expect(await waitUntil { !viewer.isSurveying && viewer.path == active })
            let one = try #require(content.listedEntry(at: active))
            let oneMenu = try #require(tab.contextMenus.contentMenu(for: [one]))
            let alone = try #require(viewer.fileContextMenu())
            #expect(Array(rows(alone).dropFirst(3)) == rows(oneMenu).filter { $0 != "Open in Viewer" })
            #expect(try !item("Move to Trash", in: alone).keyEquivalent.isEmpty)
        }

        // Reveal in Folder from the Viewer view's menu over search results does what its key does: the results put
        // away, the view before the Viewer, the file selected in its folder.
        @Test func revealInFolderFromTheViewerLeavesIt() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithPictures(harness)
            let engine = FakeSearchEngine()
            tab.search.session.engine = engine
            tab.search.session.timers = ManualTimers()
            engine.finds = { _ in (["b.jpg"], false, false) }
            let b = real(harness, "b.jpg")
            tab.search.session.submit("b")
            #expect(await waitUntil { tab.activePane.searchStore?.showsResults == true })
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: b) != nil })
            let viewer = try open(b, in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            #expect(tab.viewerInView === viewer)
            try choose("Reveal in Folder", in: viewer.fileContextMenu())
            #expect(await waitUntil { tab.viewerInView == nil && !tab.search.session.isSearchMode })
            #expect(await waitUntil { tab.activePane.content.selection.paths == [b] })
            #expect(tab.activePane.shownViewMode != .viewer)
        }

        // Text being read keeps its own items a reader uses (Copy, Look Up, Search), not Cut and Paste, the list's
        // menu for the file below a line; no turns. A PDF keeps PDFKit's items for its selection, without its zoom and
        // pages, the list's menu below.
        @Test func textAndAPDFKeepTheirOwnItemsWithTheFilesBelow() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            var box = CGRect(x: 0, y: 0, width: 612, height: 792)
            let context = try #require(CGContext(harness.folder.appending("d.pdf") as CFURL, mediaBox: &box, nil))
            context.beginPDFPage(nil)
            context.endPDFPage()
            context.closePDF()
            let tab = try await harness.open()
            tab.perform(.refreshOrApplySearchSort)
            let (note, pdf) = (real(harness, "note.txt"), real(harness, "d.pdf"))
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: pdf) != nil })

            let viewer = try open(note, in: tab)
            #expect(await waitUntil { viewer.isText })
            let leftOut: Set = ["Open in Viewer"]
            let noteEntry = try #require(tab.activePane.content.listedEntry(at: note))
            let noteMenu = rows(tab.contextMenus.contentMenu(for: [noteEntry])).filter { !leftOut.contains($0) }
            let text = rows(viewer.textView.menu(for: try rightClick(on: viewer.textView)))
            let line = try #require(text.firstIndex(of: noteMenu.first ?? "Open")) - 1
            #expect(text[line] == "-")
            #expect(
                text[..<line].contains("Copy") && !text[..<line].contains("Cut") && !text[..<line].contains("Paste"))
            // Beside the text's own Copy and Share, the file's are named for the file.
            let named = noteMenu.map { $0 == "Copy" ? "Copy File" : $0 == "Share…" ? "Share File…" : $0 }
            #expect(Array(text[(line + 1)...]) == named)
            // Text being edited copies its text with ⌘C: Copy File shows no key.
            viewer.setEditing(true)
            tab.window?.makeFirstResponder(viewer.textView)
            #expect(tab.isTextFieldEditing)
            let editing = viewer.textView.menu(for: try rightClick(on: viewer.textView))
            #expect(try item("Copy File", in: editing).keyEquivalent.isEmpty)
            viewer.setEditing(false)

            tab.stepFile(by: -1)
            #expect(await waitUntil { viewer.path == pdf && viewer.pdfView.document != nil })
            let pages = rows(viewer.pdfView.menu(for: try rightClick(on: viewer.pdfView)))
            let pdfEntry = try #require(tab.activePane.content.listedEntry(at: pdf))
            let pdfMenu = rows(tab.contextMenus.contentMenu(for: [pdfEntry])).filter { !leftOut.contains($0) }
            #expect(Array(pages.suffix(pdfMenu.count)) == pdfMenu, "\(pages)")
            #expect(!pages.contains("Zoom In") && !pages.contains("Single Page") && !pages.contains("Next Page"))
            #expect(!pages.contains("Rotate Left"))

            // PDFKit's items for a selection stay; its zoom, layouts and page steps go, with the lines between them.
            let own = NSMenu()
            own.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "")
            own.addItem(.separator())
            own.addItem(withTitle: "Zoom In", action: #selector(PDFView.zoomIn(_:)), keyEquivalent: "")
            own.addItem(.separator())
            own.addItem(withTitle: "Next Page", action: #selector(PDFView.goToNextPage(_:)), keyEquivalent: "")
            #expect(rows(ViewerPDFView.selectionItems(of: own)) == ["Copy"])
        }

        // The other pane's Viewer view, Open in Other Pane's, has the list's menu for its own selection, as the pane's
        // own Viewer view has; a right-click there makes it the active pane.
        @Test func theOtherPanesViewerViewHasTheListsMenu() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            let note = real(harness, "note.txt")
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: note) != nil })
            let list = tab.activePane
            tab.openFileInOtherPane(note)
            #expect(await waitUntil { tab.otherPane?.viewer?.isText == true && tab.otherPane?.viewer?.path == note })
            let pane = try #require(tab.otherPane)
            let viewer = try #require(pane.viewer)
            #expect(tab.activePane === list)
            let menu = try #require(viewer.fileContextMenu())
            #expect(tab.activePane === pane && rows(menu).contains("Move to Trash"))
            #expect(!rows(menu).contains("Open in Viewer"))
            let pasteboard = NSPasteboard.withUniqueName()
            defer { pasteboard.releaseGlobally() }
            tab.contextMenus.pasteboard = pasteboard
            try choose("Copy Path", in: menu)
            #expect(pasteboard.string(forType: .string) == note)
        }

        // Quick Look's preview makes a menu of its own: a right-click there has the file's in its place.
        @Test func aQuickLookPreviewHasTheFilesItems() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try #"{\rtf1\ansi Hello}"#.write(to: harness.folder.appending("c.rtf"), atomically: true, encoding: .utf8)
            let tab = try await harness.open()
            tab.perform(.refreshOrApplySearchSort)
            let c = real(harness, "c.rtf")
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: c) != nil })
            let viewer = try open(c, in: tab)
            #expect(await waitUntil { !viewer.quickLook.isHidden })
            let menu = viewer.fileMenuInPlaceOfTheirs(at: viewer.quickLook)
            #expect(rows(menu).first == "Open" && rows(menu).contains("Move to Trash"), "\(rows(menu))")
            #expect(!rows(menu).contains("Rotate Left"))
            #expect(viewer.fileMenuInPlaceOfTheirs(at: viewer.textView) == nil)
        }
    }
}
