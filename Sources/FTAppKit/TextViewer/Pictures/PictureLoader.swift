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

    /// What `made`, the work of one job begun from an earlier copy of these, adds to them: each part it tried that
    /// these haven't. Two jobs for one file (its embedded JPEG asked for while the RAW renders) each start from what
    /// was kept when they began, and the one that ends last would otherwise drop what the other made.
    func adding(_ made: PictureVersions) -> PictureVersions {
        var merged = self
        if made.headerTried, !headerTried {
            merged.header = made.header
            merged.headerTried = true
            merged.modified = made.modified
            merged.longestSide = made.longestSide
        }
        if made.embeddedTried, !embeddedTried {
            merged.embedded = made.embedded
            merged.embeddedTried = true
        }
        if made.renderTried, !renderTried {
            merged.rendered = made.rendered
            merged.renderTried = true
        }
        return merged
    }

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

/// Work for one picture shown of which only the latest asked for matters (the part shown at its own pixels, the
/// histogram and the warnings): one runs at a time, and one asked for while it runs waits in place of any that waited
/// before it. Work begun can't be stopped part way (Core Image's rendering of a RAW, a picture decoded whole), so a
/// pan with pauses at 100% renders one part and the last asked for, not one for each pause side by side.
@MainActor
final class LatestWork {
    /// The work: run off the main thread by `PictureWork`, then `isCurrent` says whether its answer is still wanted:
    /// false once `cancel` was called after it was asked for.
    typealias Work = @MainActor (_ isCurrent: @escaping @MainActor () -> Bool) async -> Void

    private var running = false
    private var waiting: Work?
    /// Counts the cancels: work asked for before the last is no longer wanted.
    private var era = 0
    /// How many have been started, for a test.
    private(set) var startedCount = 0

    /// Whether work runs or waits, for a test.
    var isBusy: Bool { running || waiting != nil }

    /// Runs `work` now, or once what runs ends, in place of any waiting.
    func run(_ work: @escaping Work) {
        if running {
            waiting = work
        } else {
            start(work)
        }
    }

    /// What waits is dropped, and what runs is no longer wanted.
    func cancel() {
        waiting = nil
        era += 1
    }

    private func start(_ work: @escaping Work) {
        running = true
        startedCount += 1
        let era = self.era
        Task { [weak self] in
            await work { [weak self] in self?.era == era }
            guard let self else { return }
            self.running = false
            if let next = self.waiting {
                self.waiting = nil
                self.start(next)
            }
        }
    }
}

/// What the viewer asks of a picture.
struct PictureWants: Equatable, Sendable {
    /// A RAW's embedded JPEG. Another picture has one picture, decoded whichever of the two is asked for: Embedded
    /// JPEG Only asks for no RAW rendered, not for no JPEG.
    var embedded: Bool
    /// The picture made at the screen's size: a RAW rendered, any other decoded.
    var rendered: Bool
    /// The longest side to make them at (`PictureDecodeSize`), for the screen the viewer is on.
    var room: CGSize
    /// With the light above white a gain map or a ProRAW holds, for a display that shows it.
    var hdr: Bool
    /// A RAW rendered too, where `rendered` asks for it: a file far ahead asks for its embedded JPEG only.
    var rendersRaw = true

    /// What this and `other` ask for together, made at the larger room.
    func union(_ other: PictureWants) -> PictureWants {
        PictureWants(
            embedded: embedded || other.embedded, rendered: rendered || other.rendered,
            room: room.width * room.height >= other.room.width * other.room.height ? room : other.room,
            hdr: hdr || other.hdr, rendersRaw: rendersRaw || other.rendersRaw)
    }

    /// Whether this asks for a RAW rendered.
    var rendersARaw: Bool { rendered && rendersRaw }

