import FTFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// When photos were taken, for renaming by date, and for the order, the groups and the List's column of Date Taken.
public enum DatesTaken {
    /// One answer per path, in order: "2026-05-14T18:02:11" on the clock of this Mac, or nil when the item has no
    /// such date (it isn't a photo, has no metadata, or can't be read). Reading many files takes a while, and a disk
    /// may stop answering, so it runs as `BlockingWork`.
    public static func read(_ paths: [String]) async -> [String?] {
        await BlockingWork.run { paths.map(dateTaken) }
    }

    /// The date an order or groups by Date Taken go by, in milliseconds since 1970: when the photo was taken, as its
    /// EXIF says (DateTimeOriginal, else DateTimeDigitized), in the offset the camera wrote with it (OffsetTimeOriginal)
    /// and on this Mac's clock where it wrote none; for anything else, or a photo without the date, `createdMs`, the
    /// file's creation date. Only the file's header is read, never its picture, and a file whose data is in iCloud
    /// only is not read at all, so nothing is downloaded.
    public static func milliseconds(of path: String, createdMs: Int64?) -> Int64? {
        takenMilliseconds(path) ?? createdMs
    }

    /// When the photo at `path` was taken, in milliseconds since 1970; nil for anything else.
    public static func takenMilliseconds(_ path: String) -> Int64? {
        guard PictureFacts.kind(ofExtension: String(NodePath.extname(path).dropFirst())) == .picture else { return nil }
        var info = stat()
        guard stat(path, &info) == 0, info.st_flags & UInt32(SF_DATALESS) == 0,
            let exif = exif(DiskPath(path).url(isDirectory: false)),
            let local = localDate(fromExif: exif[kCGImagePropertyExifDateTimeOriginal])
                ?? localDate(fromExif: exif[kCGImagePropertyExifDateTimeDigitized])
        else { return nil }
        let offset =
            exif[kCGImagePropertyExifDateTimeOriginal] != nil
            ? exif[kCGImagePropertyExifOffsetTimeOriginal] : exif[kCGImagePropertyExifOffsetTimeDigitized]
        return milliseconds(local: local, offset: offset as? String)
    }

    /// "2026-05-14T18:02:11" in the offset "+03:00", or on this Mac's clock without one, in milliseconds since 1970.
    static func milliseconds(local: String, offset: String?) -> Int64? {
        let parts = local.split { $0 == "-" || $0 == "T" || $0 == ":" }.compactMap { Int($0) }
        guard parts.count == 6 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = offset.flatMap(timeZone(offset:)) ?? .current
        let components = DateComponents(
            year: parts[0], month: parts[1], day: parts[2], hour: parts[3], minute: parts[4], second: parts[5])
        return calendar.date(from: components).map { Int64(($0.timeIntervalSince1970 * 1000).rounded()) }
    }

    /// EXIF's "+03:00" or "-05:30" as a time zone; nil for anything else.
    static func timeZone(offset: String) -> TimeZone? {
        let bytes = Array(offset.utf8)
        guard bytes.count == 6, bytes[0] == UInt8(ascii: "+") || bytes[0] == UInt8(ascii: "-"),
            bytes[3] == UInt8(ascii: ":"), let hours = Int(String(decoding: bytes[1..<3], as: UTF8.self)),
            let minutes = Int(String(decoding: bytes[4..<6], as: UTF8.self))
        else { return nil }
        let seconds = (hours * 3600 + minutes * 60) * (bytes[0] == UInt8(ascii: "-") ? -1 : 1)
        return TimeZone(secondsFromGMT: seconds)
    }

    /// "2026:05:14 18:02:11" (EXIF) becomes "2026-05-14T18:02:11"; nil for anything else.
    static func localDate(fromExif value: Any?) -> String? {
        guard let text = value as? String else { return nil }
        let bytes = Array(text.utf8)
        guard bytes.count >= 19 else { return nil }
        for position in [0, 1, 2, 3, 5, 6, 8, 9, 11, 12, 14, 15, 17, 18] {
            guard (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(bytes[position]) else { return nil }
        }
        // Cameras that don't know the date write zeros, or spaces.
        if bytes.starts(with: Array("0000".utf8)) { return nil }
        func part(_ range: Range<Int>) -> String { String(decoding: bytes[range], as: UTF8.self) }
        return "\(part(0..<4))-\(part(5..<7))-\(part(8..<10))T\(part(11..<13)):\(part(14..<16)):\(part(17..<19))"
    }

    /// The picture's EXIF, from its header only; nil when it has none or can't be read.
    private static func exif(_ url: URL) -> [CFString: Any]? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, options) as? [CFString: Any]
        else { return nil }
        return properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
    }

    /// The date the camera wrote into the file: EXIF DateTimeOriginal, else DateTimeDigitized. A local time
    /// without a zone, passed on as it is. Only the file's header is read, not its picture.
    private static func photoDate(_ url: URL) -> String? {
        guard let exif = exif(url) else { return nil }
        return localDate(fromExif: exif[kCGImagePropertyExifDateTimeOriginal])
            ?? localDate(fromExif: exif[kCGImagePropertyExifDateTimeDigitized])
    }

    private static func dateTaken(_ path: String) -> String? {
        let ext = String(NodePath.extname(path).dropFirst())
        guard !ext.isEmpty, let type = UTType(filenameExtension: ext), type.conforms(to: .image) else { return nil }
        return photoDate(DiskPath(path).url(isDirectory: false))
    }
}
