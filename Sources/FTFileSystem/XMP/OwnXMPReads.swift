// A picture's own XMP, read from its header once while the file is unchanged, a RAW one picture of a disk at a time
import FTFoundation
import Foundation
import ImageIO
import os

/// A picture's own XMP, for the views that find it from the picture alone (`XMPLookup`): kept by the picture's path
/// while its file is unchanged, and a RAW's read one RAW of a disk at a time.
///
/// For a RAW, ImageIO has macOS's RAW decoder set the picture up to answer, and File Trail crashed in it with three such
/// reads at once, the Icons view asking for the turn of every RAW on screen side by side, each several times. Kept, a
/// picture is read once, and later asks cost a `stat`. By disk, a disk that stopped answering holds back only its own
/// RAWs, which a read of it would hold anyway. Other pictures don't go through the RAW decoder and aren't held back.
final class OwnXMPReads: Sendable {
    /// What a picture's file is, as `stat` gives it: a change in any of it reads the picture again.
    struct Stamp: Hashable, Sendable {
        var device: UInt64
        var inode: UInt64
        var modifiedSeconds: Int
        var modifiedNanoseconds: Int
        var size: Int64

        init(device: UInt64, inode: UInt64 = 0, modifiedSeconds: Int = 0, modifiedNanoseconds: Int = 0, size: Int64 = 0)
        {
            self.device = device
            self.inode = inode
            self.modifiedSeconds = modifiedSeconds
            self.modifiedNanoseconds = modifiedNanoseconds
            self.size = size
        }

        init(_ info: stat) {
            self.init(
                device: UInt64(UInt32(bitPattern: info.st_dev)), inode: UInt64(info.st_ino),
                modifiedSeconds: info.st_mtimespec.tv_sec, modifiedNanoseconds: info.st_mtimespec.tv_nsec,
                size: Int64(info.st_size))
        }
    }

    /// What a read of a picture's header found.
    enum Read: Sendable {
        /// What its own XMP says; nil for none, which is kept as well.
        case fields(XMPFields?)
        /// The file couldn't be opened: nothing is kept, so it is read again when next asked.
        case unreadable
    }

    /// The one the app reads through.
    static let shared = OwnXMPReads()

    /// The most pictures kept: the first quarter kept is let go past it. A picture's XMP is a few hundred bytes.
    let limit: Int
    private let read: @Sendable (String) -> Read

    private struct Kept {
        var byPath: [DiskPath: (stamp: Stamp, fields: XMPFields?)] = [:]
        /// The paths in the order they were first kept.
        var order: [DiskPath] = []
    }

    private let kept = OSAllocatedUnfairLock(initialState: Kept())
    /// A lock for each disk read from, by its device number, held while one of its RAWs is read.
    private let disks = OSAllocatedUnfairLock(initialState: [UInt64: NSLock]())

    init(limit: Int = 10_000, read: @escaping @Sendable (String) -> Read = OwnXMPReads.header) {
        self.limit = max(limit, 1)
        self.read = read
    }

    /// The own XMP of the picture at `path`; nil where it has none, can't be read, or is in iCloud only (reading it
    /// would download it). Reads the file the first time, and again once it changes: off the main thread.
    func fields(ofPicture path: String) -> XMPFields? {
        var info = stat()
        guard stat(path, &info) == 0, info.st_flags & UInt32(SF_DATALESS) == 0 else { return nil }
        return fields(path, stamp: Stamp(info))
    }

    /// The own XMP of the picture at `path`, whose file is as `stamp` says: kept, or read, a RAW on its disk's lock.
    func fields(_ path: String, stamp: Stamp) -> XMPFields? {
        // By the path's bytes: two spellings of one name are two pictures on a disk that keeps both.
        let key = DiskPath(path)
        if let known = known(key, stamp: stamp) { return known }
        // Another picture is read at once: two asking for one at the same moment may both read it, which is harmless.
        guard PicturePreviewRenderer.isRaw(extension: String(NodePath.extname(path).dropFirst())) else {
            return readAndKeep(path, key: key, stamp: stamp)
        }
        let disk = lock(forDisk: stamp.device)
        disk.lock()
        defer { disk.unlock() }
        // Read by another while this one waited its turn.
        if let known = known(key, stamp: stamp) { return known }
        return readAndKeep(path, key: key, stamp: stamp)
    }

    /// Every property of the picture's own XMP, read now, not kept: for the develop settings in a DNG, which only Use
    /// Saved Edits asks for, as its RAW is rendered. A RAW is read on its disk's lock, as `fields` reads it; nil where
    /// it has none, can't be read, or is in iCloud only.
    func properties(ofPicture path: String) -> [XMPProperty]? {
        var info = stat()
        guard stat(path, &info) == 0, info.st_flags & UInt32(SF_DATALESS) == 0 else { return nil }
        let read = {
            CGImageSourceCreateWithURL(
                DiskPath(path).fileURL() as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary
            ).flatMap(XMPReader.embeddedProperties(in:))
        }
        guard PicturePreviewRenderer.isRaw(extension: String(NodePath.extname(path).dropFirst())) else { return read() }
        let disk = lock(forDisk: Stamp(info).device)
        disk.lock()
        defer { disk.unlock() }
        return read()
    }

    private func readAndKeep(_ path: String, key: DiskPath, stamp: Stamp) -> XMPFields? {
        guard case .fields(let fields) = read(path) else { return nil }
        keep(fields, key: key, stamp: stamp)
        return fields
    }

    /// What is kept of the picture at `key` while its file is as `stamp` says: `.some(nil)` for a picture kept with no
    /// XMP, nil for one not kept.
    private func known(_ key: DiskPath, stamp: Stamp) -> XMPFields?? {
        kept.withLock { state in
            guard let known = state.byPath[key], known.stamp == stamp else { return nil }
            return .some(known.fields)
        }
    }

    private func keep(_ fields: XMPFields?, key: DiskPath, stamp: Stamp) {
        let limit = self.limit
        kept.withLock { state in
            if state.byPath[key] == nil { state.order.append(key) }
            state.byPath[key] = (stamp, fields)
            guard state.order.count > limit else { return }
            // A quarter at once, so a folder past the limit doesn't move the whole list for each picture read; the one
            // just kept stays.
            let goes = state.order.count - max(limit - limit / 4, 1)
            for path in state.order.prefix(goes) { state.byPath[path] = nil }
            state.order.removeFirst(goes)
        }
    }

    private func lock(forDisk device: UInt64) -> NSLock {
        disks.withLock { locks in
            if let lock = locks[device] { return lock }
            let lock = NSLock()
            locks[device] = lock
            return lock
        }
    }

    /// Whether a picture is kept for `path`, whatever its file is now: for a test.
    func isKept(_ path: String) -> Bool {
        kept.withLock { $0.byPath[DiskPath(path)] != nil }
    }

    /// The picture's own XMP from its header, by ImageIO; unreadable where it can't be opened (no permission to read
    /// it). One ImageIO opens with no picture in it is kept as having none: a RAW newer than macOS's RAW support says
    /// so on every read, and a read cut short says the same (complete, with no picture), so the two can't be told apart.
    static func header(_ path: String) -> Read {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(DiskPath(path).fileURL() as CFURL, options) else {
            return .unreadable
        }
        return .fields(XMPReader.embedded(in: source))
    }
}
