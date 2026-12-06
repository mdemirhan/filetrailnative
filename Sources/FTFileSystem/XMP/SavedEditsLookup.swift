// The edits Lightroom or Capture One saved for a RAW, found beside it, in it, or in its Capture One session
import FTFoundation
import Foundation

/// Edits found for a picture, with the file they were read from and its date, which says whether they changed since.
public struct FoundEdits: Equatable, Sendable {
    public var edits: SavedEdits
    /// The file they were read from: a sidecar, the picture itself (a DNG), or a Capture One settings file.
    public var source: String
    /// That file's modification date.
    public var modified: Date

    public init(edits: SavedEdits, source: String, modified: Date) {
        self.edits = edits
        self.source = source
        self.modified = modified
    }
}

/// Finds the edits another app saved for a RAW: Capture One's in the settings file of a session beside it
/// (`CaptureOne/Settings…/name.cos`), or else Lightroom's, Camera Raw's or Bridge's develop settings in the XMP sidecars
/// beside it or, for a DNG, in the file itself. Reads files: off the main thread.
public enum SavedEditsLookup {
    /// The largest Capture One settings file read: one with many layers runs to a few hundred kilobytes.
    static let largestSettings = 8 << 20

    /// The edits saved for the picture at `path`; nil where none is found, or what is found leaves the picture as the
    /// app first renders it. Capture One's come first, wherever its settings hold adjustments: an XMP sidecar's date
    /// changes with any metadata written to it (stars, tags, by this app or another), so it says nothing of when its
    /// develop settings were saved. Of Adobe's, found in more than one place (a sidecar by each name, a DNG's own), the
    /// latest saved.
    /// Its sidecars and Capture One's file are read each time it is asked (a few small files, for the RAW rendered),
    /// and nothing of them is read before, so the views that read sidecars for their stars read no develop settings.
    public static func edits(ofPicture path: String) -> FoundEdits? {
        if let settings = captureOneSettings(ofPicture: path), let date = modified(settings),
            let edits = captureOneEdits(at: settings)
        {
            return FoundEdits(edits: edits, source: settings, modified: date)
        }
        var found: [FoundEdits] = []
        for sidecar in XMPLookup.sidecars(ofPicture: path) {
            guard let date = modified(sidecar), let properties = XMPReader.sidecarProperties(at: sidecar),
                let edits = SavedEdits.lightroom(properties)
            else { continue }
            found.append(FoundEdits(edits: edits, source: sidecar, modified: date))
        }
        // Lightroom writes a DNG's edits into the DNG itself; another RAW's it keeps beside it.
        if NodePath.extname(path).lowercased() == ".dng", let date = modified(path),
            let properties = OwnXMPReads.shared.properties(ofPicture: path),
            let edits = SavedEdits.lightroom(properties)
        {
            found.append(FoundEdits(edits: edits, source: path, modified: date))
        }
        // The latest saved; of two saved in the same moment, the first found.
        return found.enumerated().max { a, b in
            a.element.modified != b.element.modified ? a.element.modified < b.element.modified : a.offset > b.offset
        }?.element
    }

    /// The date of the file the edits applied were read from, now: one that differs from `FoundEdits.modified` says
    /// they changed since. Nil where it is gone.
    public static func modified(_ path: String) -> Date? {
        var info = stat()
        guard stat(path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else { return nil }
        return Date(
            timeIntervalSince1970: TimeInterval(info.st_mtimespec.tv_sec)
                + TimeInterval(info.st_mtimespec.tv_nsec) / 1_000_000_000)
    }

    // MARK: Capture One

    /// The settings file a Capture One session keeps for the picture at `path`: `CaptureOne/Settings…/name.cos` beside
    /// it, from the folder of the latest version of Capture One that has one. Each version writes into a folder of its
    /// own (`Settings1680` for 16.8, `Settings1690` for 16.9) and carries the settings of the one before over, so the
    /// latest version's is the one Capture One shows. Nil where none is found.
    public static func captureOneSettings(ofPicture path: String) -> String? {
        let picture = DiskPath(path)
        let session = picture.parent.appending("CaptureOne")
        guard let folders = try? FileManager.default.contentsOfDirectory(atPath: session.string) else { return nil }
        let name = picture.name + ".cos"
        let candidates = folders.compactMap { folder -> (version: CaptureOneVersion, path: String, date: Date)? in
            guard let version = CaptureOneVersion(folderName: folder) else { return nil }
            let settings = session.appending(folder).appending(name).string
            var info = stat()
            guard lstat(settings, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG, let date = modified(settings) else {
                return nil
            }
            return (version, settings, date)
        }
        return candidates.max { a, b in a.version != b.version ? a.version < b.version : a.date < b.date }?.path
    }

    /// The edits in the Capture One settings file at `path`; nil where it can't be read (in iCloud only, too large, not
    /// a settings file) or gives the picture no adjustments.
    static func captureOneEdits(at path: String) -> SavedEdits? {
        var info = stat()
        guard stat(path, &info) == 0, info.st_flags & UInt32(SF_DATALESS) == 0, info.st_size > 0,
            info.st_size <= largestSettings, let data = FileManager.default.contents(atPath: path)
        else { return nil }
        return SavedEdits.captureOne(data)
    }
}

/// The version of Capture One a session's settings folder is for, by its name: `Settings1690` is 16.9, `Settings153`
/// is 15.3, `Settings100` is 10.0, `Settings90` is 9.0, `Settings170` would be 17.0. Two digits are a major version of
/// one digit and its minor; three or more, a major version of two digits and the rest the minor, read as decimals, so
/// 17.0 comes after 16.9 although 170 is less than 1690.
struct CaptureOneVersion: Comparable, Sendable {
    let major: Int
    let minor: Double

    /// Nil for a folder that isn't a settings folder.
    init?(folderName: String) {
        guard folderName.hasPrefix("Settings") else { return nil }
        let digits = folderName.dropFirst("Settings".count)
        guard digits.allSatisfy(\.isASCIIDigit) else { return nil }
        guard digits.count >= 2 else {
            // A folder of an early version with no number, or one digit: before any numbered one.
            major = digits.isEmpty ? 0 : Int(digits) ?? 0
            minor = 0
            return
        }
        let majorDigits = digits.count == 2 ? 1 : 2
        major = Int(digits.prefix(majorDigits)) ?? 0
        minor = Double("0." + digits.dropFirst(majorDigits)) ?? 0
    }

    static func < (lhs: CaptureOneVersion, rhs: CaptureOneVersion) -> Bool {
        lhs.major != rhs.major ? lhs.major < rhs.major : lhs.minor < rhs.minor
    }
}

extension Character {
    fileprivate var isASCIIDigit: Bool { isASCII && isNumber }
}
