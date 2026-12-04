// Sidecar files: the small files a photo editor keeps beside a picture, found from a folder's names alone
import Foundation

/// How a pane shows sidecar files: as items of their own, or folded into the picture they belong to, which then
/// carries them through every write. Show as Files at first.
public enum SidecarMode: String, Codable, CaseIterable, Sendable, Hashable {
    case files, fold

    /// What View ▸ Sidecar Files calls it.
    public var title: String {
        switch self {
        case .files: "Show as Files"
        case .fold: "Fold into Pictures"
        }
    }

    /// The command that chooses it.
    public var command: AppCommand {
        switch self {
        case .files: .sidecarsAsFiles
        case .fold: .sidecarsFolded
        }
    }

    /// The status bar's tooltip for the segment.
    public var tooltip: String {
        switch self {
        case .files: "Sidecar Files: Show as Files"
        case .fold: "Sidecar Files: Fold into Pictures"
        }
    }
}

/// Which items of a folder are sidecars, and the pictures they belong to, worked out from the folder's names alone in
/// one pass: a sidecar is a file with a sidecar's extension whose name is a picture's (or a movie's) name with that
/// extension, `IMG_0138.xmp` or darktable's `IMG_0138.ARW.xmp`, beside a file of that name in the same folder.
/// `IMG_0138.ARW.xmp` belongs to `IMG_0138.ARW` alone; `IMG_0138.xmp` to every picture named `IMG_0138` (a RAW and
/// its JPEG). A file with a sidecar's extension and no picture of its name is an item as any other. Names are compared
/// as the folder's disk compares them: whatever the case on a disk that ignores it, and however an accent is encoded.
public struct SidecarIndex: Equatable, Sendable {
    /// The positions of each picture's sidecars, in the order the names were given, by the picture's position.
    public private(set) var sidecarsOf: [Int: [Int]] = [:]
    /// The pictures each sidecar belongs to, in order, by the sidecar's position.
    public private(set) var picturesOf: [Int: [Int]] = [:]

    /// The extensions a sidecar can have, lowercased: XMP (Lightroom, Capture One, Bridge, darktable), ACR (Lightroom
    /// Classic's heavy edits, its masks and AI settings, beside the XMP since 15.0), AAE (Photos' edits from an iPhone),
    /// THM (Canon and GoPro thumbnails), LRV (GoPro's low-resolution video), DOP (DxO), PP3 (RawTherapee), ON1, SRT (a
    /// drone's flight data, beside a video only) and COS (Capture One).
    public static let extensions: Set<String> = ["xmp", "acr", "aae", "thm", "lrv", "dop", "pp3", "on1", "srt", "cos"]

    /// The extensions whose sidecars belong to a movie only.
    static let movieOnlyExtensions: Set<String> = ["srt"]

    /// No sidecars.
    public static let none = SidecarIndex()

    public var isEmpty: Bool { picturesOf.isEmpty }

    private init() {}

