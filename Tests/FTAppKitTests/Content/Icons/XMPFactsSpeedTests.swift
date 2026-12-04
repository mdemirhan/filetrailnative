import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

/// What reading XMP adds to the main thread stays small for a folder of thousands of RAWs with sidecars: each picture's
/// stamp with its sidecars', the facts looked up by it, and the Rating filter over the folder; and a sidecar rewritten
/// with the same turn leaves a picture's preview as it is.
@MainActor
struct XMPFactsSpeedTests {
    private func entry(_ name: String, size: Int64 = 25_000_000) -> DirectoryEntry {
        var entry = ContentModelTests.entry(name, size: size)
        entry.modifiedMs = 1_700_000_000_000
        return entry
    }

    // 5,000 RAWs, each with its sidecar: their stamps made, their facts kept and looked up, on the main thread, in a
    // small share of a frame's budget for the folder.
    @Test func stampsAndFactsOfFiveThousandRAWsAreQuick() {
        let pictures = (0..<5000).map { entry(String(format: "IMG_%04d.ARW", $0)) }
        let sidecars = pictures.map { [entry(($0.name as NSString).deletingPathExtension + ".xmp", size: 4000)] }
        let cache = PreviewFactsCache()
        let facts = PreviewFacts(width: 4000, height: 6000, rating: .stars(3), sidecarTurn: 6)
        let (stamps, made) = CPUTime.measureThread {
            zip(pictures, sidecars).map { PreviewFactsCache.Stamp($0, sidecars: $1) }
        }
        for (picture, stamp) in zip(pictures, stamps) {
            cache.keep(.facts(facts), of: DiskPath(picture.path), stamp: stamp)
        }
        let (found, lookedUp) = CPUTime.measureThread {
            zip(pictures, stamps).reduce(0) { count, pair in
                count + ((cache.facts(of: DiskPath(pair.0.path), pair.1) ?? nil)?.rating == .stars(3) ? 1 : 0)
            }
        }
        #expect(found == 5000)
        #expect(made < 0.1, "\(made) s to stamp 5,000 pictures")
        #expect(lookedUp < 0.1, "\(lookedUp) s to look up 5,000 pictures' facts")
    }

    // The Rating filter over 20,000 pictures, as a choice in the menu applies it.
    @Test func theRatingFilterOverTwentyThousandPicturesIsQuick() {
        let ratings: [XMPRating?] = [nil, .stars(1), .stars(2), .stars(3), .stars(4), .stars(5), .rejected]
        let items = (0..<20_000).map { index in
            FilterFacts(
                name: "IMG_\(index).ARW", isFolder: false, tags: [], category: .category(.pictures),
                date: .unread, fileExtension: .fileExtension("arw"),
                rating: FilterValue.ratings(ratings[index % ratings.count]))
        }
        var filters = PaneFilters(isShown: true)
        filters.toggle(FilterValue.rating(atLeast: 3).id, in: .rating)
        let (kept, seconds) = CPUTime.measureThread { filters.filter(items, facts: { $0 }) }
        #expect(kept.count == 20_000 / 7 * 3 + min(3, max(0, 20_000 % 7 - 3)))
        #expect(seconds < 0.25, "\(seconds) s to filter 20,000 pictures by rating")
    }

    // A sidecar rewritten with the same turn, as Lightroom does while a picture is edited, leaves the version of its
    // picture's preview as it was, so nothing is made again; a new turn changes it.
    @Test func aSidecarRewrittenWithTheSameTurnMakesNothingAgain() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let raw = root.appending("IMG_0001.ARW")
        try Data(count: 64).write(to: raw)
        let turns = SidecarTurns()
        turns.set(6, forPath: raw.path)
        let first = try #require(PreviewThumbnails.previewVersion(ofPath: raw.path, turns: turns))
        // The facts read again after the sidecar changed, with the same turn: nothing changes.
        #expect(!turns.set(6, forPath: raw.path))
        #expect(PreviewThumbnails.previewVersion(ofPath: raw.path, turns: turns) == first)
        #expect(turns.set(3, forPath: raw.path))
        #expect(PreviewThumbnails.previewVersion(ofPath: raw.path, turns: turns) != first)
    }
}
