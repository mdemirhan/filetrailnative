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

    // A place is drawn whole, inside what the strip shows and clear of the line along its top; its tags go on the
    // place's top right corner whatever it draws, inside it, so the tags along the strip line up.
    @Test func aPlaceAndItsTagsAreNeverCut() {
        let strip = FilmstripView(frame: NSRect(x: 0, y: 0, width: 400, height: FilmstripView.height))
        strip.layoutSubtreeIfNeeded()
        let shown = strip.shownRect
        #expect(shown.minY >= FilmstripView.border, "\(shown)")
        #expect(shown.maxY <= FilmstripView.height, "\(shown)")
        let place = strip.placeRect(of: 0)
        #expect(shown.contains(place), "\(place) in \(shown)")
        // No room kept under the places for anything: as much under them as above.
        #expect(shown.maxY - place.maxY == place.minY - shown.minY, "\(place) in \(shown)")
        for count in 1...3 {
            let backdrop = FilmstripView.tagBackdrop(in: place, count: count)
            #expect(place.contains(backdrop), "\(backdrop) in \(place)")
            #expect(backdrop.maxX == place.maxX - FilmstripView.tagInset)
            #expect(backdrop.minY == place.minY + FilmstripView.tagInset)
        }
    }

    // Items came or went in the folder shown (Move to Trash, Undo, another app's file): the previews of those still
    // listed stay, not dropped to be asked for anew, and the file that was shown stays where it was on screen; the
    // strip of another folder starts over, the file shown in its middle.
    @Test func itemsComingAndGoingKeepThePreviewsOfTheOthersAndTheirPlace() async throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        func pictures(_ names: [String], in folder: URL) throws -> [FilmstripItem] {
            try names.map { name in
                let url = folder.appending(path: name)
                try TestPictures.writeJPEG(width: 96, height: 64, color: .blue, exif: nil, to: url)
                return FilmstripItem(path: url.path, icon: IconEntry(path: url.path), tagColors: [])
            }
        }
        let items = try pictures((0..<40).map { String(format: "%02d.jpg", $0) }, in: folder.url)
        let step = FilmstripView.place + FilmstripView.gap
        let strip = FilmstripView(frame: NSRect(x: 0, y: 0, width: 6 * step, height: FilmstripView.height))
        strip.layoutSubtreeIfNeeded()
        strip.show(items, current: 20)
        let near = Set(items[17..<24].map(\.path))
        #expect(await waitUntil(timeout: .seconds(60)) { strip.previewPaths.isSuperset(of: near) })
        let place = strip.placeRect(of: 20).minX
        // One before the file shown goes: the others keep their previews, and the file shown its place on screen.
        var fewer = items
        fewer.remove(at: 18)
        strip.show(fewer, current: 19)
        #expect(strip.previewPaths.isSuperset(of: near.subtracting([items[18].path])))
        #expect(!strip.previewPaths.contains(items[18].path))
        #expect(strip.placeRect(of: 19).minX == place)
        // It comes back (Undo): the others still have theirs.
        strip.show(items, current: 20)
        #expect(strip.previewPaths.isSuperset(of: near.subtracting([items[18].path])))
        #expect(strip.placeRect(of: 20).minX == place)
        // Another folder: nothing of the first is kept, and its file shown is in the middle.
        let other = try TemporaryDirectory()
        defer { other.remove() }
        let others = try pictures((0..<40).map { String(format: "o%02d.jpg", $0) }, in: other.url)
        strip.show(others, current: 20)
        #expect(strip.previewPaths.isDisjoint(with: Set(items.map(\.path))))
        let middle = strip.placeRect(of: 20).midX
        #expect(abs(middle - strip.shownRect.midX) <= 1, "\(middle) in \(strip.shownRect)")
    }

    // A name that left the folder and came back as another file (one moved to the Trash, another put in its place):
    // its preview is checked against the file now there, not the one kept of the file that left.
    @Test func aNameThatComesBackAsAnotherFileHasItsOwnPreview() async throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        var items: [FilmstripItem] = []
        for index in 0..<4 {
            let url = folder.url.appending(path: "\(index).jpg")
            try TestPictures.writeJPEG(width: 96, height: 64, color: .blue, exif: nil, to: url)
            items.append(FilmstripItem(path: url.path, icon: IconEntry(path: url.path), tagColors: []))
        }
        let strip = FilmstripView(frame: NSRect(x: 0, y: 0, width: 600, height: FilmstripView.height))
        strip.layoutSubtreeIfNeeded()
        strip.show(items, current: 0)
        #expect(await waitUntil(timeout: .seconds(60)) { strip.previewPaths.count == 4 })
        func isRed(_ index: Int) -> Bool {
            guard let image = strip.drawnPicture(at: index).cgImage(forProposedRect: nil, context: nil, hints: nil),
                let color = TestPictures.middleColor(of: image)
            else { return false }
            return color.red > color.blue && color.red > color.green
        }
        #expect(!isRed(2))
        strip.show(items.filter { $0.path != items[2].path }, current: 0)
        try await Task.sleep(for: .milliseconds(50))
        try TestPictures.writeJPEG(
            width: 128, height: 64, color: .red, exif: nil, to: URL(fileURLWithPath: items[2].path))
        strip.show(items, current: 0)
        #expect(await waitUntil(timeout: .seconds(60)) { isRed(2) })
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

    // A RAW's sidecar turning it, changed on disk while the file itself didn't: told of it, the strip asks for its
    // preview again, drawn turned; until then the one it had stays, as the file's own date says nothing changed.
    @Test func aRawTurnedByItsSidecarIsDrawnAgainTurned() async throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let url = folder.url.appending(path: "turned.dng")
        try TestPictures.writeDNG(
            width: 900, height: 600, raw: .green, embedded: .green, embeddedWidth: 450, to: url)
        let path = url.path
        let strip = FilmstripView(frame: NSRect(x: 0, y: 0, width: 400, height: FilmstripView.height))
        strip.layoutSubtreeIfNeeded()
        strip.show([FilmstripItem(path: path, icon: IconEntry(path: path), tagColors: [])], current: 0)
        #expect(await waitUntil(timeout: .seconds(60)) { strip.previewPaths.contains(path) })
        let upright = strip.drawnPicture(at: 0).size
        #expect(upright.width > upright.height, "\(upright)")
        try Data(
            """
            <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
            <rdf:Description rdf:about="" xmlns:tiff="http://ns.adobe.com/tiff/1.0/" tiff:Orientation="6"/>
            </rdf:RDF></x:xmpmeta>
            """.utf8
        ).write(to: folder.url.appending(path: "turned.xmp"))
        strip.ring(0)
        try await Task.sleep(for: .milliseconds(300))
        #expect(strip.drawnPicture(at: 0).size == upright)
        strip.picturesChanged([DiskPath(path)])
        #expect(
            await waitUntil(timeout: .seconds(60)) {
                let size = strip.drawnPicture(at: 0).size
                return size.height > size.width
            }, "\(strip.drawnPicture(at: 0).size)")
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
