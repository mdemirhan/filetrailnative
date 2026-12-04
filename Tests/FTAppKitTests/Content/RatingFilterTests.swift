import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing
import os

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

        // A folder of more pictures than the facts kept for the app hold, and more than they grow to: the filter is
        // settled once every rating is read, by what was read, and each picture is asked for once.
        @Test func aFolderPastTheFactsKeptIsFilteredOnce() async throws {
            let cache = PreviewFactsCache.shared
            let (capacity, largest) = (cache.capacity, PreviewFactsCache.largestCapacity)
            cache.removeAll()
            cache.limit(to: 2, largest: 2)
            defer { cache.limit(to: capacity, largest: largest) }
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open(try shoot(harness))
            tab.perform(.toggleFilterBar)
            tab.content.toggleFilterValue(FilterValue.rating(atLeast: 2).id, in: .rating)
            #expect(await waitUntil { pictures(tab) == ["a.jpg", "b.jpg"] && !tab.content.readingRatings })
            #expect(cache.capacity == 2)
            // Nothing more is read: the list stays as it is.
            await settle()
            #expect(pictures(tab) == ["a.jpg", "b.jpg"] && !tab.content.readingRatings)
            #expect(tab.content.ratingsAskedCount == 4)
            let rows = Dictionary(
                uniqueKeysWithValues: tab.content.filterMenuRows(.rating).map { ($0.value.title, $0.count) })
            #expect(rows["Unrated"] == 1 && rows["Rejected"] == 1)
        }

        // A rating read while its sidecar is in iCloud only is for now: the filter goes by it, asks for it again once the
        // folder is listed again (the sidecar may have come down, though nothing of it changed), and not again within a
        // listing.
        @Test func aRatingForNowIsAskedForAgainOnceAListing() async throws {
            let inCloud = OSAllocatedUnfairLock(initialState: true)
            PreviewsViewController.readFactsForTests = { path in
                let xmp = (path as NSString).deletingPathExtension + ".xmp"
                let sidecars = FileManager.default.fileExists(atPath: xmp) ? [xmp] : []
                return PreviewFacts.find(
                    path, sidecars: sidecars,
                    inCloudOnly: { sidecar in sidecar.hasSuffix("/b.xmp") && inCloud.withLock { $0 } })
            }
            defer { PreviewsViewController.readFactsForTests = nil }
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let folder = try shoot(harness)
            let tab = try await harness.open(folder)
            tab.perform(.toggleFilterBar)
            tab.content.toggleFilterValue(FilterValue.rating(atLeast: 2).id, in: .rating)
            #expect(await waitUntil { pictures(tab) == ["a.jpg"] && !tab.content.readingRatings })
            let asked = tab.content.ratingsAskedCount
            // Within the listing, another choice asks for nothing again.
            tab.content.toggleFilterValue(FilterValue.rejected.id, in: .rating)
            #expect(await waitUntil { pictures(tab) == ["a.jpg", "d.jpg"] })
            tab.content.toggleFilterValue(FilterValue.rejected.id, in: .rating)
            #expect(await waitUntil { pictures(tab) == ["a.jpg"] })
            #expect(tab.content.ratingsAskedCount == asked)
            // The sidecar came down: the folder listed again, as its watch does, reads it, and its two stars show.
            inCloud.withLock { $0 = false }
            tab.services.directoryService.cache.clear()
            harness.windows.folderChanged(
                windowID: tab.windowID,
                FolderChange(
                    path: tab.folderPath,
                    changedPaths: [URL(fileURLWithPath: folder).appendingPathComponent("b.xmp").path]))
            #expect(await waitUntil { pictures(tab) == ["a.jpg", "b.jpg"] }, "\(pictures(tab))")
            #expect(tab.content.ratingsAskedCount == asked + 1)
        }

        // A name typed narrows the pictures whose ratings are read: the menu's counts show once those are, though the
        // pictures the name hides were never read.
        @Test func theCountsShowForThePicturesATypedNameShows() async throws {
            PreviewFactsCache.shared.removeAll()
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open(try shoot(harness))
            tab.perform(.toggleFilterBar)
            tab.content.setFilter("a")
            #expect(await waitUntil { pictures(tab) == ["a.jpg"] }, "\(pictures(tab))")
            tab.content.toggleFilterValue(FilterValue.rating(atLeast: 2).id, in: .rating)
            #expect(await waitUntil { pictures(tab) == ["a.jpg"] && !tab.content.readingRatings })
            #expect(
                await waitUntil {
                    tab.content.filterMenuRows(.rating).allSatisfy(\.countKnown)
                })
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

        // In Preview Grid, its sidecars folded, a sidecar another app rewrites gives its picture's stars at once: the
        // picture is drawn again with them, though its own file didn't change; and a viewer showing it reads it again.
        @Test func aSidecarRewrittenRedrawsItsPicturesStars() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let folder = try shoot(harness)
            let tab = try await harness.open(folder)
            tab.perform(.viewAsPreviewGrid)
            tab.perform(.sidecarsFolded)
            #expect(await waitUntil { tab.content.mode == .previewGrid })
            let previews = try #require(tab.content.pane as? PreviewsViewController)
            let b = try #require(tab.content.entries.first { $0.name == "b.jpg" })
            let key = DiskPath(b.path)
            #expect(await waitUntil { previews.itemLook(for: b, key: key)?.rating == .stars(2) })
            try sidecar(URL(fileURLWithPath: folder).appendingPathComponent("b.xmp"), rating: 4)
            tab.services.directoryService.cache.clear()
            harness.windows.folderChanged(
                windowID: tab.windowID,
                FolderChange(path: tab.folderPath, changedPaths: [folder + "/b.xmp"]))
            #expect(
                await waitUntil {
                    let now = tab.content.entries.first { $0.name == "b.jpg" }
                    return now.flatMap { previews.itemLook(for: $0, key: key)?.rating } == .stars(4)
                })
            // Shown in the viewer: rewritten again, the viewer's stars follow.
            tab.content.select(paths: [b.path])
            tab.perform(.viewFile)
            let viewer = try #require(tab.activePane.viewer)
            #expect(await waitUntil { viewer.namedRating == .stars(4) })
            try sidecar(URL(fileURLWithPath: folder).appendingPathComponent("b.xmp"), rating: 1)
            tab.services.directoryService.cache.clear()
            harness.windows.folderChanged(
                windowID: tab.windowID,
                FolderChange(path: tab.folderPath, changedPaths: [folder + "/b.xmp"]))
            #expect(await waitUntil { viewer.namedRating == .stars(1) })
        }

        // Where there is a caption, its name's line carries the marks: under the picture the sidecars' badge after the
        // name, the stars kept at the picture's bottom left as "★★★★★"; on its foot "★5" before the name, the badge at
        // the line's right end. With no caption, both on the picture's bottom corners.
        @Test func theMarksSitOnTheCaptionsLine() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let folder = try shoot(harness)
            let tab = try await harness.open(folder)
            tab.perform(.viewAsPreviewGrid)
            tab.perform(.sidecarsFolded)
            tab.perform(.previewCaptionName)
            #expect(await waitUntil { tab.content.mode == .previewGrid })
            let probe = GridProbe(tab: tab)
            func item() -> PreviewItem? {
                harness.layout(tab)
                probe.layout()
                let item = probe.previewItems["a.jpg"]
                item?.view.layoutSubtreeIfNeeded()
                return item
            }
            #expect(await waitUntil { item().map { !$0.ratingMark.isHidden && !$0.sidecarMark.isHidden } == true })
            var shown = try #require(item())
            let line = { (item: PreviewItem) in
                item.caption.lineFrame.offsetBy(dx: item.caption.frame.minX, dy: item.caption.frame.minY)
            }
            // Below: the badge after the name, on its line; the stars on the picture.
            #expect(
                !shown.ratingMark.onLine && shown.ratingMark.stringValue == "\u{2605}\u{2605}\u{2605}\u{2605}\u{2605}")
            #expect(shown.pictureFrame.contains(shown.ratingMark.frame))
            #expect(shown.sidecarMark.frame.minX >= shown.caption.frame.minX + shown.caption.nameFrame.maxX)
            #expect(abs(shown.sidecarMark.frame.midY - line(shown).midY) <= 1)
            #expect(shown.caption.trailingRoom > 0 && shown.caption.leadingRoom == 0)

            // On the picture's foot: "★5" before the name, the badge at the line's right end.
            tab.perform(.previewCaptionsOver)
            #expect(await waitUntil { item()?.ratingMark.onLine == true })
            shown = try #require(item())
            #expect(shown.ratingMark.stringValue == "\u{2605}5")
            #expect(abs(shown.ratingMark.frame.minX - shown.caption.frame.minX) <= 1)
            #expect(shown.caption.frame.minX + shown.caption.nameFrame.minX >= shown.ratingMark.frame.maxX)
            #expect(abs(shown.sidecarMark.frame.maxX - shown.caption.frame.maxX) <= 1)
            #expect(abs(shown.ratingMark.frame.midY - line(shown).midY) <= 1)
            #expect(abs(shown.sidecarMark.frame.midY - line(shown).midY) <= 1)

            // No caption: both on the picture's bottom corners.
            tab.perform(.previewCaptionNone)
            #expect(await waitUntil { item().map { !$0.ratingMark.onLine && $0.caption.isHidden } == true })
            shown = try #require(item())
            #expect(shown.pictureFrame.contains(shown.ratingMark.frame))
            #expect(shown.pictureFrame.contains(shown.sidecarMark.frame))
            #expect(shown.sidecarMark.frame.midX > shown.pictureFrame.midX)
        }

        // A RAW and a JPEG of one shot share a sidecar that names the RAW, which is read after the folder shows: the
        // JPEG loses the sidecar's mark, and its facts, read with the sidecars it has by name and stamped by them, stay
        // known (no second read of its header) and never take the RAW's rating.
        @Test func aPictureThatLosesASharedSidecarKeepsItsFacts() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let folder = harness.folder.url.appendingPathComponent("Pair")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try TestPictures.writeDNG(folder.appendingPathComponent("IMG.dng").path)
            try TestPictures.writeJPEG(width: 40, height: 30, color: .red, to: folder.appendingPathComponent("IMG.jpg"))
            let packet = """
                <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
                <rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/"
                 xmlns:photoshop="http://ns.adobe.com/photoshop/1.0/" xmp:Rating="3"
                 photoshop:SidecarForExtension="DNG"/></rdf:RDF></x:xmpmeta>
                """
            try Data(packet.utf8).write(to: folder.appendingPathComponent("IMG.xmp"))
            let tab = try await harness.open(folder.path)
            tab.perform(.viewAsPreviewGrid)
            tab.perform(.sidecarsFolded)
            #expect(await waitUntil { tab.content.mode == .previewGrid })
            let jpeg = DiskPath(folder.path).appending("IMG.jpg")
            let raw = DiskPath(folder.path).appending("IMG.dng")
            #expect(
                await waitUntil {
                    tab.content.sidecarMark(for: raw) == "XMP" && tab.content.sidecarMark(for: jpeg) == nil
                })
            let entry = try #require(tab.content.entries.first { $0.name == "IMG.jpg" })
            #expect(tab.content.sidecarFiles(for: jpeg).map(\.name) == ["IMG.xmp"])
            let stamp = PreviewFactsCache.Stamp(entry, sidecars: tab.content.sidecarFiles(for: jpeg))
            #expect(await waitUntil { PreviewFactsCache.shared.facts(of: jpeg, stamp) != nil })
            #expect(PreviewFactsCache.shared.facts(of: jpeg, stamp)??.rating == nil)
        }

        // A RAW with a sidecar waits for its facts to make its preview, which a sidecar may turn; its facts read, it
        // doesn't wait again though the facts kept in memory are let go of (macOS short of memory), nothing being
        // there to read them again.
        @Test func aRAWsPreviewWaitsForItsTurnOnce() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let folder = harness.folder.url.appendingPathComponent("Turned")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try TestPictures.writeDNG(folder.appendingPathComponent("IMG.dng").path)
            try sidecar(folder.appendingPathComponent("IMG.xmp"), rating: 3)
            let tab = try await harness.open(folder.path)
            tab.perform(.viewAsPreviewGrid)
            #expect(await waitUntil { tab.content.mode == .previewGrid })
            let previews = try #require(tab.content.pane as? PreviewsViewController)
            let raw = try #require(tab.content.entries.first { $0.name == "IMG.dng" })
            let key = DiskPath(raw.path)
            #expect(await waitUntil { previews.itemLook(for: raw, key: key)?.rating == .stars(3) })
            #expect(!previews.previewWaitsForTurn(raw, key: key))
            PreviewFactsCache.shared.removeAll()
            #expect(!previews.previewWaitsForTurn(raw, key: key))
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