    /// Whether this asks for a picture that isn't a RAW decoded: any picture at all.
    var decodesAPicture: Bool { embedded || rendered }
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
    /// 1 GB, which keeps the file shown and its neighbours, both kinds, at a 6K display's size; with More memory for
    /// speed, a sixteenth up to 2 GB (`MemoryForSpeed`).
    nonisolated static func memoryLimit(physicalMemory: UInt64, _ level: MemoryForSpeed = .standard) -> Int {
        MemoryBudget.share(
            of: physicalMemory, divisor: level.pictureMemoryDivisor, floor: level.pictureMemoryFloor,
            cap: level.pictureMemoryCap)
    }

    /// How many pictures are made at once at first: one for the file shown while the next is made ahead.
    static let concurrentWork = MemoryForSpeed.standard.picturesAtOnce

    /// How many are made at once now (`use`).
    private(set) var atOnce = PictureLoader.concurrentWork
    /// The setting the budget follows; nil for a loader given a budget of its own, which keeps it.
    private var level: MemoryForSpeed?

    /// What is kept of each file, by its path's bytes: two names that differ only in how an accent is stored are two
    /// files, each with its own pictures (`DiskPath`).
    private var cache: CostLimitedCache<DiskPath, PictureVersions>
    /// The memory the pictures and the parts at their own pixels may take together.
    private var budget: Int
    /// The files each viewer wants made, by viewer (`keep(only:for:)`).
    private var wanted: [ObjectIdentifier: Set<DiskPath>] = [:]
    /// The parts at their own pixels the slots keep, by slot, counted in `budget`: the pictures kept give way to them.
    private var parts: [ObjectIdentifier: Int] = [:]
    /// Those waiting for each file's pictures, told of each one made.
    private var listeners: [DiskPath: [Int: (PictureVersions) -> Void]] = [:]
    private var listenerCount = 0
    private var pending: [Job] = []
    private var running: [Job] = []
    private var jobCount = 0
    /// The file shown, whose work goes first.
    private var shown: DiskPath?
    /// How many times each file was forgotten: work begun before is dropped when it ends.
    private var forgotten: [DiskPath: Int] = [:]
    /// What the file shown asks for, which a job begun for it ahead of need, asking for less, goes on to.
    private var shownWants: (path: DiskPath, wants: PictureWants)?
    /// A RAW is being rendered, by a job or for a part at its own pixels: one at a time, as one takes near 1 GB.
    private var rendersRaw = false
    /// The parts at their own pixels waiting for the RAW rendered before them to end.
    private var partsWaiting: [CheckedContinuation<Void, Never>] = []

    private struct Job {
        let id: Int
        let path: String
        /// `path` by its bytes, which the work is compared by.
        var key: DiskPath { DiskPath(path) }
        var step: Step
        var wants: PictureWants
        var ahead: Bool
        let generation: Int
    }

    /// The two steps of a picture's work: its header with a RAW's embedded JPEG or any other picture decoded; a RAW
    /// rendered.
    enum Step: Equatable, Sendable { case first, render }

    /// Does a step of the work, off the main thread (`PictureLoader.work`; a test's own).
    typealias Work =
        @Sendable (_ step: Step, _ path: String, _ wants: PictureWants, _ kept: PictureVersions) ->
        PictureVersions
    private let work: Work

    init(memoryLimit: Int? = nil, pressure: MemoryPressure = .shared, work: @escaping Work = PictureLoader.work) {
        self.work = work
        level = memoryLimit == nil ? .standard : nil
        budget = memoryLimit ?? Self.memoryLimit(physicalMemory: ProcessInfo.processInfo.physicalMemory)
        cache = CostLimitedCache(costLimit: budget, freeLimit: 256) { $0.bytes }
        pressure.subscribe(self) { [weak self] level in self?.cache.relieve(level) }
    }

