// Pictures for the viewer, made off the main thread, the files on either side ahead, and kept while memory allows
import AppKit
import FTFoundation

/// What the viewer has of a picture: its header, a RAW's embedded JPEG and the picture made at the screen's size (a
/// RAW rendered, any other decoded), and whether each was tried, so nothing is made twice.
struct PictureVersions: @unchecked Sendable {
    var header: PictureHeader?
    var embedded: DecodedPicture?
    var rendered: DecodedPicture?
    /// What a RAW's rendering applied (its saved edits, or its auto adjustment), which its part at 100% and its whole
    /// apply too; nil for any other picture, and for a RAW not rendered yet.
    var develop: RawDevelop?
    /// The header was read, or found not to be there: the file isn't a picture ImageIO or the RAW scan reads.
    var headerTried = false
    var embeddedTried = false
    var renderTried = false
    /// The longest side the pictures were made at.
    var longestSide = 0
    /// The file's date when it was read: one changed since is read again.
    var modified: Date?
    /// What was made for a smaller room, handed to a slot to draw until the picture for its room is made
    /// (`PictureLoader.load`): nothing is asked of it (a part, a whole), and the picture made takes its place whole.
    var standsIn = false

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
            merged.develop = made.develop
            merged.renderTried = true
        }
        return merged
    }

    /// What it costs in memory.
    var bytes: Int { (embedded?.bytes ?? 0) + (rendered?.bytes ?? 0) }

    /// What another key's versions of the same file give one asking anew: its header and a RAW's embedded JPEG, which
    /// no adjustment changes, so only the RAW is rendered again; another picture whole, which no adjustment touches.
    var shared: PictureVersions {
        var shared = self
        shared.standsIn = false
        guard header?.isRaw == true else { return shared }
        shared.rendered = nil
        shared.develop = nil
        shared.renderTried = !(header?.readsInImageIO ?? true)
        return shared
    }
}

/// What the loader keeps a file's pictures by: the file, by its path's bytes, and what its RAW's rendering applies, so
/// a RAW rendered with its saved edits is never drawn where it is asked for without them, and two panes asking for the
/// same RAW two ways each keep their own. Any other picture is the same whatever is asked; it is kept once for each
/// way it is asked, which only two panes set apart ever do.
struct PictureKey: Hashable, Comparable, Sendable {
    let path: DiskPath
    let adjustments: RawAdjustments

    init(_ path: DiskPath, _ adjustments: RawAdjustments) {
        self.path = path
        self.adjustments = adjustments
    }

    /// By the path, then the adjustments, nothing applied first.
    static func < (lhs: PictureKey, rhs: PictureKey) -> Bool {
        guard lhs.path == rhs.path else { return lhs.path < rhs.path }
        let order = RawAdjustments.every
        return (order.firstIndex(of: lhs.adjustments) ?? 0) < (order.firstIndex(of: rhs.adjustments) ?? 0)
    }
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
    /// The picture made whole too, at all its pixels, as its rules allow (`PictureWholeRules`): only for a file shown,
    /// whose pictures are outside the budget.
    var whole = false
    /// The whole made now, by a step of its own once the picture was made; otherwise only with the picture made anyway
    /// (a RAW rendered), which costs little more than that picture alone.
    var wholeNow = false
    /// What a RAW rendered applies: its saved edits, its auto adjustment. Part of what its pictures are kept by
    /// (`PictureKey`).
    var adjustments = RawAdjustments.none

    /// What this and `other` ask for together, made at the larger room: of the same key, so with this one's
    /// adjustments.
    func union(_ other: PictureWants) -> PictureWants {
        PictureWants(
            embedded: embedded || other.embedded, rendered: rendered || other.rendered,
            room: room.width * room.height >= other.room.width * other.room.height ? room : other.room,
            hdr: hdr || other.hdr, rendersRaw: rendersRaw || other.rendersRaw, whole: whole || other.whole,
            wholeNow: wholeNow || other.wholeNow, adjustments: adjustments)
    }

    /// Whether this asks for a RAW rendered.
    var rendersARaw: Bool { rendered && rendersRaw }

    /// Whether this asks for a picture that isn't a RAW decoded: any picture at all.
    var decodesAPicture: Bool { embedded || rendered }
}

/// A whole asked of a step of the work: the rules and the Mac's memory that say whether it may be made at all.
struct WholeAsk: Sendable {
    var rules: PictureWholeRules
    var physicalMemory: UInt64

    /// Whether `header`'s whole is made, with the light above white or not (`hdr`), for a picture made at
    /// `longestSide`: as its rules allow, and where it adds to that picture.
    func allows(_ header: PictureHeader, hdr: Bool, longestSide: Int) -> Bool {
        rules.allows(header, hdr: header.madeHDR(hdr), physicalMemory: physicalMemory)
            && PictureWholeRules.addsToScreen(header, longestSide: longestSide)
    }
}

/// One step of the work for a file: which, what is asked, what was kept of it when it began, and the whole asked of
/// it, if any.
struct PictureJob: Sendable {
    let step: PictureLoader.Step
    let path: String
    let wants: PictureWants
    let kept: PictureVersions
    var whole: WholeAsk?
}

/// A part at its own pixels a slot keeps, as the loader counts it: its picture, of which file, whether of the file shown
/// or kept of one stepped away from, and the whole it is where it is one, which another slot showing the file may
/// share (`PictureLoader.takeWhole`).
struct HeldPart: @unchecked Sendable {
    let image: CGImage
    let bytes: Int
    let path: String
    let shown: Bool
    let whole: WholePicture?