    /// `names[i]` is the name of the folder's i-th item, `isFolder[i]` whether it is a folder (a folder is never a
    /// sidecar nor has one). `caseSensitive`: the disk tells names apart by case.
    public init(names: [String], isFolder: [Bool], caseSensitive: Bool) {
        // The names with a sidecar's extension, and the names their pictures would have.
        var candidates: [(position: Int, base: String, ext: String, baseHasPictureExtension: Bool)] = []
        var wanted = Set<String>()
        for (position, name) in names.enumerated() where !(position < isFolder.count && isFolder[position]) {
            guard let ext = Self.sidecarExtension(of: name) else { continue }
            let base = name.utf8.dropLast(ext.utf8.count + 1)
            guard !base.isEmpty, let baseText = String(base) else { continue }
            let key = Self.key(baseText, caseSensitive: caseSensitive)
            let baseExtension = Self.lastExtension(of: baseText)
            candidates.append(
                (position, key, ext, baseExtension.map { Self.isPictureOrMovie(extension: $0) } ?? false))
            wanted.insert(key)
        }
        guard !candidates.isEmpty else { return }
        let sidecarPositions = Set(candidates.lazy.map(\.position))
        // The items a sidecar can belong to, by their whole name and by their name without its extension, for the names
        // wanted only.
        var byName: [String: Int] = [:]
        var byStem: [String: [Int]] = [:]
        for (position, name) in names.enumerated()
        where !(position < isFolder.count && isFolder[position]) && !sidecarPositions.contains(position) {
            guard let ext = Self.lastExtension(of: name) else { continue }
            let full = Self.key(name, caseSensitive: caseSensitive)
            if wanted.contains(full), byName[full] == nil { byName[full] = position }
            guard let stem = String(name.utf8.dropLast(ext.utf8.count + 1)), !stem.isEmpty else { continue }
            let stemKey = Self.key(stem, caseSensitive: caseSensitive)
            if wanted.contains(stemKey) { byStem[stemKey, default: []].append(position) }
        }
        guard !byName.isEmpty || !byStem.isEmpty else { return }
        var kinds: [String: PreviewKind] = [:]
        func belongs(_ position: Int, sidecarExtension: String) -> Bool {
            guard let ext = Self.lastExtension(of: names[position])?.lowercased() else { return false }
            let kind = kinds[ext] ?? PreviewKind.of(fileExtension: ext)
            kinds[ext] = kind
            if Self.movieOnlyExtensions.contains(sidecarExtension) { return kind == .movies }
            return kind == .pictures || kind == .movies
        }
        for candidate in candidates {
            let pictures: [Int]
            if let exact = byName[candidate.base] {
                // Named after the whole name: that file's alone.
                pictures = belongs(exact, sidecarExtension: candidate.ext) ? [exact] : []
            } else if candidate.baseHasPictureExtension {
                // Named after a picture that isn't there.
                pictures = []
            } else {
                pictures = (byStem[candidate.base] ?? []).filter { belongs($0, sidecarExtension: candidate.ext) }
            }
            guard !pictures.isEmpty else { continue }
            picturesOf[candidate.position] = pictures
            for picture in pictures { sidecarsOf[picture, default: []].append(candidate.position) }
        }
    }

    /// The key of a sidecar's name without its extension (`IMG_0138` of `IMG_0138.xmp`, `IMG_0138.ARW` of
    /// `IMG_0138.ARW.xmp`), which the pictures it belongs to are found by; nil for a name without a sidecar's extension.
    public static func baseKey(ofSidecar name: String, caseSensitive: Bool) -> String? {
        guard let ext = sidecarExtension(of: name), let base = String(name.utf8.dropLast(ext.utf8.count + 1)),
            !base.isEmpty
        else { return nil }
        return key(base, caseSensitive: caseSensitive)
    }

    /// The keys of the sidecars (`baseKey(ofSidecar:)`) whose pictures a file named `name` coming into their folder can
    /// change: one named after its whole name, one named after its name without the extension, and, for a sidecar,
    /// itself. A sidecar of any other name belongs to the same pictures as before.
    public static func baseKeys(touchedBy name: String, caseSensitive: Bool) -> Set<String> {
        var keys: Set<String> = [key(name, caseSensitive: caseSensitive)]
        if let ext = lastExtension(of: name), let stem = String(name.utf8.dropLast(ext.utf8.count + 1)), !stem.isEmpty {
            keys.insert(key(stem, caseSensitive: caseSensitive))
        }
        if let own = baseKey(ofSidecar: name, caseSensitive: caseSensitive) { keys.insert(own) }
        return keys
    }

    /// The sidecar's extension of `name`, lowercased; nil for a name without one. Every sidecar's extension has three
    /// letters, so most names are told apart by their length alone.
    static func sidecarExtension(of name: String) -> String? {
        let bytes = name.utf8
        guard bytes.count > 4, let dot = bytes.lastIndex(of: UInt8(ascii: ".")),
            bytes.distance(from: dot, to: bytes.endIndex) == 4
        else { return nil }
        let ext = String(decoding: bytes[bytes.index(after: dot)...].map(Self.asciiLower), as: UTF8.self)
        return extensions.contains(ext) ? ext : nil
    }

    /// What follows the last dot of `name`, as it is spelled; nil when there is no dot, or nothing on either side of it.
    static func lastExtension(of name: String) -> String? {
        let bytes = name.utf8
        guard let dot = bytes.lastIndex(of: UInt8(ascii: ".")), dot != bytes.startIndex else { return nil }
        let after = bytes.index(after: dot)
        guard after != bytes.endIndex else { return nil }
        return String(bytes[after...])
    }

    /// A key two names have alike when the disk takes them for one name: lowercased unless the disk tells case apart,
    /// accents decomposed. A name in ASCII, as a camera's are, is lowercased byte by byte.
    static func key(_ name: String, caseSensitive: Bool) -> String {
        let bytes = name.utf8
        guard bytes.allSatisfy({ $0 < 0x80 }) else { return NameKeys.nameKey(name, caseSensitive: caseSensitive) }
        return caseSensitive ? name : String(decoding: bytes.map(Self.asciiLower), as: UTF8.self)
    }

