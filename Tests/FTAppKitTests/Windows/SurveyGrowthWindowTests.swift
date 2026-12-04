import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    /// Survey grown and shrunk in the viewer: ⇧→ and ⇧← from the picture shown or Compare's two, the files that
    /// aren't pictures passed over, six at most; clicks with ⌘ and ⇧ in the filmstrip, which Survey keeps and rings;
    /// Esc back to the active picture alone; the keys with the strip hidden, and over text.
    @MainActor
    @Suite struct SurveyGrowthWindowTests {
        private func real(_ harness: ExplorerHarness, _ name: String) -> String {
            let path = harness.folder.path + "/" + name
            guard let resolved = realpath(path, nil) else { return path }
            defer { free(resolved) }
            return String(cString: resolved)
        }

        /// Seven pictures, 1.jpg to 7.jpg, with a text file between the second and the third (and the harness's own
        /// note.txt after them): the list's order is 1, 2, 2b.txt, 3, 4, 5, 6, 7, note.txt.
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

        /// ← or →, with `flags` (⇧ for Survey's keys).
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

        // ⇧→ from the picture shown opens Survey with the next picture, active, the text file between two pictures
        // passed over, up to six; the filmstrip stays and rings them, and the list selects the active one. ⇧← takes
        // them back out, down to the picture grown from, which shows alone again, selected.
        @Test func shiftArrowsGrowSurveyFromThePictureShownPassingOverOtherFiles() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness)
            let viewer = try open(pictures[0], in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            #expect(viewer.pictureCommandApplies(.viewerExtendSurveyRight))

            try shiftArrow(right: true, in: tab)
            #expect(viewer.isSurveying && viewer.pictures.survey?.paths == Array(pictures[0...1]))
            #expect(viewer.surveyActivePath == pictures[1] && viewer.surveyTitle == "Survey \u{00B7} 2 pictures")
            #expect(viewer.pictures.survey?.grewInViewer == true)
            #expect(tab.activePane.content.selection.paths == [pictures[1]])
            // The strip is shown in Survey, the active picture ringed in the accent and the other more lightly.
            #expect(!viewer.filmstrip.isHidden)
            #expect(viewer.filmstrip.current == places([pictures[1]], in: viewer).first)
            #expect(viewer.filmstrip.members == places(Array(pictures[0...1]), in: viewer))

            // The text file between 2.jpg and 3.jpg is passed over.
            try shiftArrow(right: true, in: tab)
            #expect(viewer.pictures.survey?.paths == Array(pictures[0...2]))
            try shiftArrow(right: true, times: 3, in: tab)
            #expect(viewer.pictures.survey?.paths == Array(pictures[0...5]) && viewer.surveyActivePath == pictures[5])
            // Six: no seventh, nothing changed.
            try shiftArrow(right: true, in: tab)
            #expect(viewer.pictures.survey?.paths == Array(pictures[0...5]))
            #expect(viewer.filmstrip.members == places(Array(pictures[0...5]), in: viewer))

            // Back the other way they go, the last added first.
            try shiftArrow(right: false, in: tab)
            #expect(viewer.pictures.survey?.paths == Array(pictures[0...4]) && viewer.surveyActivePath == pictures[4])
            #expect(tab.activePane.content.selection.paths == [pictures[4]])
            try shiftArrow(right: false, times: 4, in: tab)
            #expect(!viewer.isSurveying && viewer.pictures.survey == nil)
            #expect(viewer.path == pictures[0] && tab.activePane.viewer === viewer)
            #expect(tab.activePane.content.selection.paths == [pictures[0]])
            #expect(viewer.filmstrip.members.isEmpty && viewer.filmstrip.current == 0)
            // Past the picture grown from, the other way: the first picture has none before it.
            try shiftArrow(right: false, in: tab)
            #expect(!viewer.isSurveying)
        }

        // Esc of a Survey grown in the viewer shows its active picture alone, as Esc ends Compare, the list selecting
        // it; a second Esc closes the viewer. Return shows the active picture alone, and ⇧→ from there brings Survey
        // back with one more.
        @Test func escOfAGrownSurveyShowsItsActivePictureAlone() async throws {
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
            // ← moves the active picture, and the list follows it.
            try arrow(right: false, in: tab)
            #expect(viewer.surveyActivePath == pictures[4])
            #expect(tab.activePane.content.selection.paths == [pictures[4]])

            try press("\u{1b}", 53, in: tab)
            #expect(!viewer.isSurveying && viewer.pictures.survey == nil && tab.activePane.viewer === viewer)
            #expect(viewer.path == pictures[4] && tab.activePane.content.selection.paths == [pictures[4]])
            try press("\u{1b}", 53, in: tab)
            #expect(await waitUntil { tab.activePane.viewer == nil })
            #expect(tab.activePane.content.selection.paths == [pictures[4]])
        }

        // From Compare, ⇧→ makes the select and the candidate a Survey of three, the next picture active; ⇧← back
        // toward the select takes it out again and leaves the two in Survey.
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

        // In the filmstrip a ⌘-click puts a picture in Survey, beginning it from the picture shown, or takes it out; a
        // ⇧-click extends Survey to a picture; a plain click on one of Survey's makes it active, and on another file
        // ends Survey and shows that file alone. A ⌘-click on a file that isn't a picture changes nothing.
        @Test func filmstripClicksChangeSurveyAsInAList() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness)
            let viewer = try open(pictures[0], in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            let strip = viewer.filmstrip
            func place(_ path: String) throws -> Int { try #require(strip.items.firstIndex { $0.path == path }) }
            let text = real(harness, "2b.txt")

            strip.onChoose(try place(pictures[4]), .toggle)
            #expect(viewer.isSurveying && viewer.pictures.survey?.paths == [pictures[0], pictures[4]])
            #expect(viewer.surveyActivePath == pictures[4])
            #expect(tab.window?.firstResponder === viewer.keyboardView)
            // ⇧-click: the run from the picture ⌘-clicked in, the first picture kept apart from it.
            strip.onChoose(try place(pictures[2]), .extend)
            #expect(viewer.pictures.survey?.paths == [pictures[0], pictures[2], pictures[3], pictures[4]])
            #expect(viewer.surveyActivePath == pictures[2])
            strip.onChoose(try place(text), .toggle)
            #expect(viewer.pictures.survey?.paths.count == 4)
            // ⌘-click on one of Survey's takes it out.
            strip.onChoose(try place(pictures[3]), .toggle)
            #expect(viewer.pictures.survey?.paths == [pictures[0], pictures[2], pictures[4]])
            // A plain click on one of Survey's makes it active.
            strip.onChoose(try place(pictures[0]), .plain)
            #expect(viewer.isSurveying && viewer.surveyActivePath == pictures[0])
            #expect(strip.current == (try place(pictures[0])))
            // A plain click on another file ends Survey and shows that file alone, selected.
            strip.onChoose(try place(text), .plain)
            #expect(await waitUntil { viewer.path == text })
            #expect(!viewer.isSurveying && viewer.pictures.survey == nil)
            #expect(tab.activePane.content.selection.paths == [text])
        }

        // A right-click in the filmstrip on one of Survey's pictures makes it active, its menu then the list's for
        // it; on another file it opens that file's menu with Survey kept, and without Move to Trash.
        @Test func aRightClickInTheStripKeepsSurvey() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness)
            let viewer = try open(pictures[0], in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try shiftArrow(right: true, times: 2, in: tab)
            let strip = viewer.filmstrip
            func place(_ path: String) throws -> Int { try #require(strip.items.firstIndex { $0.path == path }) }
            func hasTrash(_ menu: NSMenu?) -> Bool { menu?.items.contains { $0.title == "Move to Trash" } == true }

            let member = try #require(viewer.onFilmstripMenu(try place(pictures[1])))
            #expect(viewer.isSurveying && viewer.surveyActivePath == pictures[1] && hasTrash(member))
            let other = try #require(viewer.onFilmstripMenu(try place(pictures[5])))
            #expect(viewer.isSurveying && viewer.pictures.survey?.paths == Array(pictures[0...2]))
            #expect(viewer.surveyActivePath == pictures[1] && !hasTrash(other))
        }

        // The keys work with the filmstrip hidden: Survey grows as it does with the strip, which stays hidden.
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
            // F shows it again, Survey's pictures ringed.
            try press("f", 3, in: tab)
            #expect(
                !viewer.filmstrip.isHidden && viewer.filmstrip.members == places(Array(pictures[0...2]), in: viewer))
            try press("f", 3, in: tab)
        }

        // Over a file that isn't a picture the keys aren't Survey's: no Survey begins, and the ⋯ menu dims them.
        @Test func overTextTheKeysAreNotSurveys() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, _) = try await folder(harness)
            let text = real(harness, "2b.txt")
            let viewer = try open(text, in: tab)
            #expect(await waitUntil { viewer.isText })
            #expect(!viewer.pictureCommandApplies(.viewerExtendSurveyRight))
            try shiftArrow(right: true, in: tab)
            #expect(!viewer.isSurveying && viewer.pictures.survey == nil && viewer.path == text)
        }

        // A Survey opened from the list keeps the filmstrip, ringing its pictures; ⇧→ goes on after its last picture,
        // and Esc still closes the viewer, the list selecting those it showed.
        @Test func aSurveyOfTheListGrowsAfterItsLastPicture() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness)
            tab.activePane.content.select(paths: Array(pictures[0...2]))
            tab.perform(.survey)
            let viewer = try #require(tab.activePane.viewer)
            #expect(viewer.isSurveying && viewer.pictures.survey?.grewInViewer == false)
            #expect(
                !viewer.filmstrip.isHidden && viewer.filmstrip.members == places(Array(pictures[0...2]), in: viewer))
            try shiftArrow(right: true, in: tab)
            #expect(viewer.pictures.survey?.paths == Array(pictures[0...3]) && viewer.surveyActivePath == pictures[3])
            try press("\u{1b}", 53, in: tab)
            #expect(await waitUntil { tab.activePane.viewer == nil })
            #expect(Set(tab.activePane.content.selection.paths) == Set(pictures[0...3]))
        }

        // ⌘⌫ on the active picture of a grown Survey takes it to the Trash and out of Survey; ⇧→ then goes on past the
        // end, not bringing it back, and Undo puts it back in its place.
        @Test func aPictureTrashedLeavesTheGrownSurveyAndUndoBringsItBack() async throws {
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
            #expect(tab.canPerform(.trashSelection))
            tab.perform(.trashSelection)
            #expect(await waitUntil { viewer.pictures.survey?.paths == [pictures[0], pictures[2]] })
            #expect(await waitUntil { !FileManager.default.fileExists(atPath: pictures[1]) && !tab.isWriteLocked })
            try shiftArrow(right: true, in: tab)
            #expect(viewer.pictures.survey?.paths == [pictures[0], pictures[2], pictures[3]])
            tab.perform(.undo)
            #expect(await waitUntil { FileManager.default.fileExists(atPath: pictures[1]) && !tab.isWriteLocked })
            tab.activePane.reload(changedPaths: nil)
            #expect(await waitUntil { viewer.pictures.survey?.paths == Array(pictures[0...3]) })
            await harness.close()
        }
        // After Return a step on to another picture forgets the Survey waiting behind (the owner, 2026-12-04): Return
        // then brings nothing back, ⇧→ grows anew from the picture on screen, and Esc acts on the picture on screen, as
        // with no Survey. Return straight back, with no step, still brings Survey back; so does it after a click in the
        // filmstrip on the picture shown, which is no step. Esc from the active picture alone stays in the viewer,
        // Survey forgotten.
        @Test func afterReturnAndAStepTheKeysGrowFromThePictureShown() async throws {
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
            try arrow(right: true, in: tab)
            #expect(await waitUntil { viewer.path == pictures[4] })
            #expect(viewer.pictures.survey == nil)
            // Return over the picture on screen brings no Survey back.
            try press("\r", 36, in: tab)
            #expect(!viewer.isSurveying && viewer.pictures.survey == nil && viewer.path == pictures[4])
            try arrow(right: true, in: tab)
            #expect(await waitUntil { viewer.path == pictures[5] })
            try shiftArrow(right: true, in: tab)
            #expect(viewer.isSurveying && viewer.pictures.survey?.paths == Array(pictures[5...6]))
            #expect(viewer.pictures.survey?.anchor == pictures[5])

            try press("\r", 36, in: tab)
            #expect(!viewer.isSurveying && viewer.path == pictures[6])
            try press("\u{1b}", 53, in: tab)
            #expect(viewer.pictures.survey == nil && tab.activePane.viewer === viewer && viewer.path == pictures[6])

            // A click in the strip on another file after Return is a step too: Esc then closes the viewer, as it does
            // over any picture shown alone.
            try shiftArrow(right: false, in: tab)
            #expect(viewer.isSurveying && viewer.pictures.survey?.paths == Array(pictures[5...6]))
            try press("\r", 36, in: tab)
            #expect(!viewer.isSurveying && viewer.path == pictures[5])
            let strip = viewer.filmstrip
            let first = try #require(strip.items.firstIndex { $0.path == pictures[0] })
            strip.onChoose(first, .plain)
            #expect(await waitUntil { viewer.path == pictures[0] })
            #expect(viewer.pictures.survey == nil)
            try press("\u{1b}", 53, in: tab)
            #expect(await waitUntil { tab.activePane.viewer == nil })
        }

        // After Return, ⌘⌫ on the picture shown alone goes on to the next file, as a step does, and forgets the
        // Survey waiting behind: ⌘⌫ again does the same, and Return then brings back no Survey and never closes the
        // viewer. A Survey waiting behind is never left with fewer than two pictures.
        @Test func afterReturnMoveToTrashIsAStepAndForgetsSurvey() async throws {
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
            tab.perform(.trashSelection)
            #expect(await waitUntil { viewer.path == pictures[5] })
            #expect(viewer.pictures.survey == nil)
            #expect(await waitUntil { !FileManager.default.fileExists(atPath: pictures[4]) && !tab.isWriteLocked })
            tab.perform(.trashSelection)
            #expect(await waitUntil { viewer.path == pictures[6] })
            #expect(await waitUntil { !FileManager.default.fileExists(atPath: pictures[5]) && !tab.isWriteLocked })
            tab.activePane.reload(changedPaths: nil)
            try press("\r", 36, in: tab)
            try await Task.sleep(for: .milliseconds(200))
            #expect(tab.activePane.viewer === viewer && viewer.path == pictures[6] && viewer.pictures.survey == nil)

            // Waiting behind, its other picture gone another way: one picture left is no Survey, and Return then
            // shows none.
            try shiftArrow(right: false, in: tab)
            #expect(viewer.isSurveying && viewer.pictures.survey?.paths == [pictures[3], pictures[6]])
            try press("\r", 36, in: tab)
            #expect(!viewer.isSurveying && viewer.path == pictures[3] && viewer.pictures.survey != nil)
            try FileManager.default.removeItem(atPath: pictures[6])
            // Read again as the folder's watch would have it: the windowless harness watches no folder.
            tab.services.directoryService.cache.clear()
            tab.activePane.reload(changedPaths: nil)
            #expect(await waitUntil { viewer.pictures.survey == nil })
            try press("\r", 36, in: tab)
            try await Task.sleep(for: .milliseconds(200))
            #expect(tab.activePane.viewer === viewer && viewer.path == pictures[3] && !viewer.isSurveying)
            await harness.close()
        }

        // After Return, two steps and Esc: the Survey was forgotten at the first step, and Esc closes the viewer as
        // it does over any picture.
        @Test func afterReturnStepsThenEscClosesTheViewer() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness)
            let viewer = try open(pictures[0], in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try shiftArrow(right: true, in: tab)
            try press("\r", 36, in: tab)
            try arrow(right: true, in: tab)
            try arrow(right: true, in: tab)
            #expect(await waitUntil { viewer.path == pictures[2] })
            #expect(viewer.pictures.survey == nil)
            try press("\u{1b}", 53, in: tab)
            #expect(await waitUntil { tab.activePane.viewer == nil })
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
            #expect(tab.activePane.content.selection.paths == [candidate])
            strip.onChoose(try place(pictures[0]), .plain)
            #expect(await waitUntil { viewer.path == pictures[0] && viewer.pictures.main.drawn != nil })

            try await compare()
            strip.onChoose(try place(candidate), .toggle)
            #expect(await waitUntil { !viewer.isComparing && viewer.path == pictures[0] })
        }

        // A viewer opened on several selected items grows Survey among them only, and the list's selection stays.
        @Test func aSelectionSteppedThroughGrowsAmongItsOwn() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness)
            let chosen = [pictures[0], pictures[2], pictures[4], pictures[6]]
            tab.activePane.content.select(paths: chosen)
            tab.perform(.viewFile)
            let viewer = try #require(tab.activePane.viewer)
            #expect(viewer.selectionSet != nil && viewer.path == pictures[0])
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try shiftArrow(right: true, times: 2, in: tab)
            #expect(viewer.pictures.survey?.paths == [pictures[0], pictures[2], pictures[4]])
            #expect(Set(tab.activePane.content.selection.paths) == Set(chosen))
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
