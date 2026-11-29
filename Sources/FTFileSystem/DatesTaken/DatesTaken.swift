import FTFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers
import os

/// When photos were taken, for renaming by date, and for the order, the groups and the List's column of Date Taken.
public enum DatesTaken {
    /// One answer per path, in order: "2026-05-14T18:02:11" on the clock of this Mac, or nil when the item has no
    /// such date (it isn't a photo, has no metadata, or can't be read). Reading many files takes a while, and a disk
    /// may stop answering, so it runs as `BlockingWork`.
    public static func read(_ paths: [String]) async -> [String?] {
        await BlockingWork.run { paths.map(dateTaken) }
    }

    /// The date an order or groups by Date Taken go by, in milliseconds since 1970: when the photo was taken, as its
    /// EXIF says (DateTimeOriginal, else DateTimeDigitized), the camera's clock read on this Mac's (`milliseconds(local:)`);
    /// for anything else, or a photo without the date, `createdMs`, the file's creation date. Only the file's header is read, never its picture, and a file whose data is in iCloud
    /// only is not read at all, so nothing is downloaded.
    public static func milliseconds(of path: String, createdMs: Int64?) -> Int64? {
        takenMilliseconds(path) ?? createdMs
    }

    /// When the photo at `path` was taken, in milliseconds since 1970; nil for anything else. A file's header is read
    /// once for each version of it (`Version`): a folder sorted or grouped by Date Taken is listed again at every change
    /// in it, as each tag a cull puts on, and its photos' dates are then known without opening them again.
    public static func takenMilliseconds(_ path: String) -> Int64? {
        guard PreviewFacts.kind(ofExtension: String(NodePath.extname(path).dropFirst())) == .picture else { return nil }
        var info = stat()
        guard stat(path, &info) == 0, info.st_flags & UInt32(SF_DATALESS) == 0 else { return nil }
        let version = Version(info)
        if let known = knownDates.withLock({ $0.read(path) }), known.version == version {
            return known.local.flatMap(milliseconds(local:))
        }
        let local = taken(fromExif: exif(DiskPath(path).url(isDirectory: false)))?.local
        knownDates.withLock { _ = $0.write(Known(version: version, local: local), for: path) }
        return local.flatMap(milliseconds(local:))
    }

    /// Reads the dates taken of `paths` (the photos among them) a few at a time, into those kept, so a listing sorted or
    /// grouped by Date Taken then finds each one known: one file after another, 10,000 JPEGs took about 8 s before the
    /// list came; the disk answers several reads at once nearly as fast as one.
    public static func readAhead(_ paths: [String]) {
        let photos = paths.filter {
            PreviewFacts.kind(ofExtension: String(NodePath.extname($0).dropFirst())) == .picture
        }
        guard photos.count > 1 else { return }
        let workers = min(readAheadAtOnce, photos.count)
        DispatchQueue.concurrentPerform(iterations: workers) { worker in
            for index in stride(from: worker, to: photos.count, by: workers) { _ = takenMilliseconds(photos[index]) }
        }
    }

    /// How many photos' headers are read at once ahead of a listing.
    static let readAheadAtOnce = 4

    /// A version of a file: its modification time to the nanosecond, its size and its file number. Its date taken
    /// is read again when any of them changes.
    struct Version: Hashable {
        var seconds: Int
        var nanoseconds: Int
        var size: Int64
        var file: UInt64

        init(_ info: stat) {
            seconds = info.st_mtimespec.tv_sec
            nanoseconds = info.st_mtimespec.tv_nsec
            size = info.st_size
            file = info.st_ino
        }
    }

    /// The date taken a version of a file has, kept as the camera wrote it, so it is counted on this Mac's clock as it
    /// is when asked.
    struct Known {
        var version: Version
        var local: String?
    }

    /// The dates taken read, by path: a few dozen bytes each, the most recently asked kept.
    private static let knownDates = OSAllocatedUnfairLock(uncheckedState: LRUCache<String, Known>(capacity: 100_000))

    /// When a photo was taken, as its EXIF writes it: DateTimeOriginal, else DateTimeDigitized, as
    /// "2026-05-14T18:02:11", and the offset from UTC the camera wrote with it ("+03:00"), if it wrote one.
    public static func taken(fromExif exif: [CFString: Any]?) -> (local: String, offset: String?)? {
        guard let exif else { return nil }
        if let local = localDate(fromExif: exif[kCGImagePropertyExifDateTimeOriginal]) {
            return (local, (exif[kCGImagePropertyExifOffsetTimeOriginal] as? String).flatMap(validOffset))
        }
        guard let local = localDate(fromExif: exif[kCGImagePropertyExifDateTimeDigitized]) else { return nil }
        return (local, (exif[kCGImagePropertyExifOffsetTimeDigitized] as? String).flatMap(validOffset))
    }

    private static func validOffset(_ offset: String) -> String? { timeZone(offset: offset) == nil ? nil : offset }

    /// "2026-05-14T18:02:11" on this Mac's clock, in milliseconds since 1970. A photo's time is the camera's clock as
    /// it showed it where it was taken, never moved into this Mac's zone: 15:00 abroad reads 15:00 here (the owner,
    /// 2026-11-29), and the Info panel says the offset the camera wrote beside it.
    public static func milliseconds(local: String) -> Int64? {
        let parts = local.split { $0 == "-" || $0 == "T" || $0 == ":" }.compactMap { Int($0) }
        guard parts.count == 6 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        // A date no clock shows (the 13th month, 25 o'clock, 31 February) is no date, rather than rolled into another.
        guard (1...12).contains(parts[1]), (1...31).contains(parts[2]), (0...23).contains(parts[3]),
            (0...59).contains(parts[4]), (0...60).contains(parts[5])
        else { return nil }
        let components = DateComponents(
            year: parts[0], month: parts[1], day: parts[2], hour: parts[3], minute: parts[4], second: parts[5])
        guard let date = calendar.date(from: components),
            calendar.component(.month, from: date) == parts[1], calendar.component(.day, from: date) == parts[2]
        else { return nil }
        return Int64((date.timeIntervalSince1970 * 1000).rounded())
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
        // A file whose data is in iCloud only isn't read: reading its header would download it.
        var info = stat()
        guard stat(path, &info) == 0, info.st_flags & UInt32(SF_DATALESS) == 0 else { return nil }
        return photoDate(DiskPath(path).url(isDirectory: false))
    }
}
