// Reading the facts of a folder's pictures ahead: a list read in its order and told in batches, the files in view
// told at once and read before the rest, a new list in the place of the old, stop, pause, a file in iCloud only
// read again, and a file changed since it was read read again
import FTFileSystem
import FTFoundation
import Foundation
import Testing

@testable import FTAppKit

@MainActor
@Suite struct PreviewFactsReadingTests {
    /// Stands for the reads of the files: notes each path read, can be held at one, and finds what `found` says.
    private final class Reads: @unchecked Sendable {
        private let lock = NSLock()
        private var paths: [String] = []
        private var held: String?
        private let release = DispatchSemaphore(value: 0)
        var found: @Sendable (String) -> PreviewFacts.Found = { _ in .facts(PreviewFacts(width: 3, height: 2)) }
        var delay: TimeInterval = 0

        var read: [String] { lock.withLock { paths } }

        /// The read of `path` waits until `letGo`.
        func hold(_ path: String) { lock.withLock { held = path } }
        func letGo() { release.signal() }

        func callAsFunction(_ path: String) -> PreviewFacts.Found {
            let holds = lock.withLock { () -> Bool in
                paths.append(path)
                return held == path
            }
            if holds { release.wait() }
            if delay > 0 { Thread.sleep(forTimeInterval: delay) }
            return found(path)
        }
    }

    private func wanted(_ names: [String]) -> [PreviewFactsReading.Wanted] {
        names.map { name in
            let entry = ContentModelTests.entry(name)
            return .init(key: DiskPath(entry.path), path: entry.path, stamp: PreviewFactsCache.Stamp(entry))
        }
    }

    private func names(_ count: Int) -> [String] { (0..<count).map { String(format: "%04d.jpg", $0) } }

    private func reading(_ reads: Reads, cache: PreviewFactsCache) -> (PreviewFactsReading, Told) {
        let reading = PreviewFactsReading(cache: cache) { reads($0) }
        let told = Told()
        reading.onRead = { told.batches.append($0.map(\.name)) }
        return (reading, told)
    }

    @MainActor private final class Told {
        var batches: [[String]] = []
        var all: [String] { batches.flatMap { $0 } }
    }

    // The list is read in its order and told in batches, the last of them too, every file once; then it ends, and the
    // facts are kept.
    @Test func aListIsReadInOrderAndToldInBatches() async {
        let reads = Reads()
        reads.delay = 0.0005
        let cache = PreviewFactsCache()
        let (reading, told) = reading(reads, cache: cache)
        let all = names(600)
        reading.read(wanted(all + ["0001.jpg"]))
        #expect(reading.isReading)
        // Where the reading and the lanes were, if it doesn't end: it once stopped after 571 files with no thread
        // reading (2026-11-30).
        let ended = await waitUntil { !reading.isReading }
        #expect(ended, "\(reading.state); \(BlockingWork.counts)")
        #expect(told.all == all)
        #expect(told.batches.count > 1 && told.batches.allSatisfy { !$0.isEmpty })
        let entry = ContentModelTests.entry("0599.jpg")
        #expect(cache.facts(of: DiskPath(entry.path), entry)??.aspect == 1.5)
    }

    // The files to read first are read before the rest of the list and told as soon as they are, without waiting for
    // a tenth of a second of the others.
    @Test func theFilesInViewAreReadFirstAndToldAtOnce() async throws {
        let reads = Reads()
        reads.delay = 0.002
        let cache = PreviewFactsCache()
        let (reading, told) = reading(reads, cache: cache)
        let all = names(300)
        reads.hold("/f/" + all[0])
        reading.read(wanted(all))
        #expect(await waitUntil { reads.read == ["/f/" + all[0]] })
        // Asked while the first file is being read: those first.
        reading.readFirst(wanted([all[200], all[201], all[0]]))
        reads.letGo()
        // Told in a batch that ends with them, without the rest of the list after them. (The file being read when
        // they were asked may have been told alone before them, its tenth of a second gone while its read was held.)
        #expect(await waitUntil { told.all.contains(all[201]) })
        let batch = try #require(told.batches.first { $0.contains(all[200]) })
        #expect(batch.suffix(2) == [all[200], all[201]])
        #expect(batch.allSatisfy { [all[0], all[200], all[201]].contains($0) })
        #expect(await waitUntil { !reading.isReading })
        #expect(Array(reads.read.prefix(3)) == ["/f/" + all[0], "/f/" + all[200], "/f/" + all[201]])
        #expect(told.all.count == 300 && Set(told.all).count == 300)
    }

    // A new list takes the place of the old: what the old one was reading is not told, and its files left are not
    // read. Stopped, nothing more is read or told.
    @Test func aNewListTakesThePlaceOfTheOldAndStopEndsIt() async {
        let reads = Reads()
        let cache = PreviewFactsCache()
        let (reading, told) = reading(reads, cache: cache)
        reads.hold("/f/a.jpg")
        reading.read(wanted(["a.jpg", "b.jpg", "c.jpg"]))
        #expect(await waitUntil { reads.read == ["/f/a.jpg"] })
        reading.read(wanted(["d.jpg", "e.jpg"]))
        reads.letGo()
        #expect(await waitUntil { !reading.isReading })
        #expect(told.all == ["d.jpg", "e.jpg"])
        #expect(!reads.read.contains("/f/b.jpg"))
        let a = ContentModelTests.entry("a.jpg")
        #expect(cache.facts(of: DiskPath(a.path), a) == nil)

        reads.hold("/f/f.jpg")
        reading.read(wanted(["f.jpg", "g.jpg"]))
        #expect(await waitUntil { reads.read.last == "/f/f.jpg" })
        reading.stop()
        #expect(!reading.isReading)
        reads.letGo()
        try? await Task.sleep(for: .milliseconds(200))
        #expect(told.all == ["d.jpg", "e.jpg"])
        #expect(!reads.read.contains("/f/g.jpg"))
    }

