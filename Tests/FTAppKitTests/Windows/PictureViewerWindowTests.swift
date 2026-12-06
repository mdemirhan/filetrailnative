import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import FTAppKit

extension ExplorerWindowlessTests {
    /// Pictures in the viewer: a RAW's embedded JPEG then the RAW rendered, the files on either side made ahead, the
    /// tools and their letters, Compare, rotation for viewing, the filmstrip, the menus' dimming, and Move to Trash
    /// going on to the next file.
    @MainActor
    @Suite struct PictureViewerWindowTests {
        private func real(_ harness: ExplorerHarness, _ name: String) -> String {
            let path = harness.folder.path + "/" + name
            guard let resolved = realpath(path, nil) else { return path }
            defer { free(resolved) }
            return String(cString: resolved)
        }

        /// A tab on the harness's folder, its files written by `write` and read.
        private func tab(_ harness: ExplorerHarness, last: String, _ write: () throws -> Void) async throws
            -> MainWindowController
        {
            try write()
            let tab = try await harness.open()
            tab.perform(.refreshOrApplySearchSort)
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: real(harness, last)) != nil })
            return tab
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
            // A key pressed and let go at once: a tap, not a key held.
            func event(_ type: NSEvent.EventType) throws -> NSEvent {
                try #require(
                    NSEvent.keyEvent(
                        with: type, location: .zero, modifierFlags: flags, timestamp: 0,
                        windowNumber: window.windowNumber, context: nil, characters: characters,
                        charactersIgnoringModifiers: ignoring, isARepeat: false, keyCode: keyCode))
            }
            // As NSApplication gives a key: offered to the window's views as a key equivalent first (the viewer takes
            // Next Item's there), then sent to the window if none took it.
            let down = try event(.keyDown)
            if !window.performKeyEquivalent(with: down) { window.sendEvent(down) }
            tab.viewerKeyUp(try event(.keyUp))
        }

        private func arrow(right: Bool, _ flags: NSEvent.ModifierFlags = [], in tab: MainWindowController) throws {
            let key = String(UnicodeScalar(UInt16(right ? NSRightArrowFunctionKey : NSLeftArrowFunctionKey))!)
            try press(key, right ? 124 : 123, flags.union([.function, .numericPad]), in: tab)
        }

        /// The color at the middle of the picture a panel draws.
        private func shownColor(_ slot: PictureSlot) -> TestPictures.Color? {
            slot.drawn.flatMap { TestPictures.middleColor(of: $0.image) }
        }

        private func isGreen(_ color: TestPictures.Color?) -> Bool {
            color.map { $0.green > 0.4 && $0.green > $0.red + 0.2 } ?? false
        }

        private func isRed(_ color: TestPictures.Color?) -> Bool {
            color.map { $0.red > 0.6 && $0.red > $0.green + 0.3 } ?? false
        }

        /// The bar's menu `id` names: the Picture menu (`textViewer.pictureMenu`) or ⋯ (`textViewer.menu`); nil for the
        /// Picture menu while no picture shows.
        /// As it opens: brought up to date by its delegate, as AppKit asks before showing it.
        private func barMenu(_ id: String, in viewer: TextViewerController) -> NSMenu? {
            let menu = (identified(id, in: viewer.view).first as? NSPopUpButton).flatMap { $0.isHidden ? nil : $0.menu }
            if let menu { menu.delegate?.menuNeedsUpdate?(menu) }
            return menu
        }

        /// The item called `title` of the bar's menus, the Picture menu's first, then ⋯'s.
        private func menuItem(_ title: String, in viewer: TextViewerController) -> NSMenuItem? {
            ["textViewer.pictureMenu", "textViewer.menu"].compactMap { barMenu($0, in: viewer) }.flatMap(\.items)
                .first { $0.title == title || $0.attributedTitle?.string.hasPrefix(title) == true }
        }

        /// The titles of a bar's menu, without separators, a title with a key cut before the tab that holds it.
        private func menuTitles(_ id: String, in viewer: TextViewerController) -> [String] {
            barMenu(id, in: viewer)?.items.filter { !$0.isSeparatorItem }.map { String($0.title.prefix { $0 != "\t" }) }
                ?? []
        }

        // A RAW shows its embedded JPEG at once, the badge saying so, then the RAW rendered in its place; J switches
        // between them, and the next file's work is made ahead.
        @Test func aRawShowsItsEmbeddedJPEGThenTheRawRenderedAndJSwitches() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "c.jpg") {
                try TestPictures.writeJPEG(width: 300, height: 200, color: .blue, to: harness.folder.appending("a.jpg"))
                try TestPictures.writeDNG(
                    width: 900, height: 600, raw: .green, embedded: .red, embeddedWidth: 450,
                    to: harness.folder.appending("b.dng"))
                try TestPictures.writeJPEG(width: 300, height: 200, color: .grey, to: harness.folder.appending("c.jpg"))
            }
            let (a, b, c) = (real(harness, "a.jpg"), real(harness, "b.dng"), real(harness, "c.jpg"))
            let viewer = try open(b, in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil })
            // The embedded JPEG first, unless the RAW was rendered already by then.
            let first = slot.badge
            #expect(first == .embedded || first == .raw(.nothing))
            #expect(viewer.imageView.pixelSize == NSSize(width: 900, height: 600))
            #expect(await waitUntil { slot.badge == .raw(.nothing) && !slot.isRendering })
            #expect(isGreen(shownColor(slot)), "\(String(describing: shownColor(slot)))")
            #expect(
                identified("textViewer.badge", in: viewer.view).first.map { ($0 as? NSTextField)?.stringValue }
                    == "RAW")
            // The files on either side are made ahead.
            #expect(await waitUntil { PictureLoader.shared.versions(of: c)?.renderTried == true })
            #expect(await waitUntil { PictureLoader.shared.versions(of: a)?.renderTried == true })

            try press("j", 38, in: tab)
            #expect(slot.badge == .embedded)
            #expect(isRed(shownColor(slot)), "\(String(describing: shownColor(slot)))")
            #expect(menuItem("Embedded JPEG", in: viewer)?.state == .on)
            try press("j", 38, in: tab)
            #expect(await waitUntil { slot.badge == .raw(.nothing) })

            // A picture that isn't a RAW: J doesn't apply, its item is dimmed and the key beeps.
            try arrow(right: true, in: tab)
            #expect(await waitUntil { viewer.path == c && slot.drawn != nil })
            #expect(slot.badge == nil)
            #expect(menuItem("Embedded JPEG", in: viewer)?.isEnabled == false)
            #expect(!viewer.runPictureCommand(.viewerRawPreview))
        }

        // RAW Only shows nothing until the RAW is rendered; Embedded JPEG Only never renders it until J asks.
        @Test func theRawSettingSaysWhatARawShows() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "d.dng") {
                try TestPictures.writeDNG(
                    width: 600, height: 400, raw: .green, embedded: .red, embeddedWidth: 300,
                    to: harness.folder.appending("d.dng"))
            }
            let d = real(harness, "d.dng")
            tab.activePane.changeOwnSettings { $0.rawFiles.show = .embeddedOnly }
            let viewer = try open(d, in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil })
            try await Task.sleep(for: .milliseconds(400))
            #expect(slot.badge == .embedded && !slot.isRendering)
            #expect(PictureLoader.shared.versions(of: d)?.renderTried == false)
            #expect(isRed(shownColor(slot)))
            #expect(viewer.runPictureCommand(.viewerRawPreview))
            #expect(await waitUntil { slot.badge == .raw(.nothing) })
            #expect(isGreen(shownColor(slot)))

            PictureLoader.shared.forget(d)
            tab.activePane.changeOwnSettings { $0.rawFiles.show = .rawOnly }
            await tab.closeViewer(in: tab.activePane)
            let again = try open(d, in: tab)
            #expect(await waitUntil { again.pictures.main.drawn != nil })
            #expect(again.pictures.main.badge == .raw(.nothing))
            #expect(PictureLoader.shared.versions(of: d)?.embedded == nil)
        }

        // A RAW macOS can't render shows its embedded JPEG, the badge saying "Not supported by macOS"; J is dimmed.
        @Test func aRawMacOSCantRenderShowsItsEmbeddedJPEG() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "e.dng") {
                try TestPictures.writeDNG(
                    width: 600, height: 400, raw: .green, embedded: .red, embeddedWidth: 300, make: "Unknown",
                    to: harness.folder.appending("e.dng"))
            }
            let viewer = try open(real(harness, "e.dng"), in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.badge == .unsupported }, "\(String(describing: slot.badge))")
            #expect(isRed(shownColor(slot)))
            #expect(
                identified("textViewer.badge", in: viewer.view).first.map { ($0 as? NSTextField)?.stringValue }
                    == "Not supported by macOS")
            #expect(!viewer.pictureCommandApplies(.viewerRawPreview))
        }

        // H, E and I turn the histogram, the warnings and the info on and off for the app; they show over a picture
        // and say what it holds.
        @Test func theToolsLettersShowTheHistogramWarningsAndInfo() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "p.jpg") {
                try TestPictures.writeJPEG(
                    width: 400, height: 200, color: .grey, blackColumns: 40, whiteColumns: 80,
                    to: harness.folder.appending("p.jpg"))
            }
            let viewer = try open(real(harness, "p.jpg"), in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil })
            let panel = slot.panel
            #expect(panel.histogram.isHidden && panel.info.isHidden && slot.imageView.marks == nil)
            // The bar shows the tools while a picture shows, each key in its tooltip.
            let histogramButton = try #require(
                identified("textViewer.tool.histogram", in: viewer.view).first as? NSButton)
            #expect(!histogramButton.isHidden && histogramButton.toolTip == "Histogram (H)")

            try press("h", 4, in: tab)
            #expect(tab.preferences.textViewerSettings.pictureTools.histogram)
            #expect(await waitUntil { !panel.histogram.isHidden && panel.histogram.histogram != nil })
            let histogram = try #require(panel.histogram.histogram)
            #expect(abs(histogram.blockedShare - 0.1) < 0.02 && abs(histogram.blownShare - 0.2) < 0.02)
            #expect(panel.histogram.captionText == histogram.clippedText)
            #expect(histogramButton.state == .on)

            try press("e", 14, in: tab)
            #expect(await waitUntil { slot.imageView.marks != nil })
            try press("e", 14, in: tab)
            #expect(await waitUntil { slot.imageView.marks == nil })

            try press("i", 34, in: tab)
            #expect(await waitUntil { !panel.info.isHidden })
            #expect(
                panel.info.shownLines == [
                    "p.jpg", "Canon EOS R5 · RF24-70mm F2.8 L IS USM", "1/250 s · f/8 · ISO 100 · 35 mm",
                    "May 1, 2026, 10:20 AM",
                ])
            try press("i", 34, in: tab)
            #expect(panel.info.isHidden)
            try press("h", 4, in: tab)
            #expect(panel.histogram.isHidden && !tab.preferences.textViewerSettings.pictureTools.histogram)
        }

        // Z: 100% at the middle and back to fit; R and ⇧R turn the picture on screen only.
        @Test func zZoomsTo100AndBackAndRTurnsThePicture() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "w.jpg") {
                try TestPictures.writeJPEG(
                    width: 3000, height: 1000, color: .blue, to: harness.folder.appending("w.jpg"))
            }
            let w = real(harness, "w.jpg")
            let before = try Data(contentsOf: URL(fileURLWithPath: w))
            let viewer = try open(w, in: tab)
            let picture = viewer.imageView
            #expect(await waitUntil { picture.image != nil })
            try #require(tab.window).layoutIfNeeded()
            #expect(picture.scale < 1)
            try press("z", 6, in: tab)
            #expect(picture.isActualSize)
            try press("z", 6, in: tab)
            #expect(picture.fits)

            try press("r", 15, in: tab)
            #expect(picture.rotation.quarters == 1)
            #expect(picture.documentView?.frame.size == NSSize(width: 1000, height: 3000))
            #expect(picture.fits)
            try press("R", 15, [.shift], in: tab)
            try press("R", 15, [.shift], in: tab)
            #expect(picture.rotation.quarters == 3)
            // Nothing is written.
            #expect(try Data(contentsOf: URL(fileURLWithPath: w)) == before)
            // ⌥→ moves a picture wider than the pane sideways; → would be the next file.
            try press("r", 15, in: tab)
            #expect(picture.rotation.quarters == 0)
            try press("z", 6, in: tab)
            #expect(picture.isLargerThanPane && !picture.isGliding)
            try arrow(right: true, .option, in: tab)
            #expect(picture.isGliding)
            try await Task.sleep(for: .milliseconds(200))
            #expect(viewer.path == w)
            // ⌥↓ moves it within as ⌥→ does, whatever its zoom; ⌥ with any arrow is the picture's.
            picture.stopGliding()
            #expect(!picture.isGliding)
            let down = String(try #require(UnicodeScalar(UInt16(NSDownArrowFunctionKey))))
            try press(down, 125, [.option, .function, .numericPad], in: tab)
            #expect(picture.isGliding)
            #expect(viewer.path == w)
        }

        // A picture smaller than the pane opens at 100%, the zoom Z would go to: Z enlarges it to fit the pane instead,
        // and Z again shows it as it opened, at 100%, so Z always changes what shows; the next picture opens fitted, as
        // pictures open, not at a 100% kept from a Z that only took the small one back to its own size.
        @Test func zOnAPictureSmallerThanThePaneEnlargesItToFit() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "b.jpg") {
                try TestPictures.writeJPEG(width: 400, height: 300, color: .blue, to: harness.folder.appending("a.jpg"))
                try TestPictures.writeJPEG(
                    width: 3000, height: 2000, color: .green, to: harness.folder.appending("b.jpg"))
            }
            let viewer = try open(real(harness, "a.jpg"), in: tab)
            let picture = viewer.imageView
            #expect(await waitUntil { picture.image != nil })
            try #require(tab.window).layoutIfNeeded()
            #expect(picture.isActualSize && picture.fit == .opening && picture.zoomTarget == 1)
            try press("z", 6, in: tab)
            #expect(picture.fits && picture.scale > 1)
            try press("z", 6, in: tab)
            #expect(picture.isActualSize && picture.fit == .opening)
            try arrow(right: true, in: tab)
            #expect(await waitUntil { viewer.path == real(harness, "b.jpg") && picture.image != nil })
            #expect(picture.fit == .opening && picture.scale < 1)

            // Z, Z, Z: fitted, enlarged, is how the next opens.
            try arrow(right: false, in: tab)
            #expect(await waitUntil { viewer.path == real(harness, "a.jpg") && picture.image != nil })
            #expect(picture.isActualSize && picture.fit == .opening)
            for _ in 0..<3 { try press("z", 6, in: tab) }
            #expect(picture.fits && picture.scale > 1)
            try arrow(right: true, in: tab)
            #expect(await waitUntil { viewer.path == real(harness, "b.jpg") && picture.image != nil })
            #expect(picture.fits && picture.scale < 1)
        }

        // C: the picture shown stays on the left as the select; ← → step the candidate on the right, the selection the
        // two, the candidate leading; zoom, place and rotation move together; Esc ends it, the candidate alone.
        @Test func compareKeepsTheSelectAndStepsTheCandidate() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "4.jpg") {
                try "notes\n".write(to: harness.folder.appending("0.txt"), atomically: true, encoding: .utf8)
                for (index, color) in [TestPictures.Color.red, .green, .blue, .grey].enumerated() {
                    try TestPictures.writeJPEG(
                        width: 1600, height: 1200, color: color, to: harness.folder.appending("\(index + 1).jpg"))
                }
            }
            let one = real(harness, "1.jpg")
            let viewer = try open(one, in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try #require(tab.window).layoutIfNeeded()
            #expect(viewer.pictureCommandApplies(.viewerCompare))
            try press("c", 8, in: tab)
            #expect(viewer.isComparing)
            #expect(viewer.comparePath == real(harness, "2.jpg"))
            // The selection is the select and the candidate, the candidate leading.
            #expect(tab.activePane.content.selection.paths == [one, real(harness, "2.jpg")])
            #expect(tab.activePane.content.selection.leadPath == real(harness, "2.jpg"))
            let candidate = viewer.pictures.candidate
            #expect(await waitUntil { candidate.drawn != nil })
            #expect(!candidate.panel.isHidden && candidate.panel.caption.stringValue == "Candidate: 2.jpg")
            #expect(viewer.pictures.main.panel.caption.stringValue == "Select: 1.jpg")
            // The bar names the candidate, which the arrows step, with its place among the folder's items.
            func barSays(_ id: String) -> String? {
                (identified("textViewer.\(id)", in: viewer.view).first as? NSTextField)?.stringValue
            }
            #expect(barSays("name") == "2.jpg")
            let items = tab.viewerStrip(of: tab.activePane).items
            let place = try #require(items.firstIndex(of: real(harness, "2.jpg")))
            #expect(barSays("position") == "\(place + 1) of \(items.count)")

            // → steps the candidate through the pictures, past the text file, and stops at the last; ← back, past the
            // select, stops at the first.
            try arrow(right: true, in: tab)
            #expect(await waitUntil { viewer.comparePath == real(harness, "3.jpg") })
            try arrow(right: true, in: tab)
            #expect(await waitUntil { viewer.comparePath == real(harness, "4.jpg") })
            try arrow(right: true, in: tab)
            #expect(viewer.comparePath == real(harness, "4.jpg"))
            try arrow(right: false, in: tab)
            try arrow(right: false, in: tab)
            #expect(await waitUntil { viewer.comparePath == real(harness, "2.jpg") }, "\(viewer.comparePath ?? "")")
            try arrow(right: false, in: tab)
            #expect(viewer.comparePath == real(harness, "2.jpg"))
            #expect(viewer.path == one)
            #expect(await waitUntil { candidate.drawn != nil })

            // Zoom, place and rotation move together.
            try press("z", 6, in: tab)
            #expect(viewer.imageView.isActualSize && candidate.imageView.isActualSize)
            try press("r", 15, in: tab)
            #expect(candidate.imageView.rotation.quarters == 1)
            // Moved as the navigator moves it, by the person: the candidate goes the same way.
            viewer.imageView.move(middle: CGPoint(x: 0.25, y: 0.75))
            let middle = candidate.imageView.place.middle
            #expect(abs(middle.x - viewer.imageView.place.middle.x) < 0.02)
            #expect(abs(middle.y - viewer.imageView.place.middle.y) < 0.02)

            // Esc ends it, the two still selected (the owner, 2026-12-04), so the Viewer shows the two together, the
            // candidate leading; C compares them again.
            try press("\u{1b}", 53, in: tab)
            #expect(!viewer.isComparing && candidate.panel.isHidden)
            #expect(tab.activePane.content.selection.paths == [one, real(harness, "2.jpg")])
            #expect(
                await waitUntil {
                    tab.activePane.viewer === viewer && viewer.showsSeveral
                        && viewer.pictures.pathsShown == [one, real(harness, "2.jpg")]
                })
            try press("c", 8, in: tab)
            #expect(await waitUntil { viewer.isComparing && !viewer.showsSeveral })
            try press("c", 8, in: tab)
            #expect(await waitUntil { !viewer.isComparing && viewer.showsSeveral })
        }

        // Stepping Compare's candidate, and beginning Compare, keep the select's turn, zoom and place: the candidate
        // opens as the select shows, and the select doesn't take the new candidate's upright fit.
        @Test func steppingTheCandidateKeepsTheSelectsTurnZoomAndPlace() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "4.jpg") {
                for (index, color) in [TestPictures.Color.red, .green, .blue, .grey].enumerated() {
                    try TestPictures.writeJPEG(
                        width: 1600, height: 1200, color: color, to: harness.folder.appending("\(index + 1).jpg"))
                }
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let (main, candidate) = (viewer.pictures.main, viewer.pictures.candidate)
            #expect(await waitUntil { main.drawn != nil })
            try #require(tab.window).layoutIfNeeded()
            func candidateShows(_ name: String) async -> Bool {
                await waitUntil {
                    candidate.path == real(harness, name) && candidate.drawn != nil
                        && candidate.imageView.pixelSize != .zero
                }
            }
            // Turned before Compare begins: the select stays turned, and the candidate opens so.
            try press("r", 15, in: tab)
            #expect(main.imageView.rotation.quarters == 1)
            try press("c", 8, in: tab)
            #expect(await candidateShows("2.jpg"))
            #expect(main.imageView.rotation.quarters == 1, "\(main.imageView.rotation.quarters)")
            #expect(candidate.imageView.rotation.quarters == 1)

            try press("r", 15, in: tab)
            #expect(main.imageView.rotation.quarters == 2 && candidate.imageView.rotation.quarters == 2)
            try arrow(right: true, in: tab)
            #expect(await candidateShows("3.jpg"))
            #expect(main.imageView.rotation.quarters == 2, "\(main.imageView.rotation.quarters)")
            #expect(candidate.imageView.rotation.quarters == 2)

            // Zoomed to 100% and moved: the next candidate opens there, and the select stays.
            try press("z", 6, in: tab)
            #expect(main.imageView.isActualSize)
            main.imageView.show(place: (1, CGPoint(x: 0.3, y: 0.7)))
            let place = main.imageView.place.middle
            try arrow(right: true, in: tab)
            #expect(await candidateShows("4.jpg"))
            #expect(main.imageView.isActualSize, "\(main.imageView.scale)")
            #expect(abs(main.imageView.place.middle.x - place.x) < 0.01)
            #expect(abs(main.imageView.place.middle.y - place.y) < 0.01)
            #expect(candidate.imageView.isActualSize)
            #expect(abs(candidate.imageView.place.middle.x - place.x) < 0.02)
            #expect(abs(candidate.imageView.place.middle.y - place.y) < 0.02)
            #expect(main.imageView.rotation.quarters == 2 && candidate.imageView.rotation.quarters == 2)
        }

        // Compare with two pictures: the candidate is the only other one, so → and ← beep and leave it, rather than
        // show the select on both sides, where the tag keys and Move to Trash would act on the picture kept.
        @Test func compareWithTwoPicturesKeepsTheOnlyCandidate() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "t.txt") {
                try TestPictures.writeJPEG(width: 400, height: 300, color: .red, to: harness.folder.appending("1.jpg"))
                try TestPictures.writeJPEG(width: 400, height: 300, color: .blue, to: harness.folder.appending("2.jpg"))
                try "notes\n".write(to: harness.folder.appending("t.txt"), atomically: true, encoding: .utf8)
            }
            let (one, two) = (real(harness, "1.jpg"), real(harness, "2.jpg"))
            let viewer = try open(one, in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try press("c", 8, in: tab)
            #expect(viewer.comparePath == two)
            for right in [true, false, true] {
                try arrow(right: right, in: tab)
                #expect(viewer.comparePath == two && viewer.path == one)
                #expect(viewer.targetPath == two)
                #expect(tab.activePane.content.selection.paths == [one, two])
                #expect(tab.activePane.content.selection.leadPath == two)
            }
        }

        // S makes the candidate the select and the picture after it the candidate, the old select leaving Compare;
        // ⇧S swaps the two. The selection is the two, the candidate leading, and the turn, zoom and place go on as they
        // were. With no picture after the candidate, S stops and nothing moves.
        @Test func makeSelectAndSwapMoveComparesPictures() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "4.jpg") {
                for (index, color) in [TestPictures.Color.red, .green, .blue, .grey].enumerated() {
                    try TestPictures.writeJPEG(
                        width: 1600, height: 1200, color: color, to: harness.folder.appending("\(index + 1).jpg"))
                }
            }
            let name = { (path: String?) in path.map { ($0 as NSString).lastPathComponent } ?? "" }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let (main, candidate) = (viewer.pictures.main, viewer.pictures.candidate)
            #expect(await waitUntil { main.drawn != nil })
            try #require(tab.window).layoutIfNeeded()
            // Outside Compare they don't apply, and beep.
            #expect(!viewer.pictureCommandApplies(.viewerMakeSelect))
            #expect(!viewer.pictureCommandApplies(.viewerSwapCompare))
            try press("s", 1, in: tab)
            #expect(viewer.path == real(harness, "1.jpg") && !viewer.isComparing)

            try press("c", 8, in: tab)
            #expect(await waitUntil { candidate.drawn != nil })
            #expect(viewer.pictureCommandApplies(.viewerMakeSelect) && viewer.pictureCommandApplies(.viewerSwapCompare))
            // Turned and zoomed in on a place before the move.
            try press("r", 15, in: tab)
            try press("z", 6, in: tab)
            main.imageView.show(place: (1, CGPoint(x: 0.3, y: 0.6)))
            let place = main.imageView.place.middle

            try press("s", 1, in: tab)
            #expect(viewer.isComparing)
            #expect(name(viewer.path) == "2.jpg" && name(viewer.comparePath) == "3.jpg")
            #expect(tab.activePane.content.selection.paths == [real(harness, "2.jpg"), real(harness, "3.jpg")])
            #expect(tab.activePane.content.selection.leadPath == real(harness, "3.jpg"))
            #expect(await waitUntil { main.drawn != nil && candidate.drawn != nil && main.path == viewer.path })
            #expect(main.panel.caption.stringValue == "Select: 2.jpg")
            #expect(candidate.panel.caption.stringValue == "Candidate: 3.jpg")
            #expect(main.imageView.rotation.quarters == 1 && candidate.imageView.rotation.quarters == 1)
            #expect(main.imageView.isActualSize && candidate.imageView.isActualSize)
            #expect(abs(main.imageView.place.middle.x - place.x) < 0.02, "\(main.imageView.place.middle)")
            #expect(abs(main.imageView.place.middle.y - place.y) < 0.02, "\(main.imageView.place.middle)")
            #expect(abs(candidate.imageView.place.middle.x - place.x) < 0.02)

            // ⇧S: the two change round.
            try press("S", 1, [.shift], in: tab)
            #expect(name(viewer.path) == "3.jpg" && name(viewer.comparePath) == "2.jpg")
            #expect(tab.activePane.content.selection.paths == [real(harness, "2.jpg"), real(harness, "3.jpg")])
            #expect(tab.activePane.content.selection.leadPath == real(harness, "2.jpg"))
            #expect(await waitUntil { main.path == viewer.path && main.drawn != nil && candidate.drawn != nil })
            #expect(main.imageView.rotation.quarters == 1 && candidate.imageView.rotation.quarters == 1)

            // The candidate stepped to the last picture: S stops there, as → does, the two left as they are, and its
            // button and right-click item are dimmed, as Next Item's are at the last file; ⇧S makes the last the
            // select.
            // The bar's button, out of the bar by default and so hidden, takes its state all the same.
            let header = try #require(identified("textViewer.header", in: viewer.view).first)
            let button = try #require(
                header.subviews.first { $0.accessibilityIdentifier() == "textViewer.item.makeSelect" } as? NSButton)
            func makeSelectItem() -> NSMenuItem? {
                let panel = viewer.pictures.candidate.panel
                let point = panel.convert(NSPoint(x: panel.bounds.midX, y: panel.bounds.midY), to: nil)
                return viewer.fileContextMenu(at: point)?.items.first { $0.title == "Make Select" }
            }
            #expect(button.isEnabled && makeSelectItem()?.isEnabled == true)
            try arrow(right: true, in: tab)
            #expect(await waitUntil { name(viewer.comparePath) == "4.jpg" })
            #expect(
                !viewer.pictureCommandApplies(.viewerMakeSelect) && viewer.pictureCommandApplies(.viewerSwapCompare))
            #expect(await waitUntil { !button.isEnabled })
            #expect(makeSelectItem()?.isEnabled == false)
            try press("s", 1, in: tab)
            #expect(viewer.isComparing && name(viewer.path) == "3.jpg" && name(viewer.comparePath) == "4.jpg")
            #expect(tab.activePane.content.selection.paths == [real(harness, "3.jpg"), real(harness, "4.jpg")])
            try press("S", 1, [.shift], in: tab)
            #expect(viewer.isComparing && name(viewer.path) == "4.jpg" && name(viewer.comparePath) == "3.jpg")
            // After the candidate only the select: still nowhere to go. ← to the picture before, and it can again.
            #expect(await waitUntil { !button.isEnabled })
            try arrow(right: false, in: tab)
            #expect(await waitUntil { name(viewer.comparePath) == "2.jpg" })
            #expect(await waitUntil { button.isEnabled })
            #expect(viewer.pictureCommandApplies(.viewerMakeSelect))

            // No file is a step of Back: the history is the folder's.
            #expect(tab.activePane.navigationHistory.current.map { samePath($0, real(harness, "4.jpg")) } != true)
        }

        // A link made the select by S: its original, found as the file is read, goes on as the select, Compare kept.
        @Test func makeSelectOnALinkKeepsCompare() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "4.jpg") {
                let originals = harness.folder.url.appendingPathComponent("Originals")
                try FileManager.default.createDirectory(at: originals, withIntermediateDirectories: true)
                for (index, name) in ["1.jpg", "2.jpg", "Originals/o.jpg", "4.jpg"].enumerated() {
                    try TestPictures.writeJPEG(
                        width: 800, height: 600, color: [TestPictures.Color.red, .green, .blue, .grey][index],
                        to: harness.folder.appending(name))
                }
                try FileManager.default.createSymbolicLink(
                    atPath: harness.folder.appending("3.jpg").path,
                    withDestinationPath: originals.appendingPathComponent("o.jpg").path)
            }
            let name = { (path: String?) in path.map { ($0 as NSString).lastPathComponent } ?? "" }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let (main, candidate) = (viewer.pictures.main, viewer.pictures.candidate)
            #expect(await waitUntil { main.drawn != nil })
            try #require(tab.window).layoutIfNeeded()
            try press("c", 8, in: tab)
            #expect(await waitUntil { candidate.drawn != nil })
            try press("s", 1, in: tab)
            #expect(await waitUntil { name(viewer.comparePath) == "3.jpg" && candidate.drawn != nil })
            try press("s", 1, in: tab)
            #expect(await waitUntil { name(main.path) == "o.jpg" && main.drawn != nil })
            #expect(viewer.isComparing && name(viewer.comparePath) == "4.jpg")
        }

        // With Sync Pictures off the keys act on the lead, Compare's candidate: Z, and Zoom In, Actual Size and Zoom to
        // Fit too, the select left as it is. The next candidate keeps the zoom of the one before, as a step alone does;
        // Compare begun over a select zoomed in opens the candidate fitted, as a file opens alone.
        @Test func withSyncOffCompareZoomsAndOpensTheCandidateAlone() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "3.jpg") {
                for name in ["1.jpg", "2.jpg", "3.jpg"] {
                    try TestPictures.writeJPEG(
                        width: 3000, height: 2000, color: .blue, to: harness.folder.appending(name))
                }
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let (main, candidate) = (viewer.pictures.main, viewer.pictures.candidate)
            #expect(await waitUntil { main.drawn != nil })
            try #require(tab.window).layoutIfNeeded()
            try press("c", 8, in: tab)
            #expect(await waitUntil { viewer.isComparing && candidate.drawn != nil })
            try press("l", 37, in: tab)
            #expect(!viewer.settings.pictureTools.sync)
            #expect(viewer.zoom(.actualSize))
            #expect(candidate.imageView.isActualSize && main.imageView.fit != .none)
            #expect(viewer.zoom(.fit))
            #expect(candidate.imageView.fit != .none && main.imageView.fit != .none)
            #expect(viewer.zoom(.zoomIn))
            #expect(candidate.imageView.fit == .none && main.imageView.fit != .none)
            #expect(viewer.zoom(.actualSize) && candidate.imageView.isActualSize)
            // The next candidate at the zoom of the one before, stepped to before it was drawn too; the select still
            // fitted.
            try arrow(right: true, in: tab)
            #expect(await waitUntil { viewer.comparePath == real(harness, "3.jpg") && candidate.drawn != nil })
            #expect(candidate.imageView.isActualSize && main.imageView.fit != .none)
            try arrow(right: false, in: tab)
            try arrow(right: true, in: tab)
            #expect(await waitUntil { viewer.comparePath == real(harness, "3.jpg") && candidate.drawn != nil })
            #expect(candidate.imageView.isActualSize, "the zoom kept through a step made before the picture came")

            // The select alone, zoomed in; Compare begun opens the candidate fitted.
            try press("c", 8, in: tab)
            #expect(await waitUntil { !viewer.isComparing })
            tab.activePane.content.select(paths: [real(harness, "1.jpg")])
            #expect(
                await waitUntil { !viewer.showsSeveral && main.drawn != nil && main.path == real(harness, "1.jpg") })
            try press("z", 6, in: tab)
            #expect(main.imageView.isActualSize)
            try press("c", 8, in: tab)
            #expect(await waitUntil { viewer.isComparing && candidate.drawn != nil })
            #expect(candidate.imageView.fit != .none && main.imageView.isActualSize)
            try press("l", 37, in: tab)
        }

        // Compare ended, the two still selected show together, each fitted to its place, and the status bar's zoom says
        // the lead's new scale, not the one it had in Compare; the lead alone again fits the whole viewer, and the zoom
        // said follows again.
        @Test func theZoomSaidFollowsAPictureFittedAgainAfterCompare() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "2.jpg") {
                for name in ["1.jpg", "2.jpg"] {
                    try TestPictures.writeJPEG(
                        width: 4000, height: 3000, color: .blue, to: harness.folder.appending(name))
                }
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            let window = try #require(tab.window)
            window.layoutIfNeeded()
            try press("c", 8, in: tab)
            #expect(await waitUntil { viewer.isComparing && viewer.pictures.candidate.drawn != nil })
            window.layoutIfNeeded()
            let half = viewer.imageView.scale
            try press("\u{1b}", 53, in: tab)
            #expect(!viewer.isComparing)
            let lead = try #require(
                await waitUntil { viewer.showsSeveral && viewer.pictures.leadSlot?.drawn != nil }
                    ? viewer.pictures.leadSlot : nil)
            window.layoutIfNeeded()
            let together = "\(Int((lead.imageView.scale * 100).rounded()))%"
            #expect(await waitUntil { viewer.lastStatus?.contains(together) == true }, "\(viewer.lastStatus ?? "")")

            // The lead alone fits the whole viewer: larger than either half was.
            tab.activePane.content.select(paths: [real(harness, "2.jpg")])
            #expect(await waitUntil { !viewer.showsSeveral && viewer.pictures.main.drawn != nil })
            window.layoutIfNeeded()
            #expect(viewer.imageView.scale > half * 1.2)
            let alone = "\(Int((viewer.imageView.scale * 100).rounded()))%"
            #expect(await waitUntil { viewer.lastStatus?.contains(alone) == true }, "\(viewer.lastStatus ?? "")")
        }

        // With two pictures, Make Select has no other to step to: it stops, Compare kept. Swap changes the two round.
        @Test func makeSelectWithTwoPicturesStops() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "2.jpg") {
                try TestPictures.writeJPEG(width: 400, height: 300, color: .red, to: harness.folder.appending("1.jpg"))
                try TestPictures.writeJPEG(width: 400, height: 300, color: .blue, to: harness.folder.appending("2.jpg"))
            }
            let (one, two) = (real(harness, "1.jpg"), real(harness, "2.jpg"))
            let viewer = try open(one, in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try press("c", 8, in: tab)
            try press("S", 1, [.shift], in: tab)
            #expect(viewer.isComparing && viewer.path == two && viewer.comparePath == one)
            try press("s", 1, in: tab)
            #expect(viewer.isComparing && viewer.path == two && viewer.comparePath == one)
            #expect(tab.activePane.content.selection.paths == [one, two])
        }

        // A right-click in Compare has Make Select on the candidate and Swap on either picture, with their keys.
        @Test func compareRightClickHasMakeSelectAndSwap() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "3.jpg") {
                for (index, color) in [TestPictures.Color.red, .green, .blue].enumerated() {
                    try TestPictures.writeJPEG(
                        width: 400, height: 300, color: color, to: harness.folder.appending("\(index + 1).jpg"))
                }
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try press("c", 8, in: tab)
            try #require(tab.window).layoutIfNeeded()
            func titles(over panel: NSView) -> [NSMenuItem] {
                let point = panel.convert(NSPoint(x: panel.bounds.midX, y: panel.bounds.midY), to: nil)
                return viewer.fileContextMenu(at: point)?.items.filter { !$0.isSeparatorItem } ?? []
            }
            let overCandidate = titles(over: viewer.pictures.candidate.panel)
            let make = try #require(overCandidate.first { $0.title == "Make Select" })
            #expect(make.keyEquivalent == "s" && make.keyEquivalentModifierMask == [])
            let swap = try #require(overCandidate.first { $0.title == "Swap Select and Candidate" })
            #expect(swap.keyEquivalent.lowercased() == "s" && swap.keyEquivalentModifierMask.contains(.shift))
            // Above the file's own items.
            let titlesOnly = overCandidate.map(\.title)
            if let firstFileItem = titlesOnly.firstIndex(of: "Open With") ?? titlesOnly.firstIndex(of: "Open") {
                #expect(try #require(titlesOnly.firstIndex(of: "Make Select")) < firstFileItem)
            }
            let overSelect = titles(over: viewer.pictures.main.panel).map(\.title)
            #expect(!overSelect.contains("Make Select") && overSelect.contains("Swap Select and Candidate"))
            // Chosen, Make Select acts as S does.
            let item = try #require(overCandidate.first { $0.title == "Make Select" })
            _ = item.target?.perform(item.action)
            #expect(viewer.path == real(harness, "2.jpg") && viewer.comparePath == real(harness, "3.jpg"))
            // Outside Compare the right-click has neither.
            try press("\u{1b}", 53, in: tab)
            let outside = titles(over: viewer.pictures.main.panel).map(\.title)
            #expect(!outside.contains("Make Select") && !outside.contains("Swap Select and Candidate"))
        }

        // Over Neutral Grey and Black the viewer's bar, its filmstrip and find bar, and the pane's status bar take the
        // dark look, so a picture isn't framed by light bars; over Window, and for text, the theme's. In full screen a
        // picture has them dark whatever the background.
        @Test func theBarsAreDarkOverGreyAndBlack() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "t.txt") {
                try TestPictures.writeJPEG(width: 400, height: 300, color: .blue, to: harness.folder.appending("p.jpg"))
                try "abc\n".write(to: harness.folder.appending("t.txt"), atomically: true, encoding: .utf8)
            }
            let pane = tab.activePane
            let viewer = try open(real(harness, "p.jpg"), in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            let status = pane.content.contentShell.pathBarRow
            func dark() -> Bool {
                viewer.filmstrip.appearance?.name == .darkAqua && viewer.findBar.appearance?.name == .darkAqua
                    && status.appearance?.name == .darkAqua
            }
            func theThemes() -> Bool {
                viewer.filmstrip.appearance == nil && viewer.findBar.appearance == nil && status.appearance == nil
            }
            #expect(!viewer.chromeIsDark && theThemes())
            viewer.pictureBackground = .black
            #expect(viewer.chromeIsDark && dark())
            viewer.pictureBackground = .neutralGrey
            #expect(dark())
            // Text keeps the theme's look, whatever the background; a picture again has them dark. Each selected, as the
            // Viewer view shows a file: shown behind the selection's back, the folder read again (the files just
            // written, heard of late) would show the selection again.
            pane.content.select(paths: [real(harness, "t.txt")])
            #expect(await waitUntil { viewer.isText })
            #expect(!viewer.chromeIsDark && theThemes())
            pane.content.select(paths: [real(harness, "p.jpg")])
            #expect(await waitUntil { viewer.chromeIsDark && dark() })
            viewer.pictureBackground = .window
            #expect(theThemes())
            // In full screen, dark over Window too.
            viewer.isInFullScreen = { _ in true }
            viewer.updateChromeLook()
            #expect(dark())
            viewer.isInFullScreen = { _ in false }
            viewer.updateChromeLook()
            #expect(theThemes())
            // Closed over Black: the status bar has the theme's look back.
            viewer.pictureBackground = .black
            #expect(dark())
            #expect(await tab.closeViewer(in: pane))
            #expect(status.appearance == nil)
        }

        // Z has no hold: a press held past the key's repeat delay toggles as a tap does, and stays. A click zooms at the
        // point clicked; where the picture rests zoomed is the place Z then zooms to, which the pane keeps, the next
        // picture too; Compare's candidate follows the select there.
        @Test func zZoomsWhereThePaneLastZoomedAndHasNoHold() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "q.jpg") {
                for name in ["p.jpg", "q.jpg"] {
                    try TestPictures.writeJPEG(
                        width: 3000, height: 2000, color: .blue, to: harness.folder.appending(name))
                }
            }
            let viewer = try open(real(harness, "p.jpg"), in: tab)
            let image = viewer.imageView
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            let window = try #require(tab.window)
            window.layoutIfNeeded()
            // A long press: zoomed, and it stays.
            window.sendEvent(try zKey(.keyDown, at: 100, in: window))
            tab.viewerKeyUp(try zKey(.keyUp, at: 100 + NSEvent.keyRepeatDelay + 0.3, in: window))
            #expect(image.isActualSize && abs(image.place.middle.x - 0.5) < 0.02)
            try press("z", 6, in: tab)
            #expect(image.fit != .none)
            // A click at the left zooms nothing; a double-click there zooms there, and once it rests, the pane keeps
            // the place.
            let canvas = try #require(image.documentView)
            let left = try onPicture(image, x: 0.2)
            func mouse(_ type: NSEvent.EventType, count: Int) throws -> NSEvent {
                try #require(
                    NSEvent.mouseEvent(
                        with: type, location: left, modifierFlags: [], timestamp: 0,
                        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: count, pressure: 1)
                )
            }
            canvas.mouseDown(with: try mouse(.leftMouseDown, count: 1))
            canvas.mouseUp(with: try mouse(.leftMouseUp, count: 1))
            #expect(image.fit != .none)
            canvas.mouseDown(with: try mouse(.leftMouseDown, count: 2))
            canvas.mouseUp(with: try mouse(.leftMouseUp, count: 2))
            #expect(image.isActualSize && image.place.middle.x < 0.4)
            #expect(await waitUntil { (tab.activePane.viewerLastPlace?.x ?? 1) < 0.4 })
            // Z fits, and Z zooms at that place again.
            try press("z", 6, in: tab)
            #expect(image.fit != .none)
            try press("z", 6, in: tab)
            #expect(image.isActualSize && image.place.middle.x < 0.4)
            // ⌃Z too, after a fit.
            try press("z", 6, in: tab)
            try press("z", 6, .control, in: tab)
            #expect(image.isActualSize && image.place.middle.x < 0.4)
            try press("z", 6, .control, in: tab)
            #expect(image.fit != .none)
            // Compare: the select leads at the place, the candidate linked.
            try press("c", 8, in: tab)
            let pictures = viewer.pictures
            #expect(await waitUntil { viewer.isComparing && pictures.candidate.drawn != nil })
            try press("z", 6, in: tab)
            #expect(pictures.main.imageView.isActualSize && pictures.main.imageView.place.middle.x < 0.4)
            #expect(pictures.candidate.imageView.isActualSize && pictures.candidate.imageView.place.middle.x < 0.4)
        }

        /// A key event for Z, down or up, at `time`.
        private func zKey(_ type: NSEvent.EventType, at time: TimeInterval, in window: NSWindow) throws -> NSEvent {
            try #require(
                NSEvent.keyEvent(
                    with: type, location: .zero, modifierFlags: [], timestamp: time,
                    windowNumber: window.windowNumber, context: nil, characters: "z",
                    charactersIgnoringModifiers: "z", isARepeat: false, keyCode: 6))
        }

        /// The pointer moved to `point` in the window, over the viewer, as its root view is told.
        private func movePointer(to point: NSPoint, over viewer: TextViewerController, in window: NSWindow) throws {
            viewer.pictures.pointer = { point }
            let event = try #require(
                NSEvent.mouseEvent(
                    with: .mouseMoved, location: point, modifierFlags: [], timestamp: 0,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0))
            viewer.view.mouseMoved(with: event)
        }

        /// Where a share of the picture `image` shows, fitted, in the window.
        private func onPicture(_ image: ViewerImageView, x: CGFloat, y: CGFloat = 0.5) throws -> NSPoint {
            let canvas = try #require(image.documentView)
            let fitted = canvas.convert(canvas.bounds, to: nil)
            return NSPoint(x: fitted.minX + fitted.width * x, y: fitted.minY + fitted.height * y)
        }

        // MARK: The pointer tools

        /// A PNG `width` by `height` pixels, its left half red and its right half blue, kept without loss.
        private func writeHalves(width: Int, height: Int, to url: URL) throws {
            let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
            let context = try #require(
                CGContext(
                    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width / 2, height: height))
            context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
            context.fill(CGRect(x: width / 2, y: 0, width: width - width / 2, height: height))
            let image = try #require(context.makeImage())
            let destination = try #require(
                CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(destination, image, nil)
            #expect(CGImageDestinationFinalize(destination))
        }

        /// `count` clicks in a row on `view` at `point`, in the window, the last with that count, `flags` held.
        private func click(
            _ view: NSView, at point: NSPoint, count: Int = 1, _ flags: NSEvent.ModifierFlags = [], in window: NSWindow
        ) throws {
            for number in 1...count {
                view.mouseDown(
                    with: try #require(
                        MouseEvents.event(.leftMouseDown, at: point, in: window, clickCount: number, modifiers: flags)))
                view.mouseUp(
                    with: try #require(
                        MouseEvents.event(.leftMouseUp, at: point, in: window, clickCount: number, modifiers: flags)))
            }
        }

        /// A drag on `view` from `start` to `end`, in the window, through the middle of the two.
        private func drag(_ view: NSView, from start: NSPoint, to end: NSPoint, in window: NSWindow) throws {
            let middle = NSPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
            view.mouseDown(with: try #require(MouseEvents.event(.leftMouseDown, at: start, in: window)))
            view.mouseDragged(with: try #require(MouseEvents.event(.leftMouseDragged, at: middle, in: window)))
            view.mouseDragged(with: try #require(MouseEvents.event(.leftMouseDragged, at: end, in: window)))
            view.mouseUp(with: try #require(MouseEvents.event(.leftMouseUp, at: end, in: window)))
        }

        /// Where a share of the picture `image` shows, fitted, in the window, its share down from the picture's top.
        private func onPicture(_ image: ViewerImageView, x: CGFloat, down: CGFloat) throws -> NSPoint {
            try onPicture(image, x: x, y: 1 - down)
        }

        /// The color of the PNG `data` at pixel `x`, `y` from its top left, as its colour profile shows it in sRGB: red,
        /// blue or neither.
        private func color(of data: Data, x: Int, y: Int) throws -> String {
            let image = try #require(
                CGImageSourceCreateWithData(data as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
            )
            let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
            var pixel = [UInt8](repeating: 0, count: 4)
            let drawn = try pixel.withUnsafeMutableBytes { bytes in
                let context = try #require(
                    CGContext(
                        data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.interpolationQuality = .none
                // The pixel wanted at the context's one pixel: Core Graphics' y runs up from the foot.
                context.draw(
                    image,
                    in: CGRect(x: -x, y: y - image.height + 1, width: image.width, height: image.height))
                return true
            }
            #expect(drawn)
            if pixel[0] > 230 && pixel[2] < 25 { return "red" }
            if pixel[2] > 230 && pixel[0] < 25 { return "blue" }
            return "neither \(pixel)"
        }

        // A click on a picture zooms nothing; a double-click zooms to the zoom last chosen and back, ⇧ to 100% and
        // back (the owner, 2026-12-06). The Zoom tool zooms with a click, a double-click counting once, ⇧ to 100%;
        // off again, a click zooms nothing.
        @Test func aDoubleClickZoomsAndTheZoomToolZoomsWithAClick() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "p.jpg") {
                try TestPictures.writeJPEG(
                    width: 3000, height: 2000, color: .blue, to: harness.folder.appending("p.jpg"))
            }
            let viewer = try open(real(harness, "p.jpg"), in: tab)
            let image = viewer.imageView
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            let window = try #require(tab.window)
            window.layoutIfNeeded()
            let canvas = try #require(image.documentView)
            func middle() -> NSPoint { image.convert(NSPoint(x: image.bounds.midX, y: image.bounds.midY), to: nil) }
            try click(canvas, at: middle(), in: window)
            #expect(image.fit != .none)
            // A zoom chosen above the picture fitted, which a double-click zooms to; ⇧ goes to 100% instead.
            let chosen = (image.scale * 1.6 * 100).rounded() / 100
            #expect(chosen < 0.9)
            image.zoom(to: chosen)
            image.fitToPane()
            try click(canvas, at: middle(), count: 2, in: window)
            #expect(abs(image.scale - chosen) < 0.001 && image.fit == .none)
            try click(canvas, at: middle(), count: 2, in: window)
            #expect(image.fit != .none)
            try click(canvas, at: middle(), count: 2, .shift, in: window)
            #expect(image.isActualSize)
            try click(canvas, at: middle(), count: 2, .shift, in: window)
            #expect(image.fit != .none)
            // 100% by ⇧ is the zoom chosen now, as ⌃Z's is: a zoom by hand puts the one chosen before back.
            image.zoom(to: chosen)
            image.fitToPane()
            // The Zoom tool: a click zooms, a click fits, a double-click zooms once, ⇧ to 100% and back.
            #expect(viewer.runPictureCommand(.viewerZoomTool))
            #expect(image.pointerTool == .zoom && viewer.settings.pictureTools.pointer == .zoom)
            try click(canvas, at: middle(), in: window)
            #expect(abs(image.scale - chosen) < 0.001)
            try click(canvas, at: middle(), in: window)
            #expect(image.fit != .none)
            try click(canvas, at: middle(), count: 2, in: window)
            #expect(abs(image.scale - chosen) < 0.001 && image.fit == .none)
            try click(canvas, at: middle(), .shift, in: window)
            #expect(image.isActualSize)
            try click(canvas, at: middle(), .shift, in: window)
            #expect(image.fit != .none)
            // Off: a click zooms nothing again, a double-click still does.
            #expect(viewer.runPictureCommand(.viewerZoomTool))
            #expect(image.pointerTool == PointerTool.none && viewer.settings.pictureTools.pointer == PointerTool.none)
            try click(canvas, at: middle(), in: window)
            #expect(image.fit != .none)
            try click(canvas, at: middle(), count: 2, in: window)
            #expect(image.isActualSize)
        }

        // The Zoom tool's pointer says what a click does: on a picture smaller than the pane, shown as it opens, a click
        // enlarges it to fit, then shrinks it back; on a large one fitted, a click zooms in, then fits.
        @Test func theZoomToolsPointerSaysWhichWayAClickZooms() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "s.jpg") {
                try TestPictures.writeJPEG(
                    width: 3000, height: 2000, color: .blue, to: harness.folder.appending("l.jpg"))
                try TestPictures.writeJPEG(width: 160, height: 100, color: .red, to: harness.folder.appending("s.jpg"))
            }
            let viewer = try open(real(harness, "s.jpg"), in: tab)
            let image = viewer.imageView
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            let window = try #require(tab.window)
            window.layoutIfNeeded()
            // With no tool the pointer is the open hand, fitted or not (the owner, 2026-12-06), over the picture alone;
            // with Select Area it is the area's, and with Live Text none of the picture's, VisionKit's I-beam over its text
            // having no hand under it.
            #expect(image.cursor === NSCursor.openHand)
            #expect(viewer.runPictureCommand(.viewerSelectArea))
            #expect(image.cursor == nil)
            if PictureTextReader.isSupported {
                #expect(viewer.runPictureCommand(.viewerLiveText))
                #expect(image.cursor == nil && image.pointerPlaces.isEmpty)
            }
            #expect(viewer.runPictureCommand(.viewerZoomTool))
            #expect(image.cursor === NSCursor.zoomIn)
            let canvas = try #require(image.documentView)
            func middle() -> NSPoint { image.convert(NSPoint(x: image.bounds.midX, y: image.bounds.midY), to: nil) }
            #expect(image.isActualSize && !image.clickZoomsOut)
            try click(canvas, at: middle(), in: window)
            #expect(image.scale > 1 && image.clickZoomsOut)
            try click(canvas, at: middle(), in: window)
            #expect(image.isActualSize && !image.clickZoomsOut)
            let large = try open(real(harness, "l.jpg"), in: tab)
            #expect(await waitUntil { large.path == real(harness, "l.jpg") && large.pictures.main.drawn != nil })
            #expect(large.imageView === image && image.fit != .none && !image.clickZoomsOut)
            try click(canvas, at: middle(), in: window)
            #expect(image.isActualSize && image.clickZoomsOut)
            #expect(viewer.runPictureCommand(.viewerZoomTool))
            #expect(image.cursor === NSCursor.openHand)
        }

        // The hand is over the picture alone, never the room around it: a portrait picture fitted leaves its sides to
        // the arrow, though AppKit gives the picture's view the whole room as its visible rect; zoomed past the pane it
        // covers the pane; fitted again, its sides are the arrow's again. This checks the place as AppKit would be given
        // it at each zoom, not that AppKit is told to set it again, which no check here shows.
        @Test func theHandIsOverThePictureAlone() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "p.jpg") {
                try TestPictures.writeJPEG(
                    width: 1000, height: 2000, color: .blue, to: harness.folder.appending("p.jpg"))
            }
            let viewer = try open(real(harness, "p.jpg"), in: tab)
            let image = viewer.imageView
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try #require(tab.window).layoutIfNeeded()
            func covers(_ places: [NSRect]) -> NSRect { places.reduce(NSRect.null) { $0.union($1) } }
            let fitted = image.pictureFrame
            #expect(fitted.width < image.bounds.width - 100)
            #expect(covers(image.pointerPlaces).insetBy(dx: 0.5, dy: 0.5).width <= fitted.width)
            #expect(fitted.insetBy(dx: -0.5, dy: -0.5).contains(covers(image.pointerPlaces)))
            image.zoom(to: 1)
            #expect(covers(image.pointerPlaces).width >= image.contentView.frame.width - 1)
            image.fitToPane()
            #expect(image.pictureFrame.insetBy(dx: -0.5, dy: -0.5).contains(covers(image.pointerPlaces)))
            #expect(abs(covers(image.pointerPlaces).width - image.pictureFrame.width) < 1)
        }

        // One pointer tool at a time: M, T and the Zoom tool each turn the one on before off, the same key again turns
        // its own off. The tool is the pane's and the app's, as the picture tools are.
        @Test func pointerToolsAreOneAtATimeAndThePanes() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "p.jpg") {
                try TestPictures.writeJPEG(
                    width: 1200, height: 800, color: .blue, to: harness.folder.appending("p.jpg"))
            }
            let viewer = try open(real(harness, "p.jpg"), in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil })
            #expect(viewer.settings.pictureTools.pointer == PointerTool.none && !slot.panel.area.isActive)
            try press("m", 46, in: tab)
            #expect(viewer.settings.pictureTools.pointer == .selectArea && slot.panel.area.isActive)
            #expect(slot.imageView.pointerTool == .selectArea)
            #expect(tab.activePane.viewerSettings(tab.preferences).pictureTools.pointer == .selectArea)
            #expect(tab.preferences.textViewerSettings.pictureTools.pointer == .selectArea)
            let selectArea = viewer.pictureBar.map { $0.on.contains(.selectArea) && $0.enabled.contains(.selectArea) }
            #expect(selectArea == true)
            if PictureTextReader.isSupported {
                try press("t", 17, in: tab)
                #expect(viewer.settings.pictureTools.pointer == .liveText && !slot.panel.area.isActive)
                #expect(viewer.pictureBar?.on.contains(.selectArea) == false)
            }
            #expect(viewer.runPictureCommand(.viewerZoomTool))
            #expect(viewer.settings.pictureTools.pointer == .zoom && !slot.panel.area.isActive)
            #expect(slot.panel.text.isHidden)
            try press("m", 46, in: tab)
            #expect(viewer.settings.pictureTools.pointer == .selectArea)
            try press("m", 46, in: tab)
            #expect(viewer.settings.pictureTools.pointer == PointerTool.none && !slot.panel.area.isActive)
            #expect(tab.preferences.textViewerSettings.pictureTools.pointer == PointerTool.none)
        }

        // Select All over one picture is the whole picture as Select Area's area (the owner, 2026-12-06): from no
        // pointer tool or the Zoom tool Select Area is chosen first, as M would, the pane's and the app's; Copy then
        // copies the whole picture at its own pixels. The pane's selection doesn't change, nor the zoom. An area drawn
        // before becomes the whole picture; Esc clears it, the tool staying; turned, the area is the picture turned.
        // Over two pictures shown together it selects every item, the tool staying.
        @Test func selectAllOnOnePictureIsTheWholePictureAsAnArea() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "q.jpg") {
                try writeHalves(width: 2400, height: 1600, to: harness.folder.appending("p.png"))
                try TestPictures.writeJPEG(
                    width: 1200, height: 800, color: .green, to: harness.folder.appending("q.jpg"))
            }
            let viewer = try open(real(harness, "p.png"), in: tab)
            let slot = viewer.pictures.main
            let image = slot.imageView
            let area = slot.panel.area
            #expect(await waitUntil { slot.drawn != nil })
            let window = try #require(tab.window)
            window.layoutIfNeeded()
            let pasteboard = NSPasteboard.withUniqueName()
            defer { pasteboard.releaseGlobally() }
            viewer.pictures.pasteboard = pasteboard
            let pane = tab.activePane
            let whole = CGRect(x: 0, y: 0, width: 2400, height: 1600)
            #expect(viewer.settings.pictureTools.pointer == PointerTool.none)
            #expect(tab.viewerSelectAll(in: pane) == .pictureArea(choosesTool: true))
            #expect(!tab.menuState.disabledCommands.contains(.editSelectAll))
            tab.perform(.editSelectAll)
            #expect(viewer.settings.pictureTools.pointer == .selectArea && area.isActive)
            #expect(pane.viewerSettings(tab.preferences).pictureTools.pointer == .selectArea)
            #expect(tab.preferences.textViewerSettings.pictureTools.pointer == .selectArea)
            #expect(viewer.pictureBar?.on.contains(.selectArea) == true)
            #expect(area.area == whole && viewer.pictures.hasAreaSelected)
            #expect(pane.content.selection.paths == [real(harness, "p.png")])
            // Copy: the whole picture at its own pixels.
            #expect(viewer.copiesWhatIsSelected)
            tab.perform(.editCopy)
            #expect(await waitUntil { !viewer.pictures.isCopyingArea && pasteboard.data(forType: .png) != nil })
            let copied = try #require(pasteboard.data(forType: .png).flatMap { NSBitmapImageRep(data: $0) })
            #expect(copied.pixelsWide == 2400 && copied.pixelsHigh == 1600)
            // Esc clears it, the tool staying; ⌘A again draws it again.
            try press("\u{1b}", 53, in: tab)
            #expect(area.area == nil && viewer.settings.pictureTools.pointer == .selectArea)
            #expect(tab.viewerInView === viewer)
            #expect(tab.viewerSelectAll(in: pane) == .pictureArea(choosesTool: false))
            // An area drawn before becomes the whole picture.
            area.select(CGRect(x: 100, y: 100, width: 300, height: 200))
            tab.perform(.editSelectAll)
            #expect(area.area == whole)
            // From the Zoom tool, zoomed in: Select Area is chosen, the whole picture its area, the zoom kept.
            #expect(viewer.runPictureCommand(.viewerZoomTool))
            #expect(viewer.settings.pictureTools.pointer == .zoom && area.area == nil)
            image.zoomToggle()
            let scale = image.scale
            #expect(image.fit == .none)
            tab.perform(.editSelectAll)
            #expect(viewer.settings.pictureTools.pointer == .selectArea && area.area == whole)
            #expect(image.scale == scale)
            image.fitToPane()
            // Turned, the area goes, and Select All draws the picture as it shows, turned.
            try press("r", 15, in: tab)
            #expect(await waitUntil { image.rotation.quarters == 1 })
            #expect(area.area == nil)
            tab.perform(.editSelectAll)
            #expect(area.area == CGRect(x: 0, y: 0, width: 1600, height: 2400))
            try press("R", 15, .shift, in: tab)
            #expect(await waitUntil { image.rotation.quarters == 0 })
            // Compare's two: every item, the tool staying, no area.
            pane.content.select(paths: [real(harness, "p.png"), real(harness, "q.jpg")])
            #expect(await waitUntil { viewer.showsSeveral })
            try press("c", 8, in: tab)
            #expect(await waitUntil { viewer.isComparing })
            #expect(tab.viewerSelectAll(in: pane) == .items)
            #expect(tab.selectAllInViewer(of: pane, beeps: false))
            #expect(pane.content.selection.paths.count == pane.content.entries.count)
            #expect(viewer.settings.pictureTools.pointer == .selectArea && !viewer.pictures.hasAreaSelected)
            // Two pictures shown together: every item too.
            pane.content.select(paths: [real(harness, "p.png"), real(harness, "q.jpg")])
            #expect(await waitUntil { viewer.showsSeveral && !viewer.isComparing })
            #expect(tab.viewerSelectAll(in: pane) == .items)
            tab.perform(.editSelectAll)
            #expect(pane.content.selection.paths.count == pane.content.entries.count)
            #expect(viewer.settings.pictureTools.pointer == .selectArea && !viewer.pictures.hasAreaSelected)
        }

        // An animation takes no area and finds no text: Select All has nothing to select there, the menu's item is
        // dimmed, and ⌘A changes neither the tool nor the selection.
        @Test func selectAllHasNothingToSelectOverAnAnimation() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "a.gif") {
                try TestPictures.writeGIF(
                    width: 200, height: 150, colors: [.red, .blue], to: harness.folder.appending("a.gif"))
            }
            let viewer = try open(real(harness, "a.gif"), in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil })
            #expect(slot.isAnimated)
            let pane = tab.activePane
            for pointer in [PointerTool.none, .zoom, .selectArea, .liveText] {
                viewer.choosePointerTool(pointer)
                #expect(tab.viewerSelectAll(in: pane) == ViewerSelectAll.nothing, "\(pointer)")
                #expect(tab.menuState.disabledCommands.contains(.editSelectAll), "\(pointer)")
                tab.perform(.editSelectAll)
                #expect(viewer.settings.pictureTools.pointer == pointer && !slot.panel.area.isActive)
                #expect(pane.content.selection.paths == [real(harness, "a.gif")])
            }
        }

        // M turns Select Area on: a drag over the picture draws an area, in the picture's own pixels; Copy puts that
        // part of the file on the clipboard as a PNG at its own pixels, turned as it shows. A click outside the area
        // clears it, and a double-click zooms as on the picture; Esc clears it before leaving anything; a turn and
        // another file clear it too. Copy Area leads the right-click menu inside the area only. Compare and several
        // shown have no Select Area, the picture shown alone again has it.
        @Test func selectAreaCopiesThePartAtThePicturesOwnPixels() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "q.jpg") {
                try writeHalves(width: 2400, height: 1600, to: harness.folder.appending("p.png"))
                try TestPictures.writeJPEG(
                    width: 1200, height: 800, color: .green, to: harness.folder.appending("q.jpg"))
            }
            let viewer = try open(real(harness, "p.png"), in: tab)
            let slot = viewer.pictures.main
            let image = slot.imageView
            #expect(await waitUntil { slot.drawn != nil })
            let window = try #require(tab.window)
            window.layoutIfNeeded()
            let pasteboard = NSPasteboard(name: NSPasteboard.Name("pointer-tools-\(UUID().uuidString)"))
            defer { pasteboard.releaseGlobally() }
            viewer.pictures.pasteboard = pasteboard
            var copied: [ViewerPictures.AreaCopyEvent] = []
            viewer.pictures.onAreaCopy = { if $0 != .slow { copied.append($0) } }
            #expect(viewer.pictureCommandApplies(.viewerSelectArea))
            try press("m", 46, in: tab)
            let area = slot.panel.area
            #expect(area.isActive && area.area == nil && !viewer.pictures.hasAreaSelected)
            // From a quarter to three quarters of the picture each way: across its two halves.
            try drag(
                area, from: try onPicture(image, x: 0.25, down: 0.25), to: try onPicture(image, x: 0.75, down: 0.75),
                in: window)
            let drawn = try #require(area.area)
            #expect(abs(drawn.minX - 600) <= 2 && abs(drawn.minY - 400) <= 2, "\(drawn)")
            #expect(abs(drawn.width - 1200) <= 3 && abs(drawn.height - 800) <= 3, "\(drawn)")
            #expect(drawn == drawn.integral)
            #expect(viewer.pictures.hasAreaSelected)
            // The area follows the zoom: drawn where the picture shows it, zoomed or fitted, and kept.
            let frame = try #require(area.areaFrame)
            image.fitToPane()
            #expect(area.area == drawn && area.areaFrame == frame)
            // Copy: the part at the file's own pixels, red left of the picture's middle and blue right of it.
            window.makeFirstResponder(image.keyboardView)
            #expect(viewer.copiesWhatIsSelected)
            #expect(viewer.performEdit(.editCopy))
            #expect(await waitUntil { !viewer.pictures.isCopyingArea && pasteboard.data(forType: .png) != nil })
            let firstData = try #require(pasteboard.data(forType: .png))
            let first = try #require(NSBitmapImageRep(data: firstData))
            #expect(first.pixelsWide == Int(drawn.width) && first.pixelsHigh == Int(drawn.height))
            let split = 1200 - Int(drawn.minX)
            #expect(try color(of: firstData, x: split - 1, y: first.pixelsHigh / 2) == "red")
            #expect(try color(of: firstData, x: split, y: first.pixelsHigh / 2) == "blue")
            #expect(try color(of: firstData, x: 0, y: 0) == "red")
            #expect(try color(of: firstData, x: first.pixelsWide - 1, y: first.pixelsHigh - 1) == "blue")
            #expect(copied == [.copied(drawn.size)])
            // Copy asked again, and again, while one is made: one copy, its picture made once.
            let made = viewer.pictures.areaCopiesMade
            #expect(viewer.performEdit(.editCopy) && viewer.performEdit(.editCopy) && viewer.performEdit(.editCopy))
            #expect(await waitUntil { !viewer.pictures.isCopyingArea && copied.count == 2 })
            try await Task.sleep(for: .milliseconds(200))
            #expect(viewer.pictures.areaCopiesMade == made + 1 && copied == [.copied(drawn.size), .copied(drawn.size)])
            // Something else copied while a copy is made: that copy doesn't take its place.
            #expect(viewer.performEdit(.editCopy))
            pasteboard.clearContents()
            pasteboard.setString("newer", forType: .string)
            #expect(await waitUntil { !viewer.pictures.isCopyingArea && copied.count == 3 })
            #expect(copied.last == .dropped && pasteboard.string(forType: .string) == "newer")
            // Copy asked again for the same area once something else was copied: a copy of its own, which lands, the one
            // before it let go before it began, without a word.
            #expect(viewer.performEdit(.editCopy))
            pasteboard.clearContents()
            pasteboard.setString("newer still", forType: .string)
            #expect(viewer.performEdit(.editCopy))
            #expect(await waitUntil { !viewer.pictures.isCopyingArea && copied.count == 4 })
            #expect(copied.last == .copied(drawn.size) && pasteboard.data(forType: .png) != nil, "\(copied)")
            // Two areas asked one after the other: the later one lands, the earlier one's let go; a copy that takes a
            // while says so first.
            var events: [ViewerPictures.AreaCopyEvent] = []
            viewer.pictures.onAreaCopy = { events.append($0) }
            viewer.pictures.areaCopySlowDelay = .zero
            area.select(CGRect(x: 0, y: 0, width: 800, height: 400))
            #expect(viewer.performEdit(.editCopy))
            area.select(CGRect(x: 1600, y: 0, width: 400, height: 300))
            #expect(viewer.performEdit(.editCopy))
            #expect(
                await waitUntil {
                    !viewer.pictures.isCopyingArea && events.contains(.copied(CGSize(width: 400, height: 300)))
                })
            #expect(!events.contains(.copied(CGSize(width: 800, height: 400))) && events.contains(.slow))
            let later = try #require(pasteboard.data(forType: .png).flatMap { NSBitmapImageRep(data: $0) })
            #expect(later.pixelsWide == 400 && later.pixelsHigh == 300)
            viewer.pictures.onAreaCopy = { if $0 != .slow { copied.append($0) } }
            viewer.pictures.areaCopySlowDelay = .milliseconds(500)
            area.select(drawn)
            // The right-click menu: Copy Area first inside the area, not outside it.
            let inside = try onPicture(image, x: 0.5, down: 0.5)
            let outside = try onPicture(image, x: 0.1, down: 0.1)
            #expect(
                viewer.pictures.areaMenu(atWindowPoint: inside)?.items.map(\.title) == ["Copy Area", "Zoom to Area"])
            #expect(viewer.pictures.areaMenu(atWindowPoint: outside) == nil)
            #expect(
                viewer.fileContextMenu(adding: viewer.pictures.areaMenu(atWindowPoint: inside))?.items.first?.title
                    == "Copy Area")
            // A double-click inside the area zooms to it, the area filling the pane, kept; again, the picture fits. ⇧ goes to
            // 100% as anywhere. The menu's Zoom to Area does the same.
            try click(area, at: inside, count: 2, in: window)
            #expect(
                image.fit == .none && abs(image.scale - image.scale(fillingShown: drawn)) < 0.001 && area.area == drawn)
            let shown = try #require(area.areaFrame)
            let room = image.bounds.insetBy(dx: ViewerImageView.margin, dy: ViewerImageView.margin)
            #expect(abs(shown.width - room.width) <= 2 || abs(shown.height - room.height) <= 2, "\(shown) \(room)")
            try click(area, at: try onPicture(image, x: 0.5, down: 0.5), count: 2, in: window)
            #expect(image.fit != .none && area.area == drawn)
            // Zoom to Area is the zoom chosen, as ⌘+'s is (the owner, 2026-12-06); Z with an area drawn zooms to the
            // area, as a double-click in it does, and Z again fits. Drawing or moving an area chooses no zoom.
            let areaScale = image.scale(fillingShown: drawn)
            #expect(abs(areaScale - 1) > 0.01)
            #expect(abs((tab.activePane.viewerLastZoom ?? 0) - areaScale) < 0.001)
            image.zoom(to: 1)
            image.fitToPane()
            #expect(tab.activePane.viewerLastZoom == 1)
            area.select(CGRect(x: 0, y: 0, width: 600, height: 400))
            area.select(drawn)
            #expect(tab.activePane.viewerLastZoom == 1)
            try press("z", 6, in: tab)
            #expect(image.fit == .none && abs(image.scale - areaScale) < 0.001 && area.area == drawn)
            #expect(abs((tab.activePane.viewerLastZoom ?? 0) - areaScale) < 0.001)
            try press("z", 6, in: tab)
            #expect(image.fit != .none)
            // An area spanning the side that decides the fit fills the pane already: Z makes the ordinary zoom at its
            // middle, to the zoom chosen, rather than nothing.
            let wide = CGRect(x: 0, y: 600, width: 2400, height: 300)
            let tall = CGRect(x: 1100, y: 0, width: 200, height: 1600)
            let strip = abs(image.scale(fillingShown: wide) - image.scale) < 0.001 ? wide : tall
            #expect(abs(image.scale(fillingShown: strip) - image.scale) < 0.001)
            area.select(strip)
            try press("z", 6, in: tab)
            #expect(image.fit == .none && abs(image.scale - areaScale) < 0.001)
            try press("z", 6, in: tab)
            #expect(image.fit != .none)
            area.select(drawn)
            // ⌃Z stays 100% or fit, area or not.
            try press("z", 6, .control, in: tab)
            #expect(image.isActualSize)
            try press("z", 6, .control, in: tab)
            #expect(image.fit != .none)
            let zoom = try #require(viewer.pictures.areaMenu(atWindowPoint: inside)?.items.last)
            _ = zoom.target?.perform(zoom.action)
            #expect(image.fit == .none && abs(image.scale - image.scale(fillingShown: drawn)) < 0.001)
            try click(area, at: try onPicture(image, x: 0.5, down: 0.5), count: 2, .shift, in: window)
            #expect(image.isActualSize && area.area == drawn)
            image.fitToPane()
            // An area in a corner, and one much narrower than the pane: the place stops at the picture's edges short of
            // the area's middle, and a double-click again still fits.
            for corner in [
                CGRect(x: 0, y: 0, width: 1200, height: 800), CGRect(x: 2300, y: 0, width: 100, height: 900),
            ] {
                area.select(corner)
                let frame = try #require(area.areaFrame)
                let middle = area.convert(NSPoint(x: frame.midX, y: frame.midY), to: nil)
                try click(area, at: middle, count: 2, in: window)
                #expect(image.fit == .none && abs(image.scale - image.scale(fillingShown: corner)) < 0.001, "\(corner)")
                let again = try #require(area.areaFrame)
                try click(
                    area, at: area.convert(NSPoint(x: again.midX, y: again.midY), to: nil), count: 2,
                    in: window)
                #expect(image.fit != .none, "\(corner)")
            }
            // An area a few points wide is all handles: a double-click in it zooms to it still.
            let tiny = CGRect(x: 1190, y: 790, width: 20, height: 20)
            area.select(tiny)
            let tinyFrame = try #require(area.areaFrame)
            #expect(tinyFrame.width < 12)
            try click(
                area, at: area.convert(NSPoint(x: tinyFrame.midX, y: tinyFrame.midY), to: nil),
                count: 2, in: window)
            #expect(abs(image.scale - image.scale(fillingShown: tiny)) < 0.001)
            image.fitToPane()
            // The area gone, Z goes to the zoom its Zoom to Area chose, here the viewer's most.
            area.clear()
            try press("z", 6, in: tab)
            #expect(image.fit == .none && abs(image.scale - image.scale(fillingShown: tiny)) < 0.001)
            try press("z", 6, in: tab)
            #expect(image.fit != .none)
            area.select(drawn)
            // A drag inside moves it, held inside the picture; one on a corner resizes it.
            let chosenBefore = tab.activePane.viewerLastZoom
            try drag(area, from: inside, to: try onPicture(image, x: 0.95, down: 0.5), in: window)
            let moved = try #require(area.area)
            #expect(tab.activePane.viewerLastZoom == chosenBefore)
            #expect(moved.size == drawn.size && moved.maxX == 2400 && abs(moved.minY - drawn.minY) <= 2)
            // A click outside clears it; a double-click there zooms, the area gone.
            try click(area, at: outside, in: window)
            #expect(area.area == nil && !viewer.pictures.hasAreaSelected && image.fit != .none)
            try click(area, at: outside, count: 2, in: window)
            #expect(image.fit == .none && area.area == nil)
            image.fitToPane()
            // Esc clears an area before it leaves anything, and Copy copies the file again.
            area.select(CGRect(x: 100, y: 100, width: 300, height: 200))
            #expect(area.area == CGRect(x: 100, y: 100, width: 300, height: 200))
            try press("\u{1b}", 53, in: tab)
            #expect(area.area == nil && tab.activePane.viewer === viewer)
            #expect(!viewer.copiesWhatIsSelected)
            // Turned right, the area goes; one drawn on the picture turned copies the file's pixels turned: the top of
            // the picture turned right is its left, red.
            area.select(CGRect(x: 100, y: 100, width: 300, height: 200))
            try press("r", 15, in: tab)
            #expect(area.area == nil)
            #expect(image.shownSize == NSSize(width: 1600, height: 2400))
            area.select(CGRect(x: 200, y: 100, width: 1200, height: 900))
            #expect(viewer.performEdit(.editCopy))
            #expect(await waitUntil { !viewer.pictures.isCopyingArea && copied.count == 5 })
            let turnedData = try #require(pasteboard.data(forType: .png))
            let turned = try #require(NSBitmapImageRep(data: turnedData))
            #expect(turned.pixelsWide == 1200 && turned.pixelsHigh == 900)
            #expect(try color(of: turnedData, x: 600, y: 450) == "red")
            // The window losing the keyboard in the middle of a drag ends it: the rest of it moves nothing.
            area.select(CGRect(x: 100, y: 100, width: 300, height: 200))
            let before = try #require(area.area)
            let grab = try #require(area.areaFrame)
            let grabbed = area.convert(NSPoint(x: grab.midX, y: grab.midY), to: nil)
            area.mouseDown(with: try #require(MouseEvents.event(.leftMouseDown, at: grabbed, in: window)))
            area.mouseDragged(with: try #require(MouseEvents.event(.leftMouseDragged, at: inside, in: window)))
            #expect(area.area != before)
            let partway = try #require(area.area)
            viewer.letGoOfHolds()
            area.mouseDragged(with: try #require(MouseEvents.event(.leftMouseDragged, at: outside, in: window)))
            area.mouseUp(with: try #require(MouseEvents.event(.leftMouseUp, at: outside, in: window)))
            #expect(area.area == partway)
            // A click that only brings the window forward isn't the area's, nor is a press on a scroll bar kept beside
            // the picture.
            #expect(!area.acceptsFirstMouse(for: nil))
            image.scrollerStyle = .legacy
            image.zoom(to: 1)
            window.layoutIfNeeded()
            let scroller = try #require(image.verticalScroller)
            try #require(!scroller.isHidden)
            let onScroller = area.superview!.convert(
                NSPoint(x: scroller.bounds.midX, y: scroller.bounds.midY), from: scroller)
            #expect(area.hitTest(onScroller) == nil)
            let onPictureRoom = area.superview!.convert(
                NSPoint(x: image.contentView.bounds.midX, y: image.contentView.bounds.midY), from: image.contentView)
            #expect(area.hitTest(onPictureRoom) === area)
            image.scrollerStyle = NSScroller.preferredScrollerStyle
            image.fitToPane()
            area.clear()
            // Another file in the middle of a drag: no area, and the rest of that drag draws none on it; Select Area still
            // on.
            area.mouseDown(with: try #require(MouseEvents.event(.leftMouseDown, at: inside, in: window)))
            area.mouseDragged(with: try #require(MouseEvents.event(.leftMouseDragged, at: outside, in: window)))
            #expect(area.area != nil)
            try arrow(right: true, in: tab)
            #expect(await waitUntil { viewer.path == real(harness, "q.jpg") && slot.drawn != nil })
            area.mouseDragged(with: try #require(MouseEvents.event(.leftMouseDragged, at: inside, in: window)))
            area.mouseUp(with: try #require(MouseEvents.event(.leftMouseUp, at: inside, in: window)))
            #expect(area.area == nil && area.isActive)
            // Compare has none: M doesn't apply, the area is off, and on again once Compare ends.
            try press("c", 8, in: tab)
            #expect(await waitUntil { viewer.isComparing && viewer.pictures.candidate.drawn != nil })
            #expect(!viewer.pictureCommandApplies(.viewerSelectArea) && !area.isActive)
            #expect(viewer.pictureBar?.enabled.contains(.selectArea) == false)
            #expect(viewer.pictureCommandApplies(.viewerZoomTool))
            // Compare ended, the two shown together have none either; one shown alone has it on again.
            try press("c", 8, in: tab)
            #expect(await waitUntil { !viewer.isComparing && viewer.showsSeveral })
            #expect(!viewer.pictureCommandApplies(.viewerSelectArea) && !area.isActive)
            #expect(viewer.pictureCommandApplies(.viewerZoomTool))
            let alone = try open(real(harness, "q.jpg"), in: tab)
            #expect(await waitUntil { !alone.showsSeveral && alone.pictures.main.drawn != nil })
            #expect(await waitUntil { alone.pictures.main.panel.area.isActive })
            #expect(alone.pictureCommandApplies(.viewerSelectArea))
        }

        // Z zooms to the zoom last chosen in the pane, 100% at first: a zoom chosen by hand (200%, Zoom to 100%) is the
        // one Z then goes to and back to fit from, a zoom out to the picture fitted or under it isn't, and the pane keeps
        // it through the viewer closed and opened again; the mouse held zooms to it too.
        @Test func zZoomsToTheZoomLastChosenInThePane() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "q.jpg") {
                for name in ["p.jpg", "q.jpg"] {
                    try TestPictures.writeJPEG(
                        width: 3000, height: 2000, color: .blue, to: harness.folder.appending(name))
                }
            }
            var viewer = try open(real(harness, "p.jpg"), in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try #require(tab.window).layoutIfNeeded()
            var image = viewer.imageView
            #expect(tab.activePane.viewerLastZoom == nil && image.zoomTarget == 1)
            // No place zoomed to yet, and no pointer over the picture: the middle.
            try press("z", 6, in: tab)
            #expect(image.isActualSize && abs(image.place.middle.x - 0.5) < 0.02)
            // Chosen by hand: 200%. Z fits, and Z again comes back to 200%.
            #expect(viewer.zoom(to: 2))
            #expect(tab.activePane.viewerLastZoom == 2)
            try press("z", 6, in: tab)
            #expect(image.fit != .none)
            try press("z", 6, in: tab)
            #expect(abs(image.scale - 2) < 0.001)
            // Zoom to 100% or to Fit, ⌃Z: 100%, chosen, then fit; Z then goes to 100%.
            try press("z", 6, .control, in: tab)
            #expect(image.isActualSize && tab.activePane.viewerLastZoom == 1)
            try press("z", 6, .control, in: tab)
            #expect(image.fit != .none)
            #expect(viewer.zoom(to: 2))
            // A zoom out to the picture fitted or under it isn't one to come back to.
            #expect(viewer.zoom(to: 0.05))
            #expect(tab.activePane.viewerLastZoom == 2)
            // The viewer closed and opened again: the pane kept it; the mouse held zooms to it.
            tab.activePane.viewer?.onClose()
            #expect(await waitUntil { tab.activePane.viewer == nil })
            viewer = try open(real(harness, "q.jpg"), in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try #require(tab.window).layoutIfNeeded()
            image = viewer.imageView
            #expect(image.zoomTarget == 2)
            let canvas = try #require(image.documentView)
            let point = canvas.convert(NSPoint(x: canvas.bounds.midX, y: canvas.bounds.midY), to: nil)
            let window = try #require(tab.window)
            let down = try #require(
                NSEvent.mouseEvent(
                    with: .leftMouseDown, location: point, modifierFlags: [], timestamp: 0,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
            canvas.mouseDown(with: down)
            #expect(await waitUntil { image.isHeld })
            #expect(abs(image.scale - 2) < 0.001)
            image.letGoOfHold()
            #expect(image.fit != .none)
            // A last zoom under a picture fitted: Z zooms that picture to 100%, the pane keeping what was chosen.
            tab.activePane.viewerLastZoom = 0.01
            #expect(image.zoomTarget == 1)
        }

        // A zoom out below the picture fitted shows all of it, and chooses no place for Z to come back to; one that
        // rests zoomed in does.
        @Test func aZoomOutBelowTheFitChoosesNoPlace() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "p.jpg") {
                try TestPictures.writeJPEG(
                    width: 3000, height: 2000, color: .blue, to: harness.folder.appending("p.jpg"))
            }
            let viewer = try open(real(harness, "p.jpg"), in: tab)
            let image = viewer.imageView
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try #require(tab.window).layoutIfNeeded()
            #expect(viewer.zoom(.zoomOut) && image.fit == .none && !image.isLargerThanPane)
            try await Task.sleep(for: .seconds(ViewerImageView.settleDelay * 3))
            #expect(tab.activePane.viewerLastPlace == nil, "\(String(describing: tab.activePane.viewerLastPlace))")
            #expect(viewer.zoom(to: 2))
            #expect(await waitUntil { tab.activePane.viewerLastPlace != nil })
        }

        // The mouse held on a fitted picture shows 100% at the point pressed, following the pointer, and fits again
        // when let go; a click zooms and stays, as always.
        @Test func theMouseHeldOnAFittedPictureShowsItAtActualSizeWhileHeld() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "p.jpg") {
                try TestPictures.writeJPEG(
                    width: 3000, height: 2000, color: .blue, to: harness.folder.appending("p.jpg"))
            }
            let viewer = try open(real(harness, "p.jpg"), in: tab)
            let image = viewer.imageView
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            let window = try #require(tab.window)
            window.layoutIfNeeded()
            let canvas = try #require(image.documentView)
            let fitted = canvas.convert(canvas.bounds, to: nil)
            func mouse(_ type: NSEvent.EventType, _ point: NSPoint, count: Int = 1) throws -> NSEvent {
                try #require(
                    NSEvent.mouseEvent(
                        with: type, location: point, modifierFlags: [], timestamp: 0,
                        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: count, pressure: 1)
                )
            }
            let left = NSPoint(x: fitted.minX + fitted.width * 0.25, y: fitted.midY)
            canvas.mouseDown(with: try mouse(.leftMouseDown, left))
            #expect(await waitUntil { image.isHeld })
            #expect(image.isActualSize)
            #expect(image.place.middle.x < 0.5)
            // The pointer moving to the right shows the right of the picture.
            let right = NSPoint(x: fitted.minX + fitted.width * 0.75, y: fitted.midY)
            canvas.mouseDragged(with: try mouse(.leftMouseDragged, right))
            #expect(image.place.middle.x > 0.5)
            canvas.mouseUp(with: try mouse(.leftMouseUp, right))
            #expect(!image.isHeld && !image.isActualSize && image.fit != .none)
            // A double-click: 100% at the point, and it stays.
            canvas.mouseDown(with: try mouse(.leftMouseDown, left))
            canvas.mouseUp(with: try mouse(.leftMouseUp, left))
            #expect(image.fit != .none)
            canvas.mouseDown(with: try mouse(.leftMouseDown, left, count: 2))
            canvas.mouseUp(with: try mouse(.leftMouseUp, left, count: 2))
            #expect(image.isActualSize && !image.isHeld)
            try await Task.sleep(for: .milliseconds(400))
            #expect(image.isActualSize && !image.isHeld)
        }

        // In full screen the bar and the filmstrip hide over a picture, and come back once a step shows a file that
        // isn't one.
        @Test func inFullScreenTheBarsComeBackForAFileThatIsntAPicture() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "t.txt") {
                try TestPictures.writeJPEG(width: 400, height: 300, color: .red, to: harness.folder.appending("p.jpg"))
                try "notes\n".write(to: harness.folder.appending("t.txt"), atomically: true, encoding: .utf8)
            }
            let viewer = try open(real(harness, "p.jpg"), in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            let header = try #require(identified("textViewer.header", in: viewer.view).first)
            viewer.isInFullScreen = { _ in true }
            // The pointer away from the top and the foot.
            viewer.updateFullScreenBars(pointer: NSPoint(x: 100, y: viewer.view.bounds.midY))
            #expect(viewer.barsHidden && header.isHidden && viewer.filmstrip.isHidden)
            try arrow(right: true, in: tab)
            #expect(await waitUntil { viewer.isText })
            #expect(!viewer.barsHidden && !header.isHidden && !viewer.filmstrip.isHidden)
        }

        // A picture changed on disk while another file was shown shows as it is now when stepped back to: the picture
        // begun at once from what was kept is checked against the file's date once the file is read.
        @Test func aPictureChangedWhileAnotherWasShownShowsAsItIsNow() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "b.jpg") {
                try TestPictures.writeJPEG(width: 300, height: 200, color: .red, to: harness.folder.appending("a.jpg"))
                try TestPictures.writeJPEG(width: 300, height: 200, color: .blue, to: harness.folder.appending("b.jpg"))
            }
            let (a, b) = (real(harness, "a.jpg"), real(harness, "b.jpg"))
            let viewer = try open(a, in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil && viewer.file != nil })
            #expect(isRed(shownColor(slot)))
            try arrow(right: true, in: tab)
            #expect(await waitUntil { viewer.path == b && slot.drawn != nil && viewer.file?.path == b })
            // A file as it was is not made again: the picture drawn stays.
            let drawn = slot.drawn?.image
            try await Task.sleep(for: .milliseconds(300))
            #expect(slot.drawn?.image === drawn)
            // Saved by another app meanwhile.
            try TestPictures.writeJPEG(width: 300, height: 200, color: .green, to: URL(fileURLWithPath: a))
            try FileManager.default.setAttributes(
                [.modificationDate: Date().addingTimeInterval(60)], ofItemAtPath: a)
            #expect(PictureLoader.shared.versions(of: a) != nil)
            try arrow(right: false, in: tab)
            #expect(await waitUntil { viewer.path == a && viewer.file?.path == a })
            #expect(
                await waitUntil { self.isGreen(self.shownColor(slot)) }, "\(String(describing: shownColor(slot)))")
        }

        // A sidecar changed on disk for a picture viewed before, kept in memory though no longer beside the one shown,
        // or for one made ready ahead: stepped to, each shows what its sidecar says now, its stars, not what was made
        // of it before.
        @Test func aSidecarChangedReachesAPictureViewedBeforeAndOneMadeAhead() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let names = ["a", "b", "c", "d", "e"]
            let tab = try await tab(harness, last: "e.jpg") {
                for name in names {
                    try TestPictures.writeJPEG(
                        width: 300, height: 200, color: .blue, to: harness.folder.appending("\(name).jpg"))
                }
            }
            let paths = names.map { real(harness, "\($0).jpg") }
            let viewer = try open(paths[0], in: tab)
            let slot = viewer.pictures.main
            func shows(_ index: Int) async -> Bool {
                await waitUntil {
                    viewer.path == paths[index] && viewer.file?.path == paths[index] && slot.drawn != nil
                }
            }
            #expect(await shows(0))
            #expect(slot.header?.rating == nil)
            try arrow(right: true, in: tab)
            #expect(await shows(1))
            try arrow(right: true, in: tab)
            #expect(await shows(2))
            // The first is kept, two steps behind, and the last made ready ahead.
            #expect(await waitUntil { PictureLoader.shared.versions(of: paths[4])?.headerTried == true })
            #expect(PictureLoader.shared.versions(of: paths[0]) != nil)
            #expect(!viewer.pictures.ahead.contains(paths[0]) && viewer.pictures.ahead.contains(paths[4]))
            func sidecar(_ name: String, rating: Int) throws {
                try Data(
                    """
                    <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
                    <rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/" xmp:Rating="\(rating)"/>
                    </rdf:RDF></x:xmpmeta>
                    """.utf8
                ).write(to: harness.folder.appending("\(name).xmp"))
            }
            try sidecar("a", rating: 4)
            try sidecar("e", rating: 2)
            viewer.sidecarsChanged([paths[0], paths[4]])

            for _ in 0..<2 { try arrow(right: false, in: tab) }
            #expect(await shows(0))
            #expect(
                await waitUntil { slot.header?.rating == .stars(4) }, "\(String(describing: slot.header?.rating))")
            for _ in 0..<4 { try arrow(right: true, in: tab) }
            #expect(await shows(4))
            #expect(
                await waitUntil { slot.header?.rating == .stars(2) }, "\(String(describing: slot.header?.rating))")
        }

        // A picture made at its own size has no part made at its own pixels, however far it is zoomed: it would be
        // decoded twice, and over an animation a still frame would stop it. A picture made smaller than its pixels
        // has its part made once zoomed past them.
        @Test func onlyAPictureMadeSmallerThanItsPixelsHasAPartMade() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "c.jpg") {
                try TestPictures.writeGIF(
                    width: 200, height: 150, colors: [.red, .blue], to: harness.folder.appending("a.gif"))
                try TestPictures.writeJPEG(width: 300, height: 200, color: .grey, to: harness.folder.appending("b.jpg"))
                try TestPictures.writeJPEG(
                    width: 12_000, height: 600, color: .green, to: harness.folder.appending("c.jpg"))
            }
            let viewer = try open(real(harness, "a.gif"), in: tab)
            let slot = viewer.pictures.main
            try #require(tab.window).layoutIfNeeded()
            func zoomedAndRested(_ name: String) async throws {
                #expect(await waitUntil { viewer.path == real(harness, name) && slot.drawn != nil })
                for _ in 0..<10 { slot.imageView.zoomInStep() }
                try await Task.sleep(for: .seconds(ViewerImageView.settleDelay * 4))
            }
            try await zoomedAndRested("a.gif")
            #expect(slot.header?.frames == 2)
            // Live Text chosen over an animation, where it can't show: the picture's open hand, as with no tool.
            if PictureTextReader.isSupported {
                #expect(viewer.runPictureCommand(.viewerLiveText) == false)
                var tools = viewer.settings
                tools.pictureTools.pointer = .liveText
                viewer.settings = tools
                #expect(slot.imageView.pointerTool == PointerTool.none && slot.imageView.cursor === NSCursor.openHand)
                tools.pictureTools.pointer = .none
                viewer.settings = tools
            }
            #expect(slot.partsBegun == 0 && slot.imageView.detailRect == nil, "\(slot.partsBegun) parts")
            try arrow(right: true, in: tab)
            try await zoomedAndRested("b.jpg")
            #expect(slot.drawn?.image.width == 300)
            #expect(slot.partsBegun == 0 && slot.imageView.detailRect == nil, "\(slot.partsBegun) parts")
            try arrow(right: true, in: tab)
            try await zoomedAndRested("c.jpg")
            #expect(try #require(slot.drawn).image.width < 12_000)
            #expect(await waitUntil { slot.imageView.detailRect != nil }, "\(slot.partsBegun) parts")
        }

        // A picture too large to be made whole has the part shown made, a quarter more on each side, at the share of
        // its pixels the screen shows, outside the pictures' memory as everything on screen is.
        @Test func aLargePictureHasThePartShownMadeAtTheScreensShare() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "big.jpg") {
                try TestPictures.writeJPEG(
                    width: 10_000, height: 5_200, color: .green, exif: nil, to: harness.folder.appending("big.jpg"))
            }
            #expect(10_000 * 5_200 > PictureWholeRules().largePicturePixels)
            let viewer = try open(real(harness, "big.jpg"), in: tab)
            let slot = viewer.pictures.main
            let picture = slot.imageView
            #expect(await waitUntil(timeout: .seconds(60)) { slot.drawn != nil })
            try #require(tab.window).layoutIfNeeded()
            let backing = try #require(tab.window).backingScaleFactor
            try press("z", 6, in: tab)
            #expect(picture.isActualSize)
            #expect(await waitUntil(timeout: .seconds(60)) { slot.partDrawn != nil })
            let full = try #require(slot.partDrawn)
            let whole = CGRect(x: 0, y: 0, width: 10_000, height: 5_200)
            #expect(full.rect != whole && full.rect.contains(picture.visiblePixelRect))
            #expect(full.rect.width <= picture.visiblePixelRect.width * 1.5 + 2)
            #expect(full.resolution == 1 && full.size == full.rect.size)
            // On screen: outside the pictures' memory, which gives way to nothing for it.
            #expect(PictureLoader.shared.partsShown >= Int(full.size.width * full.size.height) * 4)
            #expect(isGreen(TestPictures.middleColor(of: try #require(slot.imageView.detailImage))))

            // Between the size drawn and 100%: the part at the share the screen shows, up to twice as many pixels.
            let drawn = CGFloat(try #require(slot.drawn).image.width)
            picture.show(place: (min(0.9, 1.5 * drawn / 10_000) / backing, CGPoint(x: 0.5, y: 0.5)))
            #expect(
                await waitUntil(timeout: .seconds(60)) { (slot.partDrawn?.resolution ?? 1) < 1 },
                "\(String(describing: slot.partDrawn))")
            let smaller = try #require(slot.partDrawn)
            let shown = picture.scale * backing
            #expect(smaller.resolution >= shown && smaller.resolution <= shown * 1.42)
            #expect(abs(smaller.size.width - smaller.rect.width * smaller.resolution) <= 1)
            #expect(smaller.rect.contains(picture.visiblePixelRect))
        }

        // A picture renamed while it is shown: the picture follows it, so a part at its own pixels is read from where
        // the file is now.
        @Test func aPictureRenamedWhileShownIsReadWhereItIsNow() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "a.jpg") {
                try TestPictures.writeJPEG(
                    width: 12_000, height: 600, color: .green, to: harness.folder.appending("a.jpg"))
            }
            let viewer = try open(real(harness, "a.jpg"), in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil && viewer.file != nil })
            try #require(tab.window).layoutIfNeeded()
            let renamed = harness.folder.path + "/b.jpg"
            try FileManager.default.moveItem(atPath: real(harness, "a.jpg"), toPath: renamed)
            let b = real(harness, "b.jpg")
            #expect(await waitUntil { viewer.path == b }, "\(viewer.path ?? "")")
            #expect(slot.path == b, "\(slot.path ?? "")")
            #expect(slot.drawn != nil)
            for _ in 0..<10 { slot.imageView.zoomInStep() }
            #expect(await waitUntil { slot.imageView.detailRect != nil }, "\(slot.partsBegun) parts")
        }

        // A file in the Trash, shown in place: Move to Trash doesn't apply to it, and ⌘⌫ neither steps on nor
        // trashes it.
        @Test func aFileShownInTheTrashIsntMovedToTheTrash() async throws {
            PreparingSheet.isEnabled = false
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let trash = harness.folder.appending(".Trash")
            try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
            for name in ["a", "b"] {
                try TestPictures.writeJPEG(
                    width: 200, height: 150, color: .blue, to: trash.appendingPathComponent("\(name).jpg"))
            }
            let tab = try await harness.open()
            tab.trashHomePath = real(harness, "")
            tab.go(to: trash.path)
            let a = real(harness, ".Trash/a.jpg")
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: a) != nil })
            let viewer = try open(a, in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            #expect(!tab.canPerform(.trashSelection))
            tab.perform(.trashSelection)
            try await Task.sleep(for: .milliseconds(300))
            #expect(viewer.path == a && FileManager.default.fileExists(atPath: a))
        }

        // Compare's candidate changed on disk while another was shown shows as it is now when stepped back to.
        @Test func aCandidateChangedOnDiskShowsAsItIsNow() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "3.jpg") {
                for (index, color) in [TestPictures.Color.red, .blue, .grey].enumerated() {
                    try TestPictures.writeJPEG(
                        width: 400, height: 300, color: color, to: harness.folder.appending("\(index + 1).jpg"))
                }
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let candidate = viewer.pictures.candidate
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try press("c", 8, in: tab)
            let two = real(harness, "2.jpg")
            #expect(await waitUntil { candidate.path == two && candidate.drawn != nil })
            try arrow(right: true, in: tab)
            #expect(await waitUntil { candidate.path == real(harness, "3.jpg") && candidate.drawn != nil })
            try TestPictures.writeJPEG(width: 400, height: 300, color: .green, to: URL(fileURLWithPath: two))
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(60)], ofItemAtPath: two)
            #expect(PictureLoader.shared.versions(of: two) != nil)
            try arrow(right: false, in: tab)
            #expect(await waitUntil { candidate.path == two })
            #expect(
                await waitUntil { self.isGreen(candidate.drawn.flatMap { TestPictures.middleColor(of: $0.image) }) })
        }

        // The letters are the viewer's for every file, and beep where their tool doesn't apply; text being edited
        // keeps them, as it does ← and →.
        @Test func theLettersBeepWhereTheirToolDoesntApplyAndTextBeingEditedTypesThem() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "t.txt") {
                try "abc\n".write(to: harness.folder.appending("t.txt"), atomically: true, encoding: .utf8)
            }
            let viewer = try open(real(harness, "t.txt"), in: tab)
            #expect(await waitUntil { viewer.isText })
            tab.focusPane(tab.activePane)
            // Text in Read: a picture's tools don't apply, the menu has none of them and the bar no buttons for them;
            // the filmstrip and Extend Selection are every file's.
            let everyFiles = TextViewerController.extendSelectionCommands.union([.viewerFilmstrip])
            for command in TextViewerController.pictureCommands where !everyFiles.contains(command) {
                #expect(!viewer.pictureCommandApplies(command), "\(command)")
            }
            #expect(viewer.pictureCommandApplies(.viewerFilmstrip))
            #expect(menuItem("Histogram", in: viewer) == nil)
            #expect(menuItem("Compare", in: viewer) == nil)
            let toolButtons = identified("textViewer.tool.histogram", in: viewer.view)
            #expect(toolButtons.allSatisfy { $0.isHidden }, "\(toolButtons.map { $0.isHidden })")
            try press("h", 4, in: tab)
            #expect(!tab.preferences.textViewerSettings.pictureTools.histogram)
            // In Edit the text types them.
            viewer.setEditing(true)
            viewer.textView.setSelectedRange(NSRange(location: 0, length: 0))
            try press("z", 6, in: tab)
            #expect(viewer.textView.string == "zabc\n")
        }

        // A function key Settings gave to a viewer command works while text is edited: it types nothing there, so
        // the text doesn't keep it. Next Item's F5 steps on from the file in Edit, Close Viewer's F6 closes it.
        @Test func aFunctionKeyGivenToAViewerCommandWorksWhileTextIsEdited() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "u.txt") {
                for name in ["t.txt", "u.txt"] {
                    try "abc\n".write(to: harness.folder.appending(name), atomically: true, encoding: .utf8)
                }
            }
            tab.updatePreferences { $0.shortcutOverrides = ["nextViewerFile": ["F5"], "closeViewer": ["F6"]] }
            #expect(tab.windowShortcuts.shortcuts.viewerCommand(pressed: "F5") == .nextViewerFile)
            let viewer = try open(real(harness, "t.txt"), in: tab)
            #expect(await waitUntil { viewer.isText })
            tab.focusPane(tab.activePane)
            viewer.setEditing(true)
            #expect(await waitUntil { tab.window?.firstResponder === viewer.textView })
            func functionKey(_ number: Int, _ keyCode: UInt16) throws {
                let key = String(try #require(UnicodeScalar(UInt16(NSF1FunctionKey + number - 1))))
                try press(key, keyCode, [.function], in: tab)
            }
            try functionKey(5, 96)
            #expect(await waitUntil { viewer.path == real(harness, "u.txt") && viewer.isText }, "\(viewer.path ?? "")")
            #expect(try String(contentsOfFile: real(harness, "t.txt"), encoding: .utf8) == "abc\n")
            viewer.setEditing(true)
            #expect(await waitUntil { tab.window?.firstResponder === viewer.textView })
            try functionKey(6, 97)
            #expect(await waitUntil { tab.activePane.viewer == nil })
        }

        // The bar's menus hold what applies to the file shown: under a picture the Picture menu has its tools, Compare's
        // moves, Sync Pictures and Extend Selection, the turn and what RAW files show, and ⋯ the zoom with the faces;
        // under text ⋯ has text's items and there is no Picture menu; for both ⋯ has the filmstrip, Show Next Item After
        // a Tag Key, which Settings keeps, and Show in Toolbar. The filmstrip is every file's: it shows under text as
        // under a picture, and F hides and shows it there too.
        @Test func theMenuHoldsWhatAppliesAndTheFilmstripIsEveryFiles() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "t.txt") {
                try TestPictures.writeJPEG(width: 400, height: 300, color: .blue, to: harness.folder.appending("p.jpg"))
                try "abc\n".write(to: harness.folder.appending("t.txt"), atomically: true, encoding: .utf8)
            }
            let viewer = try open(real(harness, "p.jpg"), in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            func titles() -> [String] { menuTitles("textViewer.menu", in: viewer) }
            let picture = menuTitles("textViewer.pictureMenu", in: viewer).filter {
                // Live Text is left out where this Mac reads no text in pictures.
                PictureTextReader.isSupported || $0 != "Live Text"
            }
            let liveText = PictureTextReader.isSupported ? ["Live Text"] : []
            #expect(
                picture == [
                    "", "Histogram", "Exposure Warnings", "Focus Peaking", "Info over Picture", "Navigator",
                    "Embedded JPEG", "Zoom Tool", "Select Area",
                ] + liveText + [
                    "Focus Point", "Zoom to Focus Point", "Scores", "Compare",
                    "Make Select", "Swap Select and Candidate",
                    "Sync Pictures", "Extend Selection Right", "Extend Selection Left", "Rotate Right",
                    "Rotate Left", "RAW Files", "Embedded JPEG, Then RAW", "Embedded JPEG Only", "RAW Only",
                    "Use Saved Edits", "Auto-Adjust",
                ])
            let pictureItems = titles()
            #expect(
                pictureItems == [
                    "", "Next Item", "Previous Item", "Zoom In", "Zoom Out", "Zoom to 25%", "Zoom to 50%",
                    "Actual Size", "Zoom to 200%", "Zoom to Fit", "Zoom to Fit or Last Zoom", "Zoom to 100% or to Fit",
                    "Zoom to Next Face or Subject", "Zoom to Previous Face or Subject", "Zoom to Focus Point",
                    "Filmstrip", "Show Next File After a Tag Key", "Toolbar", "Close Viewer",
                ])
            #expect(!pictureItems.contains { $0.hasPrefix("Set Keys") })
            #expect(!viewer.filmstrip.isHidden)

            // Selected, as the Viewer view shows a file: shown behind the selection's back, the folder read again (the
            // files just written, heard of late) would show the selection again.
            tab.activePane.content.select(paths: [real(harness, "t.txt")])
            #expect(await waitUntil { viewer.isText })
            tab.focusPane(tab.activePane)
            let textItems = titles()
            for title in ["Save", "Wrap Lines", "Line Numbers", "Bigger Text", "Edit in Text Editor", "Filmstrip"] {
                #expect(textItems.contains(title), "\(title) in \(textItems)")
            }
            for title in ["Histogram", "Compare", "Pictures", "Rotate Right"] {
                #expect(!textItems.contains(title), "\(title) in \(textItems)")
            }
            #expect(textItems.contains("Toolbar") && textItems.last == "Close Viewer")
            #expect(menuTitles("textViewer.pictureMenu", in: viewer).isEmpty)
            // The filmstrip under the text, its button in the bar; F turns it off and on.
            #expect(!viewer.filmstrip.isHidden)
            let button = try #require(identified("textViewer.tool.filmstrip", in: viewer.view).first as? NSButton)
            #expect(!button.isHidden && button.toolTip == "Filmstrip (F)")
            try press("f", 3, in: tab)
            #expect(viewer.filmstrip.isHidden && !tab.preferences.textViewerSettings.pictureTools.filmstrip)
            try press("f", 3, in: tab)
            #expect(!viewer.filmstrip.isHidden)

            // Show Next File After a Tag Key, checked as Settings keeps it.
            let menu = (identified("textViewer.menu", in: viewer.view).first as? NSPopUpButton)?.menu
            let next = try #require(menu?.items.first { $0.title == "Show Next File After a Tag Key" })
            #expect(next.state == .off && !tab.preferences.selectNextAfterTagKey)
            _ = (next.target as? NSObject)?.perform(next.action, with: next)
            #expect(tab.preferences.selectNextAfterTagKey)
            let checked = (identified("textViewer.menu", in: viewer.view).first as? NSPopUpButton)?.menu?.items
                .first { $0.title == "Show Next File After a Tag Key" }
            #expect(checked?.state == .on)
        }

        // The filmstrip shows the list under the picture, its folders too, the one shown ringed; a click selects it and
        // shows it. It is shown at first, and F hides it.
        @Test func theFilmstripShowsTheFolderAndAClickGoesThere() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "c.jpg") {
                for name in ["a", "b", "c"] {
                    try TestPictures.writeJPEG(
                        width: 200, height: 150, color: .blue, to: harness.folder.appending("\(name).jpg"))
                }
            }
            let viewer = try open(real(harness, "a.jpg"), in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            let strip = viewer.filmstrip
            #expect(!strip.isHidden)
            #expect(
                strip.items.map(\.path)
                    == ["Alpha", "Beta", "Gamma", "a.jpg", "b.jpg", "c.jpg", "note.txt"].map { real(harness, $0) },
                "\(strip.items.map { NodePath.basename($0.path) })")
            #expect(strip.current == 3)
            // Their previews come the first time, without a step.
            #expect(await waitUntil { strip.previewCount >= 3 }, "\(strip.previewCount) previews")
            let lists = strip.listsShown
            strip.onChoose(5, .plain)
            #expect(
                await waitUntil {
                    viewer.path == real(harness, "c.jpg") && strip.current == 5 && viewer.pictures.main.drawn != nil
                })
            #expect(tab.activePane.content.selection.paths == [real(harness, "c.jpg")])
            // A step among the same files moves the ring alone; another list of files is shown anew.
            #expect(strip.listsShown == lists)
            try TestPictures.writeJPEG(width: 200, height: 150, color: .blue, to: harness.folder.appending("b2.jpg"))
            tab.perform(.refreshOrApplySearchSort)
            #expect(await waitUntil { strip.items.contains { $0.path == real(harness, "b2.jpg") } })
            #expect(strip.listsShown > lists && strip.current == 6)
            try press("f", 3, in: tab)
            #expect(strip.isHidden && !tab.preferences.textViewerSettings.pictureTools.filmstrip)
            try press("f", 3, in: tab)
            #expect(!strip.isHidden)
        }

        // The viewer draws the background of the pane's preview view behind the picture: from the other views,
        // Preview Grid's, which View ▸ Background Behind Pictures sets while the file shows. The bar's menus have no
        // background, and the Picture menu lists what a RAW shows in the menu itself.
        @Test func theBackgroundBehindPicturesIsDrawnBehindThePicture() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "a.jpg") {
                try TestPictures.writeJPEG(width: 200, height: 150, color: .blue, to: harness.folder.appending("a.jpg"))
            }
            let viewer = try open(real(harness, "a.jpg"), in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            let stage = viewer.pictures.stage
            #expect(stage.layer?.backgroundColor == nil)
            #expect(tab.canPerform(.pictureBackgroundBlack))
            tab.perform(.pictureBackgroundBlack)
            #expect(await waitUntil { stage.layer?.backgroundColor == PictureBackground.black.color?.cgColor })
            // The Viewer view's own, Preview Grid's left as it was.
            #expect(tab.activePane.content.columnState.viewerBackground == .black)
            #expect(tab.activePane.content.columnState.previewLooks.grid.background == .window)
            tab.perform(.pictureBackgroundNeutralGrey)
            #expect(await waitUntil { (stage.layer?.backgroundColor?.components?.first ?? 0) > 0.45 })
            #expect(menuItem("Pictures", in: viewer) == nil && menuItem("Neutral Grey", in: viewer) == nil)
            for shown in RawFilesShow.allCases {
                #expect(menuItem(shown.label, in: viewer)?.state == (shown == .embeddedThenRaw ? .on : .off))
            }
        }

        // First Item and Last Item go to the ends of the folder, from a key given in Settings → Shortcuts (a letter on
        // its own is the viewer's) and from the palette, which dims the one that has nowhere to go; Zoom to 200%, 50%
        // and 25% show the picture at those scales, from a key, the palette or ⋯, and are dimmed at them.
        @Test func firstAndLastFileAndTheTwoZoomsRunFromTheirCommands() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "c.jpg") {
                for (name, color) in [("a.jpg", TestPictures.Color.blue), ("b.jpg", .green), ("c.jpg", .red)] {
                    try TestPictures.writeJPEG(
                        width: 1200, height: 800, color: color, to: harness.folder.appending(name))
                }
            }
            tab.updatePreferences { $0.shortcutOverrides = ["lastViewerFile": ["L"]] }
            let b = real(harness, "b.jpg")
            let viewer = try open(b, in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil })

            #expect(viewer.runBarCommand(.viewerZoom200))
            #expect(abs(slot.imageView.scale - 2) < 0.001)
            #expect(tab.paletteKeyCommandCanRun(.viewerZoom200) == false)
            #expect(tab.runPaletteKeyCommand(.viewerZoom50))
            #expect(abs(slot.imageView.scale - 0.5) < 0.001)
            #expect(!viewer.runBarCommand(.viewerZoom50))
            // ⋯'s item, the menu as made before the zooms.
            let quarter = try #require(menuItem("Zoom to 25%", in: viewer))
            #expect(quarter.isEnabled)
            let menu = try #require(quarter.menu)
            menu.performActionForItem(at: menu.index(of: quarter))
            #expect(abs(slot.imageView.scale - 0.25) < 0.001)
            #expect(tab.paletteKeyCommandCanRun(.viewerZoom25) == false)

            // The folder's items, the harness's own among them, folders too, as the viewer steps through them.
            let items = tab.viewerStrip(of: tab.activePane).items
            let (first, last) = (try #require(items.first), try #require(items.last))
            #expect(first != b && last != b)
            // L, given to Last Item, as the window hands a key to the viewer (`sendEvent`), never sent through it.
            let l = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                    windowNumber: tab.window?.windowNumber ?? 0, context: nil, characters: "l",
                    charactersIgnoringModifiers: "l", isARepeat: false, keyCode: 37))
            #expect(tab.viewerPagesKey(l))
            #expect(await waitUntil { viewer.path == last })
            #expect(tab.paletteKeyCommandCanRun(.lastViewerFile) == false)
            #expect(tab.paletteKeyCommandCanRun(.firstViewerFile) == true)
            #expect(tab.runPaletteKeyCommand(.firstViewerFile))
            #expect(await waitUntil { viewer.path == first })
            #expect(tab.activePane.content.selection.paths == [first])
        }

        // The navigator shows while the picture is zoomed past the pane, from the picture drawn already, its mark
        // following the place and the turn; it goes when the picture fits again, and the Picture menu's Navigator, which
        // Settings keeps, turns it off. Stepping at 100% keeps it, with the next picture; in Compare each picture has
        // its own.
        @Test func theNavigatorShowsWhileZoomedFromThePictureDrawn() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "b.jpg") {
                try TestPictures.writeJPEG(
                    width: 3000, height: 2000, color: .blue, to: harness.folder.appending("a.jpg"))
                try TestPictures.writeJPEG(
                    width: 3000, height: 2000, color: .green, to: harness.folder.appending("b.jpg"))
            }
            let (a, b) = (real(harness, "a.jpg"), real(harness, "b.jpg"))
            let viewer = try open(a, in: tab)
            let slot = viewer.pictures.main
            let navigator = slot.panel.navigator
            #expect(await waitUntil { slot.drawn != nil })
            try #require(tab.window).layoutIfNeeded()
            #expect(tab.preferences.textViewerSettings.pictureTools.navigator)
            // Fitted: none.
            #expect(navigator.isHidden && navigator.image == nil)
            #expect(viewer.runPictureCommand(.viewerZoom))
            #expect(slot.imageView.isActualSize && slot.imageView.isLargerThanPane)
            // Zoomed: the picture drawn, the same one, not one made for it.
            #expect(!navigator.isHidden)
            #expect(navigator.image === slot.drawn?.image)
            #expect(menuItem("Navigator", in: viewer)?.state == .on)
            // Moved, the mark follows.
            slot.imageView.show(place: (1, CGPoint(x: 0, y: 0)))
            try #require(tab.window).layoutIfNeeded()
            #expect(navigator.markRect.origin == .zero, "\(navigator.markRect)")
            // Turned, the overview stands on its end.
            let upright = navigator.frame.size
            #expect(viewer.runPictureCommand(.viewerRotateRight))
            try #require(tab.window).layoutIfNeeded()
            #expect(navigator.frame.size == NSSize(width: upright.height, height: upright.width))
            #expect(viewer.runPictureCommand(.viewerRotateLeft))

            // Turned off, kept by Settings, and on again.
            #expect(viewer.runPictureCommand(.viewerNavigator))
            #expect(navigator.isHidden && navigator.image == nil)
            #expect(!tab.preferences.textViewerSettings.pictureTools.navigator)
            #expect(menuItem("Navigator", in: viewer)?.state == .off)
            #expect(viewer.runPictureCommand(.viewerNavigator))
            #expect(!navigator.isHidden && tab.preferences.textViewerSettings.pictureTools.navigator)

            // The next file opens at 100%, its own picture in the navigator.
            #expect(tab.runPaletteKeyCommand(.nextViewerFile))
            #expect(await waitUntil { viewer.path == b && slot.drawn != nil })
            #expect(slot.imageView.isActualSize)
            #expect(!navigator.isHidden && navigator.image === slot.drawn?.image)

            // In Compare, each picture has its own, the select's under its caption.
            #expect(viewer.runPictureCommand(.viewerCompare))
            let candidate = viewer.pictures.candidate
            #expect(await waitUntil { candidate.drawn != nil && candidate.imageView.isActualSize })
            try #require(tab.window).layoutIfNeeded()
            #expect(await waitUntil { !candidate.panel.navigator.isHidden })
            #expect(candidate.panel.navigator.image === candidate.drawn?.image)
            #expect(navigator.frame.minY > slot.panel.caption.frame.maxY)
            viewer.endCompare()

            // The select alone again, fitted: gone, holding no picture.
            tab.activePane.content.select(paths: [b])
            #expect(await waitUntil { !viewer.showsSeveral && viewer.path == b && slot.drawn != nil })
            // It opens at 100%, as the pane last zoomed; Z fits it.
            #expect(slot.imageView.isActualSize)
            #expect(viewer.runPictureCommand(.viewerZoom))
            #expect(slot.imageView.fits)
            #expect(navigator.isHidden && navigator.image == nil)
        }

        // A RAW zoomed while its embedded JPEG shows: the navigator shows that, then the RAW rendered once it is drawn
        // in its place, the picture drawn each time.
        @Test func theNavigatorOfARawFollowsTheVersionDrawn() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "r.dng") {
                try TestPictures.writeDNG(
                    width: 3000, height: 2000, raw: .green, embedded: .red, embeddedWidth: 1500,
                    to: harness.folder.appending("r.dng"))
            }
            let viewer = try open(real(harness, "r.dng"), in: tab)
            let slot = viewer.pictures.main
            let navigator = slot.panel.navigator
            #expect(await waitUntil { slot.drawn != nil })
            try #require(tab.window).layoutIfNeeded()
            #expect(viewer.runPictureCommand(.viewerZoom))
            #expect(!navigator.isHidden && navigator.image === slot.drawn?.image)
            #expect(await waitUntil { slot.badge == .raw(.nothing) && !slot.isRendering })
            #expect(navigator.image === slot.drawn?.image)
            #expect(isGreen(navigator.image.flatMap { TestPictures.middleColor(of: $0) }))
        }

        // ⌘⌫ on a file in the Viewer view: the next file shows, and the file goes to the Trash.
        @Test func moveToTrashGoesOnToTheNextFile() async throws {
            PreparingSheet.isEnabled = false
            let harness = try ExplorerHarness.windowless()
            let writes = try harness.writeOperations()
            defer { withExtendedLifetime(writes) {} }
            let tab = try await tab(harness, last: "c.jpg") {
                for name in ["a", "b", "c"] {
                    try TestPictures.writeJPEG(
                        width: 200, height: 150, color: .blue, to: harness.folder.appending("\(name).jpg"))
                }
            }
            let (a, b) = (real(harness, "a.jpg"), real(harness, "b.jpg"))
            let viewer = try open(a, in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            #expect(tab.canPerform(.trashSelection))
            tab.perform(.trashSelection)
            #expect(await waitUntil { viewer.path == b })
            #expect(await waitUntil { !FileManager.default.fileExists(atPath: a) && !tab.isWriteLocked })
            #expect(tab.activePane.viewer === viewer && viewer.gone == nil)
            // From the last file, the one before it shows: the steps don't go round to the first.
            let files = tab.viewerStrip(of: tab.activePane).files
            let (last, beforeLast) = (try #require(files.last), files[files.count - 2])
            while tab.stepFile(by: 1, beeps: false) {}
            #expect(await waitUntil { viewer.path == last })
            tab.perform(.trashSelection)
            #expect(await waitUntil { viewer.path == beforeLast }, "\(viewer.path ?? "")")
            #expect(await waitUntil { !FileManager.default.fileExists(atPath: last) && !tab.isWriteLocked })
            await harness.close()
        }

        // MARK: Moving one picture alone, faces and focus peaking

        /// Drags the picture `view` shows by `by`, in the window's points, with ⌥ held or not: the events the mouse
        /// gives, handed to the view under the pointer, as the window would.
        private func drag(
            _ view: ViewerImageView, by: NSSize, option: Bool, in tab: MainWindowController
        ) throws {
            let window = try #require(tab.window)
            let start = view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
            let modifiers: NSEvent.ModifierFlags = option ? [.option] : []
            let end = NSPoint(x: start.x + by.width, y: start.y + by.height)
            // The window's frame view, whose own coordinates are the window's: what a hit test is asked in.
            let frameView = try #require(window.contentView?.superview)
            let target = try #require(frameView.hitTest(start))
            #expect(target.isDescendant(of: view), "\(target)")
            target.mouseDown(
                with: try #require(MouseEvents.event(.leftMouseDown, at: start, in: window, modifiers: modifiers)))
            for step in 1...4 {
                let share = CGFloat(step) / 4
                let point = NSPoint(x: start.x + by.width * share, y: start.y + by.height * share)
                target.mouseDragged(
                    with: try #require(
                        MouseEvents.event(.leftMouseDragged, at: point, in: window, modifiers: modifiers)))
            }
            target.mouseUp(
                with: try #require(MouseEvents.event(.leftMouseUp, at: end, in: window, modifiers: modifiers)))
        }

        // Sync Pictures, on at first, moves Compare's two as one: a plain drag moves both the same distance, each
        // keeping its own place against the other, and an ⌥-drag moves one alone. L turns it off, moving nothing: a
        // plain drag then moves one, an ⌥-drag both, and Z zooms the candidate, the lead, alone. On again, Z lines them
        // up.
        @Test func syncPicturesMovesComparesTwoAsOne() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "2.jpg") {
                for (index, color) in [TestPictures.Color.red, .green].enumerated() {
                    try TestPictures.writeJPEG(
                        width: 3000, height: 2000, color: color, to: harness.folder.appending("\(index + 1).jpg"))
                }
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try #require(tab.window).layoutIfNeeded()
            #expect(!viewer.pictureCommandApplies(.viewerSyncPictures), "one picture shown")
            try press("c", 8, in: tab)
            #expect(await waitUntil { viewer.isComparing && viewer.pictures.candidate.drawn != nil })
            #expect(viewer.pictureCommandApplies(.viewerSyncPictures) && viewer.settings.pictureTools.sync)
            try press("z", 6, in: tab)
            let select = viewer.pictures.main.imageView
            let candidate = viewer.pictures.candidate.imageView
            #expect(select.isActualSize && candidate.isActualSize)
            let before = (select.place.middle, candidate.place.middle)
            #expect(abs(before.0.x - before.1.x) < 0.001)

            // ⌥ moves one alone.
            try drag(candidate, by: NSSize(width: 120, height: 0), option: true, in: tab)
            #expect(abs(select.place.middle.x - before.0.x) < 0.0001, "\(select.place.middle)")
            #expect(candidate.place.middle.x < before.1.x - 0.01, "\(candidate.place.middle)")
            #expect(viewer.pictures.candidate.panel.caption.stringValue == "Candidate: 2.jpg")
            let difference = candidate.place.middle.x - select.place.middle.x

            // A plain drag moves both, the difference kept.
            try drag(select, by: NSSize(width: -80, height: 0), option: false, in: tab)
            #expect(select.place.middle.x > before.0.x + 0.005)
            #expect(abs(candidate.place.middle.x - select.place.middle.x - difference) < 0.002)

            // L turns Sync Pictures off, moving nothing.
            let placed = (select.place.middle, candidate.place.middle)
            try press("l", 37, in: tab)
            #expect(!viewer.settings.pictureTools.sync)
            #expect(select.place.middle == placed.0 && candidate.place.middle == placed.1)
            try drag(select, by: NSSize(width: 60, height: 0), option: false, in: tab)
            #expect(select.place.middle.x < placed.0.x - 0.005 && candidate.place.middle == placed.1)
            let alone = select.place.middle
            try drag(select, by: NSSize(width: 60, height: 0), option: true, in: tab)
            #expect(select.place.middle.x < alone.x - 0.005 && candidate.place.middle.x < placed.1.x - 0.005)
            // Z acts on the lead alone: the candidate fits, the select stays at 100%.
            try press("z", 6, in: tab)
            #expect(candidate.fit != .none && select.isActualSize)

            // On again: Z on the select zooms both to its zoom at the same place of each.
            try press("l", 37, in: tab)
            #expect(viewer.settings.pictureTools.sync && candidate.fit != .none && select.isActualSize)
            try press("z", 6, in: tab)
            #expect(select.fit != .none && candidate.fit != .none)
            try press("z", 6, in: tab)
            #expect(select.isActualSize && candidate.isActualSize)
            #expect(abs(select.place.middle.x - candidate.place.middle.x) < 0.001)
        }

        /// A click in the middle of `view`, with ⌥ held where `option` says, as the system sends it.
        /// A double-click in the middle of `view`, ⌥ held where `option`: its two clicks, the second's count 2, as the
        /// mouse makes them.
        private func doubleClick(_ view: ViewerImageView, option: Bool, in tab: MainWindowController) throws {
            let window = try #require(tab.window)
            let point = view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
            let modifiers: NSEvent.ModifierFlags = option ? [.option] : []
            let frameView = try #require(window.contentView?.superview)
            let target = try #require(frameView.hitTest(point))
            #expect(target.isDescendant(of: view), "\(target)")
            for count in 1...2 {
                target.mouseDown(
                    with: try #require(
                        MouseEvents.event(
                            .leftMouseDown, at: point, in: window, clickCount: count, modifiers: modifiers)))
                target.mouseUp(
                    with: try #require(
                        MouseEvents.event(.leftMouseUp, at: point, in: window, clickCount: count, modifiers: modifiers))
                )
            }
        }

        // With Sync Pictures on, an ⌥-double-click zooms one picture alone; a window made larger then fits the select
        // again as a layout does, which zooms nothing else (only what the person does moves the others); a plain
        // double-click on the select lines both up at 100%, at the same place of each.
        @Test func syncFollowsOnlyWhatThePersonDoes() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "2.jpg") {
                for (index, color) in [TestPictures.Color.red, .green].enumerated() {
                    try TestPictures.writeJPEG(
                        width: 3000, height: 2000, color: color, to: harness.folder.appending("\(index + 1).jpg"))
                }
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            let window = try #require(tab.window)
            window.layoutIfNeeded()
            try press("c", 8, in: tab)
            #expect(await waitUntil { viewer.isComparing && viewer.pictures.candidate.drawn != nil })
            window.layoutIfNeeded()
            let select = viewer.pictures.main.imageView
            let candidate = viewer.pictures.candidate.imageView
            #expect(select.fit != .none && candidate.fit != .none)

            try doubleClick(candidate, option: true, in: tab)
            #expect(candidate.isActualSize && select.fit != .none)

            var frame = window.frame
            frame.size.width += 200
            window.setFrame(frame, display: false)
            window.layoutIfNeeded()
            #expect(select.fit != .none && candidate.isActualSize)

            try doubleClick(select, option: false, in: tab)
            #expect(select.isActualSize && candidate.isActualSize)
            #expect(abs(select.place.middle.x - candidate.place.middle.x) < 0.001)
            #expect(abs(select.place.middle.y - candidate.place.middle.y) < 0.001)
        }

        // ⌃P marks the edges in focus over the picture, from the picture drawn; a picture of one color has none to
        // mark; ⌃P again takes them away, and the pane keeps the tool on or off.
        @Test func focusPeakingMarksTheEdgesOfThePictureShown() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "2.jpg") {
                try TestPictures.writeJPEG(
                    width: 1600, height: 1200, color: .grey, blackColumns: 400, to: harness.folder.appending("1.jpg"))
                try TestPictures.writeJPEG(
                    width: 1600, height: 1200, color: .grey, to: harness.folder.appending("2.jpg"))
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            #expect(viewer.pictureCommandApplies(.viewerFocusPeaking))
            #expect(viewer.pictures.main.imageView.peaking == nil)
            try press("p", 35, .control, in: tab)
            #expect(viewer.settings.pictureTools.focusPeaking)
            #expect(await waitUntil { viewer.pictures.main.imageView.peaking != nil })
            // The next picture, of one color: nothing marked.
            try press(arrow(NSRightArrowFunctionKey), 124, in: tab)
            #expect(await waitUntil { viewer.path == real(harness, "2.jpg") && viewer.pictures.main.drawn != nil })
            try await Task.sleep(for: .milliseconds(300))
            #expect(viewer.pictures.main.imageView.peaking == nil)
            try press(arrow(NSLeftArrowFunctionKey), 123, in: tab)
            #expect(await waitUntil { viewer.pictures.main.imageView.peaking != nil })
            try press("p", 35, .control, in: tab)
            #expect(!viewer.settings.pictureTools.focusPeaking && viewer.pictures.main.imageView.peaking == nil)
        }

        // A picture left for a file that isn't one: the slot keeps no focus peaking's marks of it.
        @Test func focusPeakingGoesWithThePicture() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "2.txt") {
                try TestPictures.writeJPEG(
                    width: 1600, height: 1200, color: .grey, blackColumns: 400, to: harness.folder.appending("1.jpg"))
                try "notes\n".write(to: harness.folder.appending("2.txt"), atomically: true, encoding: .utf8)
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let image = viewer.pictures.main.imageView
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try press("p", 35, .control, in: tab)
            #expect(await waitUntil { image.peaking != nil })
            try press(arrow(NSRightArrowFunctionKey), 124, in: tab)
            #expect(await waitUntil { viewer.isText })
            #expect(image.peaking == nil && image.image == nil)
            try press(arrow(NSLeftArrowFunctionKey), 123, in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil && image.peaking != nil })
            try press("p", 35, .control, in: tab)
            #expect(!viewer.settings.pictureTools.focusPeaking)
        }

        // Zoomed past the picture drawn onto a part with nothing sharp in it: the part's marks are none, and the marks
        // of the picture drawn, made smaller, give way all the same, so a soft part isn't marked sharp.
        @Test func focusPeakingOfAPartWithNothingSharpMarksNothing() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "big.jpg") {
                try TestPictures.writeJPEG(
                    width: 8000, height: 5000, color: .grey, blackColumns: 4000, to: harness.folder.appending("big.jpg")
                )
            }
            let viewer = try open(real(harness, "big.jpg"), in: tab)
            let view = viewer.pictures.main.imageView
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try #require(tab.window).layoutIfNeeded()
            try press("p", 35, .control, in: tab)
            #expect(await waitUntil { view.peaking != nil && view.showsPeakingOfPictureDrawn })
            // At 100% on the grey, far from the edge between black and grey.
            view.show(place: (1, CGPoint(x: 0.85, y: 0.5)))
            #expect(await waitUntil(timeout: .seconds(60)) { view.detailPeakingRect != nil })
            #expect(view.detailPeaking == nil && !view.showsPeakingOfPictureDrawn)
            #expect(try #require(view.detailPeakingRect).minX > 4000)
            try press("p", 35, .control, in: tab)
            #expect(view.detailPeakingRect == nil && view.peaking == nil)
        }

        // A picture larger than the screen zoomed to 100%: the part shown is marked at its own pixels, the part on
        // screen and a margin, not the whole picture, and the marks of the picture drawn give way to them.
        @Test func focusPeakingMarksThePartShownAtItsOwnPixels() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "big.jpg") {
                try TestPictures.writeJPEG(
                    width: 8000, height: 5000, color: .grey, blackColumns: 4000, to: harness.folder.appending("big.jpg")
                )
            }
            let viewer = try open(real(harness, "big.jpg"), in: tab)
            let view = viewer.pictures.main.imageView
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try #require(tab.window).layoutIfNeeded()
            try press("p", 35, .control, in: tab)
            #expect(await waitUntil { view.peaking != nil })
            try press("z", 6, in: tab)
            #expect(await waitUntil(timeout: .seconds(60)) { view.detailPeaking != nil })
            let rect = try #require(view.detailPeakingRect)
            #expect(
                rect.contains(view.visiblePixelRect.integral.insetBy(dx: 1, dy: 1)), "\(rect) \(view.visiblePixelRect)")
            #expect(rect.width < 8000 && rect.height <= 5000)
            // Fitted again, the picture drawn's marks show whole, the part's gone.
            try press("z", 6, in: tab)
            #expect(await waitUntil { view.detailPeaking == nil && view.peaking != nil })
            try press("p", 35, .control, in: tab)
            #expect(view.detailPeaking == nil && view.peaking == nil)
        }

        // ⇧Z on a picture with no face and no subject: it beeps once Vision has looked, nothing moves, and the walk
        // hasn't begun.
        @Test func zoomToNextFaceWithNoFaceLeavesThePictureFitted() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "1.jpg") {
                try TestPictures.writeJPEG(
                    width: 1600, height: 1200, color: .blue, to: harness.folder.appending("1.jpg"))
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            #expect(viewer.pictureCommandApplies(.viewerZoomToFace))
            #expect(FaceFinder.faces(in: try #require(viewer.pictures.main.drawn?.image)).isEmpty)
            viewer.pictures.main.subjectFinder = { _ in [] }
            var beeps = 0
            viewer.pictures.faceBeep = { beeps += 1 }
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { beeps == 1 })
            #expect(viewer.pictures.main.imageView.fit != .none && viewer.pictures.faceRank == nil)
        }

        // ⇧Z pressed again while Vision still looks at the picture waits for what it finds rather than looking again;
        // faces found in a picture read again meanwhile (changed on disk) aren't taken for its faces.
        @Test func theFacesAreLookedForOnceAndOnlyForThePictureShown() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "1.jpg") {
                try TestPictures.writeJPEG(
                    width: 1600, height: 1200, color: .blue, to: harness.folder.appending("1.jpg"))
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil })
            let gate = FacesGate()
            let face = PictureFace(box: CGRect(x: 0.6, y: 0.4, width: 0.1, height: 0.1))
            slot.faceFinder = { _ in await gate.look(finding: [face]) }
            // No subject either, where its faces are let go: a beep.
            slot.subjectFinder = { _ in [] }
            for _ in 0..<3 { try press("Z", 6, .shift, in: tab) }
            #expect(await waitUntil { gate.looks == 1 })
            try await Task.sleep(for: .milliseconds(100))
            #expect(gate.looks == 1)
            gate.open()
            #expect(await waitUntil { viewer.pictures.faceRank == 0 })
            #expect(slot.imageView.place.middle.x > 0.6)

            // Read again as the file changed (a new date), the picture's faces are looked for anew once it is read; read
            // again once more while they are, what that look finds is of the picture as it was, and let go: no face, a
            // beep. (Read again with nothing changed but its sidecar, its faces are kept: below.)
            try press("z", 6, in: tab)
            #expect(slot.imageView.fit != .none && viewer.pictures.faceRank == nil)
            gate.close()
            try FileManager.default.setAttributes(
                [.modificationDate: Date().addingTimeInterval(60)], ofItemAtPath: real(harness, "1.jpg"))
            slot.readAgain()
            #expect(await waitUntil { slot.isReadNow && slot.drawn != nil })
            var beeps = 0
            viewer.pictures.faceBeep = { beeps += 1 }
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { gate.looks == 2 })
            slot.readAgain()
            gate.open()
            #expect(await waitUntil { beeps == 1 })
            #expect(viewer.pictures.faceRank == nil && slot.imageView.fit != .none)

            // Read again with its file unchanged (a sidecar's stars changed): what was found stays, nothing looked at
            // again.
            let looks = gate.looks
            slot.takeFaces([face])
            slot.readAgain()
            #expect(await waitUntil { slot.isReadNow && slot.drawn != nil })
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { viewer.pictures.faceRank == 0 })
            #expect(gate.looks == looks)
        }

        // Zoomed in, ⇧Z, then Z fitting the picture while Vision still looks at it: the fit stands, the faces found
        // after it don't zoom the picture back in.
        @Test func aFitWhileTheFacesAreLookedForStands() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "1.jpg") {
                try TestPictures.writeJPEG(
                    width: 1600, height: 1200, color: .blue, to: harness.folder.appending("1.jpg"))
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil })
            let gate = FacesGate()
            let face = PictureFace(box: CGRect(x: 0.6, y: 0.4, width: 0.1, height: 0.1))
            slot.faceFinder = { _ in await gate.look(finding: [face]) }
            #expect(viewer.zoom(to: 2))
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { gate.looks == 1 })
            try press("z", 6, in: tab)
            #expect(slot.imageView.fit != .none)
            gate.open()
            try await Task.sleep(for: .milliseconds(200))
            #expect(slot.imageView.fit != .none && viewer.pictures.faceRank == nil)
        }

        // ⇧Z on a picture with no face goes to its subjects, the largest first, round, as it goes round faces, each
        // outlined while the picture stays zoomed in, the status bar saying which; fitted again, the outline goes.
        @Test func withNoFaceZoomToNextFaceGoesToTheSubjects() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "1.jpg") {
                try TestPictures.writeJPEG(
                    width: 1600, height: 1200, color: .blue, to: harness.folder.appending("1.jpg"))
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil })
            slot.takeFaces([])
            let large = CGRect(x: 0.5, y: 0.4, width: 0.3, height: 0.3)
            let small = CGRect(x: 0.1, y: 0.1, width: 0.1, height: 0.1)
            slot.takeSubjects([large, small])
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { viewer.pictures.faceRank == 0 && slot.imageView.fit == .none })
            #expect(slot.subjectShown == large && slot.panel.marks.subject == large)
            #expect(viewer.pictures.walkNote == "Subject 1 of 2 · no faces")
            // ⇧A on a picture with no focus point beeps and leaves the walk through the subjects as it was.
            slot.takeFocusAreas([])
            var beeps = 0
            viewer.pictures.faceBeep = { beeps += 1 }
            try press("A", 0, .shift, in: tab)
            #expect(await waitUntil { beeps == 1 })
            #expect(viewer.pictures.faceRank == 0 && slot.subjectShown == large)
            #expect(await waitUntil { viewer.lastStatus?.contains("Subject 1 of 2 · no faces") == true })
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { viewer.pictures.faceRank == 1 && slot.subjectShown == small })
            try press("Z", 6, [.shift, .option], in: tab)
            #expect(await waitUntil { viewer.pictures.faceRank == 0 && slot.subjectShown == large })
            try press("z", 6, in: tab)
            #expect(slot.imageView.fit != .none && slot.subjectShown == nil && slot.panel.marks.subject == nil)
            #expect(viewer.pictures.walkNote == nil)
            // A picture with faces walks them, never its subjects.
            slot.takeFaces([PictureFace(box: CGRect(x: 0.2, y: 0.2, width: 0.1, height: 0.1))])
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { viewer.pictures.faceRank == 0 && slot.imageView.fit == .none })
            #expect(slot.subjectShown == nil && viewer.pictures.walkNote == nil)
        }

        // ⇧Z goes round the faces at the zoom the picture has, ⌥⇧Z the other way; a picture fitted takes the zoom last
        // chosen in the pane, at first 100%.
        @Test func theFacesGoRoundAtTheZoomChosen() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "1.jpg") {
                try TestPictures.writeJPEG(
                    width: 1600, height: 1200, color: .blue, to: harness.folder.appending("1.jpg"))
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let pictures = viewer.pictures
            let image = pictures.main.imageView
            #expect(await waitUntil { pictures.main.drawn != nil })
            pictures.main.takeFaces([
                PictureFace(box: CGRect(x: 0.1, y: 0.4, width: 0.1, height: 0.1)),
                PictureFace(box: CGRect(x: 0.7, y: 0.4, width: 0.1, height: 0.1)),
            ])
            #expect(viewer.pictureCommandApplies(.viewerZoomToPreviousFace))
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { pictures.faceRank == 0 })
            #expect(abs(image.scale - 1) < 0.001 && image.place.middle.x < 0.5)
            #expect(viewer.zoom(to: 2))
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { pictures.faceRank == 1 })
            #expect(abs(image.scale - 2) < 0.001 && image.place.middle.x > 0.5)
            // After the last, the first again, still at 200%.
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { pictures.faceRank == 0 })
            #expect(abs(image.scale - 2) < 0.001)
            // Fitted, then ⇧Z: at the zoom last chosen in the pane; ⌥⇧Z goes back round to the last.
            try press("z", 6, in: tab)
            #expect(image.fit != .none && pictures.faceRank == nil)
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { pictures.faceRank == 0 })
            #expect(abs(image.scale - 2) < 0.001)
            try press("Z", 6, [.shift, .option], in: tab)
            #expect(await waitUntil { pictures.faceRank == 1 })
            try press("Z", 6, [.shift, .option], in: tab)
            #expect(await waitUntil { pictures.faceRank == 0 })
        }

        // ⇧Z, then Z fitting the picture again: the walk starts over, and Compare begun after it opens both pictures
        // fitted, the candidate not sent to a face of the rank left from before.
        @Test func aPictureFittedAgainStartsTheFacesOver() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "2.jpg") {
                for name in ["1.jpg", "2.jpg"] {
                    try TestPictures.writeJPEG(
                        width: 1600, height: 1200, color: .blue, to: harness.folder.appending(name))
                }
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let pictures = viewer.pictures
            #expect(await waitUntil { pictures.main.drawn != nil })
            pictures.main.takeFaces([PictureFace(box: CGRect(x: 0.2, y: 0.2, width: 0.1, height: 0.1))])
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { pictures.faceRank == 0 })
            #expect(pictures.main.imageView.fit == .none)
            try press("z", 6, in: tab)
            #expect(pictures.main.imageView.fit != .none && pictures.faceRank == nil)
            try press("c", 8, in: tab)
            #expect(await waitUntil { viewer.isComparing && pictures.candidate.drawn != nil })
            try await Task.sleep(for: .milliseconds(300))
            #expect(pictures.candidate.imageView.fit != .none)
        }

        /// A face at `x` across the middle of a picture, its eyes at `x`.
        private func face(at x: CGFloat) -> PictureFace {
            PictureFace(box: CGRect(x: x - 0.03, y: 0.45, width: 0.06, height: 0.08), eyes: CGPoint(x: x, y: 0.5))
        }

        // In Compare each picture takes its own face at the walk's step, round its own faces (the owner, 2026-12-05): a
        // select with one face stays on it while the candidate's three go round, though one is in the select's spot.
        @Test func compareWalksEachPicturesOwnFaces() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "2.jpg") {
                for name in ["1.jpg", "2.jpg"] {
                    try TestPictures.writeJPEG(
                        width: 1600, height: 1200, color: .blue, to: harness.folder.appending(name))
                }
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let pictures = viewer.pictures
            #expect(await waitUntil { pictures.main.drawn != nil })
            try press("c", 8, in: tab)
            #expect(await waitUntil { viewer.isComparing && pictures.candidate.drawn != nil })
            pictures.main.takeFaces([face(at: 0.5)])
            pictures.candidate.takeFaces([face(at: 0.35), face(at: 0.5), face(at: 0.65)])
            let gap = { pictures.candidate.imageView.place.middle.x - pictures.main.imageView.place.middle.x }
            for (rank, expected) in [(0, -0.15), (0, 0.0), (0, 0.15), (0, -0.15)] {
                try press("Z", 6, .shift, in: tab)
                #expect(await waitUntil { pictures.faceRank == rank && abs(gap() - expected) < 0.002 }, "\(gap())")
            }
            try press("Z", 6, [.shift, .option], in: tab)
            #expect(await waitUntil { abs(gap() - 0.15) < 0.002 }, "back: the candidate's last face")
        }

        // In Compare the walk goes on as the candidate steps and through Make Select: the count isn't started over by
        // another candidate, nor by the candidate made the select (the owner, 2026-12-05).
        @Test func compareGoesOnCountingAsTheCandidateSteps() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            // A fourth picture, for Make Select to step on to: from the last, it stops.
            let tab = try await tab(harness, last: "4.jpg") {
                for name in ["1.jpg", "2.jpg", "3.jpg", "4.jpg"] {
                    try TestPictures.writeJPEG(
                        width: 1600, height: 1200, color: .blue, to: harness.folder.appending(name))
                }
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let pictures = viewer.pictures
            #expect(await waitUntil { pictures.main.drawn != nil })
            let three = [face(at: 0.2), face(at: 0.5), face(at: 0.8)]
            let one = [face(at: 0.35)]
            pictures.main.faceFinder = { _ in three }
            pictures.candidate.faceFinder = { _ in one }
            try press("c", 8, in: tab)
            #expect(await waitUntil { viewer.isComparing && pictures.candidate.drawn != nil })
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { pictures.faceRank == 0 })
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { pictures.faceRank == 1 })
            // Another candidate: the next ⇧Z is the third face, not the first again.
            try arrow(right: true, in: tab)
            #expect(await waitUntil { viewer.comparePath == real(harness, "3.jpg") && pictures.candidate.drawn != nil })
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { pictures.faceRank == 2 })
            // The candidate made the select: ⌥⇧Z goes back to the second face of the new select, as the count says. Its
            // faces, three, are the file's and go with it to the select.
            pictures.candidate.takeFaces(three)
            try press("s", 1, in: tab)
            #expect(await waitUntil { pictures.main.path == viewer.path && pictures.main.drawn != nil })
            #expect(viewer.isComparing && viewer.path == real(harness, "3.jpg") && pictures.faceRank == 2)
            try press("Z", 6, [.shift, .option], in: tab)
            #expect(await waitUntil { pictures.faceRank == 1 })
        }

        // MARK: The selection

        private func arrow(_ scalar: Int) -> String { String(UnicodeScalar(UInt16(scalar)).map(Character.init) ?? " ") }

        /// A folder of four pictures, the first three of them selected, the first leading.
        private func threeSelected(_ harness: ExplorerHarness) async throws -> (MainWindowController, [String]) {
            let tab = try await tab(harness, last: "4.jpg") {
                for (index, color) in [TestPictures.Color.red, .green, .blue, .grey].enumerated() {
                    try TestPictures.writeJPEG(
                        width: 600, height: 400, color: color, to: harness.folder.appending("\(index + 1).jpg"))
                }
            }
            let chosen = ["1.jpg", "2.jpg", "3.jpg"].map { real(harness, $0) }
            tab.activePane.content.select(paths: chosen)
            tab.activePane.content.selectionChanged(
                ContentSelection(paths: chosen, anchorPath: chosen[0], leadPath: chosen[0]))
            return (tab, chosen)
        }

        // In the Viewer view the commands act on the selection, as in any view: Copy Path copies the three selected
        // while the second shows, and Share… shares them. The List's columns are dimmed in the other views.
        @Test func inTheViewerTheCommandsActOnTheSelection() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, chosen) = try await threeSelected(harness)
            tab.perform(.viewAsIcons)
            #expect(!tab.canPerform(.showSizeColumn))
            tab.perform(.viewAsDetails)
            #expect(tab.canPerform(.showSizeColumn))
            tab.perform(.viewFile)
            let viewer = try #require(tab.activePane.viewer)
            #expect(!tab.canPerform(.showSizeColumn))
            #expect(await waitUntil { viewer.path == chosen[0] && viewer.shownBodyIsPicture })
            #expect(tab.runPaletteKeyCommand(.nextViewerFile))
            #expect(await waitUntil { viewer.path == chosen[1] })
            #expect(tab.activePane.content.selection.paths == chosen)
            for command in [
                AppCommand.copyPath, .renameSelection, .duplicateSelection, .editTags, .shareSelection, .showInFinder,
            ] {
                #expect(tab.canPerform(command), "\(command)")
            }
            // As the list's: Open in Other Pane takes one item, Add to Favorites a folder. Reveal in Folder shows the
            // selection in the view the pane was in before.
            #expect(!tab.canPerform(.openSelectionInOtherPane) && tab.canPerform(.revealInFolder))
            #expect(!tab.canPerform(.toggleFavorite))
            #expect(tab.selectedPaths == chosen)
            tab.perform(.copyPath)
            #expect(harness.pasteboard.string(forType: .string) == chosen.joined(separator: "\n"))
            var shared: [[String]] = []
            tab.showSharePicker = { paths, _, _ in shared.append(paths) }
            tab.perform(.shareSelection)
            tab.shareSelection(from: try #require(tab.window?.contentView))
            #expect(shared == [chosen, chosen])
        }

        // ⌃⌘Y, View ▸ Compare, from the list, does what Space and then C do: two pictures selected open in Compare in
        // the Viewer view, the first the select and the second the candidate. In the Viewer it is the viewer's C, and
        // ends Compare, the candidate alone. One picture selected is compared with the next in the
        // folder, the last with the one before it.
        @Test func compareFromTheListOpensTheSelectedPicturesInCompare() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, chosen) = try await threeSelected(harness)
            tab.activePane.content.select(paths: [chosen[0], chosen[2]])
            #expect(tab.canPerform(.compare))
            tab.perform(.compare)
            let viewer = try #require(tab.activePane.viewer)
            #expect(await waitUntil { viewer.isComparing })
            #expect(viewer.path == chosen[0] && viewer.comparePath == chosen[2])
            #expect(tab.shownViewMode == .viewer)
            // The candidate renamed (F2 takes it): Compare goes on with it under its new name.
            let renamed = real(harness, "3.jpg").replacingOccurrences(of: "/3.jpg", with: "/3 kept.jpg")
            try FileManager.default.moveItem(atPath: chosen[2], toPath: renamed)
            tab.viewersFollow([PathMove(from: chosen[2], to: renamed)])
            #expect(viewer.isComparing && viewer.comparePath == renamed)
            #expect(viewer.pictures.candidate.label.name == "3 kept.jpg")
            try FileManager.default.moveItem(atPath: renamed, toPath: chosen[2])
            tab.viewersFollow([PathMove(from: renamed, to: chosen[2])])
            #expect(tab.canPerform(.compare))
            tab.perform(.compare)
            #expect(await waitUntil { !viewer.isComparing && viewer.path == chosen[2] }, "the candidate alone")
            _ = await tab.closeViewer(in: tab.activePane)
            #expect(tab.activePane.viewer == nil)

            tab.activePane.content.select(paths: [chosen[1]])
            tab.perform(.compare)
            let one = try #require(tab.activePane.viewer)
            #expect(await waitUntil { one.isComparing })
            #expect(one.path == chosen[1] && one.comparePath == chosen[2])
            _ = await tab.closeViewer(in: tab.activePane)

            let last = real(harness, "4.jpg")
            tab.activePane.content.select(paths: [last])
            tab.perform(.compare)
            let fromLast = try #require(tab.activePane.viewer)
            #expect(await waitUntil { fromLast.isComparing })
            #expect(fromLast.path == last && fromLast.comparePath == chosen[2])
            _ = await tab.closeViewer(in: tab.activePane)

            tab.activePane.content.select(paths: [])
            #expect(!tab.canPerform(.compare))

            // Two shown together in the Viewer: Compare of them, the lead the select, the other the candidate; ended,
            // the two show together again.
            tab.activePane.content.select(paths: [chosen[0], chosen[1]])
            #expect(tab.viewFile())
            let two = try #require(tab.activePane.viewer)
            #expect(await waitUntil { two.showsSeveral && two.pictures.severalPictures.count == 2 })
            #expect(tab.canPerform(.compare))
            tab.perform(.compare)
            // The lead, the last selected, is the select.
            #expect(await waitUntil { two.isComparing })
            #expect(two.path == chosen[1] && two.comparePath == chosen[0])
            tab.perform(.compare)
            #expect(await waitUntil { !two.isComparing && two.showsSeveral })
        }

        // MARK: Live Text

        /// A share of the picture as it is drawn now, turned and zoomed (`x` and `y` from its top left), as a point of
        /// the text over it.
        private func textPoint(_ slot: PictureSlot, _ x: CGFloat, _ y: CGFloat) -> NSPoint {
            let text = slot.panel.text
            let drawn = text.convert(slot.imageView.pictureRect, from: slot.imageView)
            return NSPoint(x: drawn.minX + x * drawn.width, y: drawn.minY + y * drawn.height)
        }

        /// Counts the text looked for, and the turns it was looked for at, finding it as the app does.
        private func countingReader(_ slot: PictureSlot) -> TextReaderCalls {
            let calls = TextReaderCalls()
            slot.textReader = { image, quarters in
                calls.turns.append(quarters)
                return await PictureTextReader.analyze(image, quarters: quarters)
            }
            return calls
        }

        // T turns Live Text on: the text of the picture shown is found on the Mac, once, and shown over it, the lines
        // under the pointer taking presses and the rest of the picture not. Off, nothing shows and nothing is found;
        // on again, what was found shows again without looking anew. A picture with no text shows none, and Select All
        // has nothing to select there.
        @Test func liveTextFindsTheTextOfThePictureShownOnce() async throws {
            guard PictureTextReader.isSupported else { return }
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "2.jpg") {
                try TestPictures.writeTextJPEG(
                    lines: ["HARBOR STREET MARKET", "OPEN EVERY SATURDAY"], to: harness.folder.appending("1.jpg"))
                try TestPictures.writeJPEG(
                    width: 1200, height: 800, color: .blue, to: harness.folder.appending("2.jpg"))
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil })
            let calls = countingReader(slot)
            // Off at first: nothing is looked for, nothing shows.
            try await Task.sleep(for: .milliseconds(400))
            #expect(calls.turns.isEmpty && slot.panel.text.isHidden)
            #expect(viewer.pictureCommandApplies(.viewerLiveText))
            #expect(tab.viewerSelectAll(in: tab.activePane) == .pictureArea(choosesTool: true))
            try press("t", 17, in: tab)
            // Still finding the text: nothing to select yet, and the menu's Select All dimmed.
            #expect(tab.viewerSelectAll(in: tab.activePane) == ViewerSelectAll.nothing)
            #expect(tab.menuState.disabledCommands.contains(.editSelectAll))
            #expect(viewer.settings.pictureTools.pointer == .liveText)
            #expect(await waitUntil { slot.pictureText != nil })
            let text = try #require(slot.pictureText)
            #expect(text.contains("HARBOR STREET MARKET") && text.contains("OPEN EVERY SATURDAY"))
            #expect(!slot.panel.text.isHidden && tab.viewerSelectAll(in: tab.activePane) == .pictureText)
            let liveText = viewer.pictureBar.map { $0.on.contains(.liveText) && $0.enabled.contains(.liveText) }
            #expect(liveText == true)
            // The first line, at the picture's top left, takes a press; its empty foot doesn't, and goes to the
            // picture (the hit falls through to it).
            #expect(slot.panel.text.takesPress(at: textPoint(slot, 0.2, 0.1)))
            #expect(!slot.panel.text.takesPress(at: textPoint(slot, 0.8, 0.85)))
            #expect(
                slot.panel.text.hitTest(slot.panel.convert(textPoint(slot, 0.8, 0.85), from: slot.panel.text)) == nil)
            // Off: nothing shows. On again: shown again, not looked for again.
            try press("t", 17, in: tab)
            #expect(slot.panel.text.isHidden && slot.pictureText == nil)
            #expect(tab.viewerSelectAll(in: tab.activePane) == .pictureArea(choosesTool: true))
            try press("t", 17, in: tab)
            #expect(await waitUntil { slot.pictureText != nil })
            #expect(calls.turns == [0])
            // A picture with no text: looked at once, and nothing shows.
            try press(arrow(NSRightArrowFunctionKey), 124, in: tab)
            #expect(await waitUntil { viewer.path == real(harness, "2.jpg") && slot.drawn != nil })
            #expect(await waitUntil { calls.turns.count == 2 && !slot.isReadingText })
            #expect(slot.pictureText == nil && slot.panel.text.isHidden)
            #expect(tab.viewerSelectAll(in: tab.activePane) == ViewerSelectAll.nothing)
        }

        // The text found follows the picture as it turns: found again for the turn it shows at, its first line, at
        // the picture's top left upright, at the top right of the picture turned right; turned back, what was found
        // upright shows again without looking anew.
        @Test func liveTextTurnsWithThePicture() async throws {
            guard PictureTextReader.isSupported else { return }
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "1.jpg") {
                try TestPictures.writeTextJPEG(
                    lines: ["HARBOR STREET MARKET", "OPEN EVERY SATURDAY"], to: harness.folder.appending("1.jpg"))
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil })
            let calls = countingReader(slot)
            try press("t", 17, in: tab)
            #expect(await waitUntil { slot.pictureText != nil })
            try press("r", 15, in: tab)
            #expect(await waitUntil { slot.imageView.rotation.quarters == 1 })
            #expect(await waitUntil { calls.turns == [0, 1] && slot.pictureText != nil })
            // Upright, the first line runs along the top from the left; turned right it runs down the right side.
            #expect(slot.panel.text.takesPress(at: textPoint(slot, 0.88, 0.2)))
            #expect(!slot.panel.text.takesPress(at: textPoint(slot, 0.2, 0.2)))
            #expect(slot.pictureText?.contains("HARBOR STREET MARKET") == true)
            try press("R", 15, .shift, in: tab)
            #expect(await waitUntil { slot.imageView.rotation.quarters == 0 && slot.pictureText != nil })
            #expect(slot.panel.text.takesPress(at: textPoint(slot, 0.2, 0.1)))
            try await Task.sleep(for: .milliseconds(300))
            #expect(calls.turns == [0, 1])
        }

        // Live Text is the picture's shown alone: in Compare and over several its button is gone, its key and menu
        // item don't apply, nothing shows and nothing is looked for; back on one picture, its text shows again.
        @Test func liveTextIsOffInCompareAndOverSeveral() async throws {
            guard PictureTextReader.isSupported else { return }
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "2.jpg") {
                try TestPictures.writeTextJPEG(
                    lines: ["HARBOR STREET MARKET"], to: harness.folder.appending("1.jpg"))
                try TestPictures.writeTextJPEG(lines: ["NEXT MARKET"], to: harness.folder.appending("2.jpg"))
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil })
            let calls = countingReader(slot)
            try press("t", 17, in: tab)
            #expect(await waitUntil { slot.pictureText != nil })
            // Compare's candidate looks for none either.
            viewer.pictures.candidate.textReader = { _, quarters in
                calls.turns.append(10 + quarters)
                return nil
            }
            try press("c", 8, in: tab)
            #expect(await waitUntil { viewer.isComparing })
            #expect(!viewer.pictureCommandApplies(.viewerLiveText))
            #expect(tab.viewerSelectAll(in: tab.activePane) == .items)
            #expect(viewer.pictureBar?.enabled.contains(.liveText) == false && slot.panel.text.isHidden)
            #expect(viewer.pictures.candidate.panel.text.isHidden)
            // Esc ends Compare and shows the two together: still none.
            try press("\u{1b}", 53, in: tab)
            #expect(await waitUntil { viewer.showsSeveral })
            #expect(!viewer.pictureCommandApplies(.viewerLiveText))
            #expect(viewer.pictureBar?.enabled.contains(.liveText) == false)
            #expect(viewer.pictures.severalSlots.allSatisfy { $0.panel.text.isHidden })
            for each in viewer.pictures.severalSlots {
                each.textReader = { _, quarters in
                    calls.turns.append(20 + quarters)
                    return nil
                }
                each.updateLiveText()
            }
            try await Task.sleep(for: .milliseconds(300))
            #expect(calls.turns == [0], "nothing is looked for in Compare or over several")
            // One picture again: its text shows again (its picture drawn anew, found again).
            tab.activePane.content.select(paths: [real(harness, "1.jpg")])
            #expect(await waitUntil { !viewer.showsSeveral && viewer.path == real(harness, "1.jpg") })
            #expect(await waitUntil { slot.pictureText != nil && !slot.panel.text.isHidden })
            #expect(viewer.pictureCommandApplies(.viewerLiveText))
        }

        // Select All with Live Text selects every line found, nothing else changing: the pane's selection, the tool, the
        // zoom; Copy then copies them as plain text. Esc clears the selection first; ⌘A again selects them again. Copy
        // (⌘C) with no text selected copies the picture as it does without Live Text.
        @Test func selectAllWithLiveTextSelectsEveryLineForCopy() async throws {
            guard PictureTextReader.isSupported else { return }
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "2.jpg") {
                try TestPictures.writeTextJPEG(
                    lines: ["HARBOR STREET MARKET", "OPEN EVERY SATURDAY", "CALL AHEAD"],
                    to: harness.folder.appending("1.jpg"))
                try TestPictures.writeJPEG(width: 600, height: 400, color: .blue, to: harness.folder.appending("2.jpg"))
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil })
            let board = NSPasteboard.withUniqueName()
            defer { board.releaseGlobally() }
            viewer.pictures.pasteboard = board
            let pane = tab.activePane
            // While Live Text is finding the text (held here until let go): nothing to select, the item dimmed, ⌘A
            // beeping and leaving Live Text the tool.
            let gate = TextGate()
            gate.isOpen = false
            slot.textReader = { image, quarters in
                await gate.pass()
                return await PictureTextReader.analyze(image, quarters: quarters)
            }
            try press("t", 17, in: tab)
            #expect(await waitUntil { slot.isReadingText })
            #expect(tab.viewerSelectAll(in: pane) == ViewerSelectAll.nothing)
            #expect(tab.menuState.disabledCommands.contains(.editSelectAll))
            #expect(!tab.selectAllInViewer(of: pane, beeps: false))
            #expect(viewer.settings.pictureTools.pointer == .liveText && !slot.panel.area.isActive)
            gate.isOpen = true
            #expect(await waitUntil { slot.pictureText != nil })
            let selected = pane.content.selection
            let scale = slot.imageView.scale
            // The keyboard on the viewer itself, as after a click on its bar: Select All gives it to the picture, so
            // Copy then copies what it selected.
            tab.window?.makeFirstResponder(viewer.view)
            tab.perform(.editSelectAll)
            #expect(slot.panel.text.hasSelection)
            #expect(slot.panel.text.selectedText.contains("HARBOR STREET MARKET"))
            #expect(slot.panel.text.selectedText.contains("OPEN EVERY SATURDAY"))
            #expect(slot.panel.text.selectedText.contains("CALL AHEAD"))
            #expect(pane.content.selection == selected && viewer.settings.pictureTools.pointer == .liveText)
            #expect(slot.imageView.scale == scale && !slot.panel.area.isActive)
            #expect(viewer.copiesWhatIsSelected)
            tab.perform(.editCopy)
            let text = try #require(board.string(forType: .string))
            #expect(text.contains("HARBOR STREET MARKET") && text.contains("CALL AHEAD"))
            #expect(text.split(whereSeparator: \.isNewline).count == 3, "\(text)")
            // Esc clears the selection, Live Text staying on; ⌘A selects it all again.
            try press("\u{1b}", 53, in: tab)
            #expect(!slot.panel.text.hasSelection && tab.viewerInView === viewer)
            #expect(viewer.settings.pictureTools.pointer == .liveText && slot.pictureText != nil)
            tab.perform(.editSelectAll)
            #expect(slot.panel.text.hasSelection)
            try press("\u{1b}", 53, in: tab)
            // No text selected: ⌘C copies the file, as over any picture (the window's Copy, not the viewer's), and the
            // canvas's own Copy, should it be sent there, the picture.
            #expect(!slot.panel.text.hasSelection && !viewer.copiesWhatIsSelected)
            NSApp.sendAction(#selector(NSText.copy(_:)), to: slot.imageView.keyboardView, from: nil)
            #expect(board.canReadObject(forClasses: [NSImage.self]) && board.string(forType: .string) == nil)
            // A picture with no text, Live Text on: nothing to select, and ⌘A leaves the tool and the selection be.
            try press(arrow(NSRightArrowFunctionKey), 124, in: tab)
            #expect(
                await waitUntil { viewer.path == real(harness, "2.jpg") && slot.drawn != nil && !slot.isReadingText })
            #expect(tab.viewerSelectAll(in: pane) == ViewerSelectAll.nothing)
            #expect(tab.menuState.disabledCommands.contains(.editSelectAll))
            tab.perform(.editSelectAll)
            #expect(pane.content.selection.paths == [real(harness, "2.jpg")])
            #expect(viewer.settings.pictureTools.pointer == .liveText && !slot.panel.area.isActive)
        }

        // A RAW's text found in its embedded JPEG stays over it while the RAW rendered in its place is looked at, the
        // two the same shape, so the outlines don't blink off and on; turned, the text of the turn before doesn't show
        // meanwhile.
        @Test func theEmbeddedJPEGsTextStaysWhileTheRawRenderedIsLookedAt() async throws {
            guard PictureTextReader.isSupported else { return }
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "d.dng") {
                try TestPictures.writeDNG(
                    width: 600, height: 400, raw: .green, embedded: .red, embeddedWidth: 300,
                    to: harness.folder.appending("d.dng"))
            }
            tab.activePane.changeOwnSettings { $0.rawFiles.show = .embeddedOnly }
            let viewer = try open(real(harness, "d.dng"), in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil && slot.badge == .embedded })
            // The text looked for is a picture of text's, whichever picture is drawn, held at the gate while it is shut.
            let text = try #require(TestPictures.textPicture(lines: ["HARBOR STREET MARKET"]))
            let gate = TextGate()
            slot.textReader = { _, quarters in
                await gate.pass()
                return await PictureTextReader.analyze(text, quarters: quarters)
            }
            try press("t", 17, in: tab)
            #expect(await waitUntil { slot.pictureText != nil })
            let embedded = try #require(slot.panel.text.analysis)
            gate.isOpen = false
            #expect(viewer.runPictureCommand(.viewerRawPreview))
            #expect(await waitUntil { slot.badge == .raw(.nothing) && gate.looks == 2 })
            #expect(slot.panel.text.analysis === embedded && !slot.panel.text.isHidden)
            gate.isOpen = true
            #expect(await waitUntil { slot.panel.text.analysis !== embedded && slot.pictureText != nil })
            // Turned: none meanwhile, then the turn's own.
            gate.isOpen = false
            try press("r", 15, in: tab)
            #expect(await waitUntil { slot.imageView.rotation.quarters == 1 && gate.looks == 3 })
            #expect(slot.panel.text.analysis == nil && slot.panel.text.isHidden)
            gate.isOpen = true
            #expect(await waitUntil { slot.pictureText != nil })
        }

        // Text selected in the picture: ⌘C copies it (the viewer's Copy, not the window's file Copy), Esc clears it
        // and goes back no further, the next Esc leaving the Viewer view; a press on the picture away from the text
        // clears it too.
        @Test func selectedTextIsCopiedAndClearedByEscOrAPress() async throws {
            guard PictureTextReader.isSupported else { return }
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "1.jpg") {
                try TestPictures.writeTextJPEG(
                    lines: ["HARBOR STREET MARKET", "OPEN EVERY SATURDAY"], to: harness.folder.appending("1.jpg"))
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let slot = viewer.pictures.main
            let text = slot.panel.text
            #expect(await waitUntil { slot.drawn != nil })
            let board = NSPasteboard.withUniqueName()
            defer { board.releaseGlobally() }
            viewer.pictures.pasteboard = board
            try press("t", 17, in: tab)
            #expect(await waitUntil { slot.pictureText != nil })
            text.selectLines([0])
            #expect(text.hasSelection && text.selectedText.contains("HARBOR STREET MARKET"))
            #expect(viewer.copiesWhatIsSelected && viewer.performEdit(.editCopy))
            #expect(board.string(forType: .string)?.contains("HARBOR STREET MARKET") == true)
            #expect(board.string(forType: .string)?.contains("SATURDAY") == false)
            // The text view's own Copy, for the keyboard in the text: the selection too.
            board.clearContents()
            #expect(NSApp.sendAction(#selector(NSText.copy(_:)), to: text, from: nil))
            #expect(board.string(forType: .string)?.contains("HARBOR STREET MARKET") == true)
            // Esc: the selection only.
            try press("\u{1b}", 53, in: tab)
            #expect(!text.hasSelection && tab.activePane.viewer === viewer && !viewer.copiesWhatIsSelected)
            // A press on the picture's empty foot reaches the picture, not the text (the window a test has takes no
            // mouse events, so the picture's press is made as its canvas makes it), and clears the selection.
            text.selectLines([1])
            #expect(text.hasSelection, "\(text.text.debugDescription)")
            let window = try #require(tab.window)
            let drawn = slot.imageView.pictureRect
            let foot = slot.imageView.convert(
                NSPoint(x: drawn.minX + drawn.width * 0.8, y: drawn.minY + drawn.height * 0.9), to: nil)
            let pressed = window.contentView?.superview?.hitTest(foot)
            #expect(pressed.map { !$0.isDescendant(of: text) } == true)
            #expect(pressed.map { $0.isDescendant(of: slot.imageView) } == true)
            slot.imageView.onPress()
            #expect(!text.hasSelection)
            // The next Esc goes on: out of the Viewer view.
            try press("\u{1b}", 53, in: tab)
            #expect(await waitUntil { tab.activePane.viewer == nil || tab.activePane.viewer?.view.window == nil })
        }

        // With the keyboard in text a press selected, the Viewer's keys still act, and once the text goes (Live Text
        // off, another file), the keyboard is the picture's again, not lost from the viewer.
        @Test func theKeyboardComesBackFromTheTextAsItGoes() async throws {
            guard PictureTextReader.isSupported else { return }
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "2.jpg") {
                try TestPictures.writeTextJPEG(lines: ["HARBOR STREET MARKET"], to: harness.folder.appending("1.jpg"))
                try TestPictures.writeTextJPEG(lines: ["NEXT MARKET"], to: harness.folder.appending("2.jpg"))
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let slot = viewer.pictures.main
            let text = slot.panel.text
            let window = try #require(tab.window)
            #expect(await waitUntil { slot.drawn != nil })
            try press("t", 17, in: tab)
            #expect(await waitUntil { slot.pictureText != nil })
            // The keyboard in the overlay, as a press on its text leaves it.
            let overlay = try #require(text.subviews.first)
            window.makeFirstResponder(overlay)
            #expect(viewer.keyboardInPictureText)
            try press("t", 17, in: tab)
            #expect(viewer.settings.pictureTools.pointer != .liveText && text.isHidden)
            #expect(window.firstResponder === slot.imageView.keyboardView)
            // On again, in the text again, and a step to the next file: the keyboard stays the viewer's.
            try press("t", 17, in: tab)
            #expect(await waitUntil { slot.pictureText != nil })
            window.makeFirstResponder(overlay)
            try press(arrow(NSRightArrowFunctionKey), 124, in: tab)
            #expect(await waitUntil { viewer.path == real(harness, "2.jpg") })
            #expect(window.firstResponder === slot.imageView.keyboardView)
            try press(arrow(NSLeftArrowFunctionKey), 123, in: tab)
            #expect(await waitUntil { viewer.path == real(harness, "1.jpg") && slot.pictureText != nil })
            // Space pages the picture zoomed in, with the keyboard in the text as on the picture.
            #expect(viewer.zoom(to: 2))
            slot.imageView.move(middle: CGPoint(x: 0.5, y: 0.2))
            let top = slot.imageView.place.middle.y
            window.makeFirstResponder(overlay)
            #expect(viewer.keyboardInPictureText)
            let space = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                    context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49))
            #expect(viewer.pagesKey(space), "Space taken by the viewer with the keyboard in the text")
            #expect(
                await waitUntil { abs(slot.imageView.place.middle.y - top) > 0.05 },
                "\(top) \(slot.imageView.place.middle)")
        }

        // The same file read again (its sidecar's stars changed, say) keeps the text found and shown, a selection in
        // it too, rather than blinking off and looking again; a scroll over the text moves the picture under it.
        @Test func aReadAgainKeepsTheTextAndAScrollOverItMovesThePicture() async throws {
            guard PictureTextReader.isSupported else { return }
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "1.jpg") {
                try TestPictures.writeTextJPEG(
                    lines: ["HARBOR STREET MARKET", "OPEN EVERY SATURDAY"], to: harness.folder.appending("1.jpg"))
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let slot = viewer.pictures.main
            let text = slot.panel.text
            #expect(await waitUntil { slot.drawn != nil })
            let calls = countingReader(slot)
            try press("t", 17, in: tab)
            #expect(await waitUntil { slot.pictureText != nil })
            let shown = try #require(text.analysis)
            text.selectLines([0])
            let drawnBefore = try #require(slot.drawn?.image)
            slot.readAgain()
            #expect(text.analysis === shown && !text.isHidden && text.hasSelection)
            #expect(await waitUntil { slot.isReadNow && slot.drawn?.image !== drawnBefore })
            try await Task.sleep(for: .milliseconds(400))
            // Read and drawn again: the same text, its selection too, not looked for anew.
            #expect(text.analysis === shown && text.hasSelection && calls.turns == [0])
            // Turned while it is read again: the text found upright doesn't lie across the picture turned.
            let drawnSecond = try #require(slot.drawn?.image)
            slot.readAgain()
            try press("r", 15, in: tab)
            #expect(slot.imageView.rotation.quarters == 1 && text.analysis == nil && text.isHidden)
            try press("R", 15, .shift, in: tab)
            // Read again again before the first was drawn: what was found is kept through both.
            slot.readAgain()
            #expect(await waitUntil { slot.isReadNow && slot.drawn?.image !== drawnSecond })
            try await Task.sleep(for: .milliseconds(400))
            // Upright again: what was found upright shows again, not looked for anew.
            #expect(text.analysis === shown)
            #expect(calls.turns == [0])
            // Zoomed in, a scroll over the first line moves the picture.
            #expect(viewer.zoom(to: 1))
            slot.imageView.move(middle: CGPoint(x: 0.3, y: 0.12))
            let before = slot.imageView.place.middle
            let line = textPoint(slot, 0.3, 0.1)
            let inWindow = text.convert(line, to: nil)
            #expect(text.takesPress(at: line))
            let scroll = try #require(
                CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: -120, wheel2: 0, wheel3: 0))
            scroll.location = CGPoint(x: inWindow.x, y: inWindow.y)
            let event = try #require(NSEvent(cgEvent: scroll))
            // To the view over the line, VisionKit's, as the window sends a scroll: it passes it on to the picture.
            let window = try #require(tab.window)
            let over = try #require(window.contentView?.superview?.hitTest(inWindow))
            #expect(over.isDescendant(of: text))
            over.scrollWheel(with: event)
            #expect(await waitUntil { slot.imageView.place.middle != before })
        }

        /// The boxes of the shapes VisionKit draws in `text`'s overlay, in `text`'s points: a selection's highlight
        /// among them.
        private func drawnShapes(in text: PictureTextView) -> [NSRect] {
            guard let host = text.layer else { return [] }
            var boxes: [NSRect] = []
            func walk(_ layer: CALayer) {
                guard !layer.isHidden else { return }
                if let shape = layer as? CAShapeLayer, let path = shape.path, !path.isEmpty {
                    boxes.append(layer.convert(path.boundingBoxOfPath, to: host))
                }
                for sublayer in layer.sublayers ?? [] { walk(sublayer) }
            }
            for sublayer in host.sublayers ?? [] { walk(sublayer) }
            return boxes
        }

        // A selection is drawn on the text selected wherever the picture is: fitted, zoomed in the middle, moved off
        // the middle while zoomed, zoomed further at a corner, at the most zoom, with the window resized, and turned.
        // VisionKit draws a selection as though the picture were in the middle of its overlay, so the overlay is kept
        // about the picture's middle, covering the view: its contents rect in its middle, mapping back to where the
        // picture is drawn, and the lines taking presses where they are drawn.
        @Test func aSelectionIsDrawnOnTheTextWhereverThePictureIs() async throws {
            guard PictureTextReader.isSupported else { return }
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "1.jpg") {
                try TestPictures.writeTextJPEG(
                    lines: ["HARBOR STREET MARKET", "OPEN EVERY SATURDAY"], to: harness.folder.appending("1.jpg"))
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let slot = viewer.pictures.main
            let text = slot.panel.text
            #expect(await waitUntil { slot.drawn != nil })
            try press("t", 17, in: tab)
            #expect(await waitUntil { slot.pictureText != nil })

            /// A box of the picture upright, as shares from its top left, where it is drawn now in `text`.
            func upright(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat = 0, _ height: CGFloat = 0) -> NSRect {
                text.convert(
                    slot.imageView.rect(ofUprightShare: CGRect(x: x, y: y, width: width, height: height)),
                    from: slot.imageView)
            }

            func check(_ state: String, lineInView: Bool = true) async {
                let drawn = text.convert(slot.imageView.pictureRect, from: slot.imageView)
                let frame = text.overlayFrame
                let contents = text.contentsRect
                // About the picture's middle, covering the view.
                #expect(frame.contains(text.bounds), "\(state): \(frame) \(text.bounds)")
                #expect(abs(contents.midX - 0.5) < 0.0001 && abs(contents.midY - 0.5) < 0.0001, "\(state): \(contents)")
                // Mapping back to where the picture is drawn, from where the overlay is.
                let mapped = NSRect(
                    x: frame.minX + contents.minX * frame.width, y: frame.minY + contents.minY * frame.height,
                    width: contents.width * frame.width, height: contents.height * frame.height)
                #expect(
                    abs(mapped.minX - drawn.minX) < 0.01 && abs(mapped.minY - drawn.minY) < 0.01
                        && abs(mapped.width - drawn.width) < 0.01 && abs(mapped.height - drawn.height) < 0.01,
                    "\(state): \(mapped) \(drawn)")
                // The first line takes a press where it is drawn, in view; the empty foot doesn't.
                if lineInView {
                    let onLine = [0.08, 0.12, 0.16].map { NSPoint(x: upright($0, 0.1).midX, y: upright($0, 0.1).midY) }
                        .filter { text.bounds.insetBy(dx: 2, dy: 2).contains($0) }
                    #expect(!onLine.isEmpty && onLine.allSatisfy { text.takesPress(at: $0) }, "\(state): \(onLine)")
                }
                let foot = upright(0.8, 0.85)
                #expect(!text.takesPress(at: NSPoint(x: foot.midX, y: foot.midY)), "\(state)")
                // The first line selected, its highlight is drawn on it: a shape that wasn't there before it was
                // selected (so not a line's outline), no taller across the line than a few lines, whose middle is on
                // the line.
                text.clearSelection()
                let before = drawnShapes(in: text)
                text.selectLines([0])
                #expect(text.selectedText == "HARBOR STREET MARKET", "\(state)")
                let line = upright(0.03, 0.04, 0.8, 0.13)
                let across = slot.imageView.rotation.quarters % 2 == 0 ? \NSRect.height : \NSRect.width
                let drawnOn = await waitUntil {
                    self.drawnShapes(in: text).contains { shape in
                        !before.contains {
                            abs($0.minX - shape.minX) < 0.5 && abs($0.minY - shape.minY) < 0.5
                                && abs($0.width - shape.width) < 0.5 && abs($0.height - shape.height) < 0.5
                        }
                            && shape[keyPath: across] > 0 && shape[keyPath: across] < 3 * line[keyPath: across]
                            && line.contains(NSPoint(x: shape.midX, y: shape.midY))
                    }
                }
                #expect(drawnOn, "\(state): \(line) \(drawnShapes(in: text))")
            }

            await check("fitted")
            // Fitted, the picture is in the middle of the view: the overlay is the view, as before anything moved.
            #expect(abs(text.overlayFrame.width - text.bounds.width) < 0.01)
            #expect(abs(text.overlayFrame.height - text.bounds.height) < 0.01)
            #expect(viewer.zoom(to: 1))
            // Zoomed in the middle: the first line, near the top, is out of view.
            await check("zoomed", lineInView: false)
            // Off the middle: the picture's top left corner in view.
            slot.imageView.move(middle: CGPoint(x: 0.2, y: 0.1))
            #expect(abs(text.convert(slot.imageView.pictureRect, from: slot.imageView).midY - text.bounds.midY) > 50)
            await check("moved")
            #expect(viewer.zoom(to: 3))
            slot.imageView.move(middle: CGPoint(x: 0.15, y: 0.1))
            await check("zoomed further")
            #expect(viewer.zoom(to: 16))
            slot.imageView.move(middle: CGPoint(x: 0.12, y: 0.1))
            await check("at the most zoom")
            // The window resized while zoomed off the middle.
            #expect(viewer.zoom(to: 3))
            slot.imageView.move(middle: CGPoint(x: 0.15, y: 0.1))
            let window = try #require(tab.window)
            let size = window.frame.size
            window.setContentSize(NSSize(width: size.width - 160, height: size.height - 90))
            window.layoutIfNeeded()
            await check("resized")
            // Turned right, its text found again for the turn, zoomed and moved off the middle.
            try press("r", 15, in: tab)
            #expect(await waitUntil { slot.imageView.rotation.quarters == 1 && slot.pictureText != nil })
            // Kept at 3×, the first line, along the right side, is out of view.
            await check("turned", lineInView: false)
            #expect(viewer.zoom(to: 2))
            // Upright (0.15, 0.1) shows at the top right turned right.
            slot.imageView.move(middle: CGPoint(x: 0.9, y: 0.15))
            await check("turned and moved")
        }

        // An animation (a GIF of several frames) has no Live Text: its text would be its first frame's over every
        // frame. T beeps and the item is dimmed.
        @Test func anAnimationHasNoLiveText() async throws {
            guard PictureTextReader.isSupported else { return }
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "a.gif") {
                try TestPictures.writeGIF(
                    width: 200, height: 150, colors: [.red, .blue], to: harness.folder.appending("a.gif"))
            }
            let viewer = try open(real(harness, "a.gif"), in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil })
            tab.updatePreferences { $0.textViewerSettings.pictureTools.pointer = .liveText }
            var settings = viewer.settings
            settings.pictureTools.pointer = .liveText
            viewer.settings = settings
            #expect(slot.isAnimated && !slot.showsLiveText)
            #expect(!viewer.pictureCommandApplies(.viewerLiveText))
            try await Task.sleep(for: .milliseconds(300))
            #expect(!slot.isReadingText && text(slot).isHidden)
        }

        private func text(_ slot: PictureSlot) -> PictureTextView { slot.panel.text }

        // A step through pictures with Live Text on looks for the text of the one stopped on only, as Scores does.
        @Test func aQuickStepFindsTextOnlyInThePictureStoppedOn() async throws {
            guard PictureTextReader.isSupported else { return }
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "4.jpg") {
                for name in ["1.jpg", "2.jpg", "3.jpg", "4.jpg"] {
                    try TestPictures.writeTextJPEG(lines: ["MARKET \(name)"], to: harness.folder.appending(name))
                }
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil })
            let calls = countingReader(slot)
            try press("t", 17, in: tab)
            #expect(await waitUntil { slot.pictureText != nil })
            for _ in 0..<3 { try press(arrow(NSRightArrowFunctionKey), 124, in: tab) }
            #expect(await waitUntil { viewer.path == real(harness, "4.jpg") && slot.drawn != nil })
            #expect(await waitUntil { slot.pictureText?.contains("4") == true })
            try await Task.sleep(for: .milliseconds(300))
            #expect(calls.turns == [0, 0], "the pictures passed before the rest aren't looked at")
        }

        /// A JPEG where its camera says it focused: EXIF's subject area, a box of 160 by 120 pixels around `middle`.
        private func writeFocused(_ url: URL, middle: (Int, Int)?) throws {
            var exif = TestPictures.Exif()
            exif.subjectArea = middle.map { [$0.0, $0.1, 160, 120] }
            try TestPictures.writeJPEG(width: 1600, height: 1200, color: .blue, exif: exif, to: url)
        }

        private func near(_ one: CGRect?, _ other: CGRect) -> Bool {
            guard let one else { return false }
            return [one.minX - other.minX, one.minY - other.minY, one.width - other.width, one.height - other.height]
                .allSatisfy { abs($0) < 0.001 }
        }

        // A turns the focus point on: the area the file records is marked over the picture, and the next picture's
        // too; a picture whose file records none has nothing marked and the status bar says so; A again turns it off,
        // and the pane keeps it as its other tools.
        @Test func theFocusPointIsMarkedWhereTheCameraFocused() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "3.jpg") {
                try writeFocused(harness.folder.appending("1.jpg"), middle: (400, 300))
                try writeFocused(harness.folder.appending("2.jpg"), middle: (1200, 900))
                try writeFocused(harness.folder.appending("3.jpg"), middle: nil)
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil })
            #expect(viewer.pictureCommandApplies(.viewerFocusPoint))
            // Off at first: nothing read, nothing marked.
            #expect(slot.panel.marks.focus.isEmpty && slot.focusAreas == nil)
            try press("a", 0, in: tab)
            #expect(viewer.settings.pictureTools.focusPoint)
            #expect(
                await waitUntil { near(slot.panel.marks.focus.first, CGRect(x: 0.2, y: 0.2, width: 0.1, height: 0.1)) })
            #expect(viewer.pictures.focusNote == nil)
            try press(arrow(NSRightArrowFunctionKey), 124, in: tab)
            #expect(await waitUntil { viewer.path == real(harness, "2.jpg") && slot.drawn != nil })
            #expect(
                await waitUntil { near(slot.panel.marks.focus.first, CGRect(x: 0.7, y: 0.7, width: 0.1, height: 0.1)) })
            try press(arrow(NSRightArrowFunctionKey), 124, in: tab)
            #expect(await waitUntil { viewer.path == real(harness, "3.jpg") && slot.focusAreas == [] })
            #expect(slot.panel.marks.focus.isEmpty && viewer.pictures.focusNote == "No focus point recorded")
            #expect(await waitUntil { viewer.lastStatus?.contains("No focus point recorded") == true })
            // A camera whose files the reader doesn't know (a Nikon, a Canon CR3): its point isn't read, not "none".
            slot.takeFocusAreas([], knowsCamera: false)
            #expect(viewer.pictures.focusNote == "Focus point not read for this camera")
            try press("a", 0, in: tab)
            #expect(!viewer.settings.pictureTools.focusPoint && viewer.pictures.focusNote == nil)
            try press(arrow(NSLeftArrowFunctionKey), 123, in: tab)
            #expect(await waitUntil { viewer.path == real(harness, "2.jpg") && slot.drawn != nil })
            try await Task.sleep(for: .milliseconds(200))
            #expect(slot.panel.marks.focus.isEmpty)
        }

        // ⇧A zooms to where the camera focused, as ⇧Z zooms to a face: at the zoom last chosen in the pane, 100% at
        // first, as Z zooms; zoomed in already, at that zoom. No focus point: a beep, and the picture stays fitted.
        @Test func zoomToFocusPointGoesThereAtTheZoomZUses() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "2.jpg") {
                try writeFocused(harness.folder.appending("1.jpg"), middle: (1000, 700))
                try writeFocused(harness.folder.appending("2.jpg"), middle: nil)
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let slot = viewer.pictures.main
            let image = slot.imageView
            #expect(await waitUntil { slot.drawn != nil })
            try press("A", 0, .shift, in: tab)
            #expect(await waitUntil { image.fit == .none && viewer.pictures.faceRank == 0 })
            #expect(image.isActualSize)
            #expect(image.place.middle.x > 0.55 && image.place.middle.y > 0.5)
            // A zoom chosen: ⇧A from fitted takes it, as Z does.
            #expect(viewer.zoom(to: 2))
            try press("z", 6, in: tab)
            #expect(image.fit != .none)
            try press("A", 0, .shift, in: tab)
            #expect(await waitUntil { image.fit == .none && abs(image.scale - 2) < 0.001 })
            // Zoomed in already, at that zoom.
            #expect(viewer.zoom(to: 3))
            try press("A", 0, .shift, in: tab)
            try await Task.sleep(for: .milliseconds(200))
            #expect(abs(image.scale - 3) < 0.001)
            // No focus point recorded: a beep, and the picture stays as it opened, at the zoom the one before had.
            try press(arrow(NSRightArrowFunctionKey), 124, in: tab)
            #expect(await waitUntil { viewer.path == real(harness, "2.jpg") && slot.drawn != nil })
            let before = image.place
            var beeps = 0
            viewer.pictures.faceBeep = { beeps += 1 }
            try press("A", 0, .shift, in: tab)
            #expect(await waitUntil { beeps == 1 })
            #expect(viewer.pictures.faceRank == nil && image.place.scale == before.scale)
            #expect(image.place.middle == before.middle)
        }

        // The marks are placed on the picture as it is drawn: turned with it, so the area at the picture's top left is
        // at its top right once turned right.
        @Test func theFocusPointTurnsWithThePicture() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "1.jpg") {
                try writeFocused(harness.folder.appending("1.jpg"), middle: (160, 120))
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil })
            let share = CGRect(x: 0.05, y: 0.05, width: 0.1, height: 0.1)
            let frame = slot.imageView.pictureFrame
            let upright = slot.imageView.rect(ofUprightShare: share)
            #expect(abs(upright.minX - frame.minX - frame.width * 0.05) < 1)
            try press("r", 15, in: tab)
            #expect(await waitUntil { slot.imageView.rotation.quarters == 1 })
            let turned = slot.imageView.rect(ofUprightShare: share)
            let turnedFrame = slot.imageView.pictureFrame
            #expect(
                turned.maxX > turnedFrame.midX && abs(turnedFrame.maxX - turned.maxX - turnedFrame.width * 0.05) < 1)
        }

        // Q turns Scores on: "Scoring…" while the picture is scored, then its panel and its faces' boxes, worked out
        // once for the file however often Scores is turned off and on; off, nothing shows and nothing is worked out.
        // (Vision's own scoring is `PictureScorerTests`'.)
        @Test func scoresAreWorkedOutOnceForThePictureShown() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "1.jpg") {
                try TestPictures.writeJPEG(
                    width: 1600, height: 1200, color: .grey, blackColumns: 400, to: harness.folder.appending("1.jpg"))
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil })
            #expect(viewer.pictureCommandApplies(.viewerScores) && slot.panel.scores.isHidden)
            let calls = ScorerCalls()
            slot.scorer = { url, _, image, _ in
                await calls.add(url.lastPathComponent)
                // The picture drawn is what is scored.
                return PictureScores(sharpness: image.width > 0 ? 64 : 0, quality: 70, faces: [])
            }
            try press("q", 12, in: tab)
            #expect(viewer.settings.pictureTools.scores)
            #expect(!slot.panel.scores.isHidden && slot.panel.scores.scores == nil)
            #expect(await waitUntil { slot.scores != nil })
            let scores = try #require(slot.scores)
            #expect(scores.faces.isEmpty && scores.sharpness == 64 && slot.panel.scores.scores == scores)
            #expect(await calls.names == ["1.jpg"])
            try press("q", 12, in: tab)
            #expect(slot.panel.scores.isHidden && slot.panel.marks.faces.isEmpty)
            try press("q", 12, in: tab)
            #expect(!slot.panel.scores.isHidden && slot.panel.scores.scores == scores)
            try await Task.sleep(for: .milliseconds(300))
            #expect(await calls.names == ["1.jpg"])
            // The faces Scores found are boxed over the picture, an eye closed or not.
            let face = ScoredFace(box: CGRect(x: 0.4, y: 0.3, width: 0.1, height: 0.12), quality: 66, eyesClosed: true)
            slot.takeScores(PictureScores(sharpness: 40, quality: 50, faces: [face]))
            #expect(slot.panel.marks.faces == [face] && slot.panel.scores.scores?.eyesClosed == 1)
        }

        // A step through pictures with Scores on scores only the one stopped on, not those passed before the rest;
        // each scored keeps its scores while it shows, and is scored again once shown again after another.
        @Test func aQuickStepScoresOnlyThePictureStoppedOn() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "4.jpg") {
                for name in ["1.jpg", "2.jpg", "3.jpg", "4.jpg"] {
                    try TestPictures.writeJPEG(
                        width: 1200, height: 800, color: .blue, to: harness.folder.appending(name))
                }
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil })
            let calls = ScorerCalls()
            slot.scorer = { url, _, _, _ in
                await calls.add(url.lastPathComponent)
                return PictureScores(sharpness: 70, quality: 60, faces: [])
            }
            try press("q", 12, in: tab)
            #expect(await waitUntil { slot.scores != nil })
            for _ in 0..<3 { try press(arrow(NSRightArrowFunctionKey), 124, in: tab) }
            #expect(await waitUntil { viewer.path == real(harness, "4.jpg") && slot.scores != nil })
            try await Task.sleep(for: .milliseconds(400))
            #expect(await calls.names == ["1.jpg", "4.jpg"])
            // Stepped back to one scored before: scored again, as it is shown again.
            try press(arrow(NSLeftArrowFunctionKey), 123, in: tab)
            #expect(await waitUntil { viewer.path == real(harness, "3.jpg") && slot.scores != nil })
            #expect(await calls.names == ["1.jpg", "4.jpg", "3.jpg"])
        }

        // In Compare each picture has its own panel; once both are scored, the sharper by enough says "Sharper", and
        // neither does when they are near; the candidate stepped to isn't the sharper until it is scored.
        @Test func compareSaysWhichPictureIsSharper() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "3.jpg") {
                for name in ["1.jpg", "2.jpg", "3.jpg"] {
                    try TestPictures.writeJPEG(
                        width: 1200, height: 800, color: .blue, to: harness.folder.appending(name))
                }
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let pictures = viewer.pictures
            #expect(await waitUntil { pictures.main.drawn != nil })
            for slot in [pictures.main, pictures.candidate] {
                slot.scorer = { _, _, _, _ in PictureScores(sharpness: 50, quality: nil, faces: []) }
            }
            try press("c", 8, in: tab)
            #expect(await waitUntil { viewer.isComparing && pictures.candidate.drawn != nil })
            try press("q", 12, in: tab)
            #expect(await waitUntil { pictures.main.scores != nil && pictures.candidate.scores != nil })
            #expect(!pictures.main.isSharper && !pictures.candidate.isSharper)
            pictures.candidate.takeScores(
                PictureScores(sharpness: 50 + PictureScores.sharperBy, quality: nil, faces: []))
            #expect(pictures.candidate.isSharper && !pictures.main.isSharper)
            pictures.main.takeScores(PictureScores(sharpness: 90, quality: nil, faces: []))
            #expect(pictures.main.isSharper && !pictures.candidate.isSharper)
            #expect(!pictures.main.panel.scores.isLine && !pictures.candidate.panel.scores.isLine)
            try press(arrow(NSRightArrowFunctionKey), 124, in: tab)
            #expect(await waitUntil { viewer.comparePath == real(harness, "3.jpg") })
            #expect(!pictures.main.isSharper && pictures.candidate.scores == nil)
        }

        // A picture hidden (behind several shown, in a pane not laid out yet) has nothing worked out: not when Scores is
        // turned on, not when its rest ends; shown again, itself or a view it is in, it is scored.
        @Test func aHiddenPictureIsNotScoredUntilShownAgain() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "1.jpg") {
                try TestPictures.writeJPEG(
                    width: 1200, height: 800, color: .blue, to: harness.folder.appending("1.jpg"))
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil })
            let calls = ScorerCalls()
            slot.scorer = { url, _, _, _ in
                await calls.add(url.lastPathComponent)
                return PictureScores(sharpness: 70, quality: 60, faces: [])
            }
            slot.panel.isHidden = true
            // Turned on as its menu item does: a hidden picture has no keyboard for the key.
            #expect(viewer.runPictureCommand(.viewerScores))
            #expect(viewer.settings.pictureTools.scores)
            try await Task.sleep(for: .milliseconds(400))
            #expect(await calls.names.isEmpty && slot.scores == nil)
            // Hidden during the rest: dropped, and begun again once shown.
            slot.panel.isHidden = false
            try await Task.sleep(for: .milliseconds(20))
            slot.panel.isHidden = true
            try await Task.sleep(for: .milliseconds(400))
            #expect(await calls.names.isEmpty && slot.scores == nil)
            // Shown again, as a view it is in shows again too (a pane's cell laid out at last): its tools run.
            slot.panel.superview?.isHidden = true
            slot.panel.isHidden = false
            try await Task.sleep(for: .milliseconds(300))
            #expect(await calls.names.isEmpty && slot.scores == nil)
            slot.panel.superview?.isHidden = false
            #expect(await waitUntil { slot.scores != nil })
            #expect(await calls.names == ["1.jpg"])
        }

        // Make Select and Swap move a file from one side to the other: what was found of it goes with it, so the new
        // select is neither scored nor read again, and Swap's candidate keeps the old select's scores.
        @Test func makeSelectAndSwapKeepWhatWasFound() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "4.jpg") {
                for name in ["1.jpg", "2.jpg", "3.jpg", "4.jpg"] {
                    try TestPictures.writeJPEG(
                        width: 1200, height: 800, color: .blue, to: harness.folder.appending(name))
                }
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let pictures = viewer.pictures
            #expect(await waitUntil { pictures.main.drawn != nil })
            let calls = ScorerCalls()
            for slot in [pictures.main, pictures.candidate] {
                slot.scorer = { url, _, _, _ in
                    await calls.add(url.lastPathComponent)
                    return PictureScores(
                        sharpness: url.lastPathComponent == "2.jpg" ? 80 : 50, quality: nil, faces: [])
                }
            }
            try press("c", 8, in: tab)
            #expect(await waitUntil { viewer.isComparing && pictures.candidate.drawn != nil })
            try press("q", 12, in: tab)
            #expect(await waitUntil { pictures.main.scores != nil && pictures.candidate.scores != nil })
            #expect(await calls.names.sorted() == ["1.jpg", "2.jpg"])
            #expect(pictures.candidate.isSharper)
            // Swap: 2 is the select, 1 the candidate, each with its scores, nothing scored again.
            try press("S", 1, .shift, in: tab)
            #expect(
                await waitUntil {
                    pictures.main.path == real(harness, "2.jpg") && pictures.candidate.path == real(harness, "1.jpg")
                })
            #expect(pictures.main.scores?.sharpness == 80 && pictures.candidate.scores?.sharpness == 50)
            #expect(pictures.main.isSharper && !pictures.candidate.isSharper)
            try await Task.sleep(for: .milliseconds(400))
            #expect(await calls.names.sorted() == ["1.jpg", "2.jpg"])
            // Make Select: the candidate (1) becomes the select, keeping its scores; the next shot (3) is scored.
            try press("s", 1, in: tab)
            #expect(
                await waitUntil { pictures.main.path == real(harness, "1.jpg") && pictures.candidate.scores != nil })
            #expect(pictures.main.scores?.sharpness == 50)
            #expect(await calls.names.sorted() == ["1.jpg", "2.jpg", "3.jpg"])
        }

        // What is handed over of a file as it was before it changed on disk (another date) is refused, and the file
        // is scored anew; of the file as it is, it is taken.
        @Test func findingsOfAFileAsItWasAreRefused() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "1.jpg") {
                try TestPictures.writeJPEG(
                    width: 1200, height: 800, color: .blue, to: harness.folder.appending("1.jpg"))
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil && slot.isReadNow })
            slot.scorer = { _, _, _, _ in
                try? await Task.sleep(for: .seconds(1))
                return PictureScores(sharpness: 70, quality: nil, faces: [])
            }
            try press("q", 12, in: tab)
            var stale = slot.found
            stale.scores = PictureScores(sharpness: 1, quality: nil, faces: [])
            stale.modified = Date(timeIntervalSince1970: 0)
            slot.takeHanded(stale)
            #expect(slot.scores == nil)
            var same = slot.found
            same.scores = PictureScores(sharpness: 2, quality: nil, faces: [])
            slot.takeHanded(same)
            #expect(slot.scores?.sharpness == 2)
        }

        // A picture renamed while it is scored is scored under its new name: the work let go with the old one is begun
        // again, and the focus point read again with it.
        @Test func aPictureRenamedWhileScoredIsScoredStill() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tab(harness, last: "1.jpg") {
                try TestPictures.writeJPEG(
                    width: 1200, height: 800, color: .blue, to: harness.folder.appending("1.jpg"))
            }
            let viewer = try open(real(harness, "1.jpg"), in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil })
            let calls = ScorerCalls()
            slot.scorer = { url, _, _, _ in
                await calls.add(url.lastPathComponent)
                try? await Task.sleep(for: .milliseconds(200))
                return PictureScores(sharpness: 70, quality: 60, faces: [])
            }
            try press("q", 12, in: tab)
            try press("a", 0, in: tab)
            // The rest passed and the scorer at work.
            try await Task.sleep(for: .milliseconds(250))
            #expect(await calls.names == ["1.jpg"] && slot.scores == nil)
            let renamed = real(harness, "1.jpg").replacingOccurrences(of: "1.jpg", with: "one.jpg")
            try FileManager.default.moveItem(atPath: real(harness, "1.jpg"), toPath: renamed)
            slot.moved(to: renamed)
            #expect(await waitUntil { slot.scores != nil && !slot.panel.scores.isHidden })
            #expect(await calls.names == ["1.jpg", "one.jpg"])
            #expect(slot.panel.scores.scores?.sharpness == 70)
        }
    }
}

/// Holds each look for text while it is shut, counting the looks.
@MainActor
private final class TextGate {
    var isOpen = true
    private(set) var looks = 0
    func pass() async {
        looks += 1
        while !isOpen { try? await Task.sleep(for: .milliseconds(20)) }
    }
}

/// The turns the text of a picture was looked for at, in order.
@MainActor
private final class TextReaderCalls {
    var turns: [Int] = []
}

/// The pictures a test's scorer was asked to score, in order.
private actor ScorerCalls {
    private(set) var names: [String] = []
    func add(_ name: String) { names.append(name) }
}

/// Stands in for Vision looking for faces: counts the looks, and holds each until opened.
@MainActor
private final class FacesGate {
    private(set) var looks = 0
    private var isOpen = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func look(finding faces: [PictureFace]) async -> [PictureFace] {
        looks += 1
        if !isOpen { await withCheckedContinuation { waiting.append($0) } }
        return faces
    }

    func open() {
        isOpen = true
        let held = waiting
        waiting = []
        for each in held { each.resume() }
    }

    func close() { isOpen = false }
}