    /// The same picture kept the same way: nothing to count again.
    func same(as other: HeldPart) -> Bool {
        image === other.image && bytes == other.bytes && shown == other.shown && DiskPath(path) == DiskPath(other.path)
            && whole?.screen === other.whole?.screen
    }
}

/// What a step made: the file's pictures, and the whole made with them, which the loader keeps apart from them
/// (`PictureLoader.wholes`); `refused`: a whole was asked and none can be made (its rules don't allow one, it adds
/// nothing to the picture at the screen's size, or it couldn't be made), for as long as the file is as it is.
struct PictureMade: @unchecked Sendable {
    var versions: PictureVersions
    var whole: WholePicture?
    var refused = false

    init(_ versions: PictureVersions, whole: WholePicture? = nil, refused: Bool = false) {
        self.versions = versions
        self.whole = whole
        self.refused = refused
    }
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
    /// The Mac's memory, which the budget and the rules for wholes follow.
    let physicalMemory: UInt64
    /// When a picture is made whole at its own pixels.
    let wholeRules: PictureWholeRules
    /// What says macOS is short of memory, which the slots showing pictures from here hear too.
    let pressure: MemoryPressure

    /// What is kept of each file, by its path's bytes (two names that differ only in how an accent is stored are two
    /// files, each with its own pictures, `DiskPath`) and what its RAW's rendering applies (`PictureKey`).
    private var cache: CostLimitedCache<PictureKey, PictureVersions>
    /// The memory the pictures at the screen's size and the part kept of the file left may take together; what is on
    /// screen is outside it.
    private var budget: Int
    /// The files each viewer wants made, by viewer (`keep(only:for:)`).
    private var wanted: [ObjectIdentifier: Set<PictureKey>] = [:]
    /// The parts at their own pixels each slot keeps, by slot: of the file it shows (an area or its whole), outside the
    /// budget, and of the file it showed before (More), counted in it, each picture once however many slots keep it.
    private var parts: [ObjectIdentifier: [HeldPart]] = [:]
    /// How to have each slot let go of the part of the file it showed before, when the pictures of the files wanted
    /// need its room.
    private var partBehindRelease: [ObjectIdentifier: () -> Void] = [:]
    /// The wholes made for a file shown and not yet taken by its slot (`takeWhole`), which takes it as it comes: on
    /// screen, outside the budget. One its slot declined (J to the embedded JPEG) goes once no slot shows the file.
    private var wholes: [PictureKey: WholePicture] = [:]
    /// The files whose whole can't be made (its rules don't allow one, it adds nothing to the picture at the screen's
    /// size, or making it failed): not asked for again until the file changes on disk.
    private var wholesRefused: Set<PictureKey> = []
    /// How many times macOS said memory is very short: a whole from a step begun before the last is not kept.
    private var criticalCount = 0
    /// What was asked of a file while a step for it ran, by file: gone on to once that step ends (`finished`).
    private var askedWhileRunning: [PictureKey: (wants: PictureWants, ahead: Bool)] = [:]
    /// Letting go of what is kept of the files stepped away from, while room is made for what is wanted more.
    private var makingRoom = false
    /// Those waiting for each file's pictures, told of each one made.
    private var listeners: [PictureKey: [Int: (PictureVersions) -> Void]] = [:]
    /// Those among them that take the file's whole: a slot showing it that makes wholes (not one of several shown, not one hidden
    /// behind them, not one whose whole was let go when memory was very short). A whole is made, kept and on screen
    /// only for a file one of them shows.
    private var wholeTakers: [PictureKey: Set<Int>] = [:]
    private var listenerCount = 0
    private var pending: [Job] = []
    private var running: [Job] = []
    private var jobCount = 0
    /// The file shown, as it is asked for, whose work goes first.
    private var shown: PictureKey?
    /// How many times each file was forgotten, as it was asked for: work begun before is dropped when it ends.
    private var forgotten: [PictureKey: Int] = [:]
    /// What the file shown asks for, which a job begun for it ahead of need, asking for less, goes on to.
    private var shownWants: (key: PictureKey, wants: PictureWants)?
    /// A RAW is being rendered, by a job or for a part at its own pixels: one at a time, as one takes near 1 GB.
    private var rendersRaw = false
    /// The parts at their own pixels waiting for the RAW rendered before them to end.
    private var partsWaiting: [CheckedContinuation<Void, Never>] = []

    private struct Job {
        let id: Int
        let path: String
        /// `path` by its bytes, with what its RAW's rendering applies, which the work is compared by.
        var key: PictureKey { PictureKey(DiskPath(path), wants.adjustments) }
        var step: Step
        var wants: PictureWants
        var ahead: Bool
        let generation: Int
        /// It renders a RAW, and holds the one turn for that (`rendersRaw`).
        var rendersRaw = false
        /// How many times memory had been very short as it began (`criticalCount`).
        var criticalAtStart = 0
    }

    /// The steps of a picture's work: its header with a RAW's embedded JPEG or any other picture decoded; a RAW
    /// rendered; the picture made whole once made at the screen's size (`PictureWants.wholeNow`).
    enum Step: Equatable, Sendable { case first, render, whole }

    /// Does a step of the work, off the main thread (`PictureLoader.work`; a test's own).
    typealias Work = @Sendable (_ job: PictureJob) -> PictureMade
    private let work: Work

    init(
        memoryLimit: Int? = nil, pressure: MemoryPressure = .shared,
        physicalMemory: UInt64 = ProcessInfo.processInfo.physicalMemory, wholeRules: PictureWholeRules = .init(),
        work: @escaping Work = PictureLoader.work
    ) {
        self.work = work
        self.physicalMemory = physicalMemory
        self.wholeRules = wholeRules
        self.pressure = pressure
        level = memoryLimit == nil ? .standard : nil
        budget = memoryLimit ?? Self.memoryLimit(physicalMemory: physicalMemory)
        cache = CostLimitedCache(costLimit: budget, freeLimit: 256) { $0.bytes }
        pressure.subscribe(self) { [weak self] level in self?.memoryShort(level) }
    }

