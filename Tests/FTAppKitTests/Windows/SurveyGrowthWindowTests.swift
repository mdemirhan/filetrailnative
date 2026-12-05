import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    /// Survey grown and shrunk in the Viewer view: Survey shows the selection, and the viewer's own gestures change
    /// it, ⇧→ and ⇧← from the picture shown or Compare's two, ⌘- and ⇧-clicks in the filmstrip, six pictures at most
    /// while Survey shows; Esc back to the lead alone, the selection kept; the keys with the strip hidden, and over
    /// text.
    @MainActor
    @Suite struct SurveyGrowthWindowTests {
        private func real(_ harness: ExplorerHarness, _ name: String) -> String {
            let path = harness.folder.path + "/" + name
            guard let resolved = realpath(path, nil) else { return path }
            defer { free(resolved) }
            return String(cString: resolved)
        }

        /// Seven pictures, 1.jpg to 7.jpg, with a text file between the second and the third (and the harness's own
        /// folders before them and note.txt after): the files' order is 1, 2, 2b.txt, 3, 4, 5, 6, 7, note.txt.
        private func folder(_ harness: ExplorerHarness) async throws -> (MainWindowController, [String]) {
            for index in 1...7 {
                try TestPictures.writeJPEG(
                    width: 300, height: 200, color: index.isMultiple(of: 2) ? .green : .blue,
                    to: harness.folder.appending("\(index).jpg"))
            }
            try "between".write(to: harness.folder.appending("2b.txt"), atomically: true, encoding: .utf8)
            let tab = try await harness.open()
            tab.perform(.refreshOrApplySearchSort)
            let pictures = (1...7).map { real(harness, "\($0).jpg") }
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: pictures[6]) != nil })
            return (tab, pictures)
        }

        private func open(_ path: String, in tab: MainWindowController) throws -> TextViewerController {
            tab.activePane.content.select(paths: [path])
            tab.perform(.viewFile)
            return try #require(tab.activePane.viewer)
        }

        private func selected(_ tab: MainWindowController) -> [String] { tab.activePane.content.selection.paths }

        /// Sends a key as it is pressed, to the window, as the system would.
        private func press(
            _ characters: String, _ keyCode: UInt16, _ flags: NSEvent.ModifierFlags = [], in tab: MainWindowController
        ) throws {
            let window = try #require(tab.window)
            func event(_ type: NSEvent.EventType) throws -> NSEvent {
                try #require(
                    NSEvent.keyEvent(
                        with: type, location: .zero, modifierFlags: flags, timestamp: 0,
                        windowNumber: window.windowNumber, context: nil, characters: characters,
                        charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode))
            }
            let down = try event(.keyDown)
            if !window.performKeyEquivalent(with: down) { window.sendEvent(down) }
            tab.viewerKeyUp(try event(.keyUp))
        }

        /// ← or →, with `flags` (⇧ to grow or shrink the selection).
        private func arrow(right: Bool, _ flags: NSEvent.ModifierFlags = [], in tab: MainWindowController) throws {
            let key = String(UnicodeScalar(UInt16(right ? NSRightArrowFunctionKey : NSLeftArrowFunctionKey))!)
            try press(key, right ? 124 : 123, flags.union([.function, .numericPad]), in: tab)
        }

        private func shiftArrow(right: Bool, times: Int = 1, in tab: MainWindowController) throws {
            for _ in 0..<times { try arrow(right: right, .shift, in: tab) }
        }

        /// The places in the filmstrip of `paths`.
        private func places(_ paths: [String], in viewer: TextViewerController) -> IndexSet {
            IndexSet(paths.compactMap { path in viewer.filmstrip.items.firstIndex { $0.path == path } })
        }

        // A click's keys say what it does in the filmstrip: ⌘ toggles, ⌘ before ⇧ as a list takes a ⌘⇧-click, ⇧
        // extends, and anything else (⌥, none) is a plain click.
        @Test func aClicksKeysSayWhatItDoesInTheStrip() {
            #expect(FilmstripClick([]) == .plain && FilmstripClick(.option) == .plain)
            #expect(FilmstripClick(.command) == .toggle && FilmstripClick([.command, .shift]) == .toggle)
            #expect(FilmstripClick(.shift) == .extend && FilmstripClick([.shift, .option]) == .extend)
        }

        // ⇧→ from the picture shown runs the selection to the next picture, and Survey shows the pictures selected,
        // the lead active; the text file between two pictures is passed over, not selected, so the strip rings what
        // Survey shows. At six pictures it beeps.
        // ⇧← takes them back out, down to the picture it grew from, which shows alone again, selected.
        @Test func shiftArrowsGrowTheSelectionAndSurveyShowsIt() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness)
            let text = real(harness, "2b.txt")
            let viewer = try open(pictures[0], in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            #expect(viewer.pictureCommandApplies(.viewerExtendSurveyRight))

            try shiftArrow(right: true, in: tab)
            #expect(selected(tab) == Array(pictures[0...1]))
            #expect(viewer.isSurveying && viewer.pictures.survey?.paths == Array(pictures[0...1]))
            #expect(viewer.surveyActivePath == pictures[1] && viewer.surveyTitle == "Survey \u{00B7} 2 pictures")
            #expect(tab.activePane.content.selection.leadPath == pictures[1])
            // The strip is shown in Survey, the lead ringed in the accent and the rest of the selection more lightly.
            #expect(!viewer.filmstrip.isHidden)
            #expect(viewer.filmstrip.current == places([pictures[1]], in: viewer).first)
            #expect(viewer.filmstrip.members == places([pictures[0]], in: viewer))

            // The text file between 2.jpg and 3.jpg is passed over: not selected, nor ringed in the strip.
            try shiftArrow(right: true, in: tab)
            #expect(selected(tab) == Array(pictures[0...2]))
            #expect(viewer.pictures.survey?.paths == Array(pictures[0...2]))
            #expect(viewer.filmstrip.members == places(Array(pictures[0...1]), in: viewer))
            #expect(!viewer.filmstrip.members.contains(try #require(places([text], in: viewer).first)))
            try shiftArrow(right: true, times: 3, in: tab)
            #expect(viewer.pictures.survey?.paths == Array(pictures[0...5]) && viewer.surveyActivePath == pictures[5])
            // Six: no seventh, nothing changed.
            try shiftArrow(right: true, in: tab)
            #expect(viewer.pictures.survey?.paths == Array(pictures[0...5]))
            #expect(selected(tab) == Array(pictures[0...5]))

            // Back the other way they go, the last added first.
            try shiftArrow(right: false, in: tab)
            #expect(viewer.pictures.survey?.paths == Array(pictures[0...4]) && viewer.surveyActivePath == pictures[4])
            #expect(tab.activePane.content.selection.leadPath == pictures[4])
            try shiftArrow(right: false, times: 4, in: tab)
            #expect(!viewer.isSurveying && viewer.pictures.survey == nil)
            #expect(await waitUntil { viewer.path == pictures[0] })
            #expect(selected(tab) == [pictures[0]])
            #expect(viewer.filmstrip.members.isEmpty)
            // Past the picture grown from, the other way: the first picture has none before it.
            try shiftArrow(right: false, in: tab)
            #expect(!viewer.isSurveying && selected(tab) == [pictures[0]])
        }

        // Esc in Survey shows its lead alone, the selection kept, as Esc ends Compare; a second Esc leaves the Viewer
        // view, the selection kept. Return shows the active picture alone, and ⇧→ from there shows Survey again with
        // one more.
        @Test func escInSurveyShowsTheLeadAloneTheSelectionKept() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness)
            let viewer = try open(pictures[3], in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try shiftArrow(right: true, in: tab)
            #expect(viewer.pictures.survey?.paths == Array(pictures[3...4]))
            // Return: the active picture alone; ⇧→ shows Survey again, one more in it.
            try press("\r", 36, in: tab)
            #expect(!viewer.isSurveying && viewer.path == pictures[4] && viewer.pictures.survey != nil)
            try shiftArrow(right: true, in: tab)
            #expect(viewer.isSurveying && viewer.pictures.survey?.paths == Array(pictures[3...5]))
            // ← moves the active picture, and the lead with it.
            try arrow(right: false, in: tab)
            #expect(viewer.surveyActivePath == pictures[4])
            #expect(tab.activePane.content.selection.leadPath == pictures[4])

            try press("\u{1b}", 53, in: tab)
            #expect(!viewer.isSurveying && viewer.pictures.survey == nil && tab.activePane.viewer === viewer)
            #expect(viewer.path == pictures[4] && selected(tab) == Array(pictures[3...5]))
            try press("\u{1b}", 53, in: tab)
            #expect(await waitUntil { tab.activePane.viewer == nil })
            #expect(selected(tab) == Array(pictures[3...5]))
            #expect(tab.activePane.content.selection.leadPath == pictures[4])
        }

        // From Compare, ⇧→ runs the selection on from the select and the candidate, and Survey shows the three, the
        // next picture active; ⇧← back toward the select leaves the two in Survey.
        @Test func compareGrowsIntoSurvey() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness)
            let viewer = try open(pictures[0], in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try press("c", 8, in: tab)
            #expect(await waitUntil { viewer.isComparing && viewer.comparePath == pictures[1] })
            try shiftArrow(right: true, in: tab)
            #expect(!viewer.isComparing && viewer.isSurveying)
            #expect(viewer.pictures.survey?.paths == Array(pictures[0...2]) && viewer.surveyActivePath == pictures[2])
            try shiftArrow(right: false, in: tab)
            #expect(viewer.pictures.survey?.paths == Array(pictures[0...1]) && viewer.surveyActivePath == pictures[1])
        }

        // In the filmstrip a ⌘-click adds an item to the selection, and from the picture shown Survey shows the
        // pictures selected; a ⇧-click selects the run's pictures from the anchor, the other files passed over; a
        // ⌘-click on a file that isn't a picture selects it, Survey passing it over; a plain click on one of Survey's
        // makes it the lead, and on another file selects that file alone, Survey over.
        @Test func filmstripClicksChangeTheSelectionAndSurveyShowsIt() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness)
            let viewer = try open(pictures[0], in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            let strip = viewer.filmstrip
            func place(_ path: String) throws -> Int { try #require(strip.items.firstIndex { $0.path == path }) }
            let text = real(harness, "2b.txt")

            strip.onChoose(try place(pictures[4]), .toggle)
            #expect(selected(tab) == [pictures[0], pictures[4]])
            #expect(viewer.isSurveying && viewer.pictures.survey?.paths == [pictures[0], pictures[4]])
            #expect(viewer.surveyActivePath == pictures[4])
            #expect(tab.window?.firstResponder === viewer.keyboardView)
            // ⇧-click: the run from the picture ⌘-clicked, as a list's.
            strip.onChoose(try place(pictures[2]), .extend)
            #expect(selected(tab) == Array(pictures[2...4]))
            #expect(viewer.pictures.survey?.paths == Array(pictures[2...4]) && viewer.surveyActivePath == pictures[2])
            // Past the text between 2.jpg and 3.jpg: its pictures, the text passed over, as ⇧→ passes it.
            strip.onChoose(try place(pictures[0]), .extend)
            #expect(selected(tab) == Array(pictures[0...4]))
            strip.onChoose(try place(pictures[2]), .extend)
            #expect(selected(tab) == Array(pictures[2...4]))
            strip.onChoose(try place(text), .toggle)
            #expect(selected(tab).contains(text) && viewer.pictures.survey?.paths.count == 3)
            #expect(tab.activePane.content.selection.leadPath == pictures[2], "the active picture still leads")
            // ⌘-click on one of Survey's takes it out.
            strip.onChoose(try place(pictures[3]), .toggle)
            #expect(viewer.pictures.survey?.paths == [pictures[2], pictures[4]])
            // A plain click on one of Survey's makes it the lead, the active picture.
            strip.onChoose(try place(pictures[4]), .plain)
            #expect(viewer.isSurveying && viewer.surveyActivePath == pictures[4])
            #expect(strip.current == (try place(pictures[4])))
            // A plain click on another file selects it alone: Survey is over, the file shown.
            strip.onChoose(try place(text), .plain)
            #expect(await waitUntil { viewer.path == text })
            #expect(!viewer.isSurveying && viewer.pictures.survey == nil)
            #expect(selected(tab) == [text])
        }

        // ⇧→ after a ⌘-click goes on from the picture ⌘-clicked in: it is the anchor, and its run grows; the picture
        // selected before stays, apart from it, and no picture between is pulled in.
        @Test func shiftArrowGoesOnFromThePictureCommandClickedIn() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness)
            let viewer = try open(pictures[2], in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            let strip = viewer.filmstrip
            func place(_ path: String) throws -> Int { try #require(strip.items.firstIndex { $0.path == path }) }
            // 3 shown, ⌘-click 6 (after it), then ⇧→: 3, 6, 7.
            strip.onChoose(try place(pictures[5]), .toggle)
            #expect(selected(tab) == [pictures[2], pictures[5]])
            try shiftArrow(right: true, in: tab)
            #expect(selected(tab) == [pictures[2], pictures[5], pictures[6]])
            #expect(viewer.isSurveying && viewer.pictures.survey?.paths == [pictures[2], pictures[5], pictures[6]])
            // ⇧← twice: the run shrinks back to the anchor and stops there, 3 kept apart.
            try shiftArrow(right: false, in: tab)
            #expect(selected(tab) == [pictures[2], pictures[5]])
            // The ⌘-clicked picture before the one selected: 6 alone, ⌘-click 2, ⇧→ selects 2's run, 3, not 3 to 6.
            viewer.endSurvey()
            strip.onChoose(try place(pictures[5]), .plain)
            #expect(await waitUntil { selected(tab) == [pictures[5]] })
            strip.onChoose(try place(pictures[1]), .toggle)
            #expect(selected(tab) == [pictures[1], pictures[5]])
            try shiftArrow(right: true, in: tab)
            #expect(selected(tab) == [pictures[1], pictures[2], pictures[5]], "the text between passed over")
        }

        // Return over a picture shown alone does nothing (the owner, 2026-12-04): no rename, no file opened, the picture
        // kept; N shows the selected pictures in Survey and shows the lead alone again.
        @Test func returnOverAPictureDoesNothingAndNTogglesSurvey() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness)
            let viewer = try open(pictures[2], in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try press("\r", 36, in: tab)
            #expect(tab.frontAlert == nil && viewer.path == pictures[2] && selected(tab) == [pictures[2]])
            #expect(!viewer.pictureCommandApplies(.viewerSurvey), "one picture selected")
            try shiftArrow(right: true, in: tab)
            #expect(viewer.isSurveying)
            try press("n", 45, in: tab)
            #expect(!viewer.isSurveying && viewer.pictures.survey == nil)
            #expect(selected(tab) == [pictures[2], pictures[3]], "the selection kept")
            try press("n", 45, in: tab)
            #expect(viewer.isSurveying && viewer.pictures.survey?.paths == [pictures[2], pictures[3]])
        }

        /// A press on the strip's item at `index`, as the system sends it: the button down, the pointer moved `drag`
        /// points with it down (0: not moved), the button up.
        private func pressStrip(
            _ index: Int, drag: Double = 0, modifiers: NSEvent.ModifierFlags = [],
            in viewer: TextViewerController
        ) throws {
            let window = try #require(viewer.view.window)
            let point = viewer.filmstrip.windowPoint(of: index)
            var queue: [NSEvent] = []
            if drag > 0,
                let moved = MouseEvents.event(
                    .leftMouseDragged, at: NSPoint(x: point.x + drag, y: point.y - drag), in: window,
                    modifiers: modifiers)
            {
                queue.append(moved)
            }
            if let up = MouseEvents.event(.leftMouseUp, at: point, in: window, clickCount: 1, modifiers: modifiers) {
                queue.append(up)
            }
            PointerTracker.source = { _, _, _ in queue.isEmpty ? nil : queue.removeFirst() }
            defer {
                PointerTracker.source = { window, mask, until in
                    window.nextEvent(
                        matching: mask, until: until ?? .distantFuture, inMode: .eventTracking, dequeue: true)
                }
            }
            let down = try #require(
                MouseEvents.event(.leftMouseDown, at: point, in: window, clickCount: 1, modifiers: modifiers))
            viewer.filmstrip.pressTarget.mouseDown(with: down)
        }

        // Dragging from the strip drags the selection, where the item pressed is one of it, without narrowing it to
        // the item; another item is selected alone as it is pressed, and dragged alone. A press let go without moving
        // narrows the selection to it, as in a list.
        @Test func aDragFromTheStripCarriesTheSelection() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness)
            let viewer = try open(pictures[2], in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            harness.layout(tab)
            let strip = viewer.filmstrip
            func place(_ path: String) throws -> Int { try #require(strip.items.firstIndex { $0.path == path }) }
            var dragged: [[String]] = []
            tab.activePane.content.dragHooks.beginDrag = { entries, _, _ in
                dragged.append(entries.map(\.path))
                return true
            }
            strip.onChoose(try place(pictures[3]), .toggle)
            #expect(selected(tab) == [pictures[2], pictures[3]])
            try pressStrip(try place(pictures[2]), drag: 20, in: viewer)
            #expect(dragged.last == [pictures[2], pictures[3]] && selected(tab) == [pictures[2], pictures[3]])
            try pressStrip(try place(pictures[5]), drag: 20, in: viewer)
            #expect(dragged.last == [pictures[5]] && selected(tab) == [pictures[5]])
            strip.onChoose(try place(pictures[6]), .toggle)
            // Survey shows the two; in the one-file layout a press let go narrows the selection to the item pressed.
            viewer.endSurvey()
            try pressStrip(try place(pictures[6]), in: viewer)
            #expect(selected(tab) == [pictures[6]], "a press let go narrows the selection to it")
            #expect(dragged.count == 2)
        }

        // Files dragged onto the Viewer view go into the folder shown; onto a folder of the strip, or a folder whose
        // card shows, into that folder.
        @Test func filesDroppedOnTheViewerGoWhereThePointerSays() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness)
            let viewer = try open(pictures[2], in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            harness.layout(tab)
            let content = tab.activePane.content
            let strip = viewer.filmstrip
            let folderPlace = try #require(content.entries.firstIndex { $0.isDirectoryLike })
            let filePlace = try #require(strip.items.firstIndex { $0.path == pictures[4] })
            let over = { (point: NSPoint) in
                MainWindowController.viewerDropFolder(at: point, viewer: viewer, content: content)?.path
            }
            #expect(over(strip.windowPoint(of: folderPlace)) == content.entries[folderPlace].path)
            #expect(over(strip.windowPoint(of: filePlace)) == nil, "a file of the strip: the folder shown")
            let middle = viewer.view.convert(NSPoint(x: viewer.view.bounds.midX, y: viewer.view.bounds.midY), to: nil)
            #expect(over(middle) == nil, "the large area over a picture: the folder shown")
            content.select(paths: [content.entries[folderPlace].path])
            #expect(await waitUntil { viewer.shownCard == .folder })
            #expect(over(middle) == content.entries[folderPlace].path, "a folder's card: into it")
            let stripEnd = strip.convert(NSPoint(x: strip.bounds.maxX - 4, y: strip.bounds.midY), to: nil)
            #expect(strip.index(atWindowPoint: stripEnd) == nil)
            #expect(over(stripEnd) == nil, "the strip's empty part is the folder shown's, the card showing")
            // Nothing in the viewer takes a drag of files before the Viewer view does: its text being read, a
            // picture, a card.
            func takers(_ view: NSView) -> [NSView] {
                (view.registeredDraggedTypes.contains(.fileURL) ? [view] : []) + view.subviews.flatMap(takers)
            }
            #expect(takers(viewer.view).isEmpty, "\(takers(viewer.view))")
            // Nor a text being read (in Edit the text takes a drop as text, a name typed in it).
            content.select(paths: [real(harness, "2b.txt")])
            #expect(await waitUntil { viewer.isText })
            #expect(takers(viewer.view).isEmpty, "\(takers(viewer.view))")
        }

        // Compare's select carries the "S" in the strip from ⌃⌘Y on, before the select is read too; Make Select moves
        // it; Compare's end takes it off. In Compare a picture pressed that wasn't selected is dragged alone.
        @Test func compareMarksItsSelectInTheStrip() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness)
            let pane = tab.activePane
            pane.content.select(paths: [pictures[2], pictures[3]])
            tab.perform(.viewAsIcons)
            tab.perform(.compare)
            let viewer = try #require(tab.viewerInView)
            func place(_ path: String) throws -> Int {
                try #require(viewer.filmstrip.items.firstIndex { $0.path == path })
            }
            #expect(viewer.filmstrip.selectMark == (try place(pictures[2])), "marked from the start")
            #expect(await waitUntil { viewer.isComparing })
            #expect(viewer.filmstrip.selectMark == (try place(pictures[2])))
            #expect(viewer.filmstrip.current == (try place(pictures[3])))
            #expect(viewer.runPictureCommand(.viewerMakeSelect))
            #expect(await waitUntil { viewer.filmstrip.selectMark == (try? place(pictures[3])) })
            var dragged: [[String]] = []
            pane.content.dragHooks.beginDrag = { entries, _, _ in
                dragged.append(entries.map(\.path))
                return true
            }
            harness.layout(tab)
            try pressStrip(try place(pictures[6]), drag: 20, in: viewer)
            #expect(dragged.last == [pictures[6]], "a picture not selected before the press goes alone")
            viewer.endCompare()
            #expect(await waitUntil { viewer.filmstrip.selectMark == nil })
        }

        // N back into a Survey waiting behind Return, after C, shows Survey again with its active picture leading,
        // Compare's marks gone; ⇧⌘Y in the Viewer goes into Survey and out again, as N does; the Picture menu checks
        // Survey while it shows.
        @Test func surveyComesBackWithItsActivePictureLeading() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness)
            let viewer = try open(pictures[2], in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try shiftArrow(right: true, times: 2, in: tab)
            #expect(viewer.isSurveying && viewer.surveyActivePath == pictures[4])
            #expect(viewer.pictureMenuTools[.viewerSurvey]?.on == true)
            try press("\r", 36, in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            #expect(viewer.runPictureCommand(.viewerCompare))
            #expect(await waitUntil { viewer.isComparing })
            try press("n", 45, in: tab)
            #expect(viewer.isSurveying && !viewer.isComparing)
            #expect(tab.activePane.content.selection.leadPath == pictures[4])
            #expect(viewer.filmstrip.selectMark == nil)
            tab.perform(.survey)
            #expect(!viewer.isSurveying && viewer.pictures.survey == nil, "⇧⌘Y ends Survey in the Viewer")
            #expect(viewer.pictureMenuTools[.viewerSurvey]?.on == false)
            tab.perform(.survey)
            #expect(viewer.isSurveying)
        }

        // A right-click in the filmstrip on a picture selected keeps Survey and the selection, its menu the list's for
        // the selection; on another file that file is selected alone first, as in a list.
        @Test func aRightClickInTheStripFollowsTheListsRule() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness)
            let viewer = try open(pictures[0], in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try shiftArrow(right: true, times: 2, in: tab)
            let strip = viewer.filmstrip
            func place(_ path: String) throws -> Int { try #require(strip.items.firstIndex { $0.path == path }) }

            let before = selected(tab)
            _ = try #require(viewer.onFilmstripMenu(try place(pictures[1])))
            #expect(viewer.isSurveying && selected(tab) == before)
            _ = try #require(viewer.onFilmstripMenu(try place(pictures[5])))
            #expect(selected(tab) == [pictures[5]])
            #expect(await waitUntil { !viewer.isSurveying && viewer.path == pictures[5] })
        }

        // The keys work with the filmstrip hidden: the selection and Survey grow as they do with the strip, which
        // stays hidden.
        @Test func theKeysWorkWithTheFilmstripHidden() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness)
            let viewer = try open(pictures[0], in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try press("f", 3, in: tab)
            #expect(viewer.filmstrip.isHidden)
            try shiftArrow(right: true, times: 2, in: tab)
            #expect(viewer.isSurveying && viewer.pictures.survey?.paths == Array(pictures[0...2]))
            #expect(viewer.filmstrip.isHidden)
            // F shows it again, the selection ringed.
            try press("f", 3, in: tab)
            #expect(!viewer.filmstrip.isHidden)
            #expect(viewer.filmstrip.members == places(selected(tab).filter { $0 != pictures[2] }, in: viewer))
            try press("f", 3, in: tab)
        }

        // Over text the keys are the text's: no Survey begins, the selection stays, and the ⋯ menu dims them.
        @Test func overTextTheKeysAreTheTexts() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, _) = try await folder(harness)
            let text = real(harness, "2b.txt")
            let viewer = try open(text, in: tab)
            #expect(await waitUntil { viewer.isText })
            #expect(!viewer.pictureCommandApplies(.viewerExtendSurveyRight))
            try shiftArrow(right: true, in: tab)
            #expect(!viewer.isSurveying && viewer.pictures.survey == nil && viewer.path == text)
            #expect(selected(tab) == [text])
        }

        // A Survey of pictures selected in the list keeps the filmstrip, ringing them; ⇧→ runs the selection on after
        // its last picture, Esc shows the lead alone, and a second Esc leaves the Viewer view, the selection kept.
        @Test func aSurveyOfTheListGrowsAfterItsLastPicture() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness)
            tab.activePane.content.select(paths: [pictures[0], pictures[1], pictures[2]])
            tab.perform(.survey)
            let viewer = try #require(tab.activePane.viewer)
            #expect(viewer.isSurveying && viewer.pictures.survey?.paths == Array(pictures[0...2]))
            #expect(!viewer.filmstrip.isHidden)
            #expect(viewer.surveyActivePath == pictures[2], "the lead, the last selected, active")
            try shiftArrow(right: true, in: tab)
            #expect(viewer.pictures.survey?.paths == Array(pictures[0...3]) && viewer.surveyActivePath == pictures[3])
            try press("\u{1b}", 53, in: tab)
            #expect(!viewer.isSurveying && viewer.path == pictures[3])
            try press("\u{1b}", 53, in: tab)
            #expect(await waitUntil { tab.activePane.viewer == nil })
            #expect(Set(selected(tab)).isSuperset(of: Set(pictures[0...3])))
        }

        // ⌘⌫ in Survey moves its active picture to the Trash, the other pictures staying in Survey; Undo puts the file
        // back.
        @Test func aPictureTrashedLeavesSurveyAndUndoPutsItBack() async throws {
            PreparingSheet.isEnabled = false
            let harness = try ExplorerHarness.windowless()
            let writes = try harness.writeOperations()
            defer { withExtendedLifetime(writes) {} }
            let (tab, pictures) = try await folder(harness)
            let viewer = try open(pictures[0], in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try shiftArrow(right: true, times: 2, in: tab)
            try arrow(right: false, in: tab)
            #expect(viewer.surveyActivePath == pictures[1])
            #expect(tab.canPerform(.trashSelection) && tab.selectedPaths == [pictures[1]])
            tab.perform(.trashSelection)
            #expect(await waitUntil { viewer.pictures.survey?.paths == [pictures[0], pictures[2]] })
            #expect(await waitUntil { !FileManager.default.fileExists(atPath: pictures[1]) && !tab.isWriteLocked })
            #expect(
                FileManager.default.fileExists(atPath: pictures[0])
                    && FileManager.default.fileExists(atPath: pictures[2]))
            tab.perform(.undo)
            #expect(await waitUntil { FileManager.default.fileExists(atPath: pictures[1]) && !tab.isWriteLocked })
            await harness.close()
        }

        // After Return a step on to another picture forgets the Survey waiting behind (the owner, 2026-12-04): Return
        // then brings nothing back, and Esc acts on the picture on screen, as with no Survey. Return straight back, with
        // no step, still brings Survey back.
        @Test func afterReturnAStepForgetsSurvey() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness)
            let viewer = try open(pictures[2], in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try shiftArrow(right: true, in: tab)
            try press("\r", 36, in: tab)
            #expect(!viewer.isSurveying && viewer.path == pictures[3] && viewer.pictures.survey != nil)
            // Return straight back: Survey again, then its active picture alone again.
            try press("\r", 36, in: tab)
            #expect(viewer.isSurveying && viewer.pictures.survey?.paths == Array(pictures[2...3]))
            try press("\r", 36, in: tab)
            #expect(!viewer.isSurveying && viewer.pictures.survey != nil)
            // → steps within the selection, from the lead: none after it, so on to nothing; ← to the other one.
            try arrow(right: false, in: tab)
            #expect(await waitUntil { viewer.path == pictures[2] })
            #expect(viewer.pictures.survey == nil)
            // Return over the picture on screen brings no Survey back.
            try press("\r", 36, in: tab)
            #expect(!viewer.isSurveying && viewer.pictures.survey == nil && viewer.path == pictures[2])
            try press("\u{1b}", 53, in: tab)
            #expect(await waitUntil { tab.activePane.viewer == nil })
        }

        // After Return, ⌘⌫ on the picture shown alone moves it to the Trash and forgets the Survey waiting behind,
        // which would be left with one picture; the other shows.
        @Test func afterReturnMoveToTrashForgetsSurvey() async throws {
            PreparingSheet.isEnabled = false
            let harness = try ExplorerHarness.windowless()
            let writes = try harness.writeOperations()
            defer { withExtendedLifetime(writes) {} }
            let (tab, pictures) = try await folder(harness)
            let viewer = try open(pictures[3], in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try shiftArrow(right: true, in: tab)
            try press("\r", 36, in: tab)
            #expect(!viewer.isSurveying && viewer.path == pictures[4] && viewer.pictures.survey != nil)
            #expect(tab.selectedPaths == [pictures[4]], "the picture shown alone, Survey waiting behind it")
            tab.perform(.trashSelection)
            #expect(await waitUntil { !FileManager.default.fileExists(atPath: pictures[4]) && !tab.isWriteLocked })
            #expect(FileManager.default.fileExists(atPath: pictures[3]), "the other picture stays")
            #expect(await waitUntil { viewer.pictures.survey == nil && !viewer.isSurveying })
            await harness.close()
        }

        // In Compare a ⌘-click on a third picture makes a Survey of three; on the select it takes the select out,
        // the candidate shown alone; on the candidate, the select shown alone.
        @Test func commandClicksInCompare() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness)
            let viewer = try open(pictures[0], in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            let strip = viewer.filmstrip
            func place(_ path: String) throws -> Int { try #require(strip.items.firstIndex { $0.path == path }) }
            func compare() async throws {
                try press("c", 8, in: tab)
                #expect(await waitUntil { viewer.isComparing && viewer.path == pictures[0] })
            }

            try await compare()
            strip.onChoose(try place(pictures[4]), .toggle)
            #expect(viewer.isSurveying && viewer.pictures.survey?.paths == [pictures[0], pictures[1], pictures[4]])
            try press("\u{1b}", 53, in: tab)
            #expect(await waitUntil { viewer.path == pictures[4] && !viewer.isSurveying })
            strip.onChoose(try place(pictures[0]), .plain)
            #expect(await waitUntil { viewer.path == pictures[0] && viewer.pictures.main.drawn != nil })

            try await compare()
            let candidate = try #require(viewer.comparePath)
            strip.onChoose(try place(pictures[0]), .toggle)
            #expect(await waitUntil { !viewer.isComparing && viewer.path == candidate })
            #expect(selected(tab) == [candidate])
            strip.onChoose(try place(pictures[0]), .plain)
            #expect(await waitUntil { viewer.path == pictures[0] && viewer.pictures.main.drawn != nil })

            try await compare()
            strip.onChoose(try place(candidate), .toggle)
            #expect(await waitUntil { !viewer.isComparing && viewer.path == pictures[0] })
            #expect(selected(tab) == [pictures[0]])
        }

        // Text being edited keeps ⇧→ for its selection.
        @Test func textBeingEditedKeepsTheKeys() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, _) = try await folder(harness)
            let viewer = try open(real(harness, "2b.txt"), in: tab)
            #expect(await waitUntil { viewer.isText })
            viewer.setEditing(true)
            #expect(await waitUntil { viewer.isEditing && tab.window?.firstResponder === viewer.textView })
            viewer.textView.setSelectedRange(NSRange(location: 0, length: 0))
            try shiftArrow(right: true, in: tab)
            #expect(viewer.textView.selectedRange() == NSRange(location: 0, length: 1))
            #expect(viewer.pictures.survey == nil)
        }
    }
}