    /// Settings → General ▸ Use more memory, disk and processor for speed: how many pictures are made at once, and what they may keep.
    func use(_ next: MemoryForSpeed) {
        guard atOnce != next.picturesAtOnce || (level != nil && level != next) else { return }
        atOnce = next.picturesAtOnce
        if level != nil {
            level = next
            budget = Self.memoryLimit(physicalMemory: ProcessInfo.processInfo.physicalMemory, next)
            fitParts()
        }
        pump()
    }

    /// The parts at their own pixels `slot` keeps now take `bytes`, which the pictures kept make room for, down to a
    /// quarter of the budget, so the files on either side are still kept.
    func holdParts(_ bytes: Int, for slot: ObjectIdentifier) {
        guard parts[slot] ?? 0 != bytes else { return }
        parts[slot] = bytes > 0 ? bytes : nil
        fitParts()
    }

    /// What the parts at their own pixels take, for a test.
    var partsHeld: Int { parts.values.reduce(0, +) }

    private func fitParts() {
        cache.setCostLimit(max(budget / 4, budget - partsHeld))
    }

    /// What is kept of `path` now.
    func versions(of path: String) -> PictureVersions? { cache.peek(DiskPath(path)) }

    /// The bytes the pictures kept take.
    var memoryUsed: Int { cache.totalCost }

    /// How much work waits or runs, for a test.
    var workCount: Int { pending.count + running.count }

    /// The paths with work waiting, for a test.
    var waitingPaths: [String] { pending.map(\.path) }

    /// How many listen for `path`'s pictures, for a test.
    func listenerCount(of path: String) -> Int { listeners[DiskPath(path)]?.count ?? 0 }

    /// Asks for `path`'s pictures as `wants` says, `ahead` of need or for the file shown; `onChange` hears of each one
    /// made, and at once of what is kept already, until the returned number is given to `stopListening`. A file whose
    /// date isn't `modified` any more is read again.
    @discardableResult
    func load(
        _ path: String, wants: PictureWants, modified: Date? = nil, ahead: Bool,
        onChange: ((PictureVersions) -> Void)? = nil
    ) -> Int? {
        let key = DiskPath(path)
        // What the file shown asks for now (J may ask for the other kind), which its work begun ahead goes on to.
        if !ahead { shownWants = (key, wants) }
        if !ahead, shown != key {
            shown = key
            // Work begun for a file no longer shown, which no one waits for any more, stops holding the file shown's
            // place: stepping fast, the file shown is made at once, not after the files stepped past.
            for index in running.indices where running[index].key != key && listeners[running[index].key] == nil {
                running[index].ahead = true
            }
        }
        if var kept = cache.read(key) {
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
            listeners[key, default: [:]][listenerCount] = onChange
            if let kept = cache.peek(key) { onChange(kept) }
        }
        schedule(path, wants: wants, ahead: ahead)
        return token
    }

    func stopListening(_ path: String, _ token: Int?) {
        guard let token else { return }
        let key = DiskPath(path)
        listeners[key]?[token] = nil
        if listeners[key]?.isEmpty == true { listeners[key] = nil }
    }

    /// Takes back the work not begun for every file but `paths`, those `viewer` wants now: the files left behind by
    /// a step. The loader is every viewer's, so what another viewer wants stays; an empty set gives up all of
    /// `viewer`'s.
    func keep(only paths: [String], for viewer: ObjectIdentifier) {
        wanted[viewer] = paths.isEmpty ? nil : Set(paths.lazy.map(DiskPath.init))
        let all = wanted.values.reduce(into: Set<DiskPath>()) { $0.formUnion($1) }
        pending.removeAll { !all.contains($0.key) }
    }

    /// `old` was moved or renamed to `new`: what is kept of it goes with it, and its work not begun is taken back,
    /// to be asked for again by its new name.
    func move(_ old: String, to new: String) {
        let (old, new) = (DiskPath(old), DiskPath(new))
        if let kept = cache.peek(old) {
            cache.remove(old)
            cache.write(kept, for: new)
        }
        pending.removeAll { $0.key == old }
    }

