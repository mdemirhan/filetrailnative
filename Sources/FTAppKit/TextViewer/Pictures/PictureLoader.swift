// Pictures for the viewer, made off the main thread, the files on either side ahead, and kept while memory allows
import AppKit
import FTFoundation

/// What the viewer has of a picture: its header, a RAW's embedded JPEG and the picture made at the screen's size (a
/// RAW rendered, any other decoded), and whether each was tried, so nothing is made twice.
struct PictureVersions: @unchecked Sendable {
    var header: PictureHeader?
    var embedded: DecodedPicture?
    var rendered: DecodedPicture?
    /// The header was read, or found not to be there: the file isn't a picture ImageIO or the RAW scan reads.
    var headerTried = false
    var embeddedTried = false
    var renderTried = false
    /// The longest side the pictures were made at.
    var longestSide = 0
    /// The file's date when it was read: one changed since is read again.
    var modified: Date?

    /// Neither the picture nor the embedded JPEG could be made: not a picture the viewer reads.
    var isUnreadable: Bool { headerTried && header == nil }

    /// What it costs in memory.
    var bytes: Int { (embedded?.bytes ?? 0) + (rendered?.bytes ?? 0) }
}

/// Runs a picture's decoding or rendering on a global dispatch queue: the viewer bounds how much runs at once itself
/// (`PictureLoader.concurrentWork`, one part and one analysis for the file shown), so its work never waits in line
/// behind the app's other blocking work, a slow disk's details among them.
enum PictureWork {
    static func run<T: Sendable>(qos: DispatchQoS.QoSClass = .userInitiated, _ work: @escaping @Sendable () -> T) async
        -> T
    {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: qos).async { continuation.resume(returning: work()) }
        }
    }
}

/// What the viewer asks of a picture.
struct PictureWants: Equatable, Sendable {
    /// A RAW's embedded JPEG; nothing for another picture.
    var embedded: Bool
    /// The picture made at the screen's size: a RAW rendered, any other decoded.
    var rendered: Bool
    /// The longest side to make them at (`PictureDecodeSize`), for the screen the viewer is on.
    var room: CGSize
    /// With the light above white a gain map or a ProRAW holds, for a display that shows it.
    var hdr: Bool
}

/// Reads and makes the viewer's pictures off the main thread, two at a time, the file shown before the files ahead
/// of it, and keeps them under a budget of memory, least recently used first out. A file stepped away from has the
/// work for it that hasn't started taken back (`keep(only:)`); work begun runs to its end, as decoding and Core
/// Image's rendering can't be stopped, and what it makes is kept while the budget allows, so a step back finds it.
/// Told that macOS is short of memory, it gives back half, or every picture when very short.
@MainActor
final class PictureLoader {
    static let shared = PictureLoader()

    /// The memory the pictures may take on a Mac with `physicalMemory` bytes: a thirty-second of it, from 256 MB to
    /// 1 GB, which keeps the file shown and its neighbours, both kinds, at a 6K display's size.
    nonisolated static func memoryLimit(physicalMemory: UInt64) -> Int {
        MemoryBudget.share(
            of: physicalMemory, divisor: 32, floor: 256 * MemoryBudget.megabyte, cap: 1024 * MemoryBudget.megabyte)
    }

    /// How many pictures are made at once: one for the file shown while the next is made ahead.
    static let concurrentWork = 2

    private var cache: CostLimitedCache<String, PictureVersions>
    /// Those waiting for each file's pictures, told of each one made.
    private var listeners: [String: [Int: (PictureVersions) -> Void]] = [:]
    private var listenerCount = 0
    private var pending: [Job] = []
    private var running: [Job] = []
    private var jobCount = 0
    /// The file shown, whose work goes first.
    private var shown: String?
    /// How many times each file was forgotten: work begun before is dropped when it ends.
    private var forgotten: [String: Int] = [:]

    private struct Job {
        let id: Int
        let path: String
        let step: Step
        let wants: PictureWants
        var ahead: Bool
        let generation: Int
    }

    private enum Step: Equatable { case first, render }

    init(
        memoryLimit: Int = PictureLoader.memoryLimit(physicalMemory: ProcessInfo.processInfo.physicalMemory),
        pressure: MemoryPressure = .shared
    ) {
        cache = CostLimitedCache(costLimit: memoryLimit, freeLimit: 256) { $0.bytes }
        pressure.subscribe(self) { [weak self] level in self?.cache.relieve(level) }
    }

    /// What is kept of `path` now.
    func versions(of path: String) -> PictureVersions? { cache.peek(path) }

    /// The bytes the pictures kept take.
    var memoryUsed: Int { cache.totalCost }

    /// How much work waits or runs, for a test.
    var workCount: Int { pending.count + running.count }

    /// The paths with work waiting, for a test.
    var waitingPaths: [String] { pending.map(\.path) }

    /// Asks for `path`'s pictures as `wants` says, `ahead` of need or for the file shown; `onChange` hears of each one
    /// made, and at once of what is kept already, until the returned number is given to `stopListening`. A file whose
    /// date isn't `modified` any more is read again.
    @discardableResult
    func load(
        _ path: String, wants: PictureWants, modified: Date? = nil, ahead: Bool,
        onChange: ((PictureVersions) -> Void)? = nil
    ) -> Int? {
        if !ahead { shown = path }
        if var kept = cache.read(path) {
            let longest = Self.longestSide(kept.header, room: wants.room)
            let changed = modified != nil && kept.modified != nil && modified != kept.modified
            if changed || (kept.headerTried && kept.longestSide < longest && kept.header != nil) {
                // Changed on disk, or made for a smaller screen: made again.
                kept = PictureVersions()
                forget(path)
            }
        }
        var token: Int?
        if let onChange {
            listenerCount += 1
            token = listenerCount
            listeners[path, default: [:]][listenerCount] = onChange
            if let kept = cache.peek(path) { onChange(kept) }
        }
        schedule(path, wants: wants, ahead: ahead)
        return token
    }

