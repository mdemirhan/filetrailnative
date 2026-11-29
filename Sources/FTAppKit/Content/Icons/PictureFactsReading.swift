// The shapes and exposures of a folder's pictures, read ahead off the main thread for the Previews view
import FTFileSystem
import FTFoundation
import Foundation

/// The facts read of pictures and PDFs (their shape, exposure, pages), for the app: kept by path with the file's
/// modification time and size as the folder read gave them, so a file changed since is read again. Fifty thousand at
/// most, the least recently used let go first; what a file has none of is kept too, so it isn't read again.
@MainActor
final class PictureFactsCache {
    static let shared = PictureFactsCache()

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
        var facts: PictureFacts?
    }

    static let capacity = 50_000
    private var kept = LRUCache<DiskPath, Kept>(capacity: PictureFactsCache.capacity)

    init() {
        // A few bytes each: half go when macOS is short of memory, however short.
        MemoryPressure.shared.subscribe(self) { [weak self] _ in
            guard let self else { return }
            self.kept.keepNewest(self.kept.count / 2)
        }
    }

    /// The facts read of the file as it is now: nil while they aren't known, `.some(nil)` when it has none.
    func facts(of key: DiskPath, _ entry: DirectoryEntry) -> PictureFacts?? {
        guard let found = kept.peek(key), found.stamp == Stamp(entry) else { return nil }
        return .some(found.facts)
    }

    func keep(_ facts: PictureFacts?, of key: DiskPath, stamp: Stamp) {
        _ = kept.write(Kept(stamp: stamp, facts: facts), for: key)
    }

    var count: Int { kept.count }

    func removeAll() { kept.removeAll() }
}

/// Reads the facts of a pane's pictures, one file after another on a thread of its own at low priority, and tells the
/// pane what it read every tenth of a second. A new list to read takes the place of what was left of the last, so
/// what is read is always the folder on screen's, from the files in view outward; `stop` ends it.
@MainActor
final class PictureFactsReading {
    struct Wanted: Sendable {
        var key: DiskPath
        var path: String
        var stamp: PictureFactsCache.Stamp
    }

    private let cache: PictureFactsCache
    private let read: @Sendable (String) -> PictureFacts?
    /// Told the paths whose facts were read.
    var onRead: ([DiskPath]) -> Void = { _ in }
    private var task: Task<Void, Never>?
    /// Which list is being read: what a list read before tells comes too late for the task's end.
    private var generation = 0

    init(
        cache: PictureFactsCache = .shared,
        read: @escaping @Sendable (String) -> PictureFacts? = { PictureFacts.read($0) }
    ) {
        self.cache = cache
        self.read = read
    }

    /// Whether it is reading now, for a test.
    var isReading: Bool { task != nil }

    /// Reads `wanted`, in their order, after the file being read now: those already known are passed over.
    func read(_ wanted: [Wanted]) {
        task?.cancel()
        task = nil
        guard !wanted.isEmpty else { return }
        let read = self.read
        generation += 1
        let generation = self.generation
        task = Task.detached(priority: .utility) { [weak self] in
            var batch: [(Wanted, PictureFacts?)] = []
            var lastSent = ContinuousClock.now
            for item in wanted {
                if Task.isCancelled { break }
                batch.append((item, read(item.path)))
                if ContinuousClock.now - lastSent > .milliseconds(100) {
                    let sent = batch
                    batch = []
                    lastSent = ContinuousClock.now
                    await self?.keep(sent, of: generation)
                }
            }
            let sent = batch
            await self?.keep(sent, of: generation, last: true)
        }
    }

    private func keep(_ batch: [(Wanted, PictureFacts?)], of generation: Int, last: Bool = false) {
        if last, generation == self.generation { task = nil }
        guard !batch.isEmpty else { return }
        for (item, facts) in batch { cache.keep(facts, of: item.key, stamp: item.stamp) }
        onRead(batch.map(\.0.key))
    }

    func stop() {
        task?.cancel()
        task = nil
        generation += 1
    }

    isolated deinit {
        task?.cancel()
    }
}
