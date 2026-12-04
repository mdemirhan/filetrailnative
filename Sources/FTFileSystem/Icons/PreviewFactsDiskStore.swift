// The facts of a folder's pictures kept on disk between launches: each folder's in one small file, beside the
// Previews view's pictures
import FTFoundation
import Foundation
import os

/// The facts read of pictures and PDFs (`PreviewFacts`: their shape, exposure, pages and date taken) kept on disk, so a
/// folder seen in an earlier launch has its shapes at once: Rows lays it out once, before any header is read again.
///
/// - **Where**: `directory`, beside the Previews view's pictures: one file for each folder, named by a hash of the
///   folder's path, which the file holds too (another folder of the same hash is a miss).
/// - **What**: each file's name, its modification time and size as the folder read gave them, and what was found of
///   it: facts, or none. A file in iCloud only isn't kept, as it is read again once it may have come.
/// - **Checked**: a file whose time or size differs from what was kept is a miss, and read again.
/// - **Encrypted volumes**: nothing is kept for a folder on an encrypted volume other than the cache's own, as the
///   Previews view's pictures aren't (`PreviewDiskCache.keeps`).
/// - **Limit**: `limit` folders; the least recently written or read first out, in the background, a while after launch
///   and after every few hundred folders written. A folder read sets its file's date at most once a day.
/// - **Robust**: a file is written to a temporary one and renamed into place; one that can't be read is a miss. Writes
///   wait until the facts stop coming for a second, or 30 seconds at most while a large folder is read, so a folder's
///   facts go in together, on a queue of their own at a low priority; what waits is written at quit too. A temporary
///   file a crash left is removed by the next trim.
public final class PreviewFactsDiskStore: Sendable {
    /// A file as the folder read gave it.
    public struct Stamp: Hashable, Sendable {
        public var modifiedMs: Int64?
        public var sizeBytes: Int64?
        /// The file's sidecars' stamp (`PreviewFacts.sidecarsStamp`); 0 for none.
        public var sidecars: UInt64

        public init(modifiedMs: Int64?, sizeBytes: Int64?, sidecars: UInt64 = 0) {
            self.modifiedMs = modifiedMs
            self.sizeBytes = sizeBytes
            self.sidecars = sidecars
        }
    }

    /// What is kept of a file.
    public struct Kept: Sendable, Hashable {
        public var stamp: Stamp
        public var found: PreviewFacts.Found

        public init(stamp: Stamp, found: PreviewFacts.Found) {
            self.stamp = stamp
            self.found = found
        }
    }

    /// The folder's file as written.
    private struct Folder: Codable {
        var version: Int
        var path: String
        var files: [String: File]
    }

    private struct File: Codable {
        var modified: Int64?
        var size: Int64?
        var width: Double?
        var height: Double?
        var exposure: String?
        var pages: Int?
        var taken: Int64?
        var sidecars: UInt64?
        var rating: Int8?
        var turn: UInt8?

        init(_ kept: Kept) {
            modified = kept.stamp.modifiedMs
            size = kept.stamp.sizeBytes
            sidecars = kept.stamp.sidecars == 0 ? nil : kept.stamp.sidecars
            if case .facts(let facts) = kept.found {
                width = facts.width
                height = facts.height
                exposure = facts.exposure
                pages = facts.pages
                taken = facts.dateTakenMs
                rating = facts.rating?.byte
                turn = facts.sidecarTurn
            }
        }

        var kept: Kept {
            let found: PreviewFacts.Found =
                if let width, let height {
                    .facts(
                        PreviewFacts(
                            width: width, height: height, exposure: exposure, pages: pages, dateTakenMs: taken,
                            rating: rating.flatMap(XMPRating.init(byte:)),
                            sidecarTurn: turn.flatMap { (1...8).contains($0) ? $0 : nil }))
                } else {
                    .none
                }
            return Kept(stamp: Stamp(modifiedMs: modified, sizeBytes: size, sidecars: sidecars ?? 0), found: found)
        }
    }

    /// 2: the rating and the sidecar's turn, and the sidecars' stamp; a folder kept by 1 is read again once.
    /// 3: a camera's own rating of 0 no longer unrates a picture (`XMPSummary`): the ratings kept by 2 are read again.
    static let formatVersion = 3
    /// How long writes wait after the last fact came, so a folder's facts go in together, and how long at most while
    /// they keep coming.
    let writeAfter: TimeInterval
    let writeWithin: TimeInterval
    /// How old a file read may be before its date is set again: at most once a day.
    static let touchAfter: TimeInterval = 24 * 60 * 60
    /// The share of the limit a trim leaves.
    static let trimTarget = 0.8
    /// How many folders are written between looks at the count.
    static let checkEvery = 200

