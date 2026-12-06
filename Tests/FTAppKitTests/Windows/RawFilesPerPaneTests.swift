import AppKit
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    /// How RAW files show (what they show, Use Saved Edits and Auto-Adjust) is each pane's, as the picture tools are
    /// (the owner, 2026-12-06): a pane that never chose starts with the app's, the last choice made in any pane, and a
    /// choice is that pane's from then on and the app's. A switch turned while a RAW shows renders it again at once,
    /// the picture changing once.
    @MainActor
    @Suite struct RawFilesPerPaneTests {
        private func real(_ harness: ExplorerHarness, _ name: String = "") -> String {
            let path = name.isEmpty ? harness.folder.path : harness.folder.path + "/" + name
            guard let resolved = realpath(path, nil) else { return path }
            defer { free(resolved) }
            return String(cString: resolved)
        }

        /// A tab on the harness's folder with two RAWs, the first with Lightroom's edits beside it (two stops
        /// brighter), read.
        private func tabWithRaws(_ harness: ExplorerHarness) async throws -> MainWindowController {
            for name in ["a.dng", "b.dng"] {
                try TestPictures.writeDNG(
                    width: 600, height: 400, raw: TestPictures.Color(0.15, 0.15, 0.15), embedded: .red,
                    embeddedWidth: 300, to: harness.folder.appending(name))
            }
            let packet = """
                <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
                <rdf:Description rdf:about="" xmlns:crs="http://ns.adobe.com/camera-raw-settings/1.0/"
                 crs:HasSettings="True" crs:Exposure2012="+2.00"/>
                </rdf:RDF></x:xmpmeta>
                """
            try Data(packet.utf8).write(to: harness.folder.appending("a.xmp"))
            let tab = try await harness.open()
            tab.perform(.refreshOrApplySearchSort)
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: real(harness, "b.dng")) != nil })
            return tab
        }

        private func arrived(_ pane: BrowserPane) async {
            #expect(await waitUntil { pane.loaded && pane.hasShownFolder && !pane.isNavigating })
            await settle()
        }

        /// `name` shown in place of `pane`'s folder, its RAW rendered.
        private func view(
            _ name: String, in pane: BrowserPane, of tab: MainWindowController, _ harness: ExplorerHarness
        ) async throws -> TextViewerController {
            tab.focusPane(pane)
            #expect(await waitUntil { pane.content.listedEntry(at: real(harness, name)) != nil })
            pane.content.select(paths: [real(harness, name)])
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.pictures.main.badge?.isRaw == true && !viewer.pictures.main.isRendering })
            return viewer
        }

        private func brightness(_ slot: PictureSlot) -> Double? {
            slot.drawn.flatMap { TestPictures.middleColor(of: $0.image) }.map { ($0.red + $0.green + $0.blue) / 3 }
        }

        /// The Picture menu, brought up to date as it opens.
        private func pictureMenu(_ viewer: TextViewerController) -> NSMenu? {
            let menu = (identified("textViewer.pictureMenu", in: viewer.view).first as? NSPopUpButton)?.menu
            if let menu { menu.delegate?.menuNeedsUpdate?(menu) }
            return menu
        }

        // A switch turned on in one pane is that pane's and the app's; the other pane's stay as they were.
        @Test func aSwitchTurnedInOnePaneLeavesTheOtherAlone() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithRaws(harness)
            let left = tab.activePane
            let right = tab.openSecondPane(at: real(harness))
            await arrived(right)
            let leftViewer = try await view("a.dng", in: left, of: tab, harness)
            let rightViewer = try await view("a.dng", in: right, of: tab, harness)

            #expect(leftViewer.runPictureCommand(.viewerUseSavedEdits))
            #expect(left.viewSizes?.rawFiles.savedEdits == true)
            #expect(tab.preferences.textViewerSettings.rawFiles.savedEdits)
            #expect(right.viewSizes?.rawFiles.savedEdits == false && !rightViewer.settings.rawFiles.savedEdits)
            #expect(await waitUntil { leftViewer.pictures.main.badge == .raw(.edits(.lightroom)) })
            #expect(rightViewer.pictures.main.badge == .raw(.nothing))

            // Auto-Adjust turned on the right: the left's stays off, the app's takes both.
            #expect(rightViewer.runPictureCommand(.viewerAutoAdjust))
            #expect(right.viewSizes?.rawFiles.autoAdjust == true && left.viewSizes?.rawFiles.autoAdjust == false)
            let app = tab.preferences.textViewerSettings.rawFiles
            #expect(app.savedEdits && app.autoAdjust)
            // The right's file has edits but the right doesn't use them: auto-adjusted.
            #expect(await waitUntil { rightViewer.pictures.main.badge == .raw(.auto) })

            // A viewer opened again in a pane starts with the pane's.
            #expect(await tab.closeViewer(in: left))
            let again = try await view("b.dng", in: left, of: tab, harness)
            #expect(again.settings.rawFiles == left.viewSizes?.rawFiles)
            #expect(again.settings.rawFiles.savedEdits && !again.settings.rawFiles.autoAdjust)
        }

        // Turned while a RAW shows, the RAW is rendered again at once and the picture changes once: the one rendered
        // before stands in, the badge's spinner turning, never its embedded JPEG; turned off, back the same way.
        @Test func aSwitchTurnedWhileARawShowsChangesThePictureOnce() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithRaws(harness)
            let viewer = try await view("a.dng", in: tab.activePane, of: tab, harness)
            let slot = viewer.pictures.main
            let plain = try #require(brightness(slot))
            let before = try #require(slot.drawn?.image)

            #expect(viewer.runPictureCommand(.viewerUseSavedEdits))
            var badges: [PictureBadge?] = []
            var drawn: [CGImage?] = []
            #expect(
                await waitUntil {
                    badges.append(slot.badge)
                    drawn.append(slot.drawn?.image)
                    return slot.badge == .raw(.edits(.lightroom)) && !slot.isRendering
                })
            #expect(badges.allSatisfy { $0?.isRaw == true }, "\(badges)")
            // Only the picture before and the one after were drawn.
            let images = drawn.compactMap { $0 }.reduce(into: [CGImage]()) { if $0.last !== $1 { $0.append($1) } }
            #expect(images.count <= 2 && images.first === before, "\(images.count) pictures drawn")
            #expect((try #require(brightness(slot))) > plain + 0.1)

            // Off again: the plain rendering kept is shown at once.
            #expect(viewer.runPictureCommand(.viewerUseSavedEdits))
            #expect(await waitUntil { slot.badge == .raw(.nothing) && !slot.isRendering })
            #expect(slot.drawn?.image === before)
        }

        /// What `slot` draws until `done`, polled: each picture once, in order, and every badge seen.
        private func watch(_ slot: PictureSlot, until done: @escaping () -> Bool) async -> (
            pictures: [CGImage], badges: [PictureBadge?], done: Bool
        ) {
            var pictures: [CGImage] = []
            var badges: [PictureBadge?] = []
            let done = await waitUntil {
                if let image = slot.drawn?.image, pictures.last !== image { pictures.append(image) }
                badges.append(slot.badge)
                return done()
            }
            return (pictures, badges, done)
        }

        // A second switch turned: the picture drawn a moment ago (with the first switch's look) stands in, never the
        // RAW as macOS renders it.
        @Test func aSecondSwitchKeepsThePictureDrawnStandingIn() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithRaws(harness)
            let viewer = try await view("a.dng", in: tab.activePane, of: tab, harness)
            let slot = viewer.pictures.main
            let plain = try #require(slot.drawn?.image)
            #expect(viewer.runPictureCommand(.viewerUseSavedEdits))
            #expect(await waitUntil { slot.badge == .raw(.edits(.lightroom)) && !slot.isRendering })
            let edited = try #require(slot.drawn?.image)
            // Auto-Adjust too: the edits win, so it renders the same look again, the edited picture standing in.
            #expect(viewer.runPictureCommand(.viewerAutoAdjust))
            let seen = await watch(slot) { !slot.isRendering && slot.drawn?.image !== edited }
            #expect(seen.done && seen.pictures.first === edited && !seen.pictures.contains { $0 === plain })
            #expect(seen.badges.allSatisfy { $0 == .raw(.edits(.lightroom)) }, "\(seen.badges)")
        }

        // Under J the embedded JPEG stays drawn as a switch turns, with no spinner left turning; J back renders the RAW
        // as the switches are now, from the embedded JPEG, never by way of the plain rendering.
        @Test func aSwitchTurnedUnderJLeavesTheJPEGAndJBackShowsTheNewLook() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithRaws(harness)
            let viewer = try await view("a.dng", in: tab.activePane, of: tab, harness)
            let slot = viewer.pictures.main
            let plain = try #require(slot.drawn?.image)
            #expect(viewer.runPictureCommand(.viewerRawPreview))
            #expect(await waitUntil { slot.badge == .embedded })
            let jpeg = try #require(slot.drawn?.image)
            #expect(viewer.runPictureCommand(.viewerUseSavedEdits))
            try await Task.sleep(for: .milliseconds(300))
            #expect(slot.drawn?.image === jpeg && !slot.isRendering && slot.badge == .embedded)
            #expect(viewer.runPictureCommand(.viewerRawPreview))
            let seen = await watch(slot) { slot.badge == .raw(.edits(.lightroom)) && !slot.isRendering }
            #expect(seen.done && !seen.pictures.contains { $0 === plain }, "\(seen.badges)")
        }

        // J pressed while the new look is rendered shows the embedded JPEG at once; J back shows the RAW only as
        // rendered now, never the picture that stood in.
        @Test func jDuringTheWaitShowsTheJPEGAndJBackOnlyTheNewLook() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithRaws(harness)
            let viewer = try await view("a.dng", in: tab.activePane, of: tab, harness)
            let slot = viewer.pictures.main
            let plain = try #require(slot.drawn?.image)
            #expect(viewer.runPictureCommand(.viewerUseSavedEdits))
            #expect(slot.isRendering)
            #expect(viewer.runPictureCommand(.viewerRawPreview))
            #expect(slot.badge == .embedded && !slot.isRendering)
            #expect(viewer.runPictureCommand(.viewerRawPreview))
            let seen = await watch(slot) { slot.badge == .raw(.edits(.lightroom)) && !slot.isRendering }
            #expect(seen.done && !seen.pictures.contains { $0 === plain }, "\(seen.badges)")
        }

        // A file kept rendered plain only, stepped to once a switch is on, shows its embedded JPEG, then the RAW
        // rendered as asked: never the plain rendering first.
        @Test func aFileKeptTheOtherWayGoesFromItsJPEGToTheNewLook() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithRaws(harness)
            let viewer = try await view("b.dng", in: tab.activePane, of: tab, harness)
            let slot = viewer.pictures.main
            // a rendered plain, kept; then back to b, and Auto-Adjust on there.
            viewer.pictures.show(real(harness, "a.dng"), modified: nil, fit: .opening, scale: 1)
            #expect(await waitUntil { slot.badge == .raw(.nothing) && !slot.isRendering })
            let plainA = try #require(slot.drawn?.image)
            viewer.pictures.show(real(harness, "b.dng"), modified: nil, fit: .opening, scale: 1)
            #expect(await waitUntil { slot.badge == .raw(.nothing) && !slot.isRendering })
            #expect(viewer.runPictureCommand(.viewerAutoAdjust))
            #expect(await waitUntil { slot.badge == .raw(.auto) && !slot.isRendering })
            // To a, kept plain only: its JPEG, then auto-adjusted.
            viewer.pictures.show(real(harness, "a.dng"), modified: nil, fit: .opening, scale: 1)
            let seen = await watch(slot) { slot.badge == .raw(.auto) }
            #expect(seen.done && !seen.pictures.contains { $0 === plainA }, "\(seen.badges)")
            #expect(seen.badges.allSatisfy { $0 != .raw(.nothing) }, "\(seen.badges)")
        }

        // The switches sit in the Picture menu's RAW Files, under what RAW files show, ticked as they are, and dimmed
        // while only the embedded JPEG shows, their ticks kept.
        @Test func theSwitchesSitInRawFilesAndDimUnderEmbeddedJPEGOnly() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithRaws(harness)
            let viewer = try await view("b.dng", in: tab.activePane, of: tab, harness)
            #expect(viewer.runPictureCommand(.viewerAutoAdjust))
            let menu = try #require(pictureMenu(viewer))
            let titles = menu.items.map { String($0.title.prefix { $0 != "\t" }) }
            let heading = try #require(titles.firstIndex(of: "RAW Files"))
            #expect(
                Array(titles[(heading + 1)...].prefix(5)) == [
                    "Embedded JPEG, Then RAW", "Embedded JPEG Only", "RAW Only", "Use Saved Edits", "Auto-Adjust",
                ])
            let auto = try #require(menu.items.first { $0.title.hasPrefix("Auto-Adjust") })
            #expect(auto.state == .on && auto.isEnabled)
            #expect(menu.items.first { $0.title.hasPrefix("Use Saved Edits") }?.state == .off)

            var next = viewer.settings
            next.rawFiles.show = .embeddedOnly
            viewer.settings = next
            viewer.onSettingsChange(next)
            #expect(
                !viewer.pictureCommandApplies(.viewerAutoAdjust) && !viewer.pictureCommandApplies(.viewerUseSavedEdits))
            let dimmed = try #require(pictureMenu(viewer)?.items.first { $0.title.hasPrefix("Auto-Adjust") })
            #expect(!dimmed.isEnabled && dimmed.state == .on)
            #expect(tab.activePane.viewSizes?.rawFiles == RawFilesOptions(show: .embeddedOnly, autoAdjust: true))
        }

        // A pane copied, Duplicate Tab and the saved tab carry the pane's own.
        @Test func copiesAndSavedTabsCarryThem() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithRaws(harness)
            let left = tab.activePane
            let viewer = try await view("b.dng", in: left, of: tab, harness)
            #expect(viewer.runPictureCommand(.viewerUseSavedEdits))
            #expect(await tab.closeViewer(in: left))
            tab.updatePreferences { $0.textViewerSettings.rawFiles = RawFilesOptions() }
            #expect(left.viewSizes?.rawFiles.savedEdits == true)
            tab.focusPane(left)
            let right = tab.openSecondPane()
            await arrived(right)
            #expect(right.viewSizes?.rawFiles.savedEdits == true)
            #expect(tab.openTab.viewSizes?.rawFiles.savedEdits == true)
            #expect(tab.openTab.secondPane?.viewSizes?.rawFiles.savedEdits == true)
        }
    }
}