    /// macOS is short of memory: the pictures kept give back half, or all when very short (`CostLimitedCache.relieve`),
    /// with the wholes no slot has taken. Very short, no whole is made: the steps waiting for one go, what is asked of
    /// the steps waiting or running is asked no more, and none from a step begun before is kept (the slots let go of
    /// theirs then, and have the part shown made).
    private func memoryShort(_ level: MemoryPressureLevel) {
        cache.relieve(level)
        wholes.removeAll()
        if level == .critical {
            criticalCount += 1
            pending.removeAll { $0.step == .whole }
            for index in pending.indices {
                pending[index].wants.whole = false
                pending[index].wants.wholeNow = false
            }
            shownWants?.wants.whole = false
            shownWants?.wants.wholeNow = false
            for (path, asked) in askedWhileRunning {
                var wants = asked.wants
                wants.whole = false
                wants.wholeNow = false
                askedWhileRunning[path] = (wants, asked.ahead)
            }
        }
        fitParts()
    }

    /// Settings → General ▸ Use more memory, disk and processor for speed: how many pictures are made at once, and what they may keep.
    func use(_ next: MemoryForSpeed) {
        guard atOnce != next.picturesAtOnce || (level != nil && level != next) else { return }
        atOnce = next.picturesAtOnce
        if level != nil {
            level = next
            budget = Self.memoryLimit(physicalMemory: physicalMemory, next)
            cache.setCostLimit(budget)
            fitParts()
        }
        pump()
    }

    /// The parts at their own pixels `slot` keeps now. Those of the file it shows are outside the budget: looking at a
    /// picture never pushes out the pictures made ahead. That of the file it showed before is counted, and gives way to
    /// the pictures at the screen's size of the files wanted (`makeRoom`). A whole a slot keeps isn't made again:
    /// another slot showing the file shares it.
    func holdParts(_ held: [HeldPart], for slot: ObjectIdentifier) {
        let kept = parts[slot] ?? []
        guard kept.count != held.count || !zip(kept, held).allSatisfy({ $0.same(as: $1) }) else { return }
        parts[slot] = held.isEmpty ? nil : held
        fitParts()
    }

    /// The bytes of `pictures`, each picture counted once.
    private static func bytes(of pictures: some Sequence<(image: CGImage, bytes: Int)>) -> Int {
        var seen = Set<ObjectIdentifier>()
        return pictures.reduce(0) { total, picture in
            seen.insert(ObjectIdentifier(picture.image)).inserted ? total + picture.bytes : total
        }
    }

    /// How `slot` lets go of the part of the file it showed before, when the pictures of the files wanted need its room.
    func onPartBehindWanted(by slot: ObjectIdentifier, _ release: @escaping () -> Void) {
        partBehindRelease[slot] = release
    }

    /// A slot gone: its parts are counted no more.
    func forgetSlot(_ slot: ObjectIdentifier) {
        parts[slot] = nil
        partBehindRelease[slot] = nil
        fitParts()
        // A viewer gone with its slots (a pane or a tab closed) tells the loader what it wants before its slots stop
        // listening: the file shown is let go once they have.
        letGoOfShownIfUnwanted()
    }

    /// The pictures on screen: those the slots show, and the wholes kept here for a file shown. Outside the budget.
    private var onScreen: Set<ObjectIdentifier> {
        Set(parts.values.joined().filter(\.shown).map { ObjectIdentifier($0.image) })
            .union(wholes.filter { takesWholes($0.key) }.map { ObjectIdentifier($0.value.picture.image) })
    }

    /// What is kept for later, counted in the budget beside the pictures at the screen's size: the parts of the files
    /// stepped away from, and a whole kept here for a file no slot shows any more, each picture once, none on screen.
    var partsHeld: Int {
        let shown = onScreen
        let later: [(image: CGImage, bytes: Int)] =
            parts.values.joined().filter { !$0.shown }.map { ($0.image, $0.bytes) }
            + wholes.values.map { ($0.picture.image, $0.bytes) }
        return Self.bytes(of: later.filter { !shown.contains(ObjectIdentifier($0.image)) })
    }

    /// What the parts on screen take, outside the budget, for a test.
    var partsShown: Int {
        let shown = onScreen
        let pictures: [(image: CGImage, bytes: Int)] =
            parts.values.joined().map { ($0.image, $0.bytes) } + wholes.values.map { ($0.picture.image, $0.bytes) }
        return Self.bytes(of: pictures.filter { shown.contains(ObjectIdentifier($0.image)) })
    }

    /// The files any viewer wants now: shown, or read ahead or behind (`keep(only:for:)`), and those a slot listens to,
    /// as it asks for them.
    private func isWanted(_ key: PictureKey) -> Bool {
        listeners[key] != nil || wanted.values.contains { $0.contains(key) }
    }

    /// What is kept for later and the pictures at the screen's size share the budget: past it, the pictures of files no
    /// viewer wants any more go first, the least recently used first (in a long session they fill the budget, and
    /// would otherwise leave the file left no room), unless what is kept for later doesn't fit beside the pictures of
    /// the files wanted anyway: then it gives way to them first (`makeRoom`), and only as many of the others go as
    /// that leaves no room for. Not while room is being made: the parts let go meanwhile tell of it one by one.
    private func fitParts() {
        guard !makingRoom, cache.totalCost + partsHeld > budget else { return }
        if cache.cost(where: isWanted) + partsHeld > budget { makeRoom() }
        guard cache.totalCost + partsHeld > budget else { return }
        cache.trim(to: max(0, budget - partsHeld)) { !isWanted($0) }
    }

