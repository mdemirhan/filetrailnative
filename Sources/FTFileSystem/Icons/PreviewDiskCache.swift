// The Previews view's own cache of its pictures on disk: one small JPEG a file and size, kept by the file's identity
// and checked against its version, least recently used first out
import CoreGraphics
import Darwin
import FTFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers
import os

/// The Previews view's pictures kept on disk between visits and launches, so a folder seen before shows its pictures
/// at once (`docs/records/previews-quick-look-and-imageio.md`: 40 ms a screen read back, against 0.65 to 1.2 s from
/// ImageIO every time, after a relaunch too). The viewer's pictures are not kept here: they stay in memory only.
///
/// - **What**: a JPEG at 0.8 of each picture ImageIO made (a PNG for one with transparency), one for each file and
///   size step (`buckets`): a request is made at the step at or above it, so nearby sizes share one file, drawn
///   scaled.
/// - **Where**: `~/Library/Caches/<the app's id>/Previews/`, in 256 folders by a hash of the name, so none holds tens
///   of thousands of files. Nothing is written beside the pictures, so it serves disks and shares that can't be
///   written, and the system may empty it when space is short.
/// - **Key**: the file's volume (its UUID) and file ID, and the step: a rename or a move on the same volume keeps
///   it. Each file holds the version it was made from (the source's file ID, its modification time to the
///   nanosecond and its size), checked on every read: a file changed is made again and its entry replaced, never shown
///   stale. Its change time is not taken, as a rename, a tag or a permission changes it.
/// - **Limit**: `limit` bytes (Settings → General: 1 GB at Standard, 2 GB with More), least recently used first out:
///   a read sets an entry's modification date at most once a day, and the folders are walked and the oldest removed
///   down to 80% of the limit in the background a while after launch, after every 50 MB written once the limit may
///   be passed, and when the limit is lowered. Nothing of it runs on the main thread.
/// - **Robust**: an entry is written to a temporary file and renamed into place; one damaged, cut short or of
///   another format is a miss and is replaced. A full disk or a folder that can't be written means nothing is
///   cached for a minute, then it is tried again. Writes wait behind the pictures on screen, on a queue of their own at
///   a low priority, and are dropped rather than held once more than `pendingLimit` bytes of pictures wait.
public final class PreviewDiskCache: Sendable {
    /// The pixels on the longer side a picture is kept at. The Previews view asks in steps of 256
    /// (`ThumbnailStore.pixelSize(forPreviewSize:)`): 256 to 1024 in Grid (64 to 512 points on a Retina screen), 256
    /// to 2048 in Rows (twice the row's height). The steps up to 1024 are kept, as each is a half to two and a quarter
    /// again the pixels of the one before, which a shared file would cost in memory and decoding at every size; 1280
    /// and 1792, rows of 320 and 448 points, share 1536's and 2048's file, a third to a half more pixels.
    public static let buckets = [256, 512, 768, 1024, 1536, 2048]

    /// The step a picture `pixels` across is kept at: the first at or above it; nil above the largest, which isn't
    /// kept.
    public static func bucket(for pixels: Int) -> Int? {
        buckets.first { $0 >= pixels }
    }

    /// The share of the limit a trim leaves.
    static let trimTarget = 0.8
    /// How many bytes are written between looks at the total.
    static let checkEvery = 50 * MemoryBudget.megabyte
    /// How old a read entry may be before its date is set again: at most once a day.
    static let touchAfter: TimeInterval = 24 * 60 * 60
    /// The bytes of pictures waiting to be written at most.
    static let pendingLimit = 64 * MemoryBudget.megabyte
    /// How long nothing is written after a write failed for want of room or of permission.
    static let restAfterFailure: TimeInterval = 60
    /// The largest entry read: a picture at 2048 pixels is a few hundred kilobytes.
    static let largestEntry = 32 * MemoryBudget.megabyte
    /// How many folders the entries are spread over.
    static let folderCount = 256

