// The shapes and exposures of a folder's pictures, read ahead off the main thread for the Previews view
import FTFileSystem
import FTFoundation
import Foundation
import os

/// The facts read of pictures and PDFs (their shape, exposure, pages), for the app: kept by path with the file's
/// modification time and size as the folder read gave them, so a file changed since is read again. Fifty thousand at
/// most, or a quarter more than the largest folder shown, up to 200,000; the least recently used let go first; what a file has none of is kept too, so it isn't read again. A file in
/// iCloud only has none for now, and is read again by the next list of files to read that holds it.
@MainActor
final class PreviewFactsCache {
    static let shared = PreviewFactsCache()

    /// What the folder read says of the file: a file with another is read again.
    struct Stamp: Hashable, Sendable {
        var modifiedMs: Int64?
        var sizeBytes: Int64?

        init(_ entry: DirectoryEntry) {
            modifiedMs = entry.modifiedMs
            sizeBytes = entry.sizeBytes
        }
    }

    private struct Kept {
        var stamp: Stamp
        var found: PreviewFacts.Found
    }

    static let capacity = 50_000
    /// The most it grows to for a folder of more files: a few hundred bytes each, path and all, so 60 MB at most,
    /// and only while such a folder was shown since launch.
    static let largestCapacity = 200_000
    private var kept = LRUCache<DiskPath, Kept>(capacity: PreviewFactsCache.capacity)

    /// How many files' facts it keeps at most now.
    var capacity: Int { kept.capacity }

    /// A pane takes in a folder of `count` files: the facts of all of them, and a quarter more of other folders', are
    /// kept, up to `largestCapacity`, so that a folder of more than 50,000 isn't read again whole each time it is read.
    func makeRoom(for count: Int) {
        let wanted = min(Self.largestCapacity, count + count / 4)
        if wanted > kept.capacity { kept.capacity = wanted }
    }

    init() {
        // A few bytes each: half go when macOS is short of memory, however short.
        MemoryPressure.shared.subscribe(self) { [weak self] _ in
            guard let self else { return }
            self.kept.keepNewest(self.kept.count / 2)
        }
    }

    /// What is known of a file as it is now.
    enum Known {
        /// Read: its facts, nil when it has none.
        case read(PreviewFacts?)
        /// In iCloud only when it was looked at: none for now, to be read again.
        case inCloudOnly
        case unknown
    }

    /// What is known of the file as it is now, now the most recently used: the folder on screen's are the last to go.
    func known(_ key: DiskPath, _ entry: DirectoryEntry) -> Known {
        guard let found = kept.read(key), found.stamp == Stamp(entry) else { return .unknown }
        switch found.found {
        case .facts(let facts): return .read(facts)
        case .none: return .read(nil)
        case .inCloudOnly: return .inCloudOnly
        }
    }

    /// The facts read of the file as it is now: nil while they aren't known, `.some(nil)` when it has none (a file in
    /// iCloud only, for now).
    func facts(of key: DiskPath, _ entry: DirectoryEntry) -> PreviewFacts?? {
        switch known(key, entry) {
        case .read(let facts): .some(facts)
        case .inCloudOnly: .some(nil)
        case .unknown: nil
        }
    }

    func keep(_ found: PreviewFacts.Found, of key: DiskPath, stamp: Stamp) {
        _ = kept.write(Kept(stamp: stamp, found: found), for: key)
    }

    var count: Int { kept.count }

    func removeAll() { kept.removeAll() }
}

/// Reads the facts of a pane's pictures one file after another, off the main thread at low priority and outside
/// Swift's shared pool (`BlockingWork`), as a disk may stop answering, and tells the pane what it read every tenth of a
/// second, and as soon as the files to read first are read. A new list to read takes the place of what was left of the
/// last, so what is read is always the folder on screen's; the files to read first (those in view, as the pane
/// scrolls) go before the rest of it; `pause` holds the list where it is while the pane is out of sight, and `stop`
/// ends it.
@MainActor
final class PreviewFactsReading {
    struct Wanted: Sendable {
        var key: DiskPath
        var path: String
        var stamp: PreviewFactsCache.Stamp

        /// The file as the folder read gave it: one asked for again with another stamp (changed in place, or still
        /// being copied in when it was first read) is read again.
        var version: Version { Version(key: key, stamp: stamp) }
    }

    struct Version: Hashable, Sendable {
        var key: DiskPath
        var stamp: PreviewFactsCache.Stamp
    }

    /// What is left to read, shared with the thread that reads it.
    private final class Queue: Sendable {
        struct State {
            /// Which list is being read: a hop of an earlier one stops at its next file, and what it read is dropped.
            var generation = 0
            var list: [Wanted] = []
            var next = 0
            var first: [Wanted] = []
            var nextFirst = 0
            /// Those read or being read, of this list, each as it was asked for.
            var taken = Set<Version>()
            var paused = false
        }

        let state = OSAllocatedUnfairLock(initialState: State())

        var generation: Int { state.withLock { $0.generation } }

        /// The next file of `generation` to read, and whether it is one to read first; nil once there is none, or the
        /// list was replaced, paused or stopped.
        func take(_ generation: Int) -> (wanted: Wanted, first: Bool)? {
            state.withLock { state in
                guard state.generation == generation, !state.paused else { return nil }
                while state.nextFirst < state.first.count {
                    let wanted = state.first[state.nextFirst]
                    state.nextFirst += 1
                    if state.taken.insert(wanted.version).inserted { return (wanted, true) }
                }
                while state.next < state.list.count {
                    let wanted = state.list[state.next]
                    state.next += 1
                    if state.taken.insert(wanted.version).inserted { return (wanted, false) }
                }
                return nil
            }
        }