    /// What is kept for later makes room for the pictures at the screen's size of the files wanted: the wholes no slot
    /// shows (declined, or of a file left before its slot took it), then the parts of the files stepped away from.
    /// What is on screen never gives way here.
    private func makeRoom() {
        guard !makingRoom else { return }
        makingRoom = true
        defer { makingRoom = false }
        // Over beside the pictures of the files wanted: those of files no longer wanted give way after (`fitParts`).
        let over = { self.cache.cost(where: self.isWanted) + self.partsHeld > self.budget }
        for path in wholes.keys.sorted() where over() && !takesWholes(path) { wholes[path] = nil }
        let behind = parts.mapValues { held in held.filter { !$0.shown }.reduce(0) { $0 + $1.bytes } }
        for (slot, bytes) in behind.sorted(by: { $0.value > $1.value }) where bytes > 0 && over() {
            partBehindRelease[slot]?()
        }
    }

    /// The whole of `path` made with `screen`, for the slot that shows it, which keeps it from then on: one kept here,
    /// handed over; else one another slot keeps (Compare's other picture after Make Select or Swap, another viewer on
    /// the same file), shared and counted once. Nil when there is none, or it was made with another version of the
    /// file.
    func takeWhole(of path: String, screen: CGImage) -> WholePicture? {
        let file = DiskPath(path)
        // Made with `screen`, which only one way of asking for the file has.
        if let key = wholes.first(where: { $0.key.path == file && $0.value.screen === screen })?.key,
            let whole = wholes.removeValue(forKey: key)
        {
            fitParts()
            return whole
        }
        return heldWhole(of: file, screen: screen)
    }

    /// A whole of `path` a slot keeps, made with `screen`.
    private func heldWhole(of path: DiskPath, screen: CGImage) -> WholePicture? {
        parts.values.joined().first { $0.whole?.screen === screen && DiskPath($0.path) == path }?.whole
    }

    /// Whether the whole of `path`, asked for with `adjustments`, can't be made, for as long as the file is as it is.
    func wholeRefused(of path: String, adjustments: RawAdjustments) -> Bool {
        wholesRefused.contains(PictureKey(DiskPath(path), adjustments))
    }

    /// Whether a whole of `path`, asked for with `adjustments`, may still come: one is kept, or work for the file
    /// waits or runs, after which the whole asked for now is made (`finished`).
    func wholeComing(of path: String, adjustments: RawAdjustments) -> Bool {
        let key = PictureKey(DiskPath(path), adjustments)
        return wholes[key] != nil || pending.contains { $0.key == key } || running.contains { $0.key == key }
    }

    /// The whole kept of `path` asked for with `adjustments`, for a test.
    func keptWhole(of path: String, adjustments: RawAdjustments = .none) -> WholePicture? {
        wholes[PictureKey(DiskPath(path), adjustments)]
    }

    /// What is kept of `path`, asked for with `adjustments`, now.
    func versions(of path: String, adjustments: RawAdjustments = .none) -> PictureVersions? {
        cache.peek(PictureKey(DiskPath(path), adjustments))
    }

    /// The bytes the pictures kept take.
    var memoryUsed: Int { cache.totalCost }

    /// How much work waits or runs, for a test.
    var workCount: Int { pending.count + running.count }

    /// The paths with work waiting, for a test.
    var waitingPaths: [String] { pending.map(\.path) }

    /// How many listen for `path`'s pictures, however they are asked for, for a test.
    func listenerCount(of path: String) -> Int {
        let file = DiskPath(path)
        return listeners.filter { $0.key.path == file }.reduce(0) { $0 + $1.value.count }
    }

    /// Asks for `path`'s pictures as `wants` says, `ahead` of need or for the file shown; `onChange` hears of each one
    /// made, and at once of what is kept already, until the returned number is given to `stopListening`, taking the
    /// file's whole where `takesWholes` (`takesWholes(_:_:token:)`). A file whose date isn't `modified` any more is read
    /// again. A RAW asked for with other adjustments than it was kept with is rendered again for them, from its
    /// header and embedded JPEG kept the other way, which no adjustment changes; what it rendered the other way is never
    /// handed out for this way (a slot whose switches were turned keeps drawing its own picture meanwhile,
    /// `PictureSlot.rawFilesChanged`).
    @discardableResult
    func load(
        _ path: String, wants: PictureWants, modified: Date? = nil, ahead: Bool, takesWholes: Bool = true,
        onChange: ((PictureVersions) -> Void)? = nil
    ) -> Int? {
        let key = PictureKey(DiskPath(path), wants.adjustments)
        // What the file shown asks for now (J may ask for the other kind), which its work begun ahead goes on to.
        if !ahead { shownWants = (key, wants) }
        if !ahead, shown != key {
            shown = key
            // Work begun for a file no longer shown, which no one waits for any more, stops holding the file shown's
            // place: stepping fast, the file shown is made at once, not after the files stepped past.
            for index in running.indices where running[index].key != key && listeners[running[index].key] == nil {
                running[index].ahead = true
            }
            // So are those waiting for it, which would otherwise be sized as the file shown's.
            for index in pending.indices where pending[index].key != key && listeners[pending[index].key] == nil {
                pending[index].ahead = true
            }
        }
        // What was made for a smaller room, shown meanwhile to the one asking now, as a step back shows what is kept.
        var standIn: PictureVersions?
        if let kept = cache.read(key) {
            let longest = Self.longestSide(kept.header, room: wants.room)
            let changed = modified != nil && kept.modified != nil && modified != kept.modified
            if changed || (kept.headerTried && kept.longestSide < longest && kept.header != nil) {
                // Changed on disk, or made for a smaller screen: made again. The smaller is the same file's, and is
                // drawn until the larger comes rather than nothing (several shown, then one of them alone); one
                // changed on disk is not, and nothing of it is drawn.
                if !changed, kept.rendered != nil || kept.embedded != nil {
                    standIn = kept
                    standIn?.standsIn = true
                }
                // Changed on disk, every way it was asked for goes; made for a smaller room, only this way.
                if changed { forget(path) } else { forget(key) }
            }
        } else if let other = keptOtherwise(key, modified: modified, room: wants.room) {
            // Kept for another way of asking: what no adjustment changes is taken, so only the RAW is rendered again.
            cache.write(other.shared, for: key)
        }
        var token: Int?
        if let onChange {
            listenerCount += 1
            token = listenerCount
            listeners[key, default: [:]][listenerCount] = onChange
            if takesWholes { wholeTakers[key, default: []].insert(listenerCount) }
            if let kept = standIn ?? cache.peek(key) { onChange(kept) }
        }
        schedule(path, wants: wants, ahead: ahead)
        return token
    }