    /// A file as the cache knows it: where it is (its volume and file ID) and its version.
    public struct Source: Sendable, Hashable {
        public var volume: String
        public var fileID: UInt64
        public var modifiedSeconds: Int64
        public var modifiedNanoseconds: Int64
        public var size: Int64
        /// Whether its volume is encrypted: then it is kept only where the cache is on that same volume.
        public var onEncryptedVolume: Bool
        /// The turn a sidecar gives it, an EXIF orientation 1 to 8, which its picture is made with; 0 for none. A
        /// picture kept with another turn is made again; one kept before turns were kept has none.
        public var turn: UInt8

        public init(
            volume: String, fileID: UInt64, modifiedSeconds: Int64, modifiedNanoseconds: Int64, size: Int64,
            onEncryptedVolume: Bool = false, turn: UInt8 = 0
        ) {
            self.volume = volume
            self.fileID = fileID
            self.modifiedSeconds = modifiedSeconds
            self.modifiedNanoseconds = modifiedNanoseconds
            self.size = size
            self.onEncryptedVolume = onEncryptedVolume
            self.turn = turn
        }

        /// The same file as it was then, turned the same: the same ID, modification time, size and turn.
        public func sameVersion(as other: Source) -> Bool {
            fileID == other.fileID && modifiedSeconds == other.modifiedSeconds
                && modifiedNanoseconds == other.modifiedNanoseconds && size == other.size && turn == other.turn
        }
    }

    /// A picture read back, as it was kept.
    public struct Picture: @unchecked Sendable {
        public let image: CGImage
        public let isOpaque: Bool
        public let averageColor: PictureColor?

        public init(image: CGImage, isOpaque: Bool, averageColor: PictureColor?) {
            self.image = image
            self.isOpaque = isOpaque
            self.averageColor = averageColor
        }
    }

    private struct State {
        var limit: Int
        /// What the entries took at the last walk, and what was written since; nil before the first walk.
        var knownTotal: Int?
        var writtenSinceCheck = 0
        var pendingBytes = 0
        /// Until when nothing is written, after a failure (system uptime).
        var restUntil: TimeInterval = 0
        var trimWaits = false
    }

    /// The folder the entries are in.
    public let directory: DiskPath
    private let state: OSAllocatedUnfairLock<State>
    private let queue: DispatchQueue
    private let now: @Sendable () -> TimeInterval
    /// Told on the walk's thread whether it is the main one, for a test.
    private let walked: (@Sendable (_ onMain: Bool) -> Void)?

    /// A cache in `directory` under `limit` bytes. `now` is the clock its dates are read by (a test's).
    /// `ownVolume` is the token of the volume the cache is on, found from `directory` when nil; `encrypted` says
    /// whether a file's volume is encrypted (a test's stands for one). `firstWalkAfter` is how long after it is asked
    /// the first walk waits (`walkSoon`).
    public init(
        directory: DiskPath, limit: Int, now: @escaping @Sendable () -> TimeInterval = { Date().timeIntervalSince1970 },
        walked: (@Sendable (_ onMain: Bool) -> Void)? = nil, ownVolume: String? = nil,
        encrypted: @escaping @Sendable (Source) -> Bool = { $0.onEncryptedVolume }, firstWalkAfter: TimeInterval = 20
    ) {
        self.firstWalkAfter = firstWalkAfter
        self.directory = directory
        state = OSAllocatedUnfairLock(initialState: State(limit: limit))
        queue = DispatchQueue(label: "filetrail.previews.disk", qos: .utility)
        self.now = now
        self.walked = walked
        self.encrypted = encrypted
        givenVolume = ownVolume
    }

    private let encrypted: @Sendable (Source) -> Bool
    private let givenVolume: String?
    private let firstWalkAfter: TimeInterval

    /// The first walk of the entries, at launch: `firstWalkAfter` seconds on, once the first window's pictures are in,
    /// whatever the limit (a limit set before then waits for it too).
    public func walkSoon() {
        trimSoon(after: firstWalkAfter)
    }