    /// Forgets what is kept of `path`, which changed on disk.
    func forget(_ path: String) {
        let key = DiskPath(path)
        cache.remove(key)
        pending.removeAll { $0.key == key }
        forgotten[key, default: 0] += 1
    }

    /// Lets go of every picture kept.
    func removeAll() {
        for key in Set(running.map(\.key)) { forgotten[key, default: 0] += 1 }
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
        let key = DiskPath(path)
        let kept = cache.peek(key)
        let step: Step?
        let isRaw = kept?.header?.isRaw
        if kept?.headerTried != true || (wants.embedded && kept?.embeddedTried != true && isRaw == true)
            || (wants.decodesAPicture && kept?.renderTried != true && isRaw == false)
        {
            step = .first
        } else if wants.rendersARaw, kept?.renderTried != true, kept?.isUnreadable == false {
            step = .render
        } else {
            step = nil
        }
        guard let step else { return }
        if let index = pending.firstIndex(where: { $0.key == key && $0.step == step }) {
            // Asked for again, now for the file shown: it goes first, with what the file shown asks for.
            pending[index].wants = pending[index].wants.union(wants)
            if !ahead { pending[index].ahead = false }
        } else if !running.contains(where: { $0.key == key && $0.step == step }) {
            jobCount += 1
            pending.append(
                Job(
                    id: jobCount, path: path, step: step, wants: wants, ahead: ahead,
                    generation: forgotten[key] ?? 0))
        }
        pump()
    }

    /// Starts what waits, `atOnce` at a time and a RAW rendered one at a time; the file shown's work never waits for
    /// work ahead of need, which may be slow on a disk that stopped answering. The nearest file ahead, the first
    /// asked for, is made as fast as the file shown, so a step lands on it made; the rest at a lower priority.
    private func pump() {
        while let index = nextJob() {
            var next = pending[index]
            pending.remove(at: index)
            let kept = cache.peek(next.key) ?? PictureVersions()
            // A RAW let go from the budget while its rendering waited: its header and embedded JPEG are read again
            // first, and the rendering asked for once they are (`finished`), rather than rendering nothing.
            if next.step == .render, !kept.headerTried {
                next.step = .first
                if let shownWants, shownWants.path == next.key { next.wants = next.wants.union(shownWants.wants) }
            }
            let job = next
            running.append(job)
            if job.step == .render { rendersRaw = true }
            let work = work
            let urgent = !job.ahead || !running.contains { $0.id != job.id && $0.ahead }
            Task { [weak self] in
                let made = await PictureWork.run(qos: urgent ? .userInitiated : .utility) {
                    work(job.step, job.path, job.wants, kept)
                }
                self?.finished(job, made)
            }
        }
    }

    /// How many may run at once, the work for files stepped past among them: `atOnce`, and room for the file shown
    /// beside two of those, whose work can't be stopped. Holding → would otherwise begin one for each file stepped
    /// past, all running side by side.
    var mostRunning: Int { atOnce + 2 }

    /// The file shown's work first, then the rest in the order asked, each as soon as it may start: while there is
    /// room for it, and for a RAW's rendering while no other RAW is rendered and the file shown waits for no
    /// rendering of its own. The file shown's work waiting for room stays first, and is taken back if it is stepped
    /// past before it begins (`keep(only:)`).
    private func nextJob() -> Int? {
        let shownBusy = running.filter { !$0.ahead }.count
        func mayStart(_ job: Job) -> Bool {
            guard (job.ahead ? running.count : shownBusy) < atOnce, running.count < mostRunning else { return false }
            guard job.step == .render else { return true }
            guard !rendersRaw, partsWaiting.isEmpty else { return false }
            return !job.ahead || job.key == shown || !shownAwaitsRendering
        }
        return pending.firstIndex { $0.key == shown && !$0.ahead && mayStart($0) }
            ?? pending.firstIndex { !$0.ahead && mayStart($0) } ?? pending.firstIndex(where: mayStart)
    }