    func stopListening(_ path: String, _ token: Int?) {
        guard let token else { return }
        listeners[path]?[token] = nil
        if listeners[path]?.isEmpty == true { listeners[path] = nil }
    }

    /// Takes back the work not begun for every file but `paths`: those left behind by a step.
    func keep(only paths: Set<String>) {
        pending.removeAll { !paths.contains($0.path) }
    }

    /// Forgets what is kept of `path`, which changed on disk.
    func forget(_ path: String) {
        cache.remove(path)
        pending.removeAll { $0.path == path }
        forgotten[path, default: 0] += 1
    }

    /// Lets go of every picture kept.
    func removeAll() {
        for path in Set(running.map(\.path)) { forgotten[path, default: 0] += 1 }
        cache.removeAll()
        pending.removeAll()
    }

    /// The longest side to make a picture at for `room`; the room's own before the header is read.
    nonisolated static func longestSide(_ header: PictureHeader?, room: CGSize) -> Int {
        guard let header else { return Int(max(room.width, room.height)) }
        return PictureDecodeSize.longestSide(of: header.pixelSize, room: room)
    }

    // MARK: Work

    private func schedule(_ path: String, wants: PictureWants, ahead: Bool) {
        let kept = cache.peek(path)
        let step: Step?
        if kept?.headerTried != true || (wants.embedded && kept?.embeddedTried != true && kept?.header?.isRaw == true) {
            step = .first
        } else if wants.rendered, kept?.renderTried != true, kept?.isUnreadable == false {
            step = .render
        } else {
            step = nil
        }
        guard let step else { return }
        if let index = pending.firstIndex(where: { $0.path == path && $0.step == step }) {
            // Asked for again, now for the file shown: it goes first.
            if !ahead { pending[index].ahead = false }
        } else if !running.contains(where: { $0.path == path && $0.step == step }) {
            jobCount += 1
            pending.append(
                Job(
                    id: jobCount, path: path, step: step, wants: wants, ahead: ahead,
                    generation: forgotten[path] ?? 0))
        }
        pump()
    }

    /// Starts what waits, two at a time; the file shown's work never waits for work ahead of need, which may be slow
    /// on a disk that stopped answering.
    private func pump() {
        while let index = nextJob() {
            let job = pending[index]
            let busy = job.ahead ? running.count : running.filter { !$0.ahead }.count
            guard busy < Self.concurrentWork else { break }
            pending.remove(at: index)
            running.append(job)
            let kept = cache.peek(job.path) ?? PictureVersions()
            Task { [weak self] in
                let made = await PictureWork.run(qos: job.ahead ? .utility : .userInitiated) {
                    Self.work(job.step, path: job.path, wants: job.wants, kept: kept)
                }
                self?.finished(job, made)
            }
        }
    }

    /// The file shown's work first, then the rest in the order asked.
    private func nextJob() -> Int? {
        pending.firstIndex { $0.path == shown && !$0.ahead } ?? pending.firstIndex { !$0.ahead }
            ?? pending.indices.first
    }

    private func finished(_ job: Job, _ made: PictureVersions) {
        running.removeAll { $0.id == job.id }
        // The file changed on disk while this was made: what it made is of the file as it was.
        guard job.generation == forgotten[job.path] ?? 0 else {
            pump()
            return
        }
        cache.write(made, for: job.path)
        for listener in (listeners[job.path] ?? [:]).values { listener(made) }
        // The RAW's own rendering, after the embedded JPEG has been shown.
        if job.step == .first, job.wants.rendered, made.header != nil {
            schedule(job.path, wants: job.wants, ahead: job.ahead && shown != job.path)
        }
        pump()
    }

    /// One step of the work, off the main thread: the header with a RAW's embedded JPEG or any other picture
    /// decoded; or a RAW rendered.
    nonisolated private static func work(
        _ step: Step, path: String, wants: PictureWants, kept: PictureVersions
    ) -> PictureVersions {
        var made = kept
        let url = DiskPath(path).url(isDirectory: false)
        switch step {
        case .first:
            if !made.headerTried {
                made.modified =
                    (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                    .contentModificationDate
                made.header = PictureReader.header(url) ?? PictureReader.unsupportedRawHeader(url)
                made.headerTried = true
            }
            guard let header = made.header else { return made }
            made.longestSide = longestSide(header, room: wants.room)
            if header.isRaw {
                if wants.embedded || !header.readsInImageIO, !made.embeddedTried {
                    made.embedded = PictureReader.embedded(url, header: header, longestSide: made.longestSide)
                    made.embeddedTried = true
                }
                if !header.readsInImageIO { made.renderTried = true }
            } else if wants.rendered, !made.renderTried {
                made.rendered = PictureReader.rendered(
                    url, header: header, longestSide: made.longestSide, hdr: wants.hdr)
                made.renderTried = true
            }
        case .render:
            guard let header = made.header else { return made }
            made.rendered = PictureReader.rendered(url, header: header, longestSide: made.longestSide, hdr: wants.hdr)
            made.renderTried = true
        }
        return made
    }
}