        /// Whether the files to read first are all read or being read.
        func firstAreTaken() -> Bool {
            state.withLock { state in
                while state.nextFirst < state.first.count,
                    state.taken.contains(state.first[state.nextFirst].version)
                {
                    state.nextFirst += 1
                }
                return state.nextFirst >= state.first.count
            }
        }

        /// Whether `generation` has files left to read and may read them now.
        func hasMore(_ generation: Int) -> Bool {
            state.withLock { state in
                state.generation == generation && !state.paused
                    && (state.next < state.list.count || state.nextFirst < state.first.count)
            }
        }
    }

    private let cache: PreviewFactsCache
    private let read: @Sendable (String) -> PreviewFacts.Found
    /// Told the paths whose facts were read.
    var onRead: ([DiskPath]) -> Void = { _ in }
    private let queue = Queue()
    private var task: Task<Void, Never>?
    /// How long a batch of what was read waits to be told, at most.
    nonisolated static let batchTime: Duration = .milliseconds(100)

    init(
        cache: PreviewFactsCache = .shared,
        read: @escaping @Sendable (String) -> PreviewFacts.Found = { PreviewFacts.find($0) }
    ) {
        self.cache = cache
        self.read = read
    }

    /// Whether it is reading now, for a test.
    var isReading: Bool { task != nil }
    /// Where the reading is, and how many batches it told: for a test that waited too long to say where it stopped.
    private(set) var stage = "not started"
    private var batchesTold = 0
    /// The reading as it is now, for a test that waited too long.
    var state: String {
        let left = queue.state.withLock { state in
            "generation \(state.generation), \(state.next) of \(state.list.count) taken, "
                + "\(state.nextFirst) of \(state.first.count) first, paused \(state.paused)"
        }
        return "\(stage) after \(batchesTold) batches; \(left); task \(task == nil ? "none" : "running")"
    }

    /// Reads `wanted`, in their order, in the place of what was left to read: those read before for this list are
    /// passed over. Held (`pause`), it waits for `resume`: a new list doesn't start a pane out of sight reading.
    func read(_ wanted: [Wanted]) {
        task = nil
        queue.state.withLock { state in
            state.generation += 1
            state.list = wanted
            state.next = 0
            state.first = []
            state.nextFirst = 0
            state.taken = []
        }
        start()
    }

    /// Reads `wanted` before the rest of the list, in the place of those to read first before: the files in view as
    /// the pane scrolls. Those already read as they are are passed over, and those of the list stay in it.
    func readFirst(_ wanted: [Wanted]) {
        queue.state.withLock { state in
            state.first = wanted
            state.nextFirst = 0
        }
        start()
    }

    /// Reads `wanted` too, before the rest of the list: files that came into the folder, or changed in it, which are
    /// read again though they were read before for this list.
    func add(_ wanted: [Wanted]) {
        guard !wanted.isEmpty else { return }
        queue.state.withLock { state in
            state.list.append(contentsOf: wanted)
            state.first = Array(state.first[state.nextFirst...]) + wanted
            state.nextFirst = 0
        }
        start()
    }

    /// Holds the list where it is, after the file being read now: the pane is out of sight.
    func pause() {
        queue.state.withLock { $0.paused = true }
    }

    /// Goes on with the list where it was held.
    func resume() {
        queue.state.withLock { $0.paused = false }
        start()
    }

    func stop() {
        task = nil
        queue.state.withLock { state in
            state.generation += 1
            state.list = []
            state.next = 0
            state.first = []
            state.nextFirst = 0
            state.taken = []
        }
    }

    /// Reads, a batch a hop off the main thread, until the list is read, replaced, paused or stopped.
    private func start() {
        let queue = self.queue
        let generation = queue.generation
        guard task == nil, queue.hasMore(generation) else { return }
        let read = self.read
        task = Task { [weak self] in
            while true {
                self?.stage = "waiting for a batch"
                let batch = await BlockingWork.run(qos: .utility) {
                    Self.readBatch(queue: queue, generation: generation, read: read)
                }
                guard let self, queue.generation == generation else { return }
                self.stage = "keeping a batch"
                self.batchesTold += 1
                self.keep(batch)
                guard queue.hasMore(generation) else {
                    self.task = nil
                    return
                }
            }
        }
    }

    /// Reads files of the list until a tenth of a second has gone, the files to read first are read, or there are no
    /// more: on a thread of its own, which a disk that stops answering holds alone.
    private nonisolated static func readBatch(
        queue: Queue, generation: Int, read: (String) -> PreviewFacts.Found
    ) -> [(Wanted, PreviewFacts.Found)] {
        var batch: [(Wanted, PreviewFacts.Found)] = []
        let began = ContinuousClock.now
        var readFirst = false
        while let next = queue.take(generation) {
            batch.append((next.wanted, read(next.wanted.path)))
            if next.first { readFirst = true }
            // The files in view are told of at once.
            if readFirst, queue.firstAreTaken() { break }
            if ContinuousClock.now - began > batchTime { break }
        }
        return batch
    }

    private func keep(_ batch: [(Wanted, PreviewFacts.Found)]) {
        guard !batch.isEmpty else { return }
        for (item, found) in batch { cache.keep(found, of: item.key, stamp: item.stamp) }
        onRead(batch.map(\.0.key))
    }

    isolated deinit {
        queue.state.withLock { $0.generation += 1 }
    }
}