    private struct State {
        var limit: Int
        /// The facts waiting to be written, by folder, then by file name.
        var pending: [String: [String: Kept]] = [:]
        /// Those being written now, which a load in the meantime finds as it would the file written.
        var writing: [String: [String: Kept]] = [:]
        var writeWaits = false
        /// When the first and the last of the facts waiting came (system uptime).
        var firstPending: TimeInterval = 0
        var lastPending: TimeInterval = 0
        var writtenSinceCheck = 0
        var trimWaits = false
    }

    public let directory: DiskPath
    private let state: OSAllocatedUnfairLock<State>
    private let queue: DispatchQueue
    private let now: @Sendable () -> TimeInterval
    private let givenVolume: String?
    private let encrypted: (@Sendable (String) -> Bool)?
    private let firstWalkAfter: TimeInterval

    /// A store in `directory` of `limit` folders at most. `now` is the clock its dates are read by; `ownVolume` the
    /// token of the volume it is on (found from `directory` when nil); `encrypted` says whether a folder's volume is
    /// encrypted (a test's stands for one); `firstWalkAfter` how long after `walkSoon` the first trim waits.
    public init(
        directory: DiskPath, limit: Int = 20_000,
        now: @escaping @Sendable () -> TimeInterval = { Date().timeIntervalSince1970 }, ownVolume: String? = nil,
        encrypted: (@Sendable (String) -> Bool)? = nil, firstWalkAfter: TimeInterval = 30,
        writeAfter: TimeInterval = 1, writeWithin: TimeInterval = 30
    ) {
        self.writeAfter = writeAfter
        self.writeWithin = writeWithin
        self.directory = directory
        state = OSAllocatedUnfairLock(initialState: State(limit: limit))
        queue = DispatchQueue(label: "filetrail.previews.facts", qos: .utility)
        self.now = now
        givenVolume = ownVolume
        self.encrypted = encrypted
        self.firstWalkAfter = firstWalkAfter
    }

    /// The folders kept at most.
    public var limit: Int {
        get { state.withLock { $0.limit } }
        set { state.withLock { $0.limit = newValue } }
    }

    // MARK: Reading

    /// What is kept of the folder's files, by name; nothing for a folder not kept or not seen. Reads a file: off the
    /// main thread.
    public func load(folder: String) -> [String: Kept] {
        guard keeps(folder: folder) else { return [:] }
        let file = filePath(folder: folder)
        var kept: [String: Kept] = [:]
        if let data = try? Data(contentsOf: file.url(isDirectory: false)),
            let stored = try? PropertyListDecoder().decode(Folder.self, from: data),
            stored.version == Self.formatVersion, stored.path == folder
        {
            touch(file)
            kept.reserveCapacity(stored.files.count)
            for (name, file) in stored.files { kept[name] = file.kept }
        }
        // Written since, not yet on disk, or being written: the newer, those waiting the newest.
        let (writing, pending) = state.withLock { ($0.writing[folder] ?? [:], $0.pending[folder] ?? [:]) }
        for (name, file) in writing { kept[name] = file }
        for (name, file) in pending { kept[name] = file }
        return kept
    }

    // MARK: Writing

    /// Keeps what was found of a file of `folder`, a moment later with the rest of what was found then. A file in
    /// iCloud only is passed over, and so are facts for now, read while a sidecar was.
    public func record(folder: String, name: String, _ kept: Kept) {
        switch kept.found {
        case .inCloudOnly, .forNow: return
        case .facts, .none: break
        }
        let uptime = ProcessInfo.processInfo.systemUptime
        let start = state.withLock { state -> Bool in
            state.pending[folder, default: [:]][name] = kept
            state.lastPending = uptime
            guard !state.writeWaits else { return false }
            state.writeWaits = true
            state.firstPending = uptime
            return true
        }
        guard start else { return }
        writeOnceQuiet(after: writeAfter)
    }