    /// What is kept of `key`'s file for another way of asking for it, of the file as it is and made for this room or
    /// a larger one, its header read: one with its embedded JPEG read too first, as it gives the most.
    private func keptOtherwise(_ key: PictureKey, modified: Date?, room: CGSize) -> PictureVersions? {
        let kept = RawAdjustments.every.filter { $0 != key.adjustments }.compactMap { adjustments -> PictureVersions? in
            guard let kept = cache.peek(PictureKey(key.path, adjustments)), kept.headerTried else { return nil }
            if modified != nil, kept.modified != nil, modified != kept.modified { return nil }
            if kept.header != nil, kept.longestSide < Self.longestSide(kept.header, room: room) { return nil }
            return kept
        }
        return kept.first { $0.embeddedTried } ?? kept.first
    }

    func stopListening(_ path: String, _ token: Int?) {
        guard let token, let key = listeners.first(where: { $0.value[token] != nil })?.key else { return }
        listeners[key]?[token] = nil
        if listeners[key]?.isEmpty == true { listeners[key] = nil }
        takesWholes(false, key, token: token)
    }

    /// Whether the slot listening with `token` takes the whole of `path`: one hidden behind several shown, or whose
    /// whole was let go when memory was very short, doesn't. With none left that does, what is kept or waits to be
    /// made of its whole goes: no one would take it.
    func takesWholes(_ takes: Bool, _ path: String, token: Int?) {
        guard let token else { return }
        let file = DiskPath(path)
        guard
            let key = (listeners.first { $0.key.path == file && $0.value[token] != nil }?.key)
                ?? (wholeTakers.first { $0.key.path == file && $0.value.contains(token) }?.key)
        else { return }
        takesWholes(takes, key, token: token)
    }

    private func takesWholes(_ takes: Bool, _ key: PictureKey, token: Int) {
        if takes {
            guard listeners[key]?[token] != nil else { return }
            wholeTakers[key, default: []].insert(token)
            return
        }
        guard wholeTakers[key]?.remove(token) != nil else { return }
        guard wholeTakers[key]?.isEmpty == true else { return }
        wholeTakers[key] = nil
        pending.removeAll { $0.key == key && $0.step == .whole }
        if wholes.removeValue(forKey: key) != nil { fitParts() }
    }

    /// Whether a slot that takes wholes shows `key`.
    private func takesWholes(_ key: PictureKey) -> Bool { wholeTakers[key]?.isEmpty == false }

    /// Takes back the work not begun for every file but `paths`, those `viewer` wants now, asked for with
    /// `adjustments`: the files left behind by a step. The loader is every viewer's, so what another viewer wants
    /// stays; an empty set gives up all of `viewer`'s.
    func keep(only paths: [String], adjustments: RawAdjustments = .none, for viewer: ObjectIdentifier) {
        wanted[viewer] = paths.isEmpty ? nil : Set(paths.lazy.map { PictureKey(DiskPath($0), adjustments) })
        let all = wanted.values.reduce(into: Set<PictureKey>()) { $0.formUnion($1) }
        pending.removeAll { !all.contains($0.key) }
        askedWhileRunning = askedWhileRunning.filter { all.contains($0.key) }
        // The file shown, which no viewer listens for or wants any more (a viewer closed before its RAW was rendered,
        // or a Viewer view that didn't come up), is the file shown no longer: the RAWs read ahead elsewhere don't wait
        // for a rendering no one will ask for. Told here, once a viewer has said what it wants, not as a slot stops
        // listening on its way to the next file, which becomes the file shown at once.
        letGoOfShownIfUnwanted()
    }

    /// The file shown that no viewer listens for or wants is the file shown no longer, and the work that waited for its
    /// rendering may begin.
    private func letGoOfShownIfUnwanted() {
        guard let shown, !isWanted(shown) else { return }
        self.shown = nil
        shownWants = nil
        pump()
    }

