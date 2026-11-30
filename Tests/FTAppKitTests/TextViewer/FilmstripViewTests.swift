// The viewer's filmstrip, never in a window: the places it asks previews for, and the previews it keeps
import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Testing

@testable import FTAppKit

@MainActor
@Suite struct FilmstripViewTests {
    // The places shown are those on screen and a screen's width either side, never past the last: a strip scrolled
    // further than a list grown shorter goes has none.
    @Test func thePlacesShownNeverGoPastTheLast() {
        let step = FilmstripView.place + FilmstripView.gap
        let screen = NSRect(x: 0, y: 0, width: 10 * step, height: FilmstripView.height)
        #expect(FilmstripView.range(shown: screen, count: 100) == 0..<21)
        #expect(FilmstripView.range(shown: screen, count: 5) == 0..<5)
        #expect(FilmstripView.range(shown: screen, count: 0) == 0..<0)
        let far = screen.offsetBy(dx: 80 * step, dy: 0)
        #expect(FilmstripView.range(shown: far, count: 100) == 69..<100)
        // Scrolled past the end of a list of three: none, where the first was past the end.
        #expect(FilmstripView.range(shown: far, count: 3) == 3..<3)
    }

    // The previews of places scrolled far away from are let go: the previews' cache keeps them under its budget, and
    // the strip keeps only those of the places it shows.
    @Test func thePreviewsOfPlacesScrolledAwayFromAreLetGo() async throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        var items: [FilmstripItem] = []
        for index in 0..<80 {
            let url = folder.url.appending(path: String(format: "%02d.jpg", index))
            try TestPictures.writeJPEG(width: 96, height: 64, color: .blue, exif: nil, to: url)
            items.append(FilmstripItem(path: url.path, icon: IconEntry(path: url.path), tagColors: []))
        }
        let step = FilmstripView.place + FilmstripView.gap
        let strip = FilmstripView(frame: NSRect(x: 0, y: 0, width: 6 * step, height: FilmstripView.height))
        strip.layoutSubtreeIfNeeded()
        strip.show(items, current: 0)
        let first = Set(items[0..<5].map(\.path))
        #expect(await waitUntil(timeout: .seconds(60)) { strip.previewPaths.isSuperset(of: first) })
        strip.ring(79)
        let last = Set(items[75..<80].map(\.path))
        #expect(await waitUntil(timeout: .seconds(60)) { strip.previewPaths.isSuperset(of: last) })
        #expect(strip.previewPaths.isDisjoint(with: first), "\(strip.previewCount) previews kept")
        #expect(strip.previewCount <= 3 * 6 + 2, "\(strip.previewCount) previews kept")
        // Back at the start, they come again.
        strip.ring(0)
        #expect(await waitUntil(timeout: .seconds(60)) { strip.previewPaths.isSuperset(of: first) })
        #expect(strip.previewPaths.isDisjoint(with: last))
    }

    // A file with no preview of its own, as an app is, shows the icon the Icons view draws for it, from the window's
    // store: the app's own, not the icon every app shares.
    @Test func anAppShowsItsOwnIcon() async throws {
        let path = "/System/Applications/Calculator.app"
        let entry = IconEntry(path: path, name: "Calculator.app", extension: "app", kind: .bundle)
        let store = FileIconStore()
        let strip = FilmstripView(frame: NSRect(x: 0, y: 0, width: 400, height: FilmstripView.height))
        strip.iconStore = store
        strip.show([FilmstripItem(path: path, icon: entry, tagColors: [])], current: 0)
        let request = IconRequest(entry: entry)
        func own() -> NSImage? {
            if case .image(let image) = store.lookup(request) { return image }
            return nil
        }
        let shared = strip.drawnPicture(at: 0)
        #expect(await waitUntil(timeout: .seconds(30)) { own() != nil })
        let drawn = strip.drawnPicture(at: 0)
        #expect(drawn === own())
        #expect(drawn !== shared)
    }
}
