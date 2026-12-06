import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    /// The Viewer view shows the selection (the owner, 2026-12-05, `docs/plans/viewer-shows-the-selection.md`): several
    /// selected items together, every kind, up to twelve places and "and N more…" past them; the lead the keys and the
    /// bar are about; the commands acting on the whole selection; Sync Pictures; nothing selected said as such.
    @MainActor
    @Suite struct SeveralWindowTests {
        private func real(_ harness: ExplorerHarness, _ name: String) -> String {
            let path = harness.folder.path + "/" + name
            guard let resolved = realpath(path, nil) else { return path }
            defer { free(resolved) }
            return String(cString: resolved)
        }

        /// A tab on the harness's folder of `count` pictures, 01.jpg on, `width` by `height`, each `tagged` if given, and
        /// `others` (names of texts, and of folders where they end in "/"), read, in Icons. The harness's own folders and
        /// note.txt come first.
        private func folder(
            _ harness: ExplorerHarness, count: Int, width: Int = 300, height: Int = 200, tagged: FinderTag? = nil,
            others: [String] = []
        ) async throws -> (MainWindowController, [String]) {
            let colors: [TestPictures.Color] = [.red, .green, .blue, .grey]
            for index in 1...count {
                let url = harness.folder.appending(String(format: "%02d.jpg", index))
                try TestPictures.writeJPEG(width: width, height: height, color: colors[(index - 1) % 4], to: url)
                if let tagged { try FinderTags.write([tagged], to: url.path) }
            }
            for name in others {
                if name.hasSuffix("/") {
                    try FileManager.default.createDirectory(
                        at: harness.folder.appending(String(name.dropLast())), withIntermediateDirectories: true)
                } else {
                    try "words\n".write(to: harness.folder.appending(name), atomically: true, encoding: .utf8)
                }
            }
            let tab = try await harness.open()
            tab.perform(.refreshOrApplySearchSort)
            let paths = (1...count).map { real(harness, String(format: "%02d.jpg", $0)) }
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: paths[count - 1]) != nil })
            tab.perform(.viewAsIcons)
            return (tab, paths)
        }

        /// `chosen` selected, `lead` leading (the first where none), and shown in the Viewer view, every picture drawn:
        /// opened on `lead`, as a double-click on it opens them.
        private func show(
            _ chosen: [String], leading lead: String? = nil, in tab: MainWindowController
        ) async throws -> TextViewerController {
            tab.activePane.content.selectionChanged(
                ContentSelection(paths: chosen, anchorPath: chosen.first, leadPath: lead ?? chosen.first))
            #expect(tab.viewFile(leading: lead ?? chosen.first))
            let viewer = try #require(tab.activePane.viewer)
            #expect(
                await waitUntil {
                    viewer.showsSeveral && viewer.pictures.severalPictures.allSatisfy { $0.drawn != nil }
                })
            try #require(tab.window).layoutIfNeeded()
            return viewer
        }

        private func selected(_ tab: MainWindowController) -> [String] { tab.activePane.content.selection.paths }
        private func lead(_ tab: MainWindowController) -> String? { tab.activePane.content.selection.leadPath }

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

        private func arrow(_ code: UInt16, in tab: MainWindowController) throws {
            let scalar: Int =
                switch code {
                case 123: NSLeftArrowFunctionKey
                case 124: NSRightArrowFunctionKey
                case 125: NSDownArrowFunctionKey
                default: NSUpArrowFunctionKey
                }
            try press(String(UnicodeScalar(UInt16(scalar))!), code, [.function, .numericPad], in: tab)
        }

        // MARK: Showing the selection

        // Space on several selected shows them together, every kind: pictures drawn, a text as its preview, a folder
        // as its icon at most 128 points on its row's line; the lead ringed, the bar naming it and its place among
        // them; nothing of a file read under them.
        // The open hand over a picture among several leaves out its ✕, whose press takes the picture out: the lead's,
        // which always shows, is a hole in the hand; one that doesn't show, none.
        @Test func theHandLeavesOutTheTakeOutButton() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, paths) = try await folder(harness, count: 3)
            let viewer = try await show(paths, in: tab)
            let pictures = viewer.pictures.severalPictures
            let lead = try #require(pictures.first { $0.path == paths[0] })
            let other = try #require(pictures.first { $0.path == paths[1] })
            let hole = try #require(lead.imageView.pointerHole())
            let button = try #require(lead.panel.overlay.takeOutFrame)
            #expect(hole == lead.imageView.convert(button, from: lead.panel.overlay))
            #expect(lead.imageView.cursor === NSCursor.openHand)
            #expect(other.panel.overlay.takeOutFrame == nil && other.imageView.pointerHole() == nil)
        }

        @Test func spaceShowsEverythingSelectedTogether() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 3, others: ["Kept/", "words.txt"])
            let chosen = [real(harness, "Kept")] + pictures + [real(harness, "words.txt")]
            let viewer = try await show(chosen, leading: pictures[1], in: tab)
            #expect(viewer.pictures.pathsShown == chosen)
            #expect(viewer.pictures.severalPictures.map(\.path) == pictures)
            let tiles = viewer.pictures.tilesShown
            #expect(tiles.map(\.path) == [chosen[0], chosen[4]])
            #expect(tiles[0].layoutItem == .icon(side: SeveralLayout.iconSide))
            #expect(tiles[0].pictureRect.width <= SeveralLayout.iconSide + 0.5)
            #expect(viewer.path == pictures[1] && viewer.file == nil && viewer.severalLead == pictures[1])
            #expect(viewer.position.map { $0.index == 2 && $0.count == 5 } == true && viewer.positionIsOfSelection)
            let rings = chosen.map { viewer.pictures.overlay(of: $0)?.look.isLead }
            #expect(rings == [false, false, true, false, false])
            #expect(viewer.pictures.moreShown == nil)
            #expect(tab.selectedPaths == chosen, "the commands act on the whole selection")
        }

        // Twelve show in twelve places; thirteen show eleven and "and 2 more…", the page the lead's: → past the eleventh
        // turns to the last page, filled from the end, eleven again; ← back; a click on "and N more…" turns the page,
        // round from the last to the first.
        @Test func pastTwelveThePagesFollowTheLead() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 13, width: 60, height: 40)
            let twelve = try await show(Array(pictures.prefix(12)), in: tab)
            #expect(twelve.pictures.pathsShown.count == 12 && twelve.pictures.moreShown == nil)
            _ = await tab.closeViewer(in: tab.activePane)

            let viewer = try await show(pictures, leading: pictures[10], in: tab)
            #expect(viewer.pictures.pathsShown == Array(pictures.prefix(11)))
            #expect(viewer.pictures.moreShown?.count == 2)
            try arrow(124, in: tab)
            #expect(await waitUntil { viewer.pictures.pathsShown == Array(pictures.suffix(11)) })
            #expect(lead(tab) == pictures[11] && viewer.pictures.moreShown?.count == 2)
            try arrow(123, in: tab)
            #expect(await waitUntil { viewer.pictures.pathsShown == Array(pictures.prefix(11)) })
            #expect(lead(tab) == pictures[10] && selected(tab) == pictures)
            viewer.pictures.onMoreClick()
            #expect(await waitUntil { lead(tab) == pictures[11] })
            viewer.pictures.onMoreClick()
            #expect(await waitUntil { lead(tab) == pictures[0] && viewer.pictures.pathsShown.first == pictures[0] })
        }

        // → and ← move the lead across the items shown, stopping at the ends with nothing changed; ↓ and ↑ go a row; a
        // click on a place leads with it; Return does nothing; Esc goes back to the view before, the selection kept.
        @Test func theKeysMoveTheLead() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 6)
            let viewer = try await show(pictures, in: tab)
            try arrow(123, in: tab)
            #expect(lead(tab) == pictures[0], "the first: nothing before it")
            try arrow(124, in: tab)
            #expect(lead(tab) == pictures[1] && viewer.path == pictures[1])
            let rows = viewer.pictures.stage.rows
            #expect(rows.count >= 2, "\(rows)")
            try arrow(125, in: tab)
            let below = try #require(lead(tab))
            #expect(pictures.firstIndex(of: below).map { $0 >= rows[0] } == true, "\(below)")
            try arrow(126, in: tab)
            #expect(pictures.firstIndex(of: try #require(lead(tab))).map { $0 < rows[0] } == true)
            viewer.pictures.onPlaceClick(pictures[4])
            #expect(lead(tab) == pictures[4] && selected(tab) == pictures)
            try press("\r", 36, in: tab)
            #expect(viewer.showsSeveral && selected(tab) == pictures)
            try press("\u{1b}", 53, in: tab)
            #expect(await waitUntil { tab.activePane.viewer == nil && tab.shownViewMode == .icons })
            #expect(selected(tab) == pictures && lead(tab) == pictures[4])
        }

        // A place's ✕ takes its item out of the selection, the lead staying; ⌫ takes the lead out, nothing done to the
        // files; one left shows alone.
        @Test func takingOutLeavesTheRestTogether() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 3)
            let viewer = try await show(pictures, leading: pictures[1], in: tab)
            viewer.pictures.overlay(of: pictures[2])?.onTakeOut()
            #expect(selected(tab) == Array(pictures.prefix(2)) && lead(tab) == pictures[1])
            #expect(await waitUntil { viewer.pictures.pathsShown == Array(pictures.prefix(2)) })
            try press("\u{7f}", 51, in: tab)
            #expect(selected(tab) == [pictures[0]])
            #expect(await waitUntil { !viewer.showsSeveral && viewer.path == pictures[0] })
            #expect(pictures.allSatisfy { FileManager.default.fileExists(atPath: $0) })
        }

        // ⌫ on the lead takes it out and leads with the item after it, the page staying, so the next ⌫ takes out the
        // item now where the ring is; from the last, the one before it.
        @Test func takingOutTheLeadLeadsWithTheNext() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 5)
            let viewer = try await show(pictures, leading: pictures[1], in: tab)
            try press("\u{7f}", 51, in: tab)
            #expect(selected(tab) == [pictures[0], pictures[2], pictures[3], pictures[4]])
            #expect(lead(tab) == pictures[2])
            #expect(await waitUntil { viewer.severalLead == pictures[2] })
            try press("\u{7f}", 51, in: tab)
            #expect(lead(tab) == pictures[3] && !selected(tab).contains(pictures[2]))
            try arrow(124, in: tab)
            #expect(await waitUntil { lead(tab) == pictures[4] })
            try press("\u{7f}", 51, in: tab)
            #expect(selected(tab) == [pictures[0], pictures[3]] && lead(tab) == pictures[3])
        }

        // Taking items out past twelve: eleven still show and "and N more…" counts down; at twelve, every one shows.
        @Test func takingOutPastTwelveKeepsThePlacesFull() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 14, width: 60, height: 40)
            let viewer = try await show(pictures, leading: pictures[13], in: tab)
            #expect(viewer.pictures.pathsShown == Array(pictures.suffix(11)) && viewer.pictures.moreShown?.count == 3)
            try press("\u{7f}", 51, in: tab)
            #expect(await waitUntil { selected(tab).count == 13 && viewer.pictures.pathsShown.count == 11 })
            #expect(viewer.pictures.moreShown?.count == 2 && viewer.severalLead == pictures[12])
            try press("\u{7f}", 51, in: tab)
            #expect(await waitUntil { selected(tab).count == 12 && viewer.pictures.pathsShown.count == 12 })
            #expect(viewer.pictures.moreShown == nil)
        }

        // Past twelve selected, the Viewer opens on the first page, led by the first item, whatever the list's lead
        // was (⌘A leaves it on the last); a lead asked for (a double-click) keeps its page.
        @Test func pastTwelveTheViewerOpensOnTheFirstPage() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 14, width: 60, height: 40)
            let pane = tab.activePane
            pane.content.selectionChanged(
                ContentSelection(paths: pictures, anchorPath: pictures[0], leadPath: pictures[13]))
            #expect(tab.viewFile())
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.showsSeveral && viewer.pictures.pathsShown == Array(pictures.prefix(11)) })
            #expect(lead(tab) == pictures[0] && viewer.pictures.moreShown?.count == 3)
            #expect(await tab.closeViewer(in: pane))
            pane.content.selectionChanged(
                ContentSelection(paths: pictures, anchorPath: pictures[0], leadPath: pictures[13]))
            #expect(tab.viewFile(leading: pictures[12]))
            let led = try #require(pane.viewer)
            #expect(await waitUntil { led.showsSeveral && led.pictures.pathsShown == Array(pictures.suffix(11)) })
            #expect(led.pictures.moreShown?.count == 3)
        }

        // MARK: Commands on the selection

        // A tag key tags every item shown, as in a list, and doesn't step on; Move to Trash takes them all, the next
        // file then shown alone; Undo brings them back, together again.
        @Test func theCommandsActOnEveryItemShown() async throws {
            PreparingSheet.isEnabled = false
            let harness = try ExplorerHarness.windowless()
            let writes = try harness.writeOperations()
            defer { withExtendedLifetime(writes) {} }
            let (tab, pictures) = try await folder(harness, count: 4)
            let chosen = Array(pictures.prefix(3))
            let viewer = try await show(chosen, in: tab)
            #expect(tab.pressTagKey(.tagKey1))
            #expect(await waitUntil { tab.tagKeyWriting == nil && !tab.isWriteLocked })
            #expect(chosen.allSatisfy { FinderTags.colors($0).contains(.red) }, "every one tagged")
            #expect(!FinderTags.colors(pictures[3]).contains(.red))
            #expect(selected(tab) == chosen && viewer.showsSeveral, "no step on")

            #expect(tab.canPerform(.trashSelection))
            tab.perform(.trashSelection)
            #expect(await waitUntil { chosen.allSatisfy { !FileManager.default.fileExists(atPath: $0) } })
            #expect(await waitUntil { !tab.isWriteLocked && selected(tab) == [pictures[3]] })
            #expect(await waitUntil { !viewer.showsSeveral && viewer.path == pictures[3] })
            tab.perform(.undo)
            #expect(await waitUntil { chosen.allSatisfy { FileManager.default.fileExists(atPath: $0) } })
            tab.activePane.reload(changedPaths: nil)
            #expect(await waitUntil { Set(selected(tab)) == Set(chosen) && viewer.showsSeveral })
            #expect(await waitUntil { viewer.pictures.pathsShown == chosen })
            await harness.close()
        }

        // Moved to the Trash and brought back by Undo, the pictures shown together come back at once, from what was
        // kept of them, each in its place from the first: none is read again, and the places don't move as they come.
        @Test func undoBringsThemBackAtOnceInTheirPlaces() async throws {
            try await undoBringsThemBack(sidecars: false)
        }

        // As above, of pictures with XMP sidecars, folded into them: the sidecars going and coming with their pictures
        // aren't a change of the sidecars that would have the pictures read again.
        @Test func undoBringsPicturesWithSidecarsBackAtOnce() async throws {
            try await undoBringsThemBack(sidecars: true)
        }

        private func undoBringsThemBack(sidecars: Bool) async throws {
            PreparingSheet.isEnabled = false
            let harness = try ExplorerHarness.windowless()
            let writes = try harness.writeOperations()
            defer { withExtendedLifetime(writes) {} }
            let (tab, pictures) = try await folder(
                harness, count: 4, others: sidecars ? ["01.xmp", "02.xmp", "03.xmp"] : [])
            let chosen = Array(pictures.prefix(3))
            if sidecars {
                #expect(await waitUntil { tab.activePane.content.listedEntry(at: real(harness, "01.xmp")) != nil })
            }
            let viewer = try await show(chosen, in: tab)
            let window = try #require(tab.window)
            let drawn = viewer.pictures.severalPictures.map { $0.drawn?.image }
            tab.perform(.trashSelection)
            #expect(await waitUntil { !tab.isWriteLocked && selected(tab) == [pictures[3]] && !viewer.showsSeveral })
            tab.perform(.undo)
            #expect(await waitUntil { Set(selected(tab)) == Set(chosen) && viewer.showsSeveral })
            let slots = viewer.pictures.severalPictures
            #expect(slots.map(\.path) == chosen)
            #expect(slots.allSatisfy { $0.drawn != nil && $0.header != nil }, "drawn at once, from what was kept")
            let placed = slots.map(\.panel.frame)
            window.layoutIfNeeded()
            #expect(slots.map(\.panel.frame) == placed, "in their places from the first")
            // The folder read again for the change on disk the write made, as the watcher would.
            tab.activePane.reload(
                changedPaths: pictures + (sidecars ? ["01.xmp", "02.xmp", "03.xmp"].map { real(harness, $0) } : []))
            // A picture made again would be drawn anew in a few milliseconds: each is still the one drawn before.
            try await Task.sleep(for: .milliseconds(800))
            #expect(zip(slots, drawn).allSatisfy { $0.drawn?.image === $1 }, "none made again")
            await harness.close()
        }

        // A change on disk that names the pictures shown together without changing them (their tags, a write of File
        // Trail's own heard again) reads none of them again, nor takes away their shapes and stars meanwhile.
        @Test func aChangeThatNamesThemWithoutChangingThemReadsNoneAgain() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 3)
            let viewer = try await show(pictures, in: tab)
            let slots = viewer.pictures.severalPictures
            let drawn = slots.map { $0.drawn?.image }
            // Read again for a change on disk naming them, the folder as it was (an echo of a write's own).
            tab.activePane.reload(changedPaths: pictures)
            // A picture read again would be made and drawn anew in a few milliseconds.
            try await Task.sleep(for: .milliseconds(800))
            #expect(zip(slots, drawn).allSatisfy { $0.drawn?.image === $1 }, "none read again")
            #expect(slots.allSatisfy { $0.versions.headerTried && $0.header != nil }, "their shapes and stars kept")
        }

        // A document shown with pictures that another app saves has its preview made again, the one shown kept until
        // the new one comes: not the file as it was until it leaves the page.
        @Test func aDocumentEditedOnDiskShowsItsNewPreview() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 1, others: ["words.txt"])
            let words = real(harness, "words.txt")
            let viewer = try await show(pictures + [words], in: tab)
            let tile = try #require(viewer.pictures.tilesShown.first)
            #expect(await waitUntil(timeout: .seconds(60)) { tile.layoutItem != .icon(side: SeveralLayout.iconSide) })
            let before = tile.picture
            let lines = (1...40).map { "A longer text, line \($0), not as it was" }.joined(separator: "\n")
            try lines.write(toFile: words, atomically: false, encoding: .utf8)
            // As the folder's watcher tells of it: the listing kept is forgotten, and the folder read again.
            tab.services.directoryService.cache.forgetFolderListings(NodePath.dirname(words), changedPaths: [words])
            tab.activePane.reload(changedPaths: [words])
            #expect(await waitUntil(timeout: .seconds(60)) { tile.picture != nil && tile.picture !== before })
        }

        // A picture shown with others read again (its sidecar changed): its shape and stars stay until it is read anew,
        // so its place doesn't fall back to a square for a moment.
        @Test func aPictureReadAgainKeepsItsShapeMeanwhile() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 2, width: 600, height: 200)
            let viewer = try await show(pictures, in: tab)
            let slot = try #require(viewer.pictures.severalPictures.first)
            let placed = slot.panel.frame
            slot.readAgain()
            #expect(slot.header?.pixelSize == CGSize(width: 600, height: 200))
            try #require(tab.window).layoutIfNeeded()
            #expect(slot.panel.frame == placed)
            #expect(await waitUntil { slot.versions.headerTried })
            #expect(slot.header?.pixelSize == CGSize(width: 600, height: 200))
        }

        // Every place shows its tags, not the lead's alone: a tag key tags every item shown.
        @Test func everyPlaceShowsItsTags() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let red = FinderTag(name: "Red", color: .red)
            let (tab, pictures) = try await folder(harness, count: 3, tagged: red)
            defer { for path in pictures { try? FinderTags.write([], to: path) } }
            let viewer = try await show(pictures, in: tab)
            for path in pictures {
                let overlay = try #require(viewer.pictures.overlay(of: path))
                #expect(await waitUntil { overlay.tagColorsShown == [.red] }, "\(NodePath.basename(path))")
            }
        }

        // With Sync Pictures off the keys act on the lead alone: over a lead that isn't a picture, Z, R and the zooms
        // don't apply, rather than acting on nothing; with it on, they act on the pictures shown.
        @Test func withSyncOffTheKeysWantAPictureLeading() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 2, others: ["words.txt"])
            let words = real(harness, "words.txt")
            let viewer = try await show(pictures + [words], leading: words, in: tab)
            for command in [ShortcutCommandID.viewerZoom, .viewerRotateRight, .viewerZoomActual] {
                #expect(viewer.pictureCommandApplies(command), "\(command) with Sync on")
            }
            try press("l", 37, in: tab)
            #expect(!viewer.settings.pictureTools.sync)
            for command in [ShortcutCommandID.viewerZoom, .viewerRotateRight, .viewerZoomActual] {
                #expect(!viewer.pictureCommandApplies(command), "\(command) with Sync off, a text leading")
            }
            #expect(viewer.pictureCommandApplies(.viewerNavigator))
            try arrow(123, in: tab)
            #expect(await waitUntil { viewer.severalLead == pictures[1] })
            #expect(viewer.pictureCommandApplies(.viewerZoom))
            try press("l", 37, in: tab)
        }

        // In Compare among several, a ⌘-click in the strip that leaves several selected ends Compare, and the Viewer
        // shows the selection as it is then: together, not the lead alone.
        @Test func compareEndedByTheSelectionShowsItTogether() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 3, others: ["words.txt"])
            let viewer = try await show(Array(pictures.prefix(2)), leading: pictures[1], in: tab)
            try press("c", 8, in: tab)
            #expect(await waitUntil { viewer.isComparing && !viewer.showsSeveral })
            let strip = viewer.filmstrip
            let words = real(harness, "words.txt")
            let place = try #require(strip.items.firstIndex { $0.path == words })
            strip.onChoose(place, .toggle)
            #expect(Set(selected(tab)) == Set(Array(pictures.prefix(2)) + [words]))
            #expect(await waitUntil { !viewer.isComparing && viewer.showsSeveral })
            #expect(Set(viewer.pictures.pathsShown) == Set(selected(tab)))
        }

        // Compare stepping among three selected: S with the last of them the candidate stops there, as → does,
        // Compare and the selection kept.
        @Test func makeSelectAtTheLastSelectedStops() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 4)
            let chosen = Array(pictures.prefix(3))
            let viewer = try await show(chosen, leading: chosen[0], in: tab)
            try press("c", 8, in: tab)
            #expect(await waitUntil { viewer.isComparing && viewer.comparePath == chosen[1] })
            try press("s", 1, in: tab)
            #expect(
                await waitUntil { viewer.isComparing && viewer.path == chosen[1] && viewer.comparePath == chosen[2] })
            try press("s", 1, in: tab)
            #expect(viewer.isComparing && viewer.path == chosen[1] && viewer.comparePath == chosen[2])
            #expect(Set(selected(tab)) == Set(chosen) && lead(tab) == chosen[2])
        }

        // A move of the lead on the same page moves only the ring: every place stays where it was, nothing read again.
        @Test func aLeadMovedOnThePageMovesOnlyTheRing() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 4)
            let viewer = try await show(pictures, in: tab)
            let frames = viewer.pictures.severalPictures.map(\.panel.frame)
            let drawn = viewer.pictures.severalPictures.map { $0.drawn?.image }
            let pages = viewer.pictures.pagesShown
            try arrow(124, in: tab)
            #expect(await waitUntil { viewer.severalLead == pictures[1] })
            #expect(viewer.pictures.overlay(of: pictures[1])?.look.isLead == true)
            #expect(viewer.pictures.overlay(of: pictures[0])?.look.isLead == false)
            #expect(viewer.pictures.severalPictures.map(\.panel.frame) == frames)
            #expect(zip(viewer.pictures.severalPictures.map { $0.drawn?.image }, drawn).allSatisfy { $0 === $1 })
            #expect(viewer.pictures.pagesShown == pages, "no page put on screen again")
        }

        // Compare among several, then nothing selected: Compare ends with it, not left on behind "No Selection".
        @Test func nothingSelectedEndsCompare() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 2)
            let viewer = try await show(pictures, in: tab)
            try press("c", 8, in: tab)
            #expect(await waitUntil { viewer.isComparing })
            tab.deselectAllInViewer(of: tab.activePane)
            #expect(await waitUntil { viewer.showsNothing && !viewer.isComparing })
            #expect(viewer.comparePath == nil)
        }

        // Space and ⇧Space don't page the pictures shown together, zoomed or not, as the page keys don't: they move by
        // a drag only.
        @Test func spaceDoesntPageThePicturesShownTogether() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 2, width: 3000, height: 2000)
            let viewer = try await show(pictures, in: tab)
            try press("z", 6, in: tab)
            let lead = try #require(viewer.pictures.leadSlot?.imageView)
            #expect(lead.isActualSize)
            let place = lead.place.middle
            try press(" ", 49, in: tab)
            try press(" ", 49, .shift, in: tab)
            #expect(lead.place.middle == place)
        }

        // Several shown follow a rename of theirs where they are: kept together, each picture as drawn, a document's
        // tile with its name, the lead still leading by its new name.
        @Test func aRenameKeepsThemShown() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 3, others: ["words.txt"])
            let words = real(harness, "words.txt")
            let viewer = try await show(pictures + [words], leading: pictures[1], in: tab)
            let slot = try #require(viewer.pictures.leadSlot)
            let drawn = slot.drawn?.image
            let tile = try #require(viewer.pictures.tilesShown.first)
            let folder = (pictures[1] as NSString).deletingLastPathComponent
            let renamed = folder + "/renamed.jpg"
            let renamedWords = folder + "/renamed words.txt"
            try FileManager.default.moveItem(atPath: pictures[1], toPath: renamed)
            try FileManager.default.moveItem(atPath: words, toPath: renamedWords)
            let pages = viewer.pictures.pagesShown
            tab.viewersFollow([PathMove(from: pictures[1], to: renamed), PathMove(from: words, to: renamedWords)])
            #expect(viewer.showsSeveral && viewer.severalLead == renamed && viewer.path == renamed)
            #expect(slot.path == renamed && slot.drawn?.image === drawn)
            #expect(
                tile.path == renamedWords && viewer.pictures.overlay(of: renamedWords)?.look.name == "renamed words.txt"
            )
            #expect(viewer.pictures.overlay(of: renamed)?.look.isLead == true)
            #expect(viewer.pictures.pagesShown == pages, "nothing put on screen again")
        }

        // The bar knows several shown with a picture among them as pictures' from the start, before any is drawn: its
        // picture buttons don't come and go as a page is read.
        @Test func theBarKnowsThePicturesBeforeTheyAreDrawn() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 3, width: 3000, height: 2000, others: ["words.txt"])
            tab.activePane.content.selectionChanged(
                ContentSelection(paths: pictures, anchorPath: pictures[0], leadPath: pictures[0]))
            #expect(tab.viewFile(leading: pictures[0]))
            let viewer = try #require(tab.activePane.viewer)
            #expect(viewer.showsSeveral && viewer.shownKind == .picture)
            tab.activePane.content.selectionChanged(
                ContentSelection(
                    paths: [real(harness, "note.txt"), real(harness, "words.txt")], anchorPath: nil,
                    leadPath: nil))
            #expect(await waitUntil { viewer.showsSeveral && viewer.shownKind == .other })
            #expect(viewer.zoomPresetsShown == nil)
        }

        // MARK: Selecting

        // In the strip a plain click selects the item alone, selected already or not; ⌘-click puts an item in or takes
        // it out, with no count; ⇧-click selects the run, the text between too.
        @Test func stripClicksSelectAsAListsDo() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 8, width: 60, height: 40, others: ["05b.txt"])
            let viewer = try await show(Array(pictures.prefix(3)), in: tab)
            let strip = viewer.filmstrip
            func place(_ path: String) throws -> Int { try #require(strip.items.firstIndex { $0.path == path }) }
            strip.onChoose(try place(pictures[1]), .plain)
            #expect(selected(tab) == [pictures[1]])
            #expect(await waitUntil { !viewer.showsSeveral && viewer.path == pictures[1] })
            for picture in pictures where picture != pictures[1] { strip.onChoose(try place(picture), .toggle) }
            #expect(Set(selected(tab)) == Set(pictures), "eight: no count stops it")
            #expect(await waitUntil { viewer.pictures.pathsShown.count == 8 })
            strip.onChoose(try place(pictures[2]), .toggle)
            #expect(!selected(tab).contains(pictures[2]))
            strip.onChoose(try place(pictures[0]), .plain)
            strip.onChoose(try place(pictures[6]), .extend)
            let text = real(harness, "05b.txt")
            #expect(selected(tab).contains(text) && selected(tab).count == 8, "the run, the text between too")
        }

        // MARK: Nothing selected

        // Nothing selected, the Viewer says so (the owner, 2026-12-05): Deselect All, ⌘6 from a view with nothing
        // selected, and Space with nothing selected; → then selects the first file and ← the last.
        @Test func nothingSelectedSaysSo() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, _) = try await folder(harness, count: 3)
            let pane = tab.activePane
            pane.content.select(paths: [])
            #expect(tab.viewFile())
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.showsNothing && viewer.path == nil })
            #expect(viewer.messageTitle == "No Selection" && selected(tab).isEmpty)
            #expect(tab.stepFile(by: 1, beeps: false))
            let first = try #require(selected(tab).first)
            #expect(await waitUntil { viewer.path == first })
            tab.deselectAllInViewer(of: pane)
            #expect(await waitUntil { viewer.showsNothing && selected(tab).isEmpty })
            #expect(tab.stepFile(by: -1, beeps: false))
            #expect(selected(tab) == [real(harness, "note.txt")], "the folder's last file")
            _ = await tab.closeViewer(in: pane)

            pane.content.select(paths: [])
            tab.perform(.viewAsViewer)
            let chosen = try #require(pane.viewer)
            #expect(await waitUntil { chosen.showsNothing && chosen.messageTitle == "No Selection" })
            #expect(selected(tab).isEmpty, "⌘6 selects nothing")
        }

        // MARK: Sync Pictures

        // Z zooms every picture shown together with Sync Pictures on; L turns it off, moving nothing, and Z then zooms
        // the lead alone.
        @Test func syncZoomsThePicturesShownTogether() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 3, width: 3000, height: 2000)
            let viewer = try await show(pictures, in: tab)
            let shown = viewer.pictures.severalPictures.map(\.imageView)
            #expect(viewer.pictureCommandApplies(.viewerSyncPictures) && viewer.settings.pictureTools.sync)
            try press("z", 6, in: tab)
            #expect(shown.allSatisfy { $0.isActualSize })
            try press("z", 6, in: tab)
            #expect(shown.allSatisfy { $0.fit != .none })
            try press("l", 37, in: tab)
            #expect(!viewer.settings.pictureTools.sync && shown.allSatisfy { $0.fit != .none })
            try press("z", 6, in: tab)
            let leadView = try #require(viewer.pictures.leadSlot?.imageView)
            #expect(leadView.isActualSize)
            #expect(shown.filter { $0 !== leadView }.allSatisfy { $0.fit != .none })
        }

        // Over several the zoom commands zoom the lead, the others following with Sync Pictures on; the warnings and
        // focus peaking show on every picture; the histogram and the info stay off (the owner, 2026-12-05).
        @Test func theZoomAndTheWarningsActOverSeveral() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 3, width: 3000, height: 2000)
            let viewer = try await show(pictures, in: tab)
            let slots = viewer.pictures.severalPictures
            let shown = slots.map(\.imageView)
            let steps = try #require(viewer.zoomSteps)
            #expect(steps.isSuperset(of: [.zoomIn, .zoomOut, .actualSize]), "\(steps)")
            #expect(viewer.zoom(.actualSize))
            #expect(shown.allSatisfy { $0.isActualSize })
            #expect(viewer.zoom(.zoomOut))
            let scale = shown[0].scale
            #expect(scale < 1 && shown.allSatisfy { abs($0.scale - scale) < 0.001 })
            #expect(viewer.zoom(.fit))
            #expect(shown.allSatisfy { $0.fit != .none })
            // The View menu's zoom, as its keys.
            #expect(tab.canPerform(.increaseSize) && tab.canPerform(.resetSize))
            // Sync Pictures off: the lead alone.
            try press("l", 37, in: tab)
            #expect(viewer.zoom(.actualSize))
            let lead = try #require(viewer.pictures.leadSlot?.imageView)
            #expect(lead.isActualSize && shown.filter { $0 !== lead }.allSatisfy { $0.fit != .none })
            try press("l", 37, in: tab)

            for command in [ShortcutCommandID.viewerExposureWarnings, .viewerFocusPeaking] {
                #expect(viewer.pictureCommandApplies(command))
            }
            #expect(!viewer.pictureCommandApplies(.viewerHistogram) && !viewer.pictureCommandApplies(.viewerInfo))
            #expect(viewer.runPictureCommand(.viewerExposureWarnings) && viewer.runPictureCommand(.viewerFocusPeaking))
            #expect(slots.allSatisfy { $0.tools.exposureWarnings && $0.tools.focusPeaking })
            #expect(!viewer.runPictureCommand(.viewerHistogram))
            var histogramOn = viewer.settings
            histogramOn.pictureTools.histogram = true
            histogramOn.pictureTools.info = true
            viewer.settings = histogramOn
            #expect(
                slots.allSatisfy { !$0.tools.histogram && !$0.tools.info }, "the pane's histogram, off over several")

            // A zoom over several isn't kept for the next picture shown alone, which opens as a picture opens.
            #expect(viewer.zoom(.zoomIn))
            tab.activePane.content.selectionChanged(
                ContentSelection(paths: [pictures[0]], anchorPath: pictures[0], leadPath: pictures[0]))
            #expect(await waitUntil { !viewer.showsSeveral && viewer.pictures.main.drawn != nil })
            #expect(viewer.imageView.fit != .none, "\(viewer.imageView.fit)")
        }

        // J over several switches every RAW shown between its embedded JPEG and the RAW rendered, all to one choice
        // whatever each showed, by the first RAW where a JPEG leads; one chosen embedded stays so when zoomed, and a
        // RAW coming in takes the choice.
        @Test func jSwitchesEveryRawShown() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            for name in ["1.dng", "2.dng", "3.dng"] {
                try TestPictures.writeDNG(
                    width: 900, height: 600, raw: .green, embedded: .red, embeddedWidth: 450,
                    to: harness.folder.appending(name))
            }
            try TestPictures.writeJPEG(width: 300, height: 200, color: .grey, to: harness.folder.appending("4.jpg"))
            let tab = try await harness.open()
            tab.perform(.refreshOrApplySearchSort)
            let paths = ["1.dng", "2.dng", "3.dng", "4.jpg"].map { real(harness, $0) }
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: paths[3]) != nil })
            tab.perform(.viewAsIcons)
            let viewer = try await show([paths[0], paths[1], paths[3]], leading: paths[3], in: tab)
            let pictures = viewer.pictures
            let raws = pictures.severalPictures.filter { $0.switchesRaw }
            try #require(raws.count == 2)
            #expect(raws.allSatisfy { $0.showsEmbedded && $0.badge == .embedded }, "several open embedded")
            #expect(viewer.pictureCommandApplies(.viewerRawPreview) && pictures.showsEmbedded)
            // Mixed: one asked for its RAW, as a zoom of it alone does; J brings both to one choice.
            raws[1].showRaw(embedded: false)
            #expect(viewer.runPictureCommand(.viewerRawPreview))
            #expect(raws.allSatisfy { !$0.showsEmbedded } && !pictures.showsEmbedded)
            #expect(await waitUntil { raws.allSatisfy { $0.badge == .raw(.nothing) } })
            #expect(viewer.runPictureCommand(.viewerRawPreview))
            #expect(raws.allSatisfy { $0.showsEmbedded } && pictures.showsEmbedded)
            #expect(await waitUntil { raws.allSatisfy { $0.badge == .embedded } })
            // Chosen so by J: a zoom keeps the embedded JPEG rather than rendering the RAW.
            #expect(viewer.zoom(.zoomIn))
            #expect(raws.allSatisfy { $0.showsEmbedded && $0.imageView.fit == .none })
            // A RAW coming in takes the choice.
            tab.activePane.content.selectionChanged(
                ContentSelection(paths: paths, anchorPath: paths[0], leadPath: paths[3]))
            let third = { pictures.severalPictures.first { $0.path.map { samePath($0, paths[2]) } ?? false } }
            #expect(await waitUntil { third()?.drawn != nil })
            #expect(third()?.showsEmbedded == true && third()?.imageView.fit == ViewerImageView.Fit.none)
            // J to the RAWs: one taken out and coming back takes that choice too.
            #expect(viewer.runPictureCommand(.viewerRawPreview))
            #expect(pictures.severalPictures.filter(\.switchesRaw).allSatisfy { !$0.showsEmbedded })
            func select(_ chosen: [String]) {
                tab.activePane.content.selectionChanged(
                    ContentSelection(paths: chosen, anchorPath: chosen[0], leadPath: chosen.last))
            }
            select([paths[0], paths[1], paths[3]])
            #expect(await waitUntil { pictures.severalPictures.count == 3 })
            select(paths)
            #expect(await waitUntil { third()?.drawn != nil })
            #expect(third()?.showsEmbedded == false, "back, at J's choice")
            // Several left and shown again: J's choice is gone, the RAWs open from their embedded JPEG.
            select([paths[3]])
            #expect(await waitUntil { !viewer.showsSeveral })
            select([paths[0], paths[1]])
            #expect(await waitUntil { viewer.showsSeveral && pictures.severalPictures.allSatisfy { $0.drawn != nil } })
            #expect(pictures.severalPictures.allSatisfy { $0.showsEmbedded } && pictures.showsEmbedded)
        }

        // ⇧Z over several, one count for all (the owner, 2026-12-05): each picture takes its own face at the walk's
        // step, round its own faces, whatever face the lead is on, a face in the lead's spot or not; one with none goes
        // to the lead's spot. Other pictures shown, or the lead fitted again, start the walk over.
        @Test func zoomToFaceLandsEveryPictureWithAFaceOnOne() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 4, width: 1600, height: 1200)
            let viewer = try await show(pictures, leading: pictures[3], in: tab)
            func face(at x: CGFloat, _ y: CGFloat = 0.5) -> PictureFace {
                PictureFace(box: CGRect(x: x - 0.03, y: y - 0.05, width: 0.06, height: 0.08), eyes: CGPoint(x: x, y: y))
            }
            let slots = viewer.pictures.severalPictures
            try #require(slots.count == 4 && slots[3] === viewer.pictures.leadSlot)
            slots[0].takeFaces([face(at: 0.8, 0.2)])
            slots[1].takeFaces([face(at: 0.1), face(at: 0.31)])
            slots[2].takeFaces([])
            // A subject of its own is passed over while the lead walks faces: Vision missed its face, most likely.
            slots[2].takeSubjects([CGRect(x: 0.8, y: 0.8, width: 0.1, height: 0.1)])
            slots[3].takeFaces([face(at: 0.3), face(at: 0.6)])
            func middle(_ index: Int) -> CGPoint { slots[index].imageView.place.middle }
            func near(_ point: CGPoint, _ x: CGFloat, _ y: CGFloat) -> Bool {
                abs(point.x - x) < 0.01 && abs(point.y - y) < 0.01
            }
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { viewer.pictures.faceRank == 0 })
            #expect(near(middle(3), 0.3, 0.5), "the lead on its first face")
            #expect(near(middle(1), 0.1, 0.5), "its own first face, though another is in the lead's spot")
            #expect(near(middle(0), 0.8, 0.2), "its own face, elsewhere")
            #expect(near(middle(2), middle(3).x, middle(3).y), "no face: the lead's spot")
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { viewer.pictures.faceRank == 1 })
            #expect(near(middle(3), 0.6, 0.5))
            #expect(near(middle(1), 0.31, 0.5), "its second face")
            #expect(near(middle(0), 0.8, 0.2), "its one face, round")
            #expect(near(middle(2), 0.6, 0.5))
            // Round to the lead's first face again.
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { viewer.pictures.faceRank == 0 })
            // Fitted again: the walk starts over, at the first face.
            try press("z", 6, in: tab)
            #expect(await waitUntil { viewer.pictures.faceRank == nil })
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { viewer.pictures.faceRank == 0 })
            // One taken out, other pictures shown: it starts over too, at once, so the next ⇧Z is the first face
            // again rather than the second.
            viewer.pictures.overlay(of: pictures[2])?.onTakeOut()
            #expect(await waitUntil { viewer.pictures.severalPictures.count == 3 })
            #expect(viewer.pictures.faceRank == nil)
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { viewer.pictures.faceRank == 0 })
        }

        // Zoomed, every picture shown together has its navigator, all of one longest side, a landscape's wide and a
        // portrait's tall, sized by the smallest place, not each by its own (the owner, 2026-12-05).
        @Test func everyPictureZoomedShowsItsNavigatorAtOneSize() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let wide = harness.folder.appending("w.jpg")
            let tall = harness.folder.appending("t.jpg")
            try TestPictures.writeJPEG(width: 3000, height: 2000, color: .blue, to: wide)
            try TestPictures.writeJPEG(width: 2000, height: 3000, color: .red, to: tall)
            let (tab, pictures) = try await folder(harness, count: 3, width: 3000, height: 2000)
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: self.real(harness, "t.jpg")) != nil })
            let all = pictures + [real(harness, "t.jpg"), real(harness, "w.jpg")]
            let viewer = try await show(all, in: tab)
            try press("z", 6, in: tab)
            let slots = viewer.pictures.severalPictures
            #expect(await waitUntil { slots.allSatisfy { !$0.panel.navigator.isHidden } })
            try #require(tab.window).layoutIfNeeded()
            let longest = try #require(slots.first?.panel.navigatorLongest)
            #expect(longest >= 56 && longest <= 120)
            for slot in slots {
                let size = slot.panel.navigator.overviewSize
                #expect(abs(max(size.width, size.height) - longest) <= 1, "\(size) of \(longest)")
            }
            let tallSlot = try #require(
                slots.first { $0.path.map { samePath($0, self.real(harness, "t.jpg")) } == true })
            #expect(tallSlot.panel.navigator.overviewSize.height > tallSlot.panel.navigator.overviewSize.width)
        }

        // MARK: What goes on around them

        // Every file moved to the Trash, folders left: the folder before them is selected, as the item that takes
        // their place is (2026-12-06; before, nothing, folders being passed over), its card shown and the items gone
        // no longer on screen.
        @Test func noFileLeftSelectsTheFolderBefore() async throws {
            PreparingSheet.isEnabled = false
            let harness = try ExplorerHarness.windowless()
            let writes = try harness.writeOperations()
            defer { withExtendedLifetime(writes) {} }
            let (tab, pictures) = try await folder(harness, count: 2)
            let files = pictures + [real(harness, "note.txt")]
            let viewer = try await show(files, in: tab)
            tab.perform(.trashSelection)
            #expect(await waitUntil { files.allSatisfy { !FileManager.default.fileExists(atPath: $0) } })
            #expect(await waitUntil { !tab.isWriteLocked && selected(tab).count == 1 })
            let folder = try #require(selected(tab).first)
            #expect(tab.activePane.content.listedEntry(at: folder)?.isDirectoryLike == true, "\(folder)")
            #expect(await waitUntil { viewer.shownCard == .folder && !viewer.showsSeveral })
            #expect(viewer.pictures.pathsShown.isEmpty)
            tab.perform(.undo)
            #expect(await waitUntil { files.allSatisfy { FileManager.default.fileExists(atPath: $0) } })
            await harness.close()
        }

        // An item gone from the list (another app moved it away) leaves the selection, and so the items shown, as in any
        // view; the rest stay together.
        @Test func anItemGoneLeaves() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 3)
            let viewer = try await show(pictures, in: tab)
            try FileManager.default.removeItem(atPath: pictures[2])
            tab.perform(.refreshOrApplySearchSort)
            #expect(await waitUntil { tab.activePane.content.position(of: pictures[2]) == nil })
            #expect(await waitUntil { viewer.pictures.pathsShown == Array(pictures.prefix(2)) })
            #expect(selected(tab) == Array(pictures.prefix(2)) && viewer.showsSeveral)
        }

        // A picture that can't be drawn says so in its place, its caption and ✕ as any other's.
        @Test func aPictureThatCantBeDrawnSaysSoInItsPlace() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 2)
            let broken = harness.folder.appending("03.jpg")
            try Data("not a picture".utf8).write(to: broken)
            tab.activePane.reload(changedPaths: nil)
            let third = real(harness, "03.jpg")
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: third) != nil })
            tab.activePane.content.selectionChanged(
                ContentSelection(paths: pictures + [third], anchorPath: pictures[0], leadPath: pictures[0]))
            #expect(tab.viewFile())
            let viewer = try #require(tab.activePane.viewer)
            #expect(await waitUntil { viewer.pictures.overlay(of: third)?.look.cannotShow == true })
            #expect(viewer.pictures.overlay(of: third)?.look.name == "03.jpg" && viewer.showsSeveral)
        }

        // Scores over eleven shown: each picture is scored once, at most four at a time, and says its scores on one
        // line at its foot, not in a panel; the picture shown alone before, let go behind them, isn't scored.
        @Test func scoresOverSeveralAreOneLineEachAndFourAtATime() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, pictures) = try await folder(harness, count: 11, width: 600, height: 400)
            let viewer = try await show(pictures, leading: pictures[0], in: tab)
            let slots = viewer.pictures.severalPictures
            try #require(slots.count == 11)
            let counter = ScoringCounter()
            let hidden = viewer.pictures.main
            hidden.scorer = { _, _, _, _ in
                await counter.hiddenScored()
                return PictureScores(sharpness: 1, quality: nil, faces: [])
            }
            for slot in slots {
                slot.scorer = { _, _, _, _ in
                    await counter.begin()
                    try? await Task.sleep(for: .milliseconds(60))
                    await counter.end()
                    return PictureScores(sharpness: 75, quality: 64, faces: [])
                }
            }
            try press("q", 12, in: tab)
            #expect(await waitUntil { slots.allSatisfy { $0.scores != nil } })
            #expect(await counter.most <= 4)
            #expect(await counter.total == 11)
            #expect(slots.allSatisfy { $0.panel.scores.isLine && !$0.panel.scores.isHidden })
            #expect(slots.allSatisfy { $0.panel.scores.frame.width > 0 })
            try await Task.sleep(for: .milliseconds(300))
            #expect(await counter.hidden == 0 && hidden.scores == nil)
            // Turned off: every line goes.
            try press("q", 12, in: tab)
            #expect(slots.allSatisfy { $0.panel.scores.isHidden })
        }
    }
}

/// How many pictures a test's scorer works on at once, at most, and in all.
private actor ScoringCounter {
    private var now = 0
    private(set) var most = 0
    private(set) var total = 0

    func begin() {
        now += 1
        total += 1
        most = max(most, now)
    }

    func end() { now -= 1 }

    private(set) var hidden = 0
    func hiddenScored() { hidden += 1 }
}
