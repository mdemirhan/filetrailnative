// Reading the facts of a folder's pictures ahead: a list read in its order and told in batches, the files in view
// told at once and read before the rest, a new list in the place of the old, stop, pause, a file in iCloud only
// read again, and a file changed since it was read read again
import FTFileSystem
import FTFoundation
import FTTestSupport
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

    /// A file of "/f" with a time and a size, as a folder's listing gives them.
    private func stamped(_ name: String) -> DirectoryEntry {
        var entry = ContentModelTests.entry(name, size: 100)
        entry.modifiedMs = 1_700_000_000_000
        return entry
    }

    private func wanted(_ names: [String]) -> [PreviewFactsReading.Wanted] {
        names.map { name in
            let entry = stamped(name)
            return .init(key: DiskPath(entry.path), path: entry.path, stamp: PreviewFactsCache.Stamp(entry))
        }
    }

    private func names(_ count: Int) -> [String] { (0..<count).map { String(format: "%04d.jpg", $0) } }

    private func reading(_ reads: Reads, cache: PreviewFactsCache) -> (PreviewFactsReading, Told) {
        let reading = PreviewFactsReading(cache: cache) { path, _ in reads(path) }
        // A file held here stays one reader's, however long a busy run takes: no other goes on past it, but where a
        // test says so.
        reading.stuckAfter = .seconds(60)
        let told = Told()
        reading.onRead = { told.batches.append($0.map(\.key.name)) }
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
        let entry = stamped("0599.jpg")
        #expect(cache.facts(of: DiskPath(entry.path), PreviewFactsCache.Stamp(entry))??.aspect == 1.5)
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
        // Told as soon as they are read, before any of the rest of the list: in the batch they end, or a frame's
        // worth at a time when the machine is busy. (The file being read when they were asked may come before them.)
        #expect(await waitUntil { told.all.contains(all[201]) })
        let first = Array(told.all.prefix { $0 != all[201] }) + [all[201]]
        #expect(first.filter { $0 != all[0] } == [all[200], all[201]])
        let batch = try #require(told.batches.first { $0.contains(all[201]) })
        #expect(batch.last == all[201])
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
        let a = stamped("a.jpg")
        #expect(cache.facts(of: DiskPath(a.path), PreviewFactsCache.Stamp(a)) == nil)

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
        let entry = stamped("cloud.jpg")
        let key = DiskPath(entry.path)
        reading.read(wanted(["cloud.jpg"]))
        #expect(await waitUntil { !reading.isReading })
        guard case .forNow = cache.known(key, PreviewFactsCache.Stamp(entry)) else {
            Issue.record("not kept as in iCloud only")
            return
        }
        #expect(cache.facts(of: key, PreviewFactsCache.Stamp(entry)) == .some(nil))
        reads.found = { _ in .facts(PreviewFacts(width: 4, height: 3)) }
        reading.read(wanted(["cloud.jpg"]))
        #expect(await waitUntil { !reading.isReading })
        #expect(cache.facts(of: key, PreviewFactsCache.Stamp(entry))??.width == 4)
    }

    // What was read of a file with no time and no size (a link, which a listing gives neither) is for now: nothing
    // would tell it changed, so the next list holds it again. A file with either is read for good.
    @Test func factsOfAFileWithNoTimeOrSizeAreForNow() {
        let cache = PreviewFactsCache()
        let link = ContentModelTests.entry("link.jpg")
        let stamp = PreviewFactsCache.Stamp(link)
        #expect(stamp.modifiedMs == nil && stamp.sizeBytes == nil)
        cache.keep(.facts(PreviewFacts(width: 4, height: 3)), of: DiskPath(link.path), stamp: stamp)
        guard case .forNow(let now) = cache.known(DiskPath(link.path), stamp) else {
            Issue.record("kept as final")
            return
        }
        #expect(now?.width == 4)
        let file = stamped("file.jpg")
        cache.keep(.facts(PreviewFacts(width: 4, height: 3)), of: DiskPath(file.path), stamp: .init(file))
        guard case .read = cache.known(DiskPath(file.path), .init(file)) else {
            Issue.record("not kept as read")
            return
        }
    }

    // A picture whose sidecar is in iCloud only has its own facts for now: its shape is known at once, but they are
    // not kept as what it has, and the next list holds it again; once the sidecar is on the Mac, its stars come.
    @Test func factsForNowAreShownAndReadAgainByTheNextList() async {
        let reads = Reads()
        reads.found = { _ in .forNow(PreviewFacts(width: 4, height: 3)) }
        let cache = PreviewFactsCache()
        let (reading, _) = reading(reads, cache: cache)
        let entry = stamped("raw.jpg")
        let key = DiskPath(entry.path)
        reading.read(wanted(["raw.jpg"]))
        #expect(await waitUntil { !reading.isReading })
        guard case .forNow(let now) = cache.known(key, PreviewFactsCache.Stamp(entry)) else {
            Issue.record("not kept as in iCloud only")
            return
        }
        #expect(now?.width == 4 && now?.rating == nil)
        #expect(cache.facts(of: key, PreviewFactsCache.Stamp(entry))??.aspect == 4.0 / 3.0)
        reads.found = { _ in .facts(PreviewFacts(width: 4, height: 3, rating: .stars(3))) }
        reading.read(wanted(["raw.jpg"]))
        #expect(await waitUntil { !reading.isReading })
        #expect(cache.facts(of: key, PreviewFactsCache.Stamp(entry))??.rating == .stars(3))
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
            var entry = stamped(name)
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
        var entry = stamped("a.jpg")
        entry.modifiedMs = (entry.modifiedMs ?? 0) + 1000
        #expect(cache.facts(of: DiskPath(entry.path), PreviewFactsCache.Stamp(entry))??.height == 3)
    }

    private func diskStore(_ directory: TemporaryDirectory) -> PreviewFactsDiskStore {
        PreviewFactsDiskStore(
            directory: DiskPath(directory.url.appending(path: "facts").path), ownVolume: "own",
            encrypted: { _ in false })
    }

    // The facts read of the files are kept on disk, and a later launch's list finds them there: told at once, its
    // files not read again, but one changed since, whose stamp differs, which is read.
    @Test func aLaterLaunchFindsTheFactsOnDiskAndReadsOnlyWhatChanged() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let first = diskStore(directory)
        let reads = Reads()
        let earlier = PreviewFactsReading(cache: PreviewFactsCache(), read: { path, _ in reads(path) }, disk: first)
        earlier.read(wanted(["a.jpg", "b.jpg", "c.jpg"]))
        #expect(await waitUntil { !earlier.isReading })
        #expect(reads.read.count == 3)
        first.flush()

        let laterReads = Reads()
        let cache = PreviewFactsCache()
        let later = PreviewFactsReading(cache: cache, read: { path, _ in laterReads(path) }, disk: diskStore(directory))
        let told = Told()
        later.onRead = { told.batches.append($0.map(\.key.name)) }
        var changed = stamped("c.jpg")
        changed.modifiedMs = (changed.modifiedMs ?? 0) + 1000
        let list =
            wanted(["a.jpg", "b.jpg"])
            + [.init(key: DiskPath(changed.path), path: changed.path, stamp: PreviewFactsCache.Stamp(changed))]
        later.read(list)
        #expect(await waitUntil { !later.isReading })
        #expect(laterReads.read == ["/f/c.jpg"])
        #expect(told.batches.first.map(Set.init) == ["a.jpg", "b.jpg"])
        #expect(Set(told.all) == ["a.jpg", "b.jpg", "c.jpg"])
        let a = stamped("a.jpg")
        #expect(cache.facts(of: DiskPath(a.path), PreviewFactsCache.Stamp(a))??.aspect == 1.5)
    }

    // A file with no time and no size, which nothing would tell changed, isn't kept on disk: a later launch reads it
    // again, and a record of its folder kept with its stamp isn't replaced by one with none.
    @Test func aFileWithNoStampIsntKeptOnDisk() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let first = diskStore(directory)
        let reads = Reads()
        let earlier = PreviewFactsReading(cache: PreviewFactsCache(), read: { path, _ in reads(path) }, disk: first)
        earlier.read(wanted(["a.jpg"]))
        #expect(await waitUntil { !earlier.isReading })
        var bare = stamped("a.jpg")
        bare.modifiedMs = nil
        bare.sizeBytes = nil
        earlier.read([.init(key: DiskPath(bare.path), path: bare.path, stamp: PreviewFactsCache.Stamp(bare))])
        #expect(await waitUntil { !earlier.isReading })
        #expect(reads.read.count == 2)
        first.flush()
        let kept = diskStore(directory).load(folder: "/f")
        #expect(kept["a.jpg"]?.stamp == PreviewFactsDiskStore.Stamp(PreviewFactsCache.Stamp(stamped("a.jpg"))))
    }

    // Files added to a reader that looks them up (the Rating filter's, in a view that reads no facts) are found on
    // disk too, told at once and not read again, also while the reader is busy with the rest; files added without it
    // are read, as a change in the folder is.
    @Test func filesAddedToLookUpAreFoundOnDisk() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let first = diskStore(directory)
        let reads = Reads()
        let earlier = PreviewFactsReading(cache: PreviewFactsCache(), read: { path, _ in reads(path) }, disk: first)
        earlier.read(wanted(["a.jpg", "b.jpg", "c.jpg"]))
        #expect(await waitUntil { !earlier.isReading })
        first.flush()

        let laterReads = Reads()
        let later = PreviewFactsReading(
            cache: PreviewFactsCache(), read: { path, _ in laterReads(path) }, disk: diskStore(directory))
        let told = Told()
        later.onRead = { told.batches.append($0.map(\.key.name)) }
        later.add(wanted(["a.jpg", "b.jpg"]), lookingUp: true)
        #expect(await waitUntil { Set(told.all) == ["a.jpg", "b.jpg"] })
        #expect(await waitUntil { !later.isReading })
        #expect(laterReads.read.isEmpty)
        later.add(wanted(["c.jpg"]))
        #expect(await waitUntil { Set(told.all) == ["a.jpg", "b.jpg", "c.jpg"] && !later.isReading })
        #expect(laterReads.read == ["/f/c.jpg"])
    }

    // A file that holds its reader past `stuckAfter` (a share that stopped answering) doesn't hold the rest of the
    // list: another reader goes on with it, and the file is told once it is read at last.
    @Test func aStuckFileDoesntHoldTheRestOfTheList() async {
        let reads = Reads()
        let cache = PreviewFactsCache()
        let (reading, told) = reading(reads, cache: cache)
        reading.stuckAfter = .milliseconds(150)
        reads.hold("/f/b.jpg")
        reading.read(wanted(["a.jpg", "b.jpg", "c.jpg", "d.jpg"]))
        // The file read before the stuck one is told, and the files after it are read by another reader; the stuck
        // one is the file whose read is slow.
        #expect(await waitUntil { Set(told.all) == ["a.jpg", "c.jpg", "d.jpg"] })
        let b = stamped("b.jpg")
        #expect(reading.stuckFiles(longerThan: .milliseconds(100)) == [DiskPath(b.path)])
        #expect(!reads.read.isEmpty && reading.isReading)
        reads.letGo()
        #expect(await waitUntil { !reading.isReading })
        #expect(Set(told.all) == ["a.jpg", "b.jpg", "c.jpg", "d.jpg"] && told.all.count == 4)
    }

    // Many files in view are told a frame's worth at a time as they are read, so the rows in view come in as their
    // shapes do, not all after the last of them.
    @Test func manyFilesInViewAreToldAFrameAtATime() async {
        let reads = Reads()
        reads.delay = 0.004
        let cache = PreviewFactsCache()
        let (reading, told) = reading(reads, cache: cache)
        let all = names(40)
        reading.read(wanted(all))
        reading.readFirst(wanted(all))
        #expect(await waitUntil { !reading.isReading })
        #expect(told.all == all)
        #expect(told.batches.count >= 4 && told.batches.allSatisfy { $0.count <= 10 })
    }

    // The facts of a folder of more than 50,000 files all stay, as the cache makes room for a quarter more than the
    // folder, up to 200,000: a folder read again isn't read again whole.
    @Test func aFolderOfMoreThanFiftyThousandKeepsAllItsFacts() {
        let cache = PreviewFactsCache()
        #expect(cache.capacity == 50_000)
        cache.makeRoom(for: 60_000)
        #expect(cache.capacity == 75_000)
        let entries = (0..<60_000).map { stamped(String(format: "%06d.jpg", $0)) }
        for entry in entries {
            cache.keep(
                .facts(PreviewFacts(width: 3, height: 2)), of: DiskPath(entry.path),
                stamp: PreviewFactsCache.Stamp(entry))
        }
        #expect(cache.count == 60_000)
        #expect(cache.facts(of: DiskPath(entries[0].path), PreviewFactsCache.Stamp(entries[0]))??.width == 3)
        cache.makeRoom(for: 10)
        #expect(cache.capacity == 75_000)
        cache.makeRoom(for: 1_000_000)
        #expect(cache.capacity == PreviewFactsCache.largestCapacity)
    }
}
