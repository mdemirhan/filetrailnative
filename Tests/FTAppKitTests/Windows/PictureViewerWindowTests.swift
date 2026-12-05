import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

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
            // Next File's there), then sent to the window if none took it.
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
            #expect(first == .embedded || first == .raw)
            #expect(viewer.imageView.pixelSize == NSSize(width: 900, height: 600))
            #expect(await waitUntil { slot.badge == .raw && !slot.isRendering })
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
            #expect(menuItem("Embedded Preview or RAW", in: viewer)?.state == .on)
            try press("j", 38, in: tab)
            #expect(await waitUntil { slot.badge == .raw })

            // A picture that isn't a RAW: J doesn't apply, its item is dimmed and the key beeps.
            try arrow(right: true, in: tab)
            #expect(await waitUntil { viewer.path == c && slot.drawn != nil })
            #expect(slot.badge == nil)
            #expect(menuItem("Embedded Preview or RAW", in: viewer)?.isEnabled == false)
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
            tab.updatePreferences { $0.textViewerSettings.rawFiles = .embeddedOnly }
            let viewer = try open(d, in: tab)
            let slot = viewer.pictures.main
            #expect(await waitUntil { slot.drawn != nil })
            try await Task.sleep(for: .milliseconds(400))
            #expect(slot.badge == .embedded && !slot.isRendering)
            #expect(PictureLoader.shared.versions(of: d)?.renderTried == false)
            #expect(isRed(shownColor(slot)))
            #expect(viewer.runPictureCommand(.viewerRawPreview))
            #expect(await waitUntil { slot.badge == .raw })
            #expect(isGreen(shownColor(slot)))

            PictureLoader.shared.forget(d)
            tab.updatePreferences { $0.textViewerSettings.rawFiles = .rawOnly }
            await tab.closeViewer(in: tab.activePane)
            let again = try open(d, in: tab)
            #expect(await waitUntil { again.pictures.main.drawn != nil })
            #expect(again.pictures.main.badge == .raw)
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
            // The bar names the candidate, which the arrows step, with its place among the folder's files.
            func barSays(_ id: String) -> String? {
                (identified("textViewer.\(id)", in: viewer.view).first as? NSTextField)?.stringValue
            }
            #expect(barSays("name") == "2.jpg")
            let files = tab.viewerStrip(of: tab.activePane).files
            let place = try #require(files.firstIndex(of: real(harness, "2.jpg")))
            #expect(barSays("position") == "\(place + 1) of \(files.count)")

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

            // Esc ends it: the candidate, the lead, alone, the two still selected (the owner, 2026-12-04).
            try press("\u{1b}", 53, in: tab)
            #expect(!viewer.isComparing && candidate.panel.isHidden)
            #expect(await waitUntil { tab.activePane.viewer === viewer && viewer.path == real(harness, "2.jpg") })
            #expect(tab.activePane.content.selection.paths == [one, real(harness, "2.jpg")])
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try press("c", 8, in: tab)
            #expect(viewer.isComparing)
            try press("c", 8, in: tab)
            #expect(!viewer.isComparing)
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
        // were. From the last picture the candidate is the one before; with no other left Compare ends.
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

            // The candidate stepped to the last picture: S takes the one before it, past the old select.
            try arrow(right: true, in: tab)
            #expect(await waitUntil { name(viewer.comparePath) == "4.jpg" })
            try press("s", 1, in: tab)
            #expect(name(viewer.path) == "4.jpg" && name(viewer.comparePath) == "2.jpg")

            // No file is a step of Back: the history is the folder's.
            #expect(tab.activePane.navigationHistory.current.map { samePath($0, real(harness, "4.jpg")) } != true)

            // Escape ends Compare with the candidate alone, the two still selected.
            try press("\u{1b}", 53, in: tab)
            #expect(await waitUntil { !viewer.isComparing && viewer.path == real(harness, "2.jpg") })
            #expect(tab.activePane.content.selection.paths == [real(harness, "2.jpg"), real(harness, "4.jpg")])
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

        // Compare ended, the select fits the whole viewer again, and the status bar's zoom says the new scale, not its
        // half's.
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
            window.layoutIfNeeded()
            #expect(viewer.imageView.scale > half * 1.2)
            let percent = "\(Int((viewer.imageView.scale * 100).rounded()))%"
            #expect(await waitUntil { viewer.lastStatus?.contains(percent) == true }, "\(viewer.lastStatus ?? "")")
        }

        // With two pictures, Make Select leaves no other: Compare ends on the new select. Swap keeps both.
        @Test func makeSelectWithTwoPicturesEndsCompareOnTheNewSelect() async throws {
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
            #expect(!viewer.isComparing && viewer.path == one)
            #expect(tab.activePane.content.selection.paths == [one])
            #expect(await waitUntil { viewer.pictures.main.drawn != nil && viewer.pictures.main.path == one })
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
            // Text keeps the theme's look, whatever the background; a picture again has them dark.
            viewer.show(real(harness, "t.txt"), focus: true)
            #expect(await waitUntil { viewer.isText })
            #expect(!viewer.chromeIsDark && theThemes())
            viewer.show(real(harness, "p.jpg"), focus: true)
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
            // A click at the left: zoomed there; once it rests, the pane keeps the place.
            let canvas = try #require(image.documentView)
            let left = try onPicture(image, x: 0.2)
            func mouse(_ type: NSEvent.EventType) throws -> NSEvent {
                try #require(
                    NSEvent.mouseEvent(
                        with: type, location: left, modifierFlags: [], timestamp: 0,
                        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
            }
            canvas.mouseDown(with: try mouse(.leftMouseDown))
            canvas.mouseUp(with: try mouse(.leftMouseUp))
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
            func mouse(_ type: NSEvent.EventType, _ point: NSPoint) throws -> NSEvent {
                try #require(
                    NSEvent.mouseEvent(
                        with: type, location: point, modifierFlags: [], timestamp: 0,
                        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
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
            // A click: 100% at the point, and it stays.
            canvas.mouseDown(with: try mouse(.leftMouseDown, left))
            canvas.mouseUp(with: try mouse(.leftMouseUp, left))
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
            // the filmstrip is every file's.
            for command in TextViewerController.pictureCommands where command != .viewerFilmstrip {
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
        // the text doesn't keep it. Next File's F5 steps on from the file in Edit, Close Viewer's F6 closes it.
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
        // and Survey's moves, the turn and what RAW files show, and ⋯ the zoom with the faces; under text ⋯ has text's
        // items and there is no Picture menu; for both ⋯ has the filmstrip, Show Next File After a Tag Key, which
        // Settings keeps, and Show in Toolbar. The filmstrip is every file's: it shows under text as under a picture,
        // and F hides and shows it there too.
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
            let picture = menuTitles("textViewer.pictureMenu", in: viewer)
            #expect(
                picture == [
                    "", "Histogram", "Exposure Warnings", "Focus Peaking", "Info over Picture", "Navigator",
                    "Embedded Preview or RAW", "Compare", "Make Select", "Swap Select and Candidate",
                    "Sync Pictures", "Survey", "Extend Selection Right", "Extend Selection Left", "Rotate Right",
                    "Rotate Left", "RAW Files Show", "Embedded JPEG, Then RAW", "Embedded JPEG Only", "RAW Only",
                ])
            let pictureItems = titles()
            #expect(
                pictureItems == [
                    "", "Next File", "Previous File", "Zoom In", "Zoom Out", "Zoom to 25%", "Zoom to 50%",
                    "Actual Size", "Zoom to 200%", "Zoom to Fit", "Zoom to Fit or Last Zoom", "Zoom to 100% or to Fit",
                    "Zoom to Next Face", "Zoom to Previous Face",
                    "Filmstrip", "Show Next File After a Tag Key", "Toolbar", "Close Viewer",
                ])
            #expect(!pictureItems.contains { $0.hasPrefix("Set Keys") })
            #expect(!viewer.filmstrip.isHidden)

            viewer.show(real(harness, "t.txt"), focus: true)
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

        // First File and Last File go to the ends of the folder, from a key given in Settings → Shortcuts (a letter on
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

            // The folder's files, the harness's own among them, as the viewer steps through them.
            let files = tab.viewerStrip(of: tab.activePane).files
            let (first, last) = (try #require(files.first), try #require(files.last))
            #expect(first != b && last != b)
            // L, given to Last File, as the window hands a key to the viewer (`sendEvent`), never sent through it.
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

            // Fitted again: gone, holding no picture.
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
            #expect(await waitUntil { slot.badge == .raw && !slot.isRendering })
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
        private func click(_ view: ViewerImageView, option: Bool, in tab: MainWindowController) throws {
            let window = try #require(tab.window)
            let point = view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
            let modifiers: NSEvent.ModifierFlags = option ? [.option] : []
            let frameView = try #require(window.contentView?.superview)
            let target = try #require(frameView.hitTest(point))
            #expect(target.isDescendant(of: view), "\(target)")
            target.mouseDown(
                with: try #require(MouseEvents.event(.leftMouseDown, at: point, in: window, modifiers: modifiers)))
            target.mouseUp(
                with: try #require(MouseEvents.event(.leftMouseUp, at: point, in: window, modifiers: modifiers)))
        }

        // With Sync Pictures on, an ⌥-click zooms one picture alone; a window made larger then fits the select again
        // as a layout does, which zooms nothing else (only what the person does moves the others); a plain click on the
        // select lines both up at 100%, at the same place of each.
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

            try click(candidate, option: true, in: tab)
            #expect(candidate.isActualSize && select.fit != .none)

            var frame = window.frame
            frame.size.width += 200
            window.setFrame(frame, display: false)
            window.layoutIfNeeded()
            #expect(select.fit != .none && candidate.isActualSize)

            try click(select, option: false, in: tab)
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

        // ⇧Z on a picture with no face: it beeps once Vision has looked, nothing moves, and the walk hasn't begun.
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
            for _ in 0..<3 { try press("Z", 6, .shift, in: tab) }
            #expect(await waitUntil { gate.looks == 1 })
            try await Task.sleep(for: .milliseconds(100))
            #expect(gate.looks == 1)
            gate.open()
            #expect(await waitUntil { viewer.pictures.faceRank == 0 })
            #expect(slot.imageView.place.middle.x > 0.6)

            // Read again (its sidecar changed), the picture's faces are looked for anew; read again once more while
            // they are, what that look finds is of the picture as it was, and let go: no face, a beep.
            try press("z", 6, in: tab)
            #expect(slot.imageView.fit != .none && viewer.pictures.faceRank == nil)
            gate.close()
            slot.readAgain()
            var beeps = 0
            viewer.pictures.faceBeep = { beeps += 1 }
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { gate.looks == 2 })
            slot.readAgain()
            gate.open()
            #expect(await waitUntil { beeps == 1 })
            #expect(viewer.pictures.faceRank == nil && slot.imageView.fit != .none)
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

        // In Compare the candidate goes to its own face nearest the select's, not the one of the same rank: one face
        // missed in the candidate leaves it linked on that face and on the right person after it.
        @Test func compareGoesToTheCandidatesNearestFace() async throws {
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
            pictures.main.takeFaces([face(at: 0.4), face(at: 0.5), face(at: 0.6)])
            pictures.candidate.takeFaces([face(at: 0.42), face(at: 0.63)])
            let gap = { pictures.candidate.imageView.place.middle.x - pictures.main.imageView.place.middle.x }
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { pictures.faceRank == 0 })
            #expect(abs(gap() - 0.02) < 0.002)
            // The middle face, missed in the candidate: it goes to the select's place.
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { pictures.faceRank == 1 })
            #expect(abs(gap()) < 0.002)
            // The face after it is still the same person's.
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { pictures.faceRank == 2 })
            #expect(abs(gap() - 0.03) < 0.002)
        }

        // MARK: Survey

        private func arrow(_ scalar: Int) -> String { String(UnicodeScalar(UInt16(scalar)).map(Character.init) ?? " ") }

        /// A folder of four pictures, the first three of them selected, the first leading.
        private func surveyed(_ harness: ExplorerHarness) async throws -> (MainWindowController, [String]) {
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
            let (tab, chosen) = try await surveyed(harness)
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
            let (tab, chosen) = try await surveyed(harness)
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

            // In a Survey of two it does what C does there: the active picture compared with the other.
            tab.activePane.content.select(paths: [chosen[0], chosen[1]])
            tab.perform(.survey)
            let survey = try #require(tab.activePane.viewer)
            #expect(await waitUntil { survey.isSurveying && survey.pictures.surveyShown.count == 2 })
            #expect(tab.canPerform(.compare))
            tab.perform(.compare)
            // The lead, the last selected, is Survey's active picture, and the select.
            #expect(await waitUntil { survey.isComparing })
            #expect(survey.path == chosen[1] && survey.comparePath == chosen[0])
        }

        // ⇧⌘Y shows the pictures selected together, the first active and the bar saying how many; → and ← move the
        // active picture, which the tag keys and the Info panel act on; ⌫ takes it out, nothing done to the file, and the
        // rest are laid out again; Return shows the active picture alone and Return again brings Survey back; Esc ends
        // it, the viewer closes and the list selects the pictures it still showed.
        @Test func surveyShowsTheSelectedPicturesTogether() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, chosen) = try await surveyed(harness)
            #expect(tab.canPerform(.survey))
            tab.perform(.survey)
            let viewer = try #require(tab.activePane.viewer)
            #expect(viewer.isSurveying && viewer.pictures.survey?.paths == chosen)
            #expect(viewer.surveyActivePath == chosen[0] && viewer.targetPath == chosen[0])
            #expect(viewer.surveyTitle == "Survey \u{00B7} 3 pictures")
            // The files beside the first, made ready ahead as the viewer opened on it, are let go.
            #expect(viewer.pictures.ahead.isEmpty)
            #expect(await waitUntil { viewer.pictures.surveyShown.count == 3 })
            #expect(await waitUntil { viewer.pictures.surveyShown.allSatisfy { $0.drawn != nil } })
            try #require(tab.window).layoutIfNeeded()
            #expect(viewer.pictures.stage.surveyRows.reduce(0, +) == 3)
            // Survey is a layout of the Viewer view, there to choose from it too.
            #expect(tab.canPerform(.survey))
            let active = { viewer.pictures.surveyShown.map(\.panel.survey.look.isActive) }
            #expect(active() == [true, false, false])
            // The bar has no tools in Survey, the Picture menu and ⋯ have them: those Survey has enabled, the others
            // dimmed.
            func item(_ title: String) -> NSMenuItem? { menuItem(title, in: viewer) }
            for title in [
                "Navigator", "Zoom to Fit or Last Zoom", "Zoom to 100% or to Fit", "Rotate Right", "Rotate Left",
            ] {
                #expect(item(title)?.isEnabled == true, "\(title)")
            }
            #expect(item("Zoom to Next Face")?.isEnabled == true)
            #expect(item("Zoom to 200%")?.isEnabled == true)
            #expect(item("Histogram")?.isEnabled == false && item("Zoom In") == nil)
            #expect(item("Sync Pictures")?.isEnabled == true && item("Sync Pictures")?.state == .on)
            // View ▸ Zoom's commands, Page Up and Down are off: the pictures zoom by Z and 25%, 50% and 200%, move by a
            // drag.
            #expect(viewer.zoomSteps == nil && viewer.canZoom(to: 2) && !viewer.page(1))
            // Turned by R, they are laid out by the shape they show; ⇧R turns them back.
            let aspects = { viewer.pictures.stage.surveyAspects().map { $0 ?? 0 } }
            #expect(aspects().allSatisfy { abs($0 - 1.5) < 0.01 })
            try press("r", 15, in: tab)
            #expect(aspects().allSatisfy { abs($0 - 2.0 / 3) < 0.01 })
            try press("R", 15, .shift, in: tab)
            #expect(aspects().allSatisfy { abs($0 - 1.5) < 0.01 })

            // The Info panel describes the active picture, not the three selected under Survey.
            #expect(tab.infoController?.targetPath == chosen[0])
            try press(arrow(NSRightArrowFunctionKey), 124, in: tab)
            #expect(viewer.surveyActivePath == chosen[1] && active() == [false, true, false])
            #expect(tab.infoController?.targetPath == chosen[1])
            try press(arrow(NSLeftArrowFunctionKey), 123, in: tab)
            try press(arrow(NSLeftArrowFunctionKey), 123, in: tab)
            #expect(viewer.surveyActivePath == chosen[0])
            // A click chooses a picture, zooming none, and the keyboard goes with it.
            #expect(viewer.pictures.surveyShown.allSatisfy { !$0.imageView.clickZooms })
            viewer.pictures.onSurveyClick(2)
            #expect(viewer.surveyActivePath == chosen[2] && active() == [false, false, true])
            #expect(tab.window?.firstResponder === viewer.pictures.surveyShown[2].imageView.keyboardView)
            viewer.pictures.onSurveyClick(0)
            #expect(viewer.surveyActivePath == chosen[0])
            // A right-click on a picture makes it the active one, which the menu acts on, not the file under Survey.
            let third = viewer.pictures.surveyShown[2].panel
            let inWindow = third.convert(NSPoint(x: third.bounds.midX, y: third.bounds.midY), to: nil)
            #expect(viewer.fileContextMenu(at: inWindow) != nil)
            #expect(viewer.surveyActivePath == chosen[2] && viewer.path == chosen[0])
            viewer.pictures.onSurveyClick(0)

            // ⌫: out of Survey, the file left where it is.
            try press("\u{7f}", 51, in: tab)
            #expect(viewer.pictures.survey?.paths == [chosen[1], chosen[2]] && viewer.surveyActivePath == chosen[1])
            #expect(FileManager.default.fileExists(atPath: chosen[0]))
            #expect(viewer.surveyTitle == "Survey \u{00B7} 2 pictures")

            // Return: the active picture alone, then Survey again.
            try press("\r", 36, in: tab)
            #expect(!viewer.isSurveying && viewer.path == chosen[1] && viewer.pictures.survey != nil)
            // The Info panel describes the picture shown alone, not the pictures selected under Survey.
            #expect(tab.infoController?.targetPath == chosen[1])
            // C compares the picture alone; Esc ends Compare only, the viewer staying and Survey waiting for Return.
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            try press("c", 8, in: tab)
            #expect(await waitUntil { viewer.isComparing })
            try press("\u{1b}", 53, in: tab)
            #expect(!viewer.isComparing && tab.activePane.viewer === viewer && viewer.pictures.survey != nil)
            try press("\r", 36, in: tab)
            #expect(viewer.isSurveying && viewer.pictures.surveyShown.count == 2)

            // Esc: Survey ends, the lead alone, the selection kept; a second Esc leaves the Viewer view.
            try press("\u{1b}", 53, in: tab)
            #expect(!viewer.isSurveying && viewer.pictures.survey == nil && tab.activePane.viewer === viewer)
            #expect(Set(tab.activePane.content.selection.paths) == Set([chosen[1], chosen[2]]))
            try press("\u{1b}", 53, in: tab)
            #expect(await waitUntil { tab.activePane.viewer == nil })
            #expect(await waitUntil { Set(tab.activePane.content.selection.paths) == Set([chosen[1], chosen[2]]) })
        }

        // The ✕ shows on the active picture and on the one under the pointer, and takes out the picture it is on, the
        // active one staying active and the file left where it is.
        @Test func surveyShowsTheCloseButtonOnThePictureUnderThePointer() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, chosen) = try await surveyed(harness)
            tab.perform(.survey)
            let viewer = try #require(tab.activePane.viewer)
            let shown = viewer.pictures.surveyShown
            #expect(await waitUntil { shown.allSatisfy { $0.drawn != nil } })
            let window = try #require(tab.window)
            window.layoutIfNeeded()
            let showing = { shown.map { !$0.panel.survey.takeOut.isHidden } }
            #expect(showing() == [true, false, false])

            try movePointer(to: try onPicture(shown[2].imageView, x: 0.5), over: viewer, in: window)
            #expect(showing() == [true, false, true])
            #expect(shown[2].panel.survey.takeOut.toolTip == "Take Out of Survey")
            try movePointer(to: try onPicture(shown[1].imageView, x: 0.5), over: viewer, in: window)
            #expect(showing() == [true, true, false])
            // Off every picture, only the active one's.
            try movePointer(to: NSPoint(x: -20, y: -20), over: viewer, in: window)
            #expect(showing() == [true, false, false])

            try movePointer(to: try onPicture(shown[1].imageView, x: 0.5), over: viewer, in: window)
            shown[1].panel.survey.takeOut.performClick(nil)
            #expect(viewer.pictures.survey?.paths == [chosen[0], chosen[2]] && viewer.surveyActivePath == chosen[0])
            #expect(FileManager.default.fileExists(atPath: chosen[1]))
        }

        // Taken out down to one, the last picture shows alone; C with two left compares them, the active one the select,
        // pressed before the first file Survey opened on was read, and after its pictures were drawn.
        @Test(arguments: [false, true])
        func surveyDownToOneShowsItAloneAndTwoCompare(drawnFirst: Bool) async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, chosen) = try await surveyed(harness)
            tab.perform(.survey)
            let viewer = try #require(tab.activePane.viewer)
            if drawnFirst {
                #expect(await waitUntil { viewer.pictures.surveyShown.allSatisfy { $0.drawn != nil } })
            }
            try press("\u{7f}", 51, in: tab)
            #expect(viewer.pictures.survey?.paths.count == 2)
            try press(arrow(NSRightArrowFunctionKey), 124, in: tab)
            try press("c", 8, in: tab)
            #expect(!viewer.isSurveying && viewer.pictures.survey == nil)
            #expect(await waitUntil { viewer.isComparing })
            #expect(viewer.path == chosen[2] && viewer.comparePath == chosen[1])
            #expect(await waitUntil { viewer.pictures.main.drawn != nil && viewer.pictures.candidate.drawn != nil })

            try press("\u{1b}", 53, in: tab)
            try press("\u{1b}", 53, in: tab)
            #expect(await waitUntil { tab.activePane.viewer == nil })
            // Two selected, the first leading: ⌫ takes the active one out, and the other shows alone.
            tab.activePane.content.select(paths: Array(chosen.prefix(2)))
            tab.activePane.content.selectionChanged(
                ContentSelection(paths: Array(chosen.prefix(2)), anchorPath: chosen[0], leadPath: chosen[0]))
            tab.perform(.survey)
            let again = try #require(tab.activePane.viewer)
            try press("\u{7f}", 51, in: tab)
            #expect(!again.isSurveying && again.pictures.survey == nil)
            #expect(await waitUntil { again.path == chosen[1] })
        }

        // ⌘⌫ at once after ⇧⌘Y: the first picture, the file the viewer opened on, goes out of Survey and to the
        // Trash, the viewer showing another of Survey's pictures under it, so Survey stays on screen; Undo brings the
        // picture back, selected again and so in its place in Survey. A tag key that moves on makes the next of Survey's pictures active, and the
        // file under Survey stays where it is.
        @Test func surveyTrashOfTheFirstPictureAndATagKeyStayInSurvey() async throws {
            PreparingSheet.isEnabled = false
            let harness = try ExplorerHarness.windowless()
            let writes = try harness.writeOperations()
            defer { withExtendedLifetime(writes) {} }
            let (tab, chosen) = try await surveyed(harness)
            defer { for path in chosen { try? FinderTags.write([], to: path) } }
            tab.perform(.survey)
            let viewer = try #require(tab.activePane.viewer)
            #expect(await waitUntil { viewer.pictures.surveyShown.allSatisfy { $0.drawn != nil } })
            #expect(viewer.path == chosen[0] && viewer.surveyActivePath == chosen[0])
            tab.perform(.trashSelection)
            #expect(await waitUntil { !FileManager.default.fileExists(atPath: chosen[0]) && !tab.isWriteLocked })
            #expect(viewer.pictures.survey?.paths == [chosen[1], chosen[2]] && viewer.isSurveying)
            #expect(viewer.path == chosen[1] && viewer.gone == nil && !viewer.pictures.stage.isHidden)
            tab.activePane.reload(changedPaths: nil)
            try await Task.sleep(for: .milliseconds(300))
            #expect(viewer.isSurveying && !viewer.pictures.stage.isHidden && viewer.gone == nil)
            tab.perform(.undo)
            #expect(await waitUntil { FileManager.default.fileExists(atPath: chosen[0]) && !tab.isWriteLocked })
            tab.activePane.reload(changedPaths: nil)
            #expect(await waitUntil { viewer.pictures.survey?.paths == chosen })

            tab.updatePreferences {
                $0.tagKeys = ["tagKey1": TagKeyTag(name: "Green", color: FinderTagColor.green.rawValue)]
                $0.selectNextAfterTagKey = true
            }
            let under = viewer.path
            let active = try #require(viewer.surveyActivePath)
            let place = try #require(chosen.firstIndex(of: active))
            #expect(await waitUntil { viewer.hasKeyboard })
            #expect(tab.pressTagKey(.tagKey1))
            #expect(await waitUntil { tab.tagKeyWriting == nil && !tab.isWriteLocked })
            #expect(((try? FinderTags.read(active)) ?? []) == [FinderTag(name: "Green", color: .green)])
            if place + 1 < chosen.count { #expect(viewer.surveyActivePath == chosen[place + 1]) }
            #expect(viewer.path == under && viewer.isSurveying)
            #expect(!tab.canStepFile(by: 1))
            // Staying on the picture tagged, its dots beside the ✕ show the tag once it is read.
            tab.updatePreferences { $0.selectNextAfterTagKey = false }
            let still = try #require(viewer.surveyActivePath)
            let slot = try #require(viewer.pictures.surveyActiveSlot)
            #expect(tab.pressTagKey(.tagKey1))
            #expect(await waitUntil { tab.tagKeyWriting == nil && !tab.isWriteLocked })
            #expect(viewer.surveyActivePath == still)
            #expect(await waitUntil { slot.panel.survey.look.tags == [.green] })
            await harness.close()
        }

        // Zoomed in, one moved alone, the first taken out: the pictures left move to new places still zoomed, each
        // showing the part it showed, the difference kept, as those kept in memory are drawn again at once.
        // Each keeps its own panel, moved to its new place: the part made at its own pixels stays drawn, nothing is
        // made again.
        @Test func surveyTakingOneOutKeepsTheZoomAndWhatEachWasMovedAlone() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let names = ["1.jpg", "2.jpg", "3.jpg"]
            let tab = try await tab(harness, last: "3.jpg") {
                for name in names {
                    // Wider than the screen, made smaller than its pixels: zoomed, each has a part at its own pixels.
                    try TestPictures.writeJPEG(
                        width: 12_000, height: 900, color: .blue, to: harness.folder.appending(name))
                }
            }
            let chosen = names.map { real(harness, $0) }
            tab.activePane.content.select(paths: chosen)
            tab.activePane.content.selectionChanged(
                ContentSelection(paths: chosen, anchorPath: chosen[0], leadPath: chosen[0]))
            tab.perform(.survey)
            let viewer = try #require(tab.activePane.viewer)
            let pictures = viewer.pictures
            #expect(
                await waitUntil {
                    pictures.surveyShown.count == 3 && pictures.surveyShown.allSatisfy { $0.drawn != nil }
                })
            try #require(tab.window).layoutIfNeeded()
            try press("z", 6, in: tab)
            let three = pictures.surveyShown.map(\.imageView)
            #expect(three.allSatisfy { $0.isActualSize })
            try drag(three[2], by: NSSize(width: -40, height: -30), option: true, in: tab)
            let kept = [three[1].place.middle, three[2].place.middle]
            let slots = pictures.surveyShown
            #expect(await waitUntil(timeout: .seconds(60)) { slots.allSatisfy { $0.imageView.detailRect != nil } })
            let parts = slots.map(\.imageView.detailImage)
            try press("\u{7f}", 51, in: tab)
            #expect(pictures.survey?.paths == Array(chosen.dropFirst()))
            // The two left are the same slots and panels, their parts still drawn: none was shown anew.
            let two = pictures.surveyShown
            #expect(two.count == 2 && two[0] === slots[1] && two[1] === slots[2])
            #expect(two[0].imageView.detailImage === parts[1] && two[1].imageView.detailImage === parts[2])
            #expect(two.allSatisfy { $0.drawn != nil })
            try #require(tab.window).layoutIfNeeded()
            #expect(two.allSatisfy { $0.imageView.isActualSize })
            for (slot, middle) in zip(two, kept) {
                let now = slot.imageView.place.middle
                #expect(abs(now.x - middle.x) < 0.01 && abs(now.y - middle.y) < 0.01, "\(now) \(middle)")
            }
        }

        // Move to Trash takes the active picture to the Trash and out of Survey at once; Undo brings it back into its
        // place. Z zooms every picture together, and Z again fits them.
        // ⇧Z in Survey walks the active picture's faces, each other picture going to its own face nearest, one with
        // none near following linked; another picture made active goes on from its face nearest; Z fitting the active
        // picture starts the walk over.
        @Test func surveyWalksTheActivePicturesFaces() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, _) = try await surveyed(harness)
            tab.perform(.survey)
            let viewer = try #require(tab.activePane.viewer)
            let pictures = viewer.pictures
            #expect(
                await waitUntil {
                    pictures.surveyShown.count == 3 && pictures.surveyShown.allSatisfy { $0.drawn != nil }
                })
            try #require(tab.window).layoutIfNeeded()
            #expect(viewer.pictureCommandApplies(.viewerZoomToFace))
            let shown = pictures.surveyShown
            shown[0].takeFaces([face(at: 0.4), face(at: 0.6)])
            shown[1].takeFaces([face(at: 0.62)])
            shown[2].takeFaces([])
            let middles = { shown.map(\.imageView.place.middle.x) }
            // At 200%, wider than the widest picture's place: zoomed in already, the faces keep that zoom.
            #expect(viewer.runBarCommand(.viewerZoom200))
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { pictures.faceRank == 0 })
            #expect(shown.allSatisfy { abs($0.imageView.scale - 2) < 0.001 })
            // None near the first face in the others: all linked, on the same part.
            #expect(abs(middles()[1] - middles()[0]) < 0.002 && abs(middles()[2] - middles()[0]) < 0.002)
            try press("Z", 6, .shift, in: tab)
            #expect(await waitUntil { pictures.faceRank == 1 })
            #expect(abs(middles()[1] - middles()[0] - 0.02) < 0.002 && abs(middles()[2] - middles()[0]) < 0.002)
            #expect(viewer.surveyTitle == "Survey \u{00B7} 3 pictures")
            // The second made active guides: on from its face nearest, its only one, the first's matching it.
            try press(arrow(NSRightArrowFunctionKey), 124, in: tab)
            #expect(pictures.surveyActiveSlot === shown[1])
            try press("Z", 6, .shift, in: tab)
            try await Task.sleep(for: .milliseconds(300))
            #expect(pictures.faceRank == 0 && abs(middles()[1] - middles()[0] - 0.02) < 0.002)
            // Z fits them, and the walk starts over.
            try press("z", 6, in: tab)
            #expect(shown.allSatisfy { $0.imageView.fit != .none } && pictures.faceRank == nil)
        }

        // Zoom to 25%, 50% and 200% in Survey zoom the active picture, the others following it.
        @Test func surveyZoomsToTheScalesOfTheirOwnTogether() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, _) = try await surveyed(harness)
            tab.perform(.survey)
            let viewer = try #require(tab.activePane.viewer)
            let pictures = viewer.pictures
            #expect(
                await waitUntil {
                    pictures.surveyShown.count == 3 && pictures.surveyShown.allSatisfy { $0.drawn != nil }
                })
            try #require(tab.window).layoutIfNeeded()
            for (command, scale) in [
                (ShortcutCommandID.viewerZoom200, 2.0), (.viewerZoom50, 0.5), (.viewerZoom25, 0.25),
            ] {
                #expect(viewer.runBarCommand(command), "\(command)")
                #expect(pictures.surveyShown.allSatisfy { abs($0.imageView.scale - scale) < 0.001 }, "\(command)")
                #expect(!viewer.barCommandApplies(command))
            }
        }

        @Test func surveyMoveToTrashAndUndoAndZoomTogether() async throws {
            PreparingSheet.isEnabled = false
            let harness = try ExplorerHarness.windowless()
            let writes = try harness.writeOperations()
            defer { withExtendedLifetime(writes) {} }
            let (tab, chosen) = try await surveyed(harness)
            tab.perform(.survey)
            let viewer = try #require(tab.activePane.viewer)
            #expect(await waitUntil { viewer.pictures.surveyShown.allSatisfy { $0.drawn != nil } })
            try #require(tab.window).layoutIfNeeded()

            try press("z", 6, in: tab)
            #expect(viewer.pictures.surveyShown.allSatisfy { $0.imageView.isActualSize })
            // An ⌥-drag moves one alone; a plain drag moves all the same distance, each keeping its own place; L turns
            // Sync Pictures off, moving nothing, and Z then fits the active picture alone.
            let shown = viewer.pictures.surveyShown.map(\.imageView)
            let middles = { shown.map(\.place.middle.x) }
            let before = middles()
            try drag(shown[1], by: NSSize(width: 40, height: 0), option: true, in: tab)
            #expect(middles()[0] == before[0] && middles()[2] == before[2] && middles()[1] < before[1] - 0.01)
            #expect(viewer.surveyTitle == "Survey \u{00B7} 3 pictures")
            let apart = middles()[1] - middles()[2]
            try drag(shown[2], by: NSSize(width: -30, height: 0), option: false, in: tab)
            #expect(middles()[2] > before[2] + 0.01 && abs(middles()[1] - middles()[2] - apart) < 0.002)
            let synced = middles()
            try press("l", 37, in: tab)
            #expect(!viewer.settings.pictureTools.sync && middles() == synced)
            try press("z", 6, in: tab)
            let active = try #require(viewer.pictures.surveyActiveSlot)
            #expect(active.imageView.fit != .none)
            #expect(viewer.pictures.surveyShown.filter { $0 !== active }.allSatisfy { $0.imageView.isActualSize })
            try press("l", 37, in: tab)
            try press("z", 6, in: tab)
            try press("z", 6, in: tab)
            #expect(viewer.pictures.surveyShown.allSatisfy { !$0.imageView.isActualSize })

            try press(arrow(NSRightArrowFunctionKey), 124, in: tab)
            #expect(tab.canPerform(.trashSelection))
            tab.perform(.trashSelection)
            #expect(await waitUntil { viewer.pictures.survey?.paths == [chosen[0], chosen[2]] })
            #expect(await waitUntil { !FileManager.default.fileExists(atPath: chosen[1]) && !tab.isWriteLocked })
            tab.perform(.undo)
            #expect(await waitUntil { FileManager.default.fileExists(atPath: chosen[1]) && !tab.isWriteLocked })
            tab.activePane.reload(changedPaths: nil)
            #expect(await waitUntil { viewer.pictures.survey?.paths == chosen })
            #expect(viewer.surveyActivePath == chosen[1])
            await harness.close()
        }
    }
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