    // Paused, the list is held after the file being read, and goes on from there once resumed.
    @Test func aPausedListGoesOnWhereItWasHeld() async {
        let reads = Reads()
        let cache = PreviewFactsCache()
        let (reading, told) = reading(reads, cache: cache)
        reads.hold("/f/a.jpg")
        reading.read(wanted(["a.jpg", "b.jpg", "c.jpg"]))
        #expect(await waitUntil { reads.read == ["/f/a.jpg"] })
        reading.pause()
        reads.letGo()
        #expect(await waitUntil { !reading.isReading })
        #expect(told.all == ["a.jpg"] && reads.read == ["/f/a.jpg"])
        reading.resume()
        #expect(await waitUntil { !reading.isReading && told.all.count == 3 })
        #expect(told.all == ["a.jpg", "b.jpg", "c.jpg"])
    }

    // A file in iCloud only has no facts for now, which are not kept as known: the next list read holds it again,
    // and once it is on the Mac its facts are read.
    @Test func aFileInICloudOnlyIsReadAgainByTheNextList() async {
        let reads = Reads()
        reads.found = { _ in .inCloudOnly }
        let cache = PreviewFactsCache()
        let (reading, _) = reading(reads, cache: cache)
        let entry = ContentModelTests.entry("cloud.jpg")
        let key = DiskPath(entry.path)
        reading.read(wanted(["cloud.jpg"]))
        #expect(await waitUntil { !reading.isReading })
        guard case .inCloudOnly = cache.known(key, entry) else {
            Issue.record("not kept as in iCloud only")
            return
        }
        #expect(cache.facts(of: key, entry) == .some(nil))
        reads.found = { _ in .facts(PreviewFacts(width: 4, height: 3)) }
        reading.read(wanted(["cloud.jpg"]))
        #expect(await waitUntil { !reading.isReading })
        #expect(cache.facts(of: key, entry)??.width == 4)
    }

    // A file asked for again with another stamp (changed in place, or still being copied in when it was first read) is
    // read again, added or among the files to read first; asked again as it was, it is passed over.
    @Test func aFileChangedSinceItWasReadIsReadAgain() async {
        let reads = Reads()
        let cache = PreviewFactsCache()
        let (reading, told) = reading(reads, cache: cache)
        reading.read(wanted(["a.jpg", "b.jpg"]))
        #expect(await waitUntil { !reading.isReading })
        #expect(told.all == ["a.jpg", "b.jpg"])
        reading.add(wanted(["a.jpg"]))
        reading.readFirst(wanted(["b.jpg"]))
        #expect(await waitUntil { !reading.isReading })
        #expect(told.all == ["a.jpg", "b.jpg"])

        func changed(_ name: String) -> PreviewFactsReading.Wanted {
            var entry = ContentModelTests.entry(name)
            entry.modifiedMs = (entry.modifiedMs ?? 0) + 1000
            return .init(key: DiskPath(entry.path), path: entry.path, stamp: PreviewFactsCache.Stamp(entry))
        }
        reads.found = { _ in .facts(PreviewFacts(width: 2, height: 3)) }
        reading.add([changed("a.jpg")])
        #expect(await waitUntil { told.all.count == 3 })
        reading.readFirst([changed("b.jpg")])
        #expect(await waitUntil { told.all.count == 4 })
        #expect(await waitUntil { !reading.isReading })
        #expect(told.all == ["a.jpg", "b.jpg", "a.jpg", "b.jpg"])
        var entry = ContentModelTests.entry("a.jpg")
        entry.modifiedMs = (entry.modifiedMs ?? 0) + 1000
        #expect(cache.facts(of: DiskPath(entry.path), entry)??.height == 3)
    }

    // The facts of a folder of more than 50,000 files all stay, as the cache makes room for a quarter more than the
    // folder, up to 200,000: a folder read again isn't read again whole.
    @Test func aFolderOfMoreThanFiftyThousandKeepsAllItsFacts() {
        let cache = PreviewFactsCache()
        #expect(cache.capacity == 50_000)
        cache.makeRoom(for: 60_000)
        #expect(cache.capacity == 75_000)
        let entries = (0..<60_000).map { ContentModelTests.entry(String(format: "%06d.jpg", $0)) }
        for entry in entries {
            cache.keep(
                .facts(PreviewFacts(width: 3, height: 2)), of: DiskPath(entry.path),
                stamp: PreviewFactsCache.Stamp(entry))
        }
        #expect(cache.count == 60_000)
        #expect(cache.facts(of: DiskPath(entries[0].path), entries[0])??.width == 3)
        cache.makeRoom(for: 10)
        #expect(cache.capacity == 75_000)
        cache.makeRoom(for: 1_000_000)
        #expect(cache.capacity == PreviewFactsCache.largestCapacity)
    }
}
