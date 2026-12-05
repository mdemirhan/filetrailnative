import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    /// Survey and Compare with what goes on around them: the filter bar narrowing what Survey shows, files renamed or
    /// gone under it, a picture that can't be drawn, Follow and Open in Other Pane, the mouse held, the bars' zoom,
    /// VoiceOver, and the keys Settings gives.
    @MainActor
    @Suite struct SurveyWindowTests {
        private func real(_ harness: ExplorerHarness, _ name: String) -> String {
            let path = harness.folder.path + "/" + name
            guard let resolved = realpath(path, nil) else { return path }
            defer { free(resolved) }
            return String(cString: resolved)
        }

        /// A tab on the harness's folder of `count` pictures, 1.jpg on, `width` by `height`, each `tagged` if given,
        /// read.
        private func pictures(
            _ harness: ExplorerHarness, count: Int, width: Int = 600, height: Int = 400, tagged: FinderTag? = nil
        ) async throws -> (MainWindowController, [String]) {
            let colors: [TestPictures.Color] = [.red, .green, .blue, .grey]
            for index in 1...count {
                let url = harness.folder.appending("\(index).jpg")
                try TestPictures.writeJPEG(width: width, height: height, color: colors[(index - 1) % 4], to: url)
                if let tagged { try FinderTags.write([tagged], to: url.path) }
            }
            let tab = try await harness.open()
            tab.perform(.refreshOrApplySearchSort)
            let paths = (1...count).map { real(harness, "\($0).jpg") }
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: paths[count - 1]) != nil })
            return (tab, paths)
        }

        /// Survey of `chosen`, selected, the first leading, and opened with ⇧⌘Y, every picture drawn.
        private func survey(_ chosen: [String], in tab: MainWindowController) async throws -> TextViewerController {
            tab.activePane.content.select(paths: chosen)
            tab.activePane.content.selectionChanged(
                ContentSelection(paths: chosen, anchorPath: chosen.first, leadPath: chosen.first))
            tab.perform(.survey)
            let viewer = try #require(tab.activePane.viewer)
            #expect(
                await waitUntil {
                    viewer.pictures.surveyShown.count == chosen.count
                        && viewer.pictures.surveyShown.allSatisfy { $0.drawn != nil }
                })
            try #require(tab.window).layoutIfNeeded()
            return viewer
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
            let ignoring = flags.contains(.shift) ? characters.uppercased() : characters
            func event(_ type: NSEvent.EventType) throws -> NSEvent {
                try #require(
                    NSEvent.keyEvent(
                        with: type, location: .zero, modifierFlags: flags, timestamp: 0,
                        windowNumber: window.windowNumber, context: nil, characters: characters,
                        charactersIgnoringModifiers: ignoring, isARepeat: false, keyCode: keyCode))
            }
            let down = try event(.keyDown)
            if !window.performKeyEquivalent(with: down) { window.sendEvent(down) }
            tab.viewerKeyUp(try event(.keyUp))
        }

        private func arrow(right: Bool, _ flags: NSEvent.ModifierFlags = [], in tab: MainWindowController) throws {
            let key = String(UnicodeScalar(UInt16(right ? NSRightArrowFunctionKey : NSLeftArrowFunctionKey))!)
            try press(key, right ? 124 : 123, flags.union([.function, .numericPad]), in: tab)
        }

        /// A mouse event at `point` in `window`.
        private func mouse(_ type: NSEvent.EventType, _ point: NSPoint, in window: NSWindow) throws -> NSEvent {
            try #require(
                NSEvent.mouseEvent(
                    with: type, location: point, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        }

        /// The middle of the picture `image` draws, in the window.
        private func middle(of image: ViewerImageView) throws -> NSPoint {
            let canvas = try #require(image.documentView)
            return canvas.convert(NSPoint(x: canvas.bounds.midX, y: canvas.bounds.midY), to: nil)
        }

        /// A pinch on `image`, as the trackpad's live magnify tells it: begun, the scale changing to `scale`, ended;
        /// `during` is asked before it ends, and its answer given back.
        @discardableResult
        private func pinch(_ image: ViewerImageView, to scale: CGFloat, during: () -> Bool = { true }) -> Bool {
            let center = NotificationCenter.default
            center.post(name: NSScrollView.willStartLiveMagnifyNotification, object: image)
            image.magnification = scale
            let answer = during()
            center.post(name: NSScrollView.didEndLiveMagnifyNotification, object: image)
            return answer
        }

        // MARK: What the list shows

        // Survey shows the selection, which the list narrows: a picture the filter bar comes to hide (Remove All Tags
        // taking off the tag the bar keeps) leaves the selection and Survey, the next one active; ⇧→ goes on from what
        // is left; taking the filter off doesn't select it again, as in any view. The filters stay on meanwhile.
        @Test func aPictureTheFiltersHideLeavesSurvey() async throws {
            PreparingSheet.isEnabled = false
            let harness = try ExplorerHarness.windowless()
            let writes = try harness.writeOperations()
            defer { withExtendedLifetime(writes) {} }
            let green = FinderTag(name: "Green", color: .green)
            let (tab, pictures) = try await pictures(harness, count: 4, tagged: green)
            let content = tab.activePane.content
            content.setPaneFilters(PaneFilters(isShown: true, chosen: [.tags: [FilterValue.tag("Green").id]]))
            #expect(await waitUntil { content.entries.count == 4 }, "\(content.entries.map(\.name))")
            let viewer = try await survey(Array(pictures[0...2]), in: tab)
            #expect(viewer.surveyActivePath == pictures[0])
            #expect(await waitUntil { viewer.hasKeyboard })

            tab.removeAllTagsByKey()
            #expect(await waitUntil { viewer.pictures.survey?.paths == Array(pictures[1...2]) })
            #expect(content.paneFilters.isFiltering && content.position(of: pictures[0]) == nil)
            #expect(viewer.isSurveying && viewer.surveyActivePath == pictures[1])
            #expect(content.selection.paths == Array(pictures[1...2]))
            // It was the file under Survey: Survey's active picture is from now on, as for a file gone.
            #expect(await waitUntil { viewer.path == pictures[1] })
            try arrow(right: true, .shift, in: tab)
            #expect(viewer.pictures.survey?.paths == Array(pictures[1...3]))

            content.setPaneFilters(PaneFilters())
            #expect(await waitUntil { content.position(of: pictures[0]) != nil })
            #expect(viewer.pictures.survey?.paths == Array(pictures[1...3]))

            // Esc shows the lead alone, the filters left on, the selection kept; a second Esc leaves the Viewer view.
            content.setPaneFilters(PaneFilters(isShown: true, chosen: [.tags: [FilterValue.tag("Green").id]]))
            #expect(await waitUntil { content.position(of: pictures[0]) == nil })
            // Esc ends Survey, the lead alone; a second Esc leaves the Viewer view.
            try press("\u{1b}", 53, in: tab)
            try press("\u{1b}", 53, in: tab)
            #expect(await waitUntil { tab.activePane.viewer == nil })
            #expect(content.selection.paths == Array(pictures[1...3]), "\(content.selection.paths)")
            #expect(content.paneFilters.isShown && content.paneFilters.isFiltering)
            await harness.close()
        }

        // MARK: Renamed and gone

        // A picture of Survey renamed by File Trail goes on in Survey under its new name, at its place in the list's
        // order, with its zoom; so does Compare's candidate, its caption saying its new name.
        @Test func aPictureOfSurveyOrCompareRenamedGoesOnWhereItIs() async throws {
            PreparingSheet.isEnabled = false
            let harness = try ExplorerHarness.windowless()
            let writes = try harness.writeOperations()
            defer { withExtendedLifetime(writes) {} }
            let (tab, pictures) = try await pictures(harness, count: 4)
            let viewer = try await survey(Array(pictures[0...2]), in: tab)
            try press("z", 6, in: tab)
            let slot = viewer.pictures.surveyShown[1]
            #expect(slot.imageView.isActualSize)

            _ = await tab.writeActions?.rename(pictures[1], to: "two.jpg")
            let two = real(harness, "two.jpg")
            // In the list's order, as the selection: two.jpg after 3.jpg now, its own slot, zoom and all, moved there.
            #expect(await waitUntil { viewer.pictures.survey?.paths == [pictures[0], pictures[2], two] })
            #expect(viewer.isSurveying && viewer.pictures.surveyShown[2] === slot && slot.path == two)
            #expect(slot.panel.survey.look.name == "two.jpg" && slot.imageView.isActualSize)
            #expect(await waitUntil { !tab.isWriteLocked })

            // Compare: the candidate renamed.
            // Esc ends Survey, the lead alone; a second Esc leaves the Viewer view.
            try press("\u{1b}", 53, in: tab)
            try press("\u{1b}", 53, in: tab)
            #expect(await waitUntil { tab.activePane.viewer == nil })
            let compared = try open(pictures[0], in: tab)
            #expect(await waitUntil { compared.pictures.main.drawn != nil })
            try press("c", 8, in: tab)
            let candidate = try #require(await waitUntil { compared.comparePath != nil } ? compared.comparePath : nil)
            #expect(await waitUntil { compared.pictures.candidate.drawn != nil })
            _ = await tab.writeActions?.rename(candidate, to: "renamed.jpg")
            let renamed = real(harness, "renamed.jpg")
            #expect(await waitUntil { compared.comparePath == renamed }, "\(compared.comparePath ?? "")")
            #expect(compared.isComparing && compared.pictures.candidate.path == renamed)
            #expect(compared.pictures.candidate.panel.caption.stringValue == "Candidate: renamed.jpg")
            #expect(await waitUntil { !tab.isWriteLocked })
            await harness.close()
        }

        // The file hidden under Survey deleted another way than by the viewer (Finder, Delete Immediately): the list
        // read again lets go of it, so it leaves Survey as one moved to the Trash does, and Survey's active picture is
        // the file under it; Survey stays.
        @Test func theFileUnderSurveyGoneLeavesSurveyAndSurveyStays() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await pictures(harness, count: 3)
            let viewer = try await survey(pictures, in: tab)
            #expect(viewer.path == pictures[0])
            #expect(await waitUntil { viewer.file != nil })
            try FileManager.default.removeItem(atPath: pictures[0])
            // Read again as the folder's watch would have it: the windowless harness watches no folder.
            tab.services.directoryService.cache.clear()
            tab.activePane.reload(changedPaths: nil)
            #expect(await waitUntil { viewer.pictures.survey?.paths == Array(pictures[1...2]) })
            #expect(await waitUntil { viewer.path == viewer.surveyActivePath })
            #expect(viewer.isSurveying && viewer.gone == nil && tab.activePane.viewer === viewer)
            try await Task.sleep(for: .milliseconds(300))
            #expect(viewer.isSurveying && viewer.gone == nil)
        }

        // MARK: A picture that can't be drawn

        // A picture that can't be drawn says so in its place in Survey, with its name and ✕; the file hidden under
        // Survey failing so doesn't end Survey, and shows as Quick Look's once it shows alone.
        @Test func aPictureThatCantBeDrawnSaysSoInItsPlace() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try Data("not a picture".utf8).write(to: harness.folder.appending("0.jpg"))
            let (tab, pictures) = try await pictures(harness, count: 2)
            let broken = real(harness, "0.jpg")
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: broken) != nil })
            tab.activePane.content.select(paths: [broken] + pictures)
            tab.activePane.content.selectionChanged(
                ContentSelection(paths: [broken] + pictures, anchorPath: broken, leadPath: broken))
            tab.perform(.survey)
            let viewer = try #require(tab.activePane.viewer)
            #expect(viewer.path == broken)
            let shown = viewer.pictures.surveyShown
            #expect(await waitUntil { shown.count == 3 && shown[0].panel.survey.look.cannotShow })
            #expect(await waitUntil { shown[1].drawn != nil && shown[2].drawn != nil })
            try #require(tab.window).layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(300))
            #expect(viewer.isSurveying && viewer.pictures.survey?.paths == [broken] + pictures)
            let overlay = shown[0].panel.survey
            #expect(!overlay.blankText.isHidden && overlay.blankText.stringValue == "Can\u{2019}t Show This File")
            #expect(!overlay.picture.isEmpty && !overlay.takeOut.isHidden)
            #expect(overlay.look.name == "0.jpg")
            // Alone (Return), it is Quick Look's, as any file the viewer can't draw, which ends Survey: Return can't
            // bring it back.
            try press("\r", 36, in: tab)
            #expect(await waitUntil { viewer.shownKind == .other })
            #expect(viewer.pictures.survey == nil && viewer.path == broken)
        }

        // Return on a picture of Survey while the file hidden under it can't be drawn: the picture shows alone and
        // Survey waits behind it, Return bringing it back; the file under Survey, giving way, is never Quick Look's
        // meanwhile, which would end the Survey waiting.
        @Test func returnFromSurveyOverAFileThatCantBeDrawnComesBack() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try Data("not a picture".utf8).write(to: harness.folder.appending("0.jpg"))
            let (tab, pictures) = try await pictures(harness, count: 2)
            let broken = real(harness, "0.jpg")
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: broken) != nil })
            tab.activePane.content.select(paths: [broken] + pictures)
            tab.activePane.content.selectionChanged(
                ContentSelection(paths: [broken] + pictures, anchorPath: broken, leadPath: broken))
            tab.perform(.survey)
            let viewer = try #require(tab.activePane.viewer)
            let shown = viewer.pictures.surveyShown
            #expect(await waitUntil { shown.count == 3 && shown[0].panel.survey.look.cannotShow })
            #expect(await waitUntil { shown[1].drawn != nil && shown[2].drawn != nil })
            #expect(viewer.pictures.main.cannotDraw)
            try arrow(right: true, in: tab)
            #expect(viewer.surveyActivePath == pictures[0])

            try press("\r", 36, in: tab)
            #expect(!viewer.isSurveying && viewer.pictures.survey?.paths == [broken] + pictures)
            #expect(viewer.path == pictures[0])
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            #expect(viewer.shownKind == .picture && viewer.pictures.survey != nil)
            try press("\r", 36, in: tab)
            #expect(viewer.isSurveying && viewer.pictures.survey?.paths == [broken] + pictures)
            #expect(viewer.surveyActivePath == pictures[0])
        }

        // MARK: VoiceOver and the ✕

        // Each picture of Survey is an image to VoiceOver, named by its file, the active one selected.
        @Test func surveysPicturesAreImagesNamedByTheirFiles() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await pictures(harness, count: 3)
            let viewer = try await survey(pictures, in: tab)
            let overlays = viewer.pictures.surveyShown.map(\.panel.survey)
            #expect(overlays.allSatisfy { $0.isAccessibilityElement() && $0.accessibilityRole() == .image })
            #expect(overlays.map { $0.accessibilityLabel() } == ["1.jpg", "2.jpg", "3.jpg"])
            #expect(overlays.map { $0.isAccessibilitySelected() } == [true, false, false])
            try arrow(right: true, in: tab)
            #expect(overlays.map { $0.isAccessibilitySelected() } == [false, true, false])
        }

        // A click on a picture's ✕ is the ✕'s alone: the click that chooses a picture refuses it, so taking a picture
        // out can't also make the one sliding into its place active.
        @Test func aClickOnTheCloseButtonChoosesNoPicture() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await pictures(harness, count: 3)
            let viewer = try await survey(pictures, in: tab)
            let window = try #require(tab.window)
            let panel = viewer.pictures.surveyShown[0].panel
            let overlay = panel.survey
            #expect(!overlay.takeOut.isHidden)
            let click = try #require(panel.gestureRecognizers.first as? NSClickGestureRecognizer)
            let delegate = try #require(click.delegate)
            let onClose = overlay.convert(
                NSPoint(x: overlay.takeOut.frame.midX, y: overlay.takeOut.frame.midY), to: nil)
            let onPicture = try middle(of: viewer.pictures.surveyShown[0].imageView)
            #expect(
                delegate.gestureRecognizer?(
                    click, shouldAttemptToRecognizeWith: try mouse(.leftMouseDown, onClose, in: window))
                    == false)
            #expect(
                delegate.gestureRecognizer?(
                    click, shouldAttemptToRecognizeWith: try mouse(.leftMouseDown, onPicture, in: window)) == true)
        }

        // MARK: Leaving for another file

        /// Two panes on the harness's folder, the first active.
        private func twoPanes(
            _ harness: ExplorerHarness, _ tab: MainWindowController, last: String
        ) async throws -> (BrowserPane, BrowserPane) {
            let left = tab.activePane
            let right = tab.openSecondPane(at: harness.folder.path, reopening: false)
            #expect(await waitUntil { right.content.listedEntry(at: last) != nil })
            tab.activate(left)
            return (left, right)
        }

        // With two panes the Viewer view offers Follow, Survey showing or not; with one, it has none.
        @Test func theViewerViewOffersFollowBesideAnotherPane() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await pictures(harness, count: 3)
            let viewer = try await survey(pictures, in: tab)
            #expect(!viewer.canFollow() && !viewer.barCommandApplies(.viewerFollow))
            _ = try await twoPanes(harness, tab, last: pictures[2])
            #expect(viewer.canFollow() && viewer.barCommandApplies(.viewerFollow))
        }

        // Open in Other Pane on a picture while the other pane shows Survey in its Viewer view: that pane selects the
        // picture, Survey over, and shows it in the Viewer view.
        @Test func openInOtherPaneSelectsThereAndSurveyEnds() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await pictures(harness, count: 4)
            let left = tab.activePane
            let right = tab.openSecondPane(at: harness.folder.path, reopening: false)
            #expect(await waitUntil { right.content.listedEntry(at: pictures[3]) != nil })
            tab.activate(right)
            let viewer = try await survey(Array(pictures[0...2]), in: tab)
            #expect(right.viewer === viewer)
            tab.activate(left)
            tab.openFileInOtherPane(pictures[3])
            #expect(await waitUntil { viewer.path == pictures[3] })
            #expect(right.shownViewMode == .viewer && tab.viewerOfView(in: right) === viewer)
            #expect(right.content.selection.paths == [pictures[3]])
            #expect(!viewer.isSurveying && viewer.pictures.survey == nil)
        }

        // A file from the pane's history while Survey shows is selected alone, which ends Survey.
        @Test func aFileFromTheHistoryLeavesSurvey() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await pictures(harness, count: 4)
            let viewer = try await survey(Array(pictures[0...2]), in: tab)
            #expect(tab.openFileFromHistory(pictures[3], move: .back))
            #expect(await waitUntil { viewer.path == pictures[3] })
            #expect(!viewer.isSurveying && viewer.pictures.survey == nil && viewer.pictures.surveyShown.isEmpty)
        }

        // MARK: Keys

        // Compare's key given ⌃⌥C in Settings compares Survey's two; ⇧ with Survey's own keys (⇧⌫, ⇧Return) isn't
        // theirs: ⇧⌫ takes nothing out.
        @Test func surveysKeysAreTheOnesSettingsGivesAndPlain() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await pictures(harness, count: 3)
            tab.updatePreferences { $0.shortcutOverrides = ["viewerCompare": ["Ctrl+Option+C"]] }
            #expect(tab.windowShortcuts.shortcuts.viewerCommand(pressed: "Ctrl+Option+C") == .viewerCompare)
            let viewer = try await survey(pictures, in: tab)
            try press("\u{7f}", 51, .shift, in: tab)
            #expect(viewer.pictures.survey?.paths == pictures)
            try press("\r", 36, .shift, in: tab)
            #expect(viewer.isSurveying)
            try press("\u{7f}", 51, in: tab)
            #expect(viewer.pictures.survey?.paths == Array(pictures[1...2]))
            try press("c", 8, [.control, .option], in: tab)
            #expect(await waitUntil { viewer.isComparing })
            #expect(viewer.path == pictures[1] && viewer.comparePath == pictures[2])
        }

        // Compare begun on Survey's picture shown alone (Return, then C) ends as Survey shows again, by Return or by ⇧→
        // growing the Survey waiting: the two are never on together.
        @Test func surveyShownAgainFromCompareEndsCompare() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await pictures(harness, count: 4)
            let viewer = try await survey(Array(pictures[0...2]), in: tab)
            for grows in [false, true] {
                try press("\r", 36, in: tab)
                #expect(!viewer.isSurveying && viewer.path == pictures[0])
                #expect(await waitUntil { viewer.pictures.main.drawn != nil })
                try press("c", 8, in: tab)
                #expect(await waitUntil { viewer.isComparing && viewer.pictures.candidate.drawn != nil })
                #expect(viewer.pictures.survey != nil)
                if grows { try arrow(right: true, .shift, in: tab) } else { try press("\r", 36, in: tab) }
                #expect(viewer.isSurveying && !viewer.isComparing && viewer.comparePath == nil)
                #expect(viewer.pictures.candidate.path == nil)
            }
            #expect(viewer.pictures.survey?.paths == pictures)
        }

        // MARK: Turn and zoom

        // R turns Survey's pictures from the turn of one drawn: a picture put in first and still being read, upright
        // until it is placed, isn't what the turn goes from, and once drawn it takes the others' turn.
        @Test func theTurnGoesFromAPictureDrawn() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await pictures(harness, count: 2)
            let viewer = try await survey(pictures, in: tab)
            try press("r", 15, in: tab)
            #expect(viewer.pictures.surveyShown.allSatisfy { $0.imageView.rotation.quarters == 1 })
            // A picture never read before, put in at the first place.
            let zero = harness.folder.appending("0.jpg")
            try TestPictures.writeJPEG(width: 4000, height: 3000, color: .grey, to: zero)
            let first = real(harness, "0.jpg")
            viewer.pictures.showSurvey([first] + pictures)
            let newcomer = try #require(viewer.pictures.surveyShown.first)
            #expect(newcomer.path == first && newcomer.drawn == nil)
            viewer.pictures.turnSurvey(right: true)
            let others = viewer.pictures.surveyShown.dropFirst()
            #expect(others.allSatisfy { $0.imageView.rotation.quarters == 2 })
            #expect(await waitUntil { newcomer.drawn != nil })
            #expect(newcomer.imageView.rotation.quarters == 2)
        }

        // MARK: Zoom

        // A pinch on one picture of Compare or Survey zooms them all as it goes, the others following its scale, and
        // the bars say the zoom of the picture they tell of: Survey's active one, Compare's candidate, here of another
        // size than the select, so fitted the two have other zooms. A drag of Survey's pictures, the zoom the same,
        // leaves the bars as they are.
        @Test func aPinchZoomsThePicturesTogetherAndTheBarsSayIt() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await pictures(harness, count: 3, width: 3000, height: 2000)
            try TestPictures.writeJPEG(width: 1800, height: 2400, color: .green, to: harness.folder.appending("2.jpg"))
            let viewer = try await survey(pictures, in: tab)
            let shown = viewer.pictures.surveyShown
            // The others follow as the pinch goes, not only once it ends.
            #expect(pinch(shown[0].imageView, to: 2) { shown.allSatisfy { abs($0.imageView.scale - 2) < 0.001 } })
            #expect(shown.allSatisfy { abs($0.imageView.scale - 2) < 0.001 && $0.imageView.fit == .none })
            #expect(viewer.lastStatus?.contains("200%") == true, "\(viewer.lastStatus ?? "")")
            var told = 0
            let stateChange = viewer.onStateChange
            viewer.onStateChange = {
                told += 1
                stateChange()
            }
            shown[2].imageView.move(middle: CGPoint(x: 0.3, y: 0.4))
            shown[2].imageView.move(middle: CGPoint(x: 0.6, y: 0.7))
            #expect(abs(shown[0].imageView.place.middle.x - shown[2].imageView.place.middle.x) < 0.01)
            #expect(told == 0)
            viewer.onStateChange = stateChange

            // Esc ends Survey, the lead alone; a second Esc leaves the Viewer view.
            try press("\u{1b}", 53, in: tab)
            try press("\u{1b}", 53, in: tab)
            #expect(await waitUntil { tab.activePane.viewer == nil })
            let compared = try open(pictures[0], in: tab)
            #expect(await waitUntil { compared.pictures.main.drawn != nil })
            try press("c", 8, in: tab)
            let candidate = compared.pictures.candidate.imageView
            #expect(await waitUntil { compared.isComparing && compared.pictures.candidate.drawn != nil })
            try #require(tab.window).layoutIfNeeded()
            #expect(pinch(compared.pictures.main.imageView, to: 1.5) { abs(candidate.scale - 1.5) < 0.001 })
            #expect(abs(candidate.scale - 1.5) < 0.001 && candidate.fit == .none)
            #expect(compared.lastStatus?.contains("150%") == true, "\(compared.lastStatus ?? "")")
            // Fitted, the window resized: the candidate fits again, and the bar says its zoom.
            try press("z", 6, .control, in: tab)
            try press("z", 6, .control, in: tab)
            #expect(candidate.fit == .fit || candidate.fit == .opening)
            let window = try #require(tab.window)
            window.setContentSize(NSSize(width: window.frame.width - 300, height: window.frame.height - 200))
            window.layoutIfNeeded()
            let percent = "\(Int((candidate.scale * 100).rounded()))%"
            #expect(compared.lastStatus?.contains(percent) == true, "\(compared.lastStatus ?? "") \(percent)")
        }

        // MARK: The mouse held

        // The mouse held on a picture of Survey that isn't the active one: the others follow, zoomed; let go, all
        // fit again, and the place the pane keeps for Z is where none was chosen, not where the hold took them. The
        // window losing the keyboard lets go too.
        @Test func theMouseHeldInSurveyZoomsAllAndChoosesNoPlace() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await pictures(harness, count: 3, width: 3000, height: 2000)
            let viewer = try await survey(pictures, in: tab)
            let window = try #require(tab.window)
            let shown = viewer.pictures.surveyShown
            let held = shown[2].imageView
            let canvas = try #require(held.documentView)
            let point = try middle(of: held)
            canvas.mouseDown(with: try mouse(.leftMouseDown, point, in: window))
            #expect(await waitUntil { held.isHeld })
            #expect(shown.allSatisfy { $0.imageView.isActualSize })
            try await Task.sleep(for: .seconds(ViewerImageView.settleDelay * 3))
            canvas.mouseUp(with: try mouse(.leftMouseUp, point, in: window))
            #expect(shown.allSatisfy { $0.imageView.fit != .none })
            // The bars say the active picture's zoom, fitted again by the one held.
            let fitted = "\(Int((shown[0].imageView.scale * 100).rounded()))%"
            #expect(viewer.lastStatus?.contains(fitted) == true, "\(viewer.lastStatus ?? "") \(fitted)")
            try await Task.sleep(for: .seconds(ViewerImageView.settleDelay * 3))
            #expect(tab.activePane.viewerLastPlace == nil, "\(String(describing: tab.activePane.viewerLastPlace))")

            canvas.mouseDown(with: try mouse(.leftMouseDown, point, in: window))
            #expect(await waitUntil { held.isHeld })
            tab.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification, object: window))
            #expect(!held.isHeld && shown.allSatisfy { $0.imageView.fit != .none })
        }

        // The mouse held on Compare's candidate: the select follows, zoomed; let go, both fit again, and no place is
        // kept for Z. The window losing the keyboard lets go.
        @Test func theMouseHeldOnTheCandidateZoomsBothAndChoosesNoPlace() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await pictures(harness, count: 2, width: 3000, height: 2000)
            let viewer = try open(pictures[0], in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try press("c", 8, in: tab)
            #expect(await waitUntil { viewer.isComparing && viewer.pictures.candidate.drawn != nil })
            let window = try #require(tab.window)
            window.layoutIfNeeded()
            let (select, candidate) = (viewer.pictures.main.imageView, viewer.pictures.candidate.imageView)
            let canvas = try #require(candidate.documentView)
            let point = try middle(of: candidate)
            canvas.mouseDown(with: try mouse(.leftMouseDown, point, in: window))
            #expect(await waitUntil { candidate.isHeld })
            #expect(candidate.isActualSize && select.isActualSize)
            try await Task.sleep(for: .seconds(ViewerImageView.settleDelay * 3))
            canvas.mouseUp(with: try mouse(.leftMouseUp, point, in: window))
            #expect(select.fit != .none && candidate.fit != .none)
            try await Task.sleep(for: .seconds(ViewerImageView.settleDelay * 3))
            #expect(tab.activePane.viewerLastPlace == nil, "\(String(describing: tab.activePane.viewerLastPlace))")

            canvas.mouseDown(with: try mouse(.leftMouseDown, point, in: window))
            #expect(await waitUntil { candidate.isHeld })
            tab.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification, object: window))
            #expect(!candidate.isHeld && select.fit != .none && candidate.fit != .none)
        }

        // MARK: Read again

        // A sidecar changed on disk reads Survey's picture and Compare's candidate again: their stars come, their
        // zoom kept; a RAW of Survey's rendered for its zoom stays rendered, not its embedded JPEG again.
        @Test func aSidecarChangedReadsSurveysPictureAndTheCandidateAgain() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            for name in ["a", "b"] {
                try TestPictures.writeDNG(
                    width: 900, height: 600, raw: .green, embedded: .red, embeddedWidth: 450,
                    to: harness.folder.appending("\(name).dng"))
            }
            let (tab, _) = try await pictures(harness, count: 2, width: 3000, height: 2000)
            let (a, b) = (real(harness, "a.dng"), real(harness, "b.dng"))
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: b) != nil })
            let viewer = try await survey([a, b], in: tab)
            let slot = viewer.pictures.surveyShown[1]
            #expect(slot.path == b)
            try press("z", 6, in: tab)
            #expect(await waitUntil { slot.badge == .raw && !slot.prefersEmbedded })
            try sidecar(harness.folder.appending("b.xmp"), rating: 4)
            viewer.sidecarsChanged([b])
            #expect(!slot.prefersEmbedded)
            #expect(await waitUntil { slot.header?.rating == .stars(4) && slot.badge == .raw })
            #expect(await waitUntil { slot.panel.survey.look.rating == .stars(4) })
            #expect(slot.imageView.isActualSize)

            // Esc ends Survey, the lead alone; a second Esc leaves the Viewer view.
            try press("\u{1b}", 53, in: tab)
            try press("\u{1b}", 53, in: tab)
            #expect(await waitUntil { tab.activePane.viewer == nil })
            let one = real(harness, "1.jpg")
            let compared = try open(one, in: tab)
            #expect(await waitUntil { compared.pictures.main.drawn != nil })
            try press("c", 8, in: tab)
            let candidate = compared.pictures.candidate
            #expect(await waitUntil { compared.isComparing && candidate.drawn != nil })
            let path = try #require(compared.comparePath)
            try press("z", 6, in: tab)
            #expect(candidate.imageView.isActualSize)
            try sidecar(
                URL(fileURLWithPath: (path as NSString).deletingPathExtension + ".xmp"), rating: 3)
            compared.sidecarsChanged([path])
            #expect(await waitUntil { candidate.header?.rating == .stars(3) })
            #expect(candidate.imageView.isActualSize && compared.isComparing)
        }

        private func sidecar(_ url: URL, rating: Int) throws {
            let packet = """
                <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
                <rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/" xmp:Rating="\(rating)"/>
                </rdf:RDF></x:xmpmeta>
                """
            try Data(packet.utf8).write(to: url)
        }
    }
}