    /// The file shown is a RAW whose rendering it asks for and hasn't had: work ahead doesn't take its turn.
    private var shownAwaitsRendering: Bool {
        guard let shownWants, shownWants.path == shown, shownWants.wants.rendersARaw else { return false }
        guard let kept = cache.peek(shownWants.path), kept.headerTried else { return true }
        return kept.header?.isRaw == true && kept.header?.readsInImageIO == true && !kept.renderTried
    }

    /// Runs `part`, a RAW's part at its own pixels for the file shown, once no other RAW is rendered: before any
    /// rendering ahead that waits.
    func renderingPart<T: Sendable>(_ part: @escaping @Sendable () -> T) async -> T {
        if rendersRaw {
            await withCheckedContinuation { partsWaiting.append($0) }
        }
        rendersRaw = true
        let made = await PictureWork.run(part)
        renderEnded()
        return made
    }

    /// A RAW's rendering ended: a part waiting goes next, else the work waiting.
    private func renderEnded() {
        if !partsWaiting.isEmpty {
            partsWaiting.removeFirst().resume()
            return
        }
        rendersRaw = false
        pump()
    }

    private func finished(_ job: Job, _ made: PictureVersions) {
        running.removeAll { $0.id == job.id }
        if job.step == .render {
            // The next RAW's rendering may begin, a part waiting first.
            if !partsWaiting.isEmpty {
                partsWaiting.removeFirst().resume()
            } else {
                rendersRaw = false
            }
        }
        // The file changed on disk while this was made: what it made is of the file as it was. It was asked for
        // again meanwhile, but no work was added beside this (`schedule`), so it is made now for whoever waits for it.
        let key = job.key
        guard job.generation == forgotten[key] ?? 0 else {
            if key == shown || listeners[key] != nil {
                let wants = shownWants?.path == key ? shownWants!.wants.union(job.wants) : job.wants
                schedule(job.path, wants: wants, ahead: job.ahead && shown != key)
            } else {
                pump()
            }
            return
        }
        // Another job for the file may have ended while this one ran: what each made is kept.
        let made = cache.peek(key)?.adding(made) ?? made
        cache.write(made, for: key)
        for listener in (listeners[key] ?? [:]).values { listener(made) }
        // The RAW's own rendering, after the embedded JPEG has been shown: as the file shown asks, if it is that.
        let wants = shownWants?.path == key ? shownWants!.wants.union(job.wants) : job.wants
        if job.step == .first, wants.rendered, made.header != nil {
            schedule(job.path, wants: wants, ahead: job.ahead && shown != key)
        }
        pump()
    }

    /// One step of the work, off the main thread: the header with a RAW's embedded JPEG or any other picture
    /// decoded; or a RAW rendered.
    @Sendable nonisolated static func work(
        _ step: Step, path: String, wants: PictureWants, kept: PictureVersions
    ) -> PictureVersions {
        var made = kept
        let url = DiskPath(path).url(isDirectory: false)
        switch step {
        case .first:
            // A RAW ImageIO doesn't know: the JPEG found in it for its header is the one shown, the file scanned once.
            var found: Data?
            if !made.headerTried {
                made.modified =
                    (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                    .contentModificationDate
                if let header = PictureReader.header(url, path: path) {
                    made.header = header
                } else if let raw = PictureReader.unsupportedRaw(url, path: path) {
                    made.header = raw.header
                    found = raw.jpeg
                }
                made.headerTried = true
            }
            guard let header = made.header else { return made }
            made.longestSide = longestSide(header, room: wants.room)
            if header.isRaw {
                if wants.embedded || !header.readsInImageIO, !made.embeddedTried {
                    made.embedded = PictureReader.embedded(
                        url, header: header, longestSide: made.longestSide, found: found)
                    made.embeddedTried = true
                }
                if !header.readsInImageIO { made.renderTried = true }
            } else if wants.decodesAPicture, !made.renderTried {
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