    /// The volume the cache is on: of its folder, or of the nearest folder above it while it isn't made yet.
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

    /// Whether pictures of `source` are kept: not those of an encrypted volume other than the cache's own (an
    /// encrypted external disk, an encrypted disk image), whose pictures would otherwise stay readable on this one
    /// after it is ejected. Unencrypted volumes and shares are kept.
    public func keeps(_ source: Source) -> Bool {
        !encrypted(source) || source.volume == ownVolume
    }

    /// The bytes it keeps at most: lowered, it is trimmed to it in the background.
    public var limit: Int {
        get { state.withLock { $0.limit } }
        set {
            let over = state.withLock { state -> Bool? in
                state.limit = newValue
                // Not walked yet, what it holds isn't known: it is walked as at launch, once the first pictures are in.
                guard let known = state.knownTotal else { return nil }
                return known + state.writtenSinceCheck > newValue
            }
            switch over {
            case true?: trimSoon(after: 0)
            case nil: walkSoon()
            case false?: break
            }
        }
    }

    // MARK: The file's identity

    /// The file at `path` (its links followed) as the cache knows it; nil when it can't be read.
    public static func source(ofPath path: String) -> Source? {
        var info = stat()
        guard stat(path, &info) == 0, info.st_mode & S_IFMT == S_IFREG, let volume = VolumeTokens.volume(ofPath: path)
        else { return nil }
        return Source(
            volume: volume.token, fileID: UInt64(info.st_ino), modifiedSeconds: Int64(info.st_mtimespec.tv_sec),
            modifiedNanoseconds: Int64(info.st_mtimespec.tv_nsec), size: Int64(info.st_size),
            onEncryptedVolume: volume.encrypted)
    }

    /// Where the entry of `source` at `bucket` is kept.
    func entryPath(_ source: Source, bucket: Int) -> String {
        let name = "\(source.volume)-\(String(source.fileID, radix: 16))-\(bucket)"
        return directory.appending(Self.folderName(of: name)).appending(name).string
    }

