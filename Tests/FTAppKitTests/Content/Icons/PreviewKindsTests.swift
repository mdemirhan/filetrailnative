// Settings → Previews: the kinds of file turned off show their icons in the Icons view and are asked of no one, in
// every tab, at once; the Previews view shows every preview
import AppKit
import FTFileSystem
import FTFoundation
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct PreviewKindsTests {
        /// A square picture of one color, as PNG.
        private func png() throws -> Data {
            let rep = try #require(
                NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 64, bitsPerSample: 8, samplesPerPixel: 3,
                    hasAlpha: false, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            for x in 0..<64 {
                for y in 0..<64 { rep.setColor(.systemTeal, atX: x, y: y) }
            }
            return try #require(rep.representation(using: .png, properties: [:]))
        }

        private func open(_ harness: ExplorerHarness, _ view: AppCommand) async throws -> (
            MainWindowController, GridProbe
        ) {
            let folder = try harness.makeFolder(named: "Kinds-\(view)", files: 0)
            try png().write(to: folder.appendingPathComponent("picture.png"))
            try "A note.\n".write(to: folder.appendingPathComponent("note.txt"), atomically: true, encoding: .utf8)
            let tab = try await harness.open(folder.path)
            tab.perform(view)
            let probe = GridProbe(tab: tab)
            #expect(await waitUntil { tab.content.entries.count == 2 && probe.pane != nil })
            harness.layout(tab)
            probe.layout()
            return (tab, probe)
        }

        private func showsPicture(_ probe: GridProbe, _ name: String) -> Bool {
            probe.layout()
            if let item = probe.previewItems[name] { return !item.picture.isHidden && item.picture.image != nil }
            guard let item = probe.iconItems[name] else { return false }
            return !item.thumbnail.isHidden && item.thumbnail.image != nil
        }

        private func showsIcon(_ probe: GridProbe, _ name: String) -> Bool {
            guard let item = probe.iconItems[name] else { return false }
            return item.thumbnail.isHidden && !item.iconView.isHidden
        }

        @Test func aKindTurnedOffShowsItsIconAndIsAskedOfNoOne() async throws {
            let harness = try ExplorerHarness.windowless()
            harness.channel.update(from: nil) { $0.iconPreviewKindsOff = [.pictures] }
            let (tab, probe) = try await open(harness, .viewAsIcons)
            let picture = tab.content.entries.first { $0.name == "picture.png" }?.path ?? ""
            #expect(tab.content.previewKindsOff == [.pictures])
            #expect(await waitUntil { showsIcon(probe, "picture.png") })
            #expect(!IconThumbnails.store.wasAsked(path: picture), "asked of Quick Look")
            let entry = try #require(tab.content.entries.first { $0.name == "picture.png" })
            #expect(probe.icons?.showsPreview(of: entry) == false)
            #expect(probe.icons?.showsPreview(of: tab.content.entries.first { $0.name == "note.txt" }!) == true)

            // Turned on from Settings, the picture is asked for and shown.
            harness.channel.update(from: nil) { $0.iconPreviewKindsOff = [] }
            #expect(tab.content.previewKindsOff.isEmpty)
            #expect(await waitUntil { showsPicture(probe, "picture.png") })

            // Turned off again, its icon is back at once.
            harness.channel.update(from: nil) { $0.iconPreviewKindsOff = [.pictures, .text] }
            #expect(showsIcon(probe, "picture.png") && showsIcon(probe, "note.txt"))
            await harness.close()
        }

        @Test func thePreviewsViewShowsEveryKindsPreviews() async throws {
            let harness = try ExplorerHarness.windowless()
            harness.channel.update(from: nil) { $0.iconPreviewKindsOff = PreviewKind.allCases }
            let (tab, probe) = try await open(harness, .viewAsPreviewGrid)
            #expect(await waitUntil { showsPicture(probe, "picture.png") })
            let entry = try #require(tab.content.entries.first { $0.name == "picture.png" })
            #expect(probe.icons?.showsPreview(of: entry) == true)
            await harness.close()
        }
    }
}