    /// Writes what waits once nothing has come for `writeAfter`, or `writeWithin` after the first came.
    private func writeOnceQuiet(after delay: TimeInterval) {
        queue.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            let now = ProcessInfo.processInfo.systemUptime
            let wait = state.withLock { state -> TimeInterval in
                let quiet = state.lastPending + writeAfter - now
                let latest = state.firstPending + writeWithin - now
                return min(quiet, latest)
            }
            if wait > 0.001 { writeOnceQuiet(after: wait) } else { writePending() }
        }
    }

    /// Writes what waits now, on the calling thread: for a test, and at quit.
    public func flush() {
        queue.sync { writePending() }
    }

    private func writePending() {
        let pending = state.withLock { state -> [String: [String: Kept]] in
            state.writeWaits = false
            state.writing = state.pending
            defer { state.pending = [:] }
            return state.pending
        }
        guard !pending.isEmpty else { return }
        for (folder, files) in pending where keeps(folder: folder) {
            write(folder: folder, files: files)
        }
        state.withLock { $0.writing = [:] }
        let trim = state.withLock { state -> Bool in
            state.writtenSinceCheck += pending.count
            guard state.writtenSinceCheck >= Self.checkEvery else { return false }
            state.writtenSinceCheck = 0
            return true
        }
        if trim { trimNow() }
    }

    private func write(folder: String, files: [String: Kept]) {
        let file = filePath(folder: folder)
        var stored =
            (try? Data(contentsOf: file.url(isDirectory: false))).flatMap {
                try? PropertyListDecoder().decode(Folder.self, from: $0)
            }
            .flatMap { $0.version == Self.formatVersion && $0.path == folder ? $0 : nil }
            ?? Folder(version: Self.formatVersion, path: folder, files: [:])
        for (name, kept) in files { stored.files[name] = File(kept) }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        guard let data = try? encoder.encode(stored) else { return }
        let bucket = file.parent
        try? FileManager.default.createDirectory(at: bucket.url(isDirectory: true), withIntermediateDirectories: true)
        let temporary = bucket.appending(".\(file.name).\(UUID().uuidString)")
        guard (try? data.write(to: temporary.url(isDirectory: false))) != nil else { return }
        if rename(temporary.string, file.string) != 0 { try? FileManager.default.removeItem(atPath: temporary.string) }
    }

    // MARK: Which folders

    /// Whether a folder's facts are kept: not those of an encrypted volume other than the store's own, whose facts
    /// would otherwise stay readable on this one after it is ejected. Asked each time a folder is read or written, as
    /// the volume at a path can change (another disk of the same name, a volume encrypted while mounted).
    func keeps(folder: String) -> Bool {
        if let encrypted { return !encrypted(folder) || folderVolume(folder) == ownVolume }
        guard let volume = VolumeTokens.volume(ofPath: folder) else { return false }
        return !volume.encrypted || volume.token == ownVolume
    }

    private func folderVolume(_ folder: String) -> String? { VolumeTokens.token(ofPath: folder) }

    private var ownVolume: String? {
        if let givenVolume { return givenVolume }
        var folder = directory
        while true {
            if let token = VolumeTokens.token(ofPath: folder.string) { return token }
            let parent = folder.parent
            guard parent != folder else { return nil }
            folder = parent
        }
    }

    // MARK: Files

    /// The folder's file: in one of 256 folders by its hash, so none holds tens of thousands.
    func filePath(folder: String) -> DiskPath {
        let hash = Self.hash(folder)
        return directory.appending(String(format: "%02x", hash & 0xff))
            .appending(String(format: "%016llx", hash) + ".facts")
    }

    func fileURL(folder: String) -> URL { filePath(folder: folder).url(isDirectory: false) }

    static func hash(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100_0000_01b3
        }
        return hash
    }

    /// Sets a file read's date, at most once a day, so the folders read often are the last to go.
    private func touch(_ file: DiskPath) {
        let at = now()
        guard
            let modified = (try? FileManager.default.attributesOfItem(atPath: file.string))?[.modificationDate]
                as? Date,
            at - modified.timeIntervalSince1970 > Self.touchAfter
        else { return }
        try? FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: at)], ofItemAtPath: file.string)
    }

    // MARK: Trimming

    /// The first trim, at launch, a while on.
    public func walkSoon() {
        let start = state.withLock { state -> Bool in
            guard !state.trimWaits else { return false }
            state.trimWaits = true
            return true
        }
        guard start else { return }
        queue.asyncAfter(deadline: .now() + firstWalkAfter) { [weak self] in
            guard let self else { return }
            state.withLock { $0.trimWaits = false }
            trimNow()
        }
    }

    /// Removes the least recently written or read folders past `limit`, down to `trimTarget` of it: on the store's
    /// queue.
    func trimNow() {
        let limit = self.limit
        let keys: [URLResourceKey] = [.contentModificationDateKey, .isRegularFileKey]
        guard
            let walk = FileManager.default.enumerator(
                at: directory.url(isDirectory: true), includingPropertiesForKeys: keys, options: [])
        else { return }
        var files: [(url: URL, date: TimeInterval)] = []
        let stale = now() - 60 * 60
        for case let url as URL in walk {
            let date = (try? url.resourceValues(forKeys: Set(keys)))?.contentModificationDate?.timeIntervalSince1970
            if url.pathExtension == "facts" {
                files.append((url, date ?? 0))
            } else if url.lastPathComponent.hasPrefix("."), url.lastPathComponent.contains(".facts."),
                (date ?? 0) < stale
            {
                // A temporary file a crash left mid-write.
                try? FileManager.default.removeItem(at: url)
            }
        }
        guard files.count > limit else { return }
        files.sort { $0.date < $1.date }
        let keep = Int(Double(limit) * Self.trimTarget)
        for file in files.prefix(files.count - keep) { try? FileManager.default.removeItem(at: file.url) }
    }
}
