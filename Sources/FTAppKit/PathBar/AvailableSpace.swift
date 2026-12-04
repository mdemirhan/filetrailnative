// The room left on the disks the status bars show
import AppKit
import FTFileSystem
import FTFoundation

/// The room left on the disk of each path a status bar shows, for every window, kept by disk: every folder on one
/// disk shares what was read of it, so a status bar going into another folder there keeps saying it while it is read
/// again. It is the file system's own count of free blocks (`statfs`, a few microseconds), not the space macOS could
/// also clear (snapshots, caches), which takes a system service some milliseconds to work out.
///
/// A path's disk is the mount it is under in the kernel's mount table (`MountTable`, which asks no file system, so it
/// is quick enough for the main thread); the folders the app shows are real paths, with no link in them that could
/// lead to another disk. The startup disk's system and data volumes, which the folders in it are on as their links in
/// the system's own folders lead, share one container and so the same room.
///
/// The room is read off the main thread, as a network disk can take its time or stop answering, and at most once at
/// a time for a disk: a read that never ends keeps one thread, not one each time it is asked. macOS says nothing when
/// free space changes, so it is read again when something may have changed it: a status bar going to another folder,
/// the folder on screen read again (at most every `readAgainGap`), the app's own writes ending, and the app coming to
/// the front. No timer reads it (the owner, 2026-12-03): a change made elsewhere on the disk while the app is in front
/// shows at the next of those.
@MainActor
final class AvailableSpace {
    static let shared = AvailableSpace()

    /// How the room left on a disk is read, by its mount point (tests put their own).
    var read: @Sendable (String) -> Int64? = { VolumeInfo.sizes(atPath: $0).availableBytes }
    /// Where the disks are mounted (tests put their own).
    var mountPoints: () -> [String] = { MountTable.list().map(\.path) }
    /// The least time between two reads for a folder read again.
    var readAgainGap = 2.0

    /// What was read of each disk a status bar shows, by its mount point; let go of once none shows it. Paths are told
    /// apart byte for byte (`DiskPath`).
    private var known: [DiskPath: Int64?] = [:]
    private var reading: Set<DiskPath> = []
    /// Disks to read again once the read under way ends.
    private var again: Set<DiskPath> = []
    /// Each status bar showing a path, the disk it is on, and what it does when that disk's room is read.
    private var watchers: [ObjectIdentifier: (path: DiskPath, disk: DiskPath, changed: () -> Void)] = [:]
    /// When a folder read again last read the room again (`systemUptime`, which a clock set back doesn't move), and
    /// whether one waits for the gap to pass.
    private var lastFolderRead: TimeInterval?
    private var folderReadWaits = false
    private var activation: NSObjectProtocol?

    /// The app's is `shared`; a test makes its own, which the app coming to the front leaves alone (`readsOnActivation`
    /// false): a test process becomes active while its tests run.
    init(readsOnActivation: Bool = true) {
        guard readsOnActivation else { return }
        // The app coming to the front reads what the status bars show again: the room may have changed while it was
        // behind.
        activation = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.readAllAgain() }
        }
    }

    isolated deinit {
        if let activation { NotificationCenter.default.removeObserver(activation) }
    }

    /// Whether the app coming to the front reads what the status bars show again.
    var readsOnActivation: Bool { activation != nil }

    /// The mount point of the disk `path` is on: the deepest mount the path is in.
    func disk(of path: String) -> String { disk(of: DiskPath(path)).string }

    private func disk(of path: DiskPath) -> DiskPath {
        var deepest: DiskPath?
        for mount in mountPoints().map(DiskPath.init) where path.isAtOrInside(mount) {
            if deepest.map({ mount.isInside($0) }) ?? true { deepest = mount }
        }
        return deepest ?? DiskPath("/")
    }

    /// The room left on `path`'s disk, as last read; nil until a read of that disk answers, or when it can't be told.
    /// Asks for a read the first time.
    func bytes(for path: String) -> Int64? {
        let path = DiskPath(path)
        let disk = watchers.values.first { $0.path == path }?.disk ?? disk(of: path)
        if known[disk] == nil { start(disk) }
        return known[disk] ?? nil
    }

    /// `owner` shows `path`'s room, and is told each time its disk's is read. A status bar going to another path reads
    /// its disk again, as what was read may be old, and says what was read until the answer comes.
    func watch(_ owner: AnyObject, path: String, changed: @escaping () -> Void) {
        let path = DiskPath(path)
        let id = ObjectIdentifier(owner)
        let before = watchers[id]
        guard before?.path != path else {
            watchers[id]?.changed = changed
            return
        }
        let disk = disk(of: path)
        watchers[id] = (path, disk, changed)
        if let before, before.disk != disk { letGoIfUnseen(before.disk) }
        if known[disk] != nil { readAgain(disk) }
    }

    /// `owner` shows no room any more.
    func unwatch(_ owner: AnyObject) {
        guard let before = watchers.removeValue(forKey: ObjectIdentifier(owner))?.disk else { return }
        letGoIfUnseen(before)
    }

    /// A folder a status bar shows was read again: what it holds changed, and with it maybe the room on its disk, and
    /// on the disk another status bar shows if it is the same. Every disk shown is read again, at most every
    /// `readAgainGap`.
    func folderReadAgain(_ path: String) {
        let path = DiskPath(path)
        guard watchers.values.contains(where: { $0.path == path }), !folderReadWaits else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let since = lastFolderRead.map { now - $0 } ?? .infinity
        guard since < readAgainGap else {
            lastFolderRead = now
            return readAllAgain()
        }
        folderReadWaits = true
        DispatchQueue.main.asyncAfter(deadline: .now() + (readAgainGap - since)) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.folderReadWaits = false
                self.lastFolderRead = ProcessInfo.processInfo.systemUptime
                self.readAllAgain()
            }
        }
    }

    /// Something may have changed the room on every disk: what the status bars show is read again.
    func readAllAgain() {
        for disk in Set(watchers.values.map(\.disk)) { readAgain(disk) }
    }

    private func isShown(_ disk: DiskPath) -> Bool { watchers.values.contains { $0.disk == disk } }

    private func letGoIfUnseen(_ disk: DiskPath) {
        guard !isShown(disk) else { return }
        known[disk] = nil
        again.remove(disk)
    }

    private func readAgain(_ disk: DiskPath) {
        guard !reading.contains(disk) else {
            again.insert(disk)
            return
        }
        start(disk)
    }

    private func start(_ disk: DiskPath) {
        guard !reading.contains(disk) else { return }
        reading.insert(disk)
        let read = read
        Task { [weak self] in
            let bytes = await BlockingWork.run(qos: .utility) { read(disk.string) }
            self?.answered(disk, bytes)
        }
    }

    private func answered(_ disk: DiskPath, _ bytes: Int64?) {
        reading.remove(disk)
        // No status bar shows it any more: nothing is kept.
        guard isShown(disk) else { return letGoIfUnseen(disk) }
        let changed = known[disk] == nil || known[disk] != bytes
        known[disk] = .some(bytes)
        if again.remove(disk) != nil { start(disk) }
        guard changed else { return }
        for watcher in watchers.values where watcher.disk == disk { watcher.changed() }
    }
}