    /// `old` was moved or renamed to `new`: what is kept of it, however it was asked for, goes with it, and its work
    /// not begun is taken back, to be asked for again by its new name.
    func move(_ old: String, to new: String) {
        let (old, new) = (DiskPath(old), DiskPath(new))
        for adjustments in RawAdjustments.every {
            let (from, to) = (PictureKey(old, adjustments), PictureKey(new, adjustments))
            // Known by its old name: what was kept by the new one, of a file that was there before, is not this one's.
            // Not known (moved already, for another slot that showed it): what the new name has stays. Nothing more is
            // kept, so nothing has to make room.
            let known = cache.peek(from) != nil || wholes[from] != nil || wholesRefused.contains(from)
            if let kept = cache.peek(from) {
                cache.remove(from)
                cache.write(kept, for: to)
            }
            if known {
                wholes[to] = wholes.removeValue(forKey: from)
                if wholesRefused.remove(from) != nil { wholesRefused.insert(to) } else { wholesRefused.remove(to) }
                askedWhileRunning[to] = nil
            }
            askedWhileRunning[from] = nil
        }
        pending.removeAll { $0.key.path == old }
    }

    /// Forgets what is kept of `path`, however it was asked for: it changed on disk, or its sidecars did.
    func forget(_ path: String) {
        for adjustments in RawAdjustments.every { forget(PictureKey(DiskPath(path), adjustments)) }
    }

    /// Forgets what is kept of `path` as it is rendered with its saved edits: they changed (`PictureSlot`'s look
    /// for them again), and what doesn't apply them stays.
    func forgetSavedEdits(of path: String) {
        for adjustments in RawAdjustments.every where adjustments.savedEdits {
            forget(PictureKey(DiskPath(path), adjustments))
        }
    }

    /// Forgets what is kept of `key`, and drops the work begun for it when it ends. Work waiting for it that a slot
    /// still listens for is asked for again from the start, all it asked together, its whole aside, as work running
    /// for it is once it ends (`finished`): another pane asking for the file this way isn't left waiting. It begins on
    /// the main actor's next turn, not now, so what the caller asks next in this one (`load`, a slot asking for the file
    /// again) joins it first, the larger room among it.
    private func forget(_ key: PictureKey) {
        cache.remove(key)
        wholes[key] = nil
        wholesRefused.remove(key)
        askedWhileRunning[key] = nil
        let waiting = listeners[key] == nil ? [] : pending.filter { $0.key == key }
        pending.removeAll { $0.key == key }
        forgotten[key, default: 0] += 1
        if let first = waiting.first {
            var wants = waiting.dropFirst().reduce(first.wants) { $0.union($1.wants) }
            wants.whole = false
            wants.wholeNow = false
            schedule(first.path, wants: wants, ahead: waiting.allSatisfy(\.ahead), starts: false)
        }
        fitParts()
        if !waiting.isEmpty { Task { [weak self] in self?.pump() } }
    }

    /// Lets go of every picture kept.
    func removeAll() {
        for key in Set(running.map(\.key)) { forgotten[key, default: 0] += 1 }
        cache.removeAll()
        wholes.removeAll()
        wholesRefused.removeAll()
        askedWhileRunning.removeAll()
        pending.removeAll()
        fitParts()
    }

    /// The longest side to make a picture at for `room`; the room's own before the header is read.
    nonisolated static func longestSide(_ header: PictureHeader?, room: CGSize) -> Int {
        guard let header else { return Int(max(room.width, room.height)) }
        return PictureDecodeSize.longestSide(of: header.pixelSize, room: room)
    }

    // MARK: Work

    /// Adds the step `path` wants next, if any, and starts what may start, unless `starts` is false (the caller does
    /// once it has told the file's slots).
    private func schedule(_ path: String, wants: PictureWants, ahead: Bool, starts: Bool = true) {
        let key = PictureKey(DiskPath(path), wants.adjustments)
        let kept = cache.peek(key)
        let step: Step?
        let isRaw = kept?.header?.isRaw
        if kept?.headerTried != true || (wants.embedded && kept?.embeddedTried != true && isRaw == true)
            || (wants.decodesAPicture && kept?.renderTried != true && isRaw == false)
        {
            step = .first
        } else if wants.rendersARaw, kept?.renderTried != true, kept?.isUnreadable == false {
            step = .render
        } else if let kept, wantsWholeStep(key, wants: wants, kept: kept) {
            step = .whole
        } else {
            step = nil
        }
        guard let step else {
            if starts { pump() }
            return
        }
        if let index = pending.firstIndex(where: { $0.key == key && $0.step == step }) {
            // Asked for again, now for the file shown: it goes first, with what the file shown asks for.
            pending[index].wants = pending[index].wants.union(wants)
            if !ahead { pending[index].ahead = false }
        } else if running.contains(where: { $0.key == key && $0.step == step }) {
            // Running already, with what was asked as it began: what is asked now is kept for when it ends, which goes
            // on to it (a whole asked for while its picture at the screen's size is made).
            let earlier = askedWhileRunning[key]
            askedWhileRunning[key] = (
                earlier.map { $0.wants.union(wants) } ?? wants, (earlier?.ahead ?? true) && ahead
            )
        } else {
            jobCount += 1
            pending.append(
                Job(
                    id: jobCount, path: path, step: step, wants: wants, ahead: ahead,
                    generation: forgotten[key] ?? 0))
        }
        if starts { pump() }
    }

    /// Whether `path`, made at the screen's size already, wants a step of its own for its whole: asked for now by the
    /// slot showing it, which its rules allow and adds to the picture made, with none kept for that picture here or by
    /// a slot (which the slot asking shares, `takeWhole`), and not refused before (a whole that can't be made is
    /// refused here, so it isn't asked for again).
    private func wantsWholeStep(_ key: PictureKey, wants: PictureWants, kept: PictureVersions) -> Bool {
        guard wants.wholeNow, wants.whole, takesWholes(key), let header = kept.header,
            let screen = kept.rendered?.image, !wholesRefused.contains(key)
        else { return false }
        if wholes[key]?.screen === screen || heldWhole(of: key.path, screen: screen) != nil { return false }
        guard wholeAsk.allows(header, hdr: wants.hdr, longestSide: kept.longestSide) else {
            wholesRefused.insert(key)
            return false
        }
        return true
    }

