import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

/// A provider that answers every ask at once with a picture the size asked, and keeps the sizes asked.
private final class AnsweringProvider: ThumbnailProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var sizes: [Int] = []

    var asked: [Int] { lock.withLock { sizes } }

    func response(path: String, size: Int, knownVersion: String?) async -> ThumbnailResponse {
        lock.withLock { sizes.append(size) }
        let picture = ThumbnailPicture(image: NSImage(size: NSSize(width: size, height: size * 3 / 4)), isOpaque: true)
        return ThumbnailResponse(version: "1", unchanged: false, picture: picture)
    }
}

@MainActor
struct ItemTileTests {
    // A document's place among several grown past what its preview was made for: the preview is asked for again at
    // the larger size, the first one made for the first time (no preview kept yet, the store's first answer nil) or
    // not; a place no larger asks for nothing.
    @Test func aPreviewIsAskedForAgainWhenItsPlaceGrows() async {
        let provider = AnsweringProvider()
        let store = ThumbnailStore(provider: provider, pressure: MemoryPressure())
        let tile = ItemTileView(path: "/f/report.pdf")
        tile.start(
            icon: NSImage(size: NSSize(width: 16, height: 16)), wantsPreview: true, kind: .file, store: store,
            pixelSize: 512)
        // Waited for by turns of the main actor, which the app's tests share: the answer is told there.
        #expect(await waitUntil { tile.shown != .icon })
        #expect(tile.shown == .preview(aspect: 4.0 / 3.0))
        tile.roomMayHaveGrown(to: 512)
        tile.roomMayHaveGrown(to: 1024)
        #expect(await waitUntil { provider.asked.contains(1024) })
        #expect(provider.asked.filter { $0 == 512 }.count == 1 && provider.asked.contains(1024))
    }
}
