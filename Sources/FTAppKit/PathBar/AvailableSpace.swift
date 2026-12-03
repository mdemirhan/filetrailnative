// The room left on the disks the status bars show
import AppKit
import FTFileSystem
import FTFoundation

/// The room left on the disk of each path a status bar shows, for every window. It is the file system's own count of
/// free blocks (`statfs`, a few microseconds), not the space macOS could also clear (snapshots, caches), which takes a
/// system service some milliseconds to work out.
///
/// It is read off the main thread, as a network disk can take its time or stop answering, and at most once at a time
/// for a path: a read that never ends keeps one thread, not one each time it is asked. macOS says nothing when free
/// space changes, so it is read again when something may have changed it: the folder on screen read again (at most
/// every `readAgainGap`), the app's own writes ending, and the app coming to the front. No timer reads it (the owner,
/// 2026-12-03): a change made elsewhere on the disk while the app is in front shows at the next of those.
@MainActor
final class AvailableSpace {
    static let shared = AvailableSpace()

    /// How the room left is read (tests put their own).
    var read: @Sendable (String) -> Int64? = { VolumeInfo.sizes(atPath: $0).availableBytes }
    /// The least time between two reads for a folder read again.
    var readAgainGap = 2.0

    /// What was read of each path a status bar shows; let go of once none shows it.
    private var known: [String: Int64?] = [:]
    private var reading: Set<String> = []
    /// Paths to read again once the read under way ends.
    private var again: Set<String> = []
    /// Each status bar showing a path, and what it does when that path's room is read.
    private var watchers: [ObjectIdentifier: (path: String, changed: () -> Void)] = [:]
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

    /// The room left on `path`'s disk, as last read; nil until a read answers, or when it can't be told. Asks for a
    /// read the first time.
    func bytes(for path: String) -> Int64? {
        if known[path] == nil { start(path) }
        return known[path] ?? nil
    }

    /// `owner` shows `path`'s room, and is told each time it is read. A path it comes to again (another folder opened,
    /// then this one) is read again, as what was read then may be old.
    func watch(_ owner: AnyObject, path: String, changed: @escaping () -> Void) {
        let id = ObjectIdentifier(owner)
        let before = watchers[id]?.path
        watchers[id] = (path, changed)
        guard before != path else { return }
        if let before { letGoIfUnseen(before) }
        if known[path] != nil { readAgain(path) }
    }

    /// `owner` shows no room any more.
    func unwatch(_ owner: AnyObject) {
        guard let before = watchers.removeValue(forKey: ObjectIdentifier(owner))?.path else { return }
        letGoIfUnseen(before)
    }

    /// A folder a status bar shows was read again: what it holds changed, and with it maybe the room on its disk, and
    /// on the disk another status bar shows if it is the same. Every path shown is read again, at most every
    /// `readAgainGap`.
    func folderReadAgain(_ path: String) {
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
        for path in Set(watchers.values.map(\.path)) { readAgain(path) }
    }

    private func isShown(_ path: String) -> Bool { watchers.values.contains { $0.path == path } }

    private func letGoIfUnseen(_ path: String) {
        guard !isShown(path) else { return }
        known[path] = nil
        again.remove(path)
    }

    private func readAgain(_ path: String) {
        guard !reading.contains(path) else {
            again.insert(path)
            return
        }
        start(path)
    }

    private func start(_ path: String) {
        guard !reading.contains(path) else { return }
        reading.insert(path)
        let read = read
        Task { [weak self] in
            let bytes = await BlockingWork.run(qos: .utility) { read(path) }
            self?.answered(path, bytes)
        }
    }

    private func answered(_ path: String, _ bytes: Int64?) {
        reading.remove(path)
        // No status bar shows it any more: nothing is kept.
        guard isShown(path) else { return letGoIfUnseen(path) }
        let changed = known[path] == nil || known[path] != bytes
        known[path] = .some(bytes)
        if again.remove(path) != nil { start(path) }
        guard changed else { return }
        for watcher in watchers.values where watcher.path == path { watcher.changed() }
    }
}