    /// The rules for wholes as a step of the work takes them.
    private var wholeAsk: WholeAsk { WholeAsk(rules: wholeRules, physicalMemory: physicalMemory) }

    /// The whole asked of `job` as it begins: none where none is asked, for a first step (a header, a RAW's embedded
    /// JPEG, any other picture decoded at the screen's size, which shows sooner without its whole, made by a step of
    /// its own after), where no slot shows the file, or where its header says its rules don't allow one, which is then
    /// refused.
    private func wholeAsk(for job: Job, kept: PictureVersions) -> WholeAsk? {
        guard job.wants.whole, job.step != .first, takesWholes(job.key) else { return nil }
        if let header = kept.header, kept.headerTried,
            !wholeAsk.allows(
                header, hdr: job.wants.hdr,
                longestSide: kept.longestSide > 0 ? kept.longestSide : Self.longestSide(header, room: job.wants.room))
        {
            wholesRefused.insert(job.key)
            return nil
        }
        return wholeAsk
    }

    /// Starts what waits, `atOnce` at a time and a RAW rendered one at a time; the file shown's work never waits for
    /// work ahead of need, which may be slow on a disk that stopped answering. The nearest file ahead, the first
    /// asked for, is made as fast as the file shown, so a step lands on it made; the rest at a lower priority.
    private func pump() {
        // Files whose whole was refused as its step began: their slots are told after, as one may ask for more at once.
        var refusedAtStart: [PictureKey] = []
        defer {
            for path in refusedAtStart {
                guard let kept = cache.peek(path) else { continue }
                for listener in (listeners[path] ?? [:]).values { listener(kept) }
            }
        }
        while let index = nextJob() {
            var next = pending[index]
            pending.remove(at: index)
            let kept = cache.peek(next.key) ?? PictureVersions()
            // A whole no slot shows any more (asked for a file shown, then stepped away from): not made.
            if next.step == .whole, !takesWholes(next.key) { continue }
            // A RAW let go from the budget while its rendering or its whole waited: its header and embedded JPEG (or
            // any other picture) are read again first, and the rest asked for once they are (`finished`), rather
            // than making nothing.
            if next.step != .first, !kept.headerTried {
                next.step = .first
                if let shownWants, shownWants.key == next.key { next.wants = next.wants.union(shownWants.wants) }
            }
            let whole = wholeAsk(for: next, kept: kept)
            // A whole step whose whole is refused as it begins has nothing to do. That is rare (its rules were weighed as
            // the step was asked for, but another viewer's ask may have joined it since, with the light above white);
            // its slot is told, and has the part shown made.
            if next.step == .whole, whole == nil {
                if takesWholes(next.key) { refusedAtStart.append(next.key) }
                continue
            }
            next.rendersRaw = Self.rendersRaw(next.step, kept: kept)
            if next.rendersRaw { rendersRaw = true }
            next.criticalAtStart = criticalCount
            let job = next
            running.append(job)
            let work = work
            let urgent = !job.ahead || !running.contains { $0.id != job.id && $0.ahead }
            let asked = PictureJob(step: job.step, path: job.path, wants: job.wants, kept: kept, whole: whole)
            Task { [weak self] in
                let made = await PictureWork.run(qos: urgent ? .userInitiated : .utility) { work(asked) }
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
            guard Self.rendersRaw(job.step, kept: cache.peek(job.key)) else { return true }
            guard !rendersRaw, partsWaiting.isEmpty else { return false }
            return !job.ahead || job.key == shown || !shownAwaitsRendering
        }
        return pending.firstIndex { $0.key == shown && !$0.ahead && mayStart($0) }
            ?? pending.firstIndex { !$0.ahead && mayStart($0) } ?? pending.firstIndex(where: mayStart)
    }

    /// Whether `step` renders a RAW, which takes the one turn for that: its rendering, or its whole (a RAW's whole is
    /// a rendering of its own, as heavy as the first).
    private static func rendersRaw(_ step: Step, kept: PictureVersions?) -> Bool {
        step == .render || (step == .whole && kept?.header?.isRaw == true)
    }

    /// The file shown is a RAW whose rendering it asks for and hasn't had: work ahead doesn't take its turn.
    private var shownAwaitsRendering: Bool {
        guard let shownWants, shownWants.key == shown, shownWants.wants.rendersARaw else { return false }
        guard let kept = cache.peek(shownWants.key), kept.headerTried else { return true }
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

    private func finished(_ job: Job, _ result: PictureMade) {
        running.removeAll { $0.id == job.id }
        if job.rendersRaw {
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
            let asked = askedWhileRunning.removeValue(forKey: key)
            if key == shown || listeners[key] != nil || asked != nil {
                // The whole this job was asked for is asked of the file as it is only where it is asked now.
                var begun = job.wants
                begun.whole = false
                begun.wholeNow = false
                var wants = shownWants?.key == key ? shownWants!.wants.union(begun) : begun
                if let asked { wants = wants.union(asked.wants) }
                schedule(job.path, wants: wants, ahead: job.ahead && shown != key && (asked?.ahead ?? true))
            } else {
                pump()
            }
            return
        }
        // Another job for the file may have ended while this one ran: what each made is kept.
        let made = cache.peek(key)?.adding(result.versions) ?? result.versions
        cache.write(made, for: key)
        let ahead = job.ahead && shown != key
        keep(result, of: job, made: made)
        // The RAW's own rendering, after the embedded JPEG has been shown, and the whole asked for now: as the file
        // shown asks, if it is that, and with what was asked while this ran. Asked for before the file's slots hear of
        // this step, so one asking whether its whole is still coming is told so (`wholeComing`), and begun after they
        // have, so one that forgets the file then (changed on disk) takes the step back before it begins.
        var wants = shownWants?.key == key ? shownWants!.wants.union(job.wants) : job.wants
        var stillAhead = ahead
        if let asked = askedWhileRunning.removeValue(forKey: key) {
            wants = wants.union(asked.wants)
            stillAhead = stillAhead && asked.ahead
        }
        // Begun before memory was very short: the whole it was asked for is asked no more.
        if job.criticalAtStart != criticalCount {
            wants.whole = shownWants?.key == key && shownWants!.wants.whole
            wants.wholeNow = shownWants?.key == key && shownWants!.wants.wholeNow
        }
        if (job.step == .first && wants.rendered && made.header != nil) || wants.wholeNow {
            schedule(job.path, wants: wants, ahead: stillAhead, starts: false)
        }
        for listener in (listeners[key] ?? [:]).values { listener(made) }
        fitParts()
        pump()
    }

    /// Keeps the whole `job` made, of the version of the file kept (`made`), for the slot that shows the file, which
    /// takes it as it hears of it. A whole that can't be made is refused, so it isn't asked for again.
    private func keep(_ result: PictureMade, of job: Job, made: PictureVersions) {
        guard let whole = result.whole else {
            if result.refused { wholesRefused.insert(job.key) }
            return
        }
        // Made with the picture of another job (two for one file, the first kept): it would be drawn over another. Begun
        // before memory was very short: not kept, as no slot takes one then. Its file left meanwhile: no one takes it.
        guard takesWholes(job.key), whole.screen === made.rendered?.image, job.criticalAtStart == criticalCount
        else { return }
        wholes[job.key] = whole
        wholesRefused.remove(job.key)
    }

    /// One step of the work, off the main thread: the header with a RAW's embedded JPEG or any other picture
    /// decoded; or a RAW rendered; or the picture made whole. A whole asked of a RAW's rendering is made with it where
    /// its rules allow: the RAW rendered whole once, its picture at the screen's size made from that. Any other picture
    /// is made whole by a step of its own, decoded apart from its picture at the screen's size, which ImageIO decodes
    /// as before, so it shows as soon and what the histogram reads of it is the same.
    @Sendable nonisolated static func work(_ job: PictureJob) -> PictureMade {
        var made = job.kept
        let wants = job.wants
        let url = DiskPath(job.path).url(isDirectory: false)
        switch job.step {
        case .first:
            // A RAW ImageIO doesn't know: the JPEG found in it for its header is the one shown, the file scanned once.
            var found: Data?
            if !made.headerTried {
                made.modified =
                    (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                    .contentModificationDate
                if let header = PictureReader.header(url, path: job.path) {
                    made.header = header
                } else if let raw = PictureReader.unsupportedRaw(url, path: job.path) {
                    made.header = raw.header
                    found = raw.jpeg
                }
                made.headerTried = true
            }
            guard let header = made.header else { return PictureMade(made) }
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
                    url, header: header, longestSide: made.longestSide, hdr: wants.hdr, develop: .plain)
                made.renderTried = true
            }
        case .render:
            guard let header = made.header else { return PictureMade(made, refused: job.whole != nil) }
            // What the rendering applies: the saved edits, read now, rendered with the picture; Auto-Adjust's
            // adjustment is worked out from the picture rendered at the screen's size, so a whole asked for with it is
            // made by a step of its own after, with the adjustment found.
            let edits = RawDevelop.savedEdits(ofPicture: job.path, for: wants.adjustments)
            let analyzes = edits == nil && wants.adjustments.autoAdjust
            if !analyzes, let ask = job.whole, ask.allows(header, hdr: wants.hdr, longestSide: made.longestSide) {
                let develop = RawDevelop(edits: edits, auto: nil)
                let both = PictureReader.renderedWithWhole(
                    url, header: header, longestSide: made.longestSide, hdr: wants.hdr, develop: develop)
                made.rendered = both?.rendered
                made.develop = develop
                made.renderTried = true
                guard let picture = both?.whole, let screen = made.rendered?.image else {
                    return PictureMade(made, refused: true)
                }
                return PictureMade(made, whole: WholePicture(picture: picture, screen: screen))
            }
            let developed = PictureReader.developed(
                url, header: header, longestSide: made.longestSide, hdr: wants.hdr, edits: edits,
                autoAdjust: wants.adjustments.autoAdjust)
            made.rendered = developed.picture
            made.develop = developed.develop
            made.renderTried = true
            // Auto-adjusted, the whole asked for comes by its own step, not refused.
            return PictureMade(made, refused: !analyzes && job.whole != nil)
        case .whole:
            guard let ask = job.whole else { return PictureMade(made) }
            return wholeMade(ask, url: url, made: made, hdr: wants.hdr)
        }
        return PictureMade(made)
    }

    /// The whole `ask` asks of the file at `url`, of the picture made at the screen's size kept in `made`: refused
    /// where there is none, its rules don't allow one, or it couldn't be made.
    private nonisolated static func wholeMade(
        _ ask: WholeAsk, url: URL, made: PictureVersions, hdr: Bool
    ) -> PictureMade {
        guard let header = made.header, let screen = made.rendered?.image,
            ask.allows(header, hdr: hdr, longestSide: made.longestSide),
            let picture = PictureReader.whole(url, header: header, hdr: hdr, develop: made.develop ?? .plain)
        else { return PictureMade(made, refused: true) }
        return PictureMade(made, whole: WholePicture(picture: picture, screen: screen))
    }
}
