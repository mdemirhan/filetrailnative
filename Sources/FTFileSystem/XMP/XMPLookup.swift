// A picture's XMP found from the picture alone: its sidecars beside it by name, and its own
import FTFoundation
import Foundation
import ImageIO
import os

/// What a picture's XMP says, for the views that show one picture at a time or read no facts (the viewer, the Info
/// panel, the Icons view's and the filmstrip's pictures of a RAW): its sidecars are found beside it by the names the
/// folder's sidecars are paired by (`SidecarIndex`), "IMG_0138.ARW.xmp" and "IMG_0138.xmp", and read with its own XMP.
/// What a sidecar says is kept by its path, time and size, so a sidecar unchanged isn't read again.
public enum XMPLookup {
    /// The XMP sidecars beside the picture at `path`: one named after its whole name, then one after its name without
    /// the extension, each spelled with a lowercase or capital extension; the same file once on a disk that ignores case.
    public static func sidecars(ofPicture path: String) -> [String] {
        let picture = DiskPath(path)
        let folder = picture.parent
        let name = picture.name
        let ext = (name as NSString).pathExtension
        guard !ext.isEmpty else { return [] }
        let stem = (name as NSString).deletingPathExtension
        var found: [String] = []
        var seen = Set<UInt64>()
        for base in [name, stem] {
            for sidecarExtension in ["xmp", "XMP"] {
                let candidate = folder.appending("\(base).\(sidecarExtension)").string
                var info = stat()
                guard lstat(candidate, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
                    seen.insert(UInt64(info.st_ino)).inserted
                else { continue }
                // By the name it has on its disk: one that ignores case finds `IMG.XMP` asked for as `IMG.xmp`.
                found.append(DiskPath.nameOnDisk(candidate).map { folder.appending($0).string } ?? candidate)
            }
        }
        return found
    }

    /// The sidecars of other apps beside the picture at `path` (`OtherSidecars.pictureExtensions`), by its whole name
    /// and by its name without its extension, each file once, in that order, by the name it has on its disk (a disk
    /// that ignores case finds `IMG_0001.AAE` asked for as `IMG_0001.aae`).
    public static func otherSidecars(ofPicture path: String) -> [String] {
        let picture = DiskPath(path)
        let name = picture.name
        guard !(name as NSString).pathExtension.isEmpty else { return [] }
        let stem = (name as NSString).deletingPathExtension
        var found: [String] = []
        var seen = Set<UInt64>()
        for sidecarExtension in OtherSidecars.pictureExtensions {
            for base in [name, stem] {
                for spelled in [sidecarExtension, sidecarExtension.uppercased()] {
                    let candidate = picture.parent.appending("\(base).\(spelled)").string
                    var info = stat()
                    guard lstat(candidate, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
                        seen.insert(UInt64(info.st_ino)).inserted
                    else { continue }
                    let named = DiskPath.nameOnDisk(candidate).map { picture.parent.appending($0).string }
                    found.append(named ?? candidate)
                }
            }
        }
        return found
    }

    /// The largest `.pp3` read: a processing profile is a few kilobytes.
    static let otherSidecarLimit = 1 << 20

    /// What the sidecar of another app at `path` says (`OtherSidecars.fields`): a `.pp3` is read, the editing apps'
    /// files only named. Reads a file: off the main thread.
    public static func otherSidecar(at path: String) -> XMPFields? {
        let name = NodePath.basename(path)
        var text: String?
        if OtherSidecars.readsText(extension: (name as NSString).pathExtension) {
            var info = stat()
            guard stat(path, &info) == 0, info.st_size <= otherSidecarLimit,
                info.st_flags & UInt32(SF_DATALESS) == 0,
                let data = FileManager.default.contents(atPath: path)
            else { return nil }
            text = String(decoding: data, as: UTF8.self)
        }
        return OtherSidecars.fields(name: name, text: text)
    }

    /// What the picture at `path` says, its sidecars' and its own XMP put together; nil where neither says anything, or
    /// it can't be read (a file in iCloud only isn't). Reads files: off the main thread.
    public static func summary(ofPicture path: String) -> XMPSummary? {
        var info = stat()
        guard stat(path, &info) == 0, info.st_flags & UInt32(SF_DATALESS) == 0 else { return nil }
        var packets = sidecars(ofPicture: path).compactMap { sidecar in
            cachedSidecar(sidecar).map { XMPPacket(origin: .sidecar(NodePath.basename(sidecar)), fields: $0) }
        }
        packets += otherSidecars(ofPicture: path).compactMap { sidecar in
            otherSidecar(at: sidecar).map { XMPPacket(origin: .sidecar(NodePath.basename(sidecar)), fields: $0) }
        }
        if let own = ownXMP(ofPicture: path) { packets.append(XMPPacket(origin: .file, fields: own)) }
        guard !packets.isEmpty else { return nil }
        let name = NodePath.basename(path)
        let summary = XMPSummary(
            packets: packets, pictureName: name,
            isRaw: PicturePreviewRenderer.isRaw(extension: String(NodePath.extname(name).dropFirst())))
        return summary.isEmpty ? nil : summary
    }

    /// The turn the sidecars beside a RAW give it, an EXIF orientation 1 to 8; nil for any other picture, and for a RAW
    /// no sidecar turns, or whose own XMP is newer than its sidecars' (a DNG turned since, in itself), as `XMPSummary`
    /// has it. Its sidecars are read, each once while it is unchanged, and its own XMP only where a sidecar turns it.
    public static func turn(ofPicture path: String) -> UInt8? {
        let name = NodePath.basename(path)
        guard PicturePreviewRenderer.isRaw(extension: String(NodePath.extname(name).dropFirst())) else { return nil }
        // A picture of a folder on screen whose listing gives it no XMP sidecar isn't looked beside on disk.
        guard ListedXMPSidecars.hasSidecar(path) != false else { return nil }
        var packets = sidecars(ofPicture: path).compactMap { sidecar in
            cachedSidecar(sidecar).map { XMPPacket(origin: .sidecar(NodePath.basename(sidecar)), fields: $0) }
        }
        guard packets.contains(where: { $0.fields.orientation != nil }) else { return nil }
        if let own = ownXMP(ofPicture: path) { packets.append(XMPPacket(origin: .file, fields: own)) }
        return XMPSummary(packets: packets, pictureName: name, isRaw: true).orientation
    }

    /// The picture's own XMP, from its header; nil where it has none, or it is in iCloud only.
    private static func ownXMP(ofPicture path: String) -> XMPFields? {
        var info = stat()
        guard stat(path, &info) == 0, info.st_flags & UInt32(SF_DATALESS) == 0 else { return nil }
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(DiskPath(path).fileURL() as CFURL, options) else { return nil }
        return XMPReader.embedded(in: source)
    }

    // MARK: Sidecars read before

    private struct Kept {
        var modifiedSeconds: Int
        var modifiedNanoseconds: Int
        var size: Int64
        var fields: XMPFields?
    }

    /// The sidecars read, by path: a thousand at most, the oldest let go first.
    private static let kept = OSAllocatedUnfairLock(initialState: (byPath: [DiskPath: Kept](), order: [DiskPath]()))
    static let keptLimit = 1000

    /// What the sidecar at `path` says, read again only when its time or size changed. One in iCloud only says nothing
    /// for now, which isn't kept: downloaded, it keeps its time and size.
    public static func cachedSidecar(_ path: String) -> XMPFields? {
        var info = stat()
        guard stat(path, &info) == 0, info.st_flags & UInt32(SF_DATALESS) == 0 else { return nil }
        let (seconds, nanoseconds, size) = (info.st_mtimespec.tv_sec, info.st_mtimespec.tv_nsec, Int64(info.st_size))
        // By the path's bytes: two spellings of one name are two sidecars on a disk that keeps both.
        let key = DiskPath(path)
        if let known = kept.withLock({ $0.byPath[key] }), known.modifiedSeconds == seconds,
            known.modifiedNanoseconds == nanoseconds, known.size == size
        {
            return known.fields
        }
        let fields = XMPReader.sidecar(at: path)
        kept.withLock { state in
            if state.byPath[key] == nil { state.order.append(key) }
            state.byPath[key] = Kept(
                modifiedSeconds: seconds, modifiedNanoseconds: nanoseconds, size: size, fields: fields)
            while state.order.count > keptLimit {
                state.byPath[state.order.removeFirst()] = nil
            }
        }
        return fields
    }
}
