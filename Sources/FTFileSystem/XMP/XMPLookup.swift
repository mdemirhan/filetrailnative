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
                found.append(candidate)
            }
        }
        return found
    }

    /// What the picture at `path` says, its sidecars' and its own XMP put together; nil where neither says anything, or
    /// it can't be read (a file in iCloud only isn't). Reads files: off the main thread.
    public static func summary(ofPicture path: String) -> XMPSummary? {
        var info = stat()
        guard stat(path, &info) == 0, info.st_flags & UInt32(SF_DATALESS) == 0 else { return nil }
        var packets = sidecars(ofPicture: path).compactMap { sidecar in
            cachedSidecar(sidecar).map { XMPPacket(origin: .sidecar(NodePath.basename(sidecar)), fields: $0) }
        }
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        if let source = CGImageSourceCreateWithURL(DiskPath(path).fileURL() as CFURL, options),
            let own = XMPReader.embedded(in: source)
        {
            packets.append(XMPPacket(origin: .file, fields: own))
        }
        guard !packets.isEmpty else { return nil }
        let name = NodePath.basename(path)
        let summary = XMPSummary(
            packets: packets, pictureName: name,
            isRaw: PicturePreviewRenderer.isRaw(extension: String(NodePath.extname(name).dropFirst())))
        return summary.isEmpty ? nil : summary
    }

    /// The turn the sidecars beside a RAW give it, an EXIF orientation 1 to 8; nil for any other picture, and for a RAW
    /// no sidecar turns. Only its sidecars are read, each once while it is unchanged.
    public static func turn(ofPicture path: String) -> UInt8? {
        let name = NodePath.basename(path)
        guard PicturePreviewRenderer.isRaw(extension: String(NodePath.extname(name).dropFirst())) else { return nil }
        let packets = sidecars(ofPicture: path).compactMap { sidecar in
            cachedSidecar(sidecar).map { XMPPacket(origin: .sidecar(NodePath.basename(sidecar)), fields: $0) }
        }
        guard !packets.isEmpty else { return nil }
        return XMPSummary(packets: packets, pictureName: name, isRaw: true).orientation
    }

    // MARK: Sidecars read before

    private struct Kept {
        var modifiedSeconds: Int
        var modifiedNanoseconds: Int
        var size: Int64
        var fields: XMPFields?
    }

    /// The sidecars read, by path: a thousand at most, the oldest let go first.
    private static let kept = OSAllocatedUnfairLock(initialState: (byPath: [String: Kept](), order: [String]()))
    static let keptLimit = 1000

    /// What the sidecar at `path` says, read again only when its time or size changed.
    public static func cachedSidecar(_ path: String) -> XMPFields? {
        var info = stat()
        guard stat(path, &info) == 0 else { return nil }
        let (seconds, nanoseconds, size) = (info.st_mtimespec.tv_sec, info.st_mtimespec.tv_nsec, Int64(info.st_size))
        if let known = kept.withLock({ $0.byPath[path] }), known.modifiedSeconds == seconds,
            known.modifiedNanoseconds == nanoseconds, known.size == size
        {
            return known.fields
        }
        let fields = XMPReader.sidecar(at: path)
        kept.withLock { state in
            if state.byPath[path] == nil { state.order.append(path) }
            state.byPath[path] = Kept(
                modifiedSeconds: seconds, modifiedNanoseconds: nanoseconds, size: size, fields: fields)
            while state.order.count > keptLimit {
                state.byPath[state.order.removeFirst()] = nil
            }
        }
        return fields
    }
}