    private static func asciiLower(_ byte: UInt8) -> UInt8 {
        byte >= 0x41 && byte <= 0x5A ? byte + 0x20 : byte
    }

    /// Whether files of the extension (any case) are pictures or movies.
    static func isPictureOrMovie(extension ext: String) -> Bool {
        guard !extensions.contains(ext.lowercased()) else { return false }
        let kind = PreviewKind.of(fileExtension: ext)
        return kind == .pictures || kind == .movies
    }
}

/// What becomes of a sidecar when its pictures are renamed, so that each picture keeps one: a RAW renamed beside the
/// JPEG it shares `IMG_0138.xmp` with takes a copy under its new name, and the JPEG keeps the sidecar.
public struct SidecarParting: Equatable, Sendable {
    /// The name the sidecar itself takes; nil where it keeps its own.
    public var renamedTo: String?
    /// The names copies of it are made under, beside it.
    public var copiedTo: [String]

    public init(renamedTo: String?, copiedTo: [String]) {
        self.renamedTo = renamedTo
        self.copiedTo = copiedTo
    }

    /// `newNames`: the name each of its pictures being renamed gives it (`SidecarNames.renamed`), in their order; one
    /// that leaves it its own name keeps it, and on a disk that ignores case (`caseSensitive` false) so does one that
    /// changes only its case, as the sidecar still matches that picture. `kept`: a picture of it keeps its name (it
    /// isn't renamed). With a picture keeping it, every other new name is a copy; with none, the last picture's new
    /// name takes the sidecar itself and the others each a copy. Names alike are one. Pictures that all change only the
    /// case of its name take it along to the last one's.
    public static func of(current: String, newNames: [String], kept: Bool, caseSensitive: Bool = true)
        -> SidecarParting
    {
        func same(_ left: String, _ right: String) -> Bool { left.utf8.elementsEqual(right.utf8) }
        var names: [String] = []
        var caseOnly: [String] = []
        var keeps = kept
        for name in newNames {
            if same(name, current) {
                keeps = true
            } else if !caseSensitive && NameKeys.namesMatchIgnoringCase(name, current) {
                caseOnly.append(name)
            } else if !names.contains(where: { same($0, name) }) {
                names.append(name)
            }
        }
        if names.isEmpty && !keeps, let last = caseOnly.last { return SidecarParting(renamedTo: last, copiedTo: []) }
        keeps = keeps || !caseOnly.isEmpty
        guard !keeps, let last = names.last else { return SidecarParting(renamedTo: nil, copiedTo: names) }
        return SidecarParting(renamedTo: last, copiedTo: Array(names.dropLast()))
    }
}

/// Names and words for sidecars.
public enum SidecarNames {
    /// The name a sidecar takes when its picture is renamed from `oldName` to `newName`: one named after the picture's
    /// whole name (`IMG_0138.ARW.xmp`) after the new whole name (`Trip.ARW.xmp`), one named after its name without the
    /// extension (`IMG_0138.xmp`) after the new one's (`Trip.xmp`). The sidecar keeps its own extension as spelled.
    public static func renamed(
        _ sidecarName: String, picture oldName: String, to newName: String, caseSensitive: Bool = false
    ) -> String {
        guard let ext = SidecarIndex.lastExtension(of: sidecarName) else { return sidecarName }
        let base = String(sidecarName.utf8.dropLast(ext.utf8.count + 1)) ?? ""
        if SidecarIndex.key(base, caseSensitive: caseSensitive)
            == SidecarIndex.key(oldName, caseSensitive: caseSensitive)
        {
            return "\(newName).\(ext)"
        }
        let newStem = SidecarIndex.lastExtension(of: newName).flatMap {
            String(newName.utf8.dropLast($0.utf8.count + 1))
        }
        return "\(newStem ?? newName).\(ext)"
    }

    /// The mark on a picture that has sidecars: the first one's extension in capitals ("XMP").
    public static func mark(_ sidecarName: String) -> String {
        (SidecarIndex.lastExtension(of: sidecarName) ?? "").uppercased()
    }

    /// The status bar's word for the pictures shown with sidecars folded into them: "6 with sidecars".
    public static func statusCount(_ pictures: Int) -> String {
        "\(FormatLocale.count(pictures)) with sidecars"
    }
}