    /// One of 256 folders, by a hash of the name.
    static func folderName(of name: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in name.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100_0000_01b3
        }
        let folder = Int(hash >> 56) % folderCount
        return String(format: "%02x", folder)
    }

    // MARK: Reading

    /// The picture kept of `source` at `bucket`, when it was made from the file as it is; nil otherwise, and for an
    /// entry damaged or cut short, which the next write replaces. Blocks while it reads: called off the main thread.
    public func read(_ source: Source, bucket: Int) -> Picture? {
        guard keeps(source) else { return nil }
        let path = entryPath(source, bucket: bucket)
        let descriptor = open(path, O_RDONLY | O_CLOEXEC)
        guard descriptor >= 0 else { return nil }
        defer { close(descriptor) }
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_size >= EntryHeader.size, info.st_size <= Self.largestEntry
        else { return nil }
        let length = Int(info.st_size)
        var data = Data(count: length)
        let got = data.withUnsafeMutableBytes { buffer -> Int in
            var done = 0
            while done < length {
                let count = Darwin.read(descriptor, buffer.baseAddress! + done, length - done)
                if count <= 0 { break }
                done += count
            }
            return done
        }
        guard got == length, let header = EntryHeader(data), header.bucket == bucket,
            header.source.sameVersion(as: source), header.payload == length - EntryHeader.size
        else { return nil }
        let payload = data.subdata(in: EntryHeader.size..<length) as CFData
        guard
            let imageSource = CGImageSourceCreateWithData(payload, [kCGImageSourceShouldCache: false] as CFDictionary),
            let image = CGImageSourceCreateImageAtIndex(
                imageSource, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary),
            image.width > 0, image.height > 0
        else { return nil }
        let used = TimeInterval(info.st_mtimespec.tv_sec)
        if now() - used > Self.touchAfter { queue.async { _ = utimes(path, nil) } }
        return Picture(image: image, isOpaque: header.isOpaque, averageColor: header.color)
    }

    // MARK: Writing

    /// Keeps `picture` of `source` (the file at `path`, as it was before it was read) at `bucket`, on the cache's own
    /// queue behind everything on screen. Not kept when the file changed since, when too many wait to be written, or
    /// for a while after a write failed.
    public func write(_ picture: Picture, of source: Source, path: String, bucket: Int) {
        guard keeps(source) else { return }
        let bytes = picture.image.bytesPerRow * picture.image.height
        let uptime = ProcessInfo.processInfo.systemUptime
        let admitted = state.withLock { state -> Bool in
            guard uptime >= state.restUntil, state.pendingBytes + bytes <= Self.pendingLimit else { return false }
            state.pendingBytes += bytes
            return true
        }
        guard admitted else { return }
        queue.async {
            defer { self.state.withLock { $0.pendingBytes -= bytes } }
            self.store(picture, of: source, path: path, bucket: bucket)
        }
    }

    private func store(_ picture: Picture, of source: Source, path: String, bucket: Int) {
        // Changed while it was read, the picture may be of either version: it isn't kept. The turn is the sidecar's,
        // not the file's, so the file is checked as it is with the turn it was made with.
        guard var current = Self.source(ofPath: path), current.volume == source.volume else { return }
        current.turn = source.turn
        guard current.sameVersion(as: source), let payload = Self.encoded(picture) else { return }
        var entry = EntryHeader(source: source, bucket: bucket, picture: picture, payload: payload.count).data
        entry.append(payload)
        let destination = entryPath(source, bucket: bucket)
        guard put(entry, at: destination) else { return }
        let written = entry.count
        let walk = state.withLock { state -> Bool in
            state.writtenSinceCheck += written
            guard state.writtenSinceCheck >= Self.checkEvery else { return false }
            if let known = state.knownTotal, known + state.writtenSinceCheck <= state.limit {
                state.knownTotal = known + state.writtenSinceCheck
                state.writtenSinceCheck = 0
                return false
            }
            return true
        }
        if walk { trimNow() }
    }

    /// The picture as a JPEG at 0.8, or a PNG where it has transparency, which a JPEG would lose.
    static func encoded(_ picture: Picture) -> Data? {
        let data = NSMutableData()
        let type = picture.isOpaque ? UTType.jpeg : UTType.png
        guard let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else {
            return nil
        }
        let options: [CFString: Any] = picture.isOpaque ? [kCGImageDestinationLossyCompressionQuality: 0.8] : [:]
        CGImageDestinationAddImage(destination, picture.image, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    /// Writes `entry` to a temporary file beside `destination` and renames it into place; false when it couldn't be,
    /// after which nothing is written for a while if the disk is full or the folder can't be written.
    private func put(_ entry: Data, at destination: String) -> Bool {
        let folder = NodePath.dirname(destination)
        let temporary = NodePath.join(folder, ".tmp-\(UUID().uuidString)")
        var descriptor = open(temporary, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o644)
        if descriptor < 0, errno == ENOENT {
            try? FileManager.default.createDirectory(
                at: DiskPath(folder).url(isDirectory: true), withIntermediateDirectories: true)
            descriptor = open(temporary, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o644)
        }
        guard descriptor >= 0 else {
            failed(errno)
            return false
        }
        let written = entry.withUnsafeBytes { buffer -> Int in
            var done = 0
            while done < buffer.count {
                let count = Darwin.write(descriptor, buffer.baseAddress! + done, buffer.count - done)
                if count <= 0 { return count < 0 ? -1 : done }
                done += count
            }
            return done
        }
        let error = errno
        close(descriptor)
        guard written == entry.count, rename(temporary, destination) == 0 else {
            let renameError = errno
            unlink(temporary)
            failed(written == entry.count ? renameError : error)
            return false
        }
        return true
    }

    /// A write that failed for want of room or of permission rests the writes for a while; any other fails alone.
    private func failed(_ error: Int32) {
        guard [ENOSPC, EDQUOT, EACCES, EPERM, EROFS, ENOENT, ENOTDIR].contains(error) else { return }
        let until = ProcessInfo.processInfo.systemUptime + Self.restAfterFailure
        state.withLock { $0.restUntil = until }
    }

    // MARK: Trimming

    /// Walks the entries `delay` seconds from now on the cache's queue, and trims them if they pass the limit.
    public func trimSoon(after delay: TimeInterval) {
        let wanted = state.withLock { state -> Bool in
            guard !state.trimWaits else { return false }
            state.trimWaits = true
            return true
        }
        guard wanted else { return }
        let walk: @Sendable () -> Void = {
            self.state.withLock { $0.trimWaits = false }
            self.trimNow()
        }
        if delay > 0 { queue.asyncAfter(deadline: .now() + delay, execute: walk) } else { queue.async(execute: walk) }
    }

    /// Waits until the writes and trims asked for so far are done: for a test.
    public func waitForWork() {
        queue.sync {}
    }

    /// What a walk found: the bytes the entries took, and how many were removed.
    public struct Walk: Sendable, Equatable {
        public var bytes: Int
        public var removed: Int
    }

    /// Walks every entry; when they take more than the limit, removes the least recently used down to 80% of it.
    /// Temporary files left by a write that never ended (the app stopped part way) go once an hour old. Never on the
    /// main thread: it reads every folder of the cache.
    @discardableResult
    public func trimNow() -> Walk {
        walked?(Thread.isMainThread)
        guard !Thread.isMainThread else { return Walk(bytes: 0, removed: 0) }
        struct Entry {
            var path: String
            var bytes: Int
            var used: Int
        }
        var entries: [Entry] = []
        var total = 0
        let oldTemporary = Int(now() - 60 * 60)
        for index in 0..<Self.folderCount {
            let folderPath = directory.appending(String(format: "%02x", index)).string
            guard let listing = opendir(folderPath) else { continue }
            let folder = dirfd(listing)
            while let item = readdir(listing) {
                let name = withUnsafeBytes(of: item.pointee.d_name) { bytes in
                    String(decoding: bytes.prefix(Int(item.pointee.d_namlen)), as: UTF8.self)
                }
                guard name != ".", name != ".." else { continue }
                var info = stat()
                guard fstatat(folder, name, &info, AT_SYMLINK_NOFOLLOW) == 0, info.st_mode & S_IFMT == S_IFREG else {
                    continue
                }
                let used = Int(info.st_mtimespec.tv_sec)
                if name.hasPrefix(".tmp-") {
                    if used < oldTemporary { unlinkat(folder, name, 0) }
                    continue
                }
                let bytes = Int(info.st_blocks) * 512
                total += bytes
                entries.append(Entry(path: NodePath.join(folderPath, name), bytes: bytes, used: used))
            }
            closedir(listing)
        }
        let limit = self.limit
        var removed = 0
        if total > limit {
            let target = Int(Double(limit) * Self.trimTarget)
            entries.sort { $0.used < $1.used }
            for entry in entries {
                guard total > target else { break }
                if unlink(entry.path) == 0 {
                    total -= entry.bytes
                    removed += 1
                }
            }
        }
        let kept = total
        state.withLock {
            $0.knownTotal = kept
            $0.writtenSinceCheck = 0
        }
        return Walk(bytes: kept, removed: removed)
    }
}

/// The 56 bytes an entry starts with: what it is, the version of the file it was made from, and what the view needs
/// of the picture, then the picture's own bytes.
struct EntryHeader {
    static let size = 56
    static let magic: UInt32 = 0x5650_5446  // "FTPV"
    static let format: UInt16 = 1

    var source: PreviewDiskCache.Source
    var bucket: Int
    var isOpaque: Bool
    var color: PictureColor?
    var payload: Int

    init(source: PreviewDiskCache.Source, bucket: Int, picture: PreviewDiskCache.Picture, payload: Int) {
        self.source = source
        self.bucket = bucket
        isOpaque = picture.isOpaque
        color = picture.averageColor
        self.payload = payload
    }

    /// The header at the start of `data`; nil when it isn't one of this format.
    init?(_ data: Data) {
        guard data.count >= Self.size else { return nil }
        func value<T: FixedWidthInteger>(_ type: T.Type, at offset: Int) -> T {
            data.withUnsafeBytes { T(littleEndian: $0.loadUnaligned(fromByteOffset: offset, as: T.self)) }
        }
        guard value(UInt32.self, at: 0) == Self.magic, value(UInt16.self, at: 4) == Self.format else { return nil }
        let flags = value(UInt16.self, at: 6)
        bucket = Int(value(UInt32.self, at: 8))
        source = PreviewDiskCache.Source(
            volume: "", fileID: value(UInt64.self, at: 12), modifiedSeconds: value(Int64.self, at: 20),
            modifiedNanoseconds: value(Int64.self, at: 28), size: value(Int64.self, at: 36),
            turn: value(UInt8.self, at: 47))
        isOpaque = flags & 1 != 0
        color =
            flags & 2 != 0
            ? PictureColor(
                red: value(UInt8.self, at: 44), green: value(UInt8.self, at: 45), blue: value(UInt8.self, at: 46))
            : nil
        let payload = value(UInt64.self, at: 48)
        guard payload <= UInt64(Int.max) else { return nil }
        self.payload = Int(payload)
    }

    var data: Data {
        var data = Data(capacity: Self.size)
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        append(Self.magic)
        append(Self.format)
        append(UInt16((isOpaque ? 1 : 0) | (color != nil ? 2 : 0)))
        append(UInt32(bucket))
        append(source.fileID)
        append(source.modifiedSeconds)
        append(source.modifiedNanoseconds)
        append(source.size)
        append(color?.red ?? 0)
        append(color?.green ?? 0)
        append(color?.blue ?? 0)
        append(source.turn)
        append(UInt64(payload))
        return data
    }
}

/// Each volume's name in the cache's keys: its UUID, or for one without (some shares), what it was mounted from and
/// its file system; and whether it is encrypted. Asked once a minute for each mount: a file's own look costs a
/// `statfs`.
enum VolumeTokens {
    /// A volume's name in the keys, and whether it is encrypted.
    struct Volume: Sendable {
        var token: String
        var encrypted: Bool
    }

    private struct Known {
        var volume: Volume
        var asked: TimeInterval
    }

    private static let known = OSAllocatedUnfairLock(initialState: [String: Known]())
    private static let freshFor: TimeInterval = 60

    static func token(ofPath path: String) -> String? { volume(ofPath: path)?.token }

    static func volume(ofPath path: String) -> Volume? {
        var info = statfs()
        guard statfs(path, &info) == 0 else { return nil }
        let from = withUnsafeBytes(of: info.f_mntfromname) {
            String(cString: $0.bindMemory(to: CChar.self).baseAddress!)
        }
        let on = withUnsafeBytes(of: info.f_mntonname) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
        let system = withUnsafeBytes(of: info.f_fstypename) {
            String(cString: $0.bindMemory(to: CChar.self).baseAddress!)
        }
        let mount = "\(info.f_fsid.val.0):\(info.f_fsid.val.1)|\(from)|\(on)"
        let now = ProcessInfo.processInfo.systemUptime
        if let found = known.withLock({ $0[mount] }), now - found.asked < freshFor { return found.volume }
        let values = try? DiskPath(on).url(isDirectory: true).resourceValues(forKeys: [
            .volumeUUIDStringKey, .volumeIsEncryptedKey,
        ])
        let volume = Volume(
            token: values?.volumeUUIDString ?? "m\(fnv("\(system)|\(from)"))",
            encrypted: values?.volumeIsEncrypted ?? false)
        known.withLock { $0[mount] = Known(volume: volume, asked: now) }
        return volume
    }

    private static func fnv(_ text: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100_0000_01b3
        }
        return String(hash, radix: 16)
    }
}
