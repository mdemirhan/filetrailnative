import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    /// The filter bar's Rating menu: offered where there are pictures, counted from their XMP, and once chosen it
    /// keeps the pictures of at least its stars, in one change once every rating is read.
    @MainActor
    @Suite struct RatingFilterTests {
        private func sidecar(_ url: URL, rating: Int) throws {
            let packet = """
                <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
                <rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/" xmp:Rating="\(rating)"/>
                </rdf:RDF></x:xmpmeta>
                """
            try Data(packet.utf8).write(to: url)
        }

        /// A shoot: three pictures, rated five, two and none by their sidecars, one rejected, and a note.
        private func shoot(_ harness: ExplorerHarness) throws -> String {
            let folder = harness.folder.url.appendingPathComponent("Shoot")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for name in ["a", "b", "c", "d"] {
                try TestPictures.writeJPEG(
                    width: 40, height: 30, color: .red, to: folder.appendingPathComponent("\(name).jpg"))
            }
            try sidecar(folder.appendingPathComponent("a.xmp"), rating: 5)
            try sidecar(folder.appendingPathComponent("b.xmp"), rating: 2)
            try sidecar(folder.appendingPathComponent("d.xmp"), rating: -1)
            try Data("notes".utf8).write(to: folder.appendingPathComponent("notes.txt"))
            return folder.path
        }

        private func pictures(_ tab: MainWindowController) -> [String] {
            tab.content.entries.map(\.name).filter { $0.hasSuffix(".jpg") || $0.hasSuffix(".txt") }
        }

        // Chosen, "★★ or More" keeps the pictures of two stars and more, once their ratings are read, and the status
        // bar says nothing of reading after; with Rejected too, the rejected picture shows as well; Unrated keeps the
        // picture with none. The note, which has no rating, goes while a rating is chosen.
        @Test func aRatingChosenKeepsThePicturesOfAtLeastItsStars() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open(try shoot(harness))
            tab.perform(.toggleFilterBar)
            tab.content.toggleFilterValue(FilterValue.rating(atLeast: 2).id, in: .rating)
            #expect(await waitUntil { pictures(tab) == ["a.jpg", "b.jpg"] })
            #expect(!tab.content.readingRatings)
            #expect(!tab.content.contentShell.pathBarRow.statusLine.text.contains("Reading ratings"))
            // The menu's counts, read: one each of five and two stars, one unrated, one rejected.
            let rows = Dictionary(
                uniqueKeysWithValues: tab.content.filterMenuRows(.rating).map { ($0.value.title, $0.count) })
            #expect(rows["Unrated"] == 1 && rows["Rejected"] == 1 && rows["\u{2605}\u{2605} or More"] == 2)
            tab.content.toggleFilterValue(FilterValue.rejected.id, in: .rating)
            #expect(await waitUntil { pictures(tab) == ["a.jpg", "b.jpg", "d.jpg"] })
            tab.content.toggleFilterValue(FilterValue.rating(atLeast: 2).id, in: .rating)
            tab.content.toggleFilterValue(FilterValue.rejected.id, in: .rating)
            tab.content.toggleFilterValue(FilterValue.unrated.id, in: .rating)
            #expect(await waitUntil { pictures(tab) == ["c.jpg"] })
        }

        // A rating another app changes while the filter is chosen shows or hides that picture alone.
        @Test func aRatingChangedElsewhereShowsOrHidesItsPicture() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let folder = try shoot(harness)
            let tab = try await harness.open(folder)
            tab.perform(.toggleFilterBar)
            tab.content.toggleFilterValue(FilterValue.rating(atLeast: 3).id, in: .rating)
            #expect(await waitUntil { pictures(tab) == ["a.jpg"] })
            let changed = URL(fileURLWithPath: folder).appendingPathComponent("b.xmp")
            try sidecar(changed, rating: 4)
            // What the folder watch does on a change: the listing kept of it goes, and the window hears.
            tab.services.directoryService.cache.clear()
            harness.windows.folderChanged(
                windowID: tab.windowID, FolderChange(path: tab.folderPath, changedPaths: [changed.path]))
            #expect(await waitUntil { pictures(tab) == ["a.jpg", "b.jpg"] })
            // Rated down again: it goes, and the rest stay.
            try sidecar(changed, rating: 1)
            tab.services.directoryService.cache.clear()
            harness.windows.folderChanged(
                windowID: tab.windowID, FolderChange(path: tab.folderPath, changedPaths: [changed.path]))
            #expect(await waitUntil { pictures(tab) == ["a.jpg"] })
        }

        // A folder with no pictures doesn't offer Rating; one with pictures does.
        @Test func ratingIsOfferedWherePicturesAre() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let notes = harness.folder.url.appendingPathComponent("Notes")
            try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
            try Data("a".utf8).write(to: notes.appendingPathComponent("a.txt"))
            let tab = try await harness.open(notes.path)
            tab.perform(.toggleFilterBar)
            await settle()
            let bar = tab.content.container.filterBar
            bar.layoutSubtreeIfNeeded()
            #expect(bar.groupButtons[.rating]?.isHidden == true)
            #expect(bar.groupButtons[.tags]?.isHidden == false)
            await tab.navigate(to: try shoot(harness))
            await settle()
            bar.layoutSubtreeIfNeeded()
            #expect(await waitUntil { bar.groupButtons[.rating]?.isHidden == false })
        }
    }
}
