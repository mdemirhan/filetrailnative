import Foundation
import UniformTypeIdentifiers

/// A section of the Info panel, in the panel's order: General and Dates, which every item has; the section of what
/// the item is, for the items that have one; Sharing & Permissions; then Downloaded and More.
public struct InfoSection: Equatable, Sendable {
    public enum ID: String, Codable, Sendable, CaseIterable {
        case general, dates
        case image, ratings, movie, sound, document, text, application, volume, diskImage
        case permissions, downloaded, more

        public var title: String {
            switch self {
            case .general: "General"
            case .dates: "Dates"
            case .permissions: "Sharing & Permissions"
            case .image: "Image"
            case .ratings: "Rating & Keywords"
            case .movie: "Movie"
            case .sound: "Sound"
            case .document: "Document"
            case .text: "Text"
            case .application: "Application"
            case .volume: "Volume"
            case .diskImage: "Disk Image"
            case .downloaded: "Downloaded"
            case .more: "More"
            }
        }

    }

    public var id: ID
    public var rows: [InfoRow]
    /// Whether its title has Edit…: Sharing & Permissions, but not a disk's.
    public var editable: Bool
    /// Whether All Metadata… ends it: a picture's, once its own file was read.
    public var allMetadata: Bool

    public init(id: ID, rows: [InfoRow], editable: Bool = false, allMetadata: Bool = false) {
        self.id = id
        self.rows = rows
        self.editable = editable
        self.allMetadata = allMetadata
    }

    public var title: String { id.title }
}

/// The disk images macOS mounts when one is opened: the extensions DiskImageMounter opens.
public enum DiskImageTypes {
    public static let extensions: Set<String> = [
        "dmg", "udif", "img", "toast", "dvdr", "cdr", "dmgpart", "iso", "sparseimage", "asif", "sparsebundle",
        "backupbundle",
    ]

    /// Those that are folders: a sparse bundle keeps its disk in files inside one.
    public static let folderExtensions: Set<String> = ["sparsebundle", "backupbundle"]
}

/// What kind of content a file is, which says the section of its own it has. The reader and the panel ask the same
/// question, the panel from the name before anything is read, so the section is there, with dashes, from the start.
public enum InfoContentKind: Equatable, Sendable {
    case image, movie, sound, pdf, document, text, diskImage, other

    /// The content of a file of a type read from it (its content type), its name's extension deciding where the app's
    /// own lists do: as its category (`FileCategory`) says.
    public static func of(_ type: UTType?, fileExtension: String = "") -> InfoContentKind {
        guard let type else { return of(extension: fileExtension) }
        return of(FileCategory.of(type: type, fileExtension: fileExtension))
    }

    /// The content of a file by its name's extension alone, before anything is read: as its category says.
    public static func of(extension fileExtension: String) -> InfoContentKind {
        of(FileCategory.of(fileExtension: fileExtension, isFolder: false))
    }

    /// The section a category's content has: presentations and spreadsheets are documents, code is text.
    public static func of(_ category: FileCategory) -> InfoContentKind {
        switch category {
        case .pictures: .image
        case .movies: .movie
        case .music: .sound
        case .pdfs: .pdf
        case .documents, .presentations, .spreadsheets: .document
        case .text, .sourceCode: .text
        case .diskImages: .diskImage
        case .fontsAndModels, .archives, .applications, .folders, .other: .other
        }
    }

    var section: InfoSection.ID? {
        switch self {
        case .image: .image
        case .movie: .movie
        case .sound: .sound
        case .pdf, .document: .document
        case .text: .text
        case .diskImage: .diskImage
        case .other: nil
        }
    }
}

/// The words of the panel's values.
public enum InfoText {
    /// The turn a sidecar gives a RAW, in words: "A quarter right", "Upside down", "Mirrored".
    public static func turn(_ orientation: UInt8) -> String {
        switch orientation {
        case 1: "Upright"
        case 2: "Mirrored"
        case 3: "Upside down"
        case 4: "Upside down, mirrored"
        case 5: "A quarter left, mirrored"
        case 6: "A quarter right"
        case 7: "A quarter right, mirrored"
        case 8: "A quarter left"
        default: "Upright"
        }
    }

    /// A field of a picture's XMP, as the Info panel names it in a sentence.
    public static func fieldName(_ field: XMPSummary.Field) -> String {
        switch field {
        case .rating: "the rating"
        case .label: "the label"
        case .orientation: "the turn"
        case .keywords: "the keywords"
        case .title: "the title"
        case .caption: "the caption"
        case .creator: "the creator"
        case .copyright: "the copyright"
        case .edited: "the edits"
        }
    }

    public static let pending = InfoPanelModel.pending

    /// "3,104,512 bytes".
    public static func bytes(_ value: Int64) -> String {
        "\(FormatLocale.count(Int(clamping: value))) \(value == 1 ? "byte" : "bytes")"
    }

    /// "3.1 MB (3,104,512 bytes)"; a size under 1 KB is its bytes already.
    public static func sizeWithBytes(_ value: Int64) -> String {
        value < 1000 ? SizeText.size(value) : "\(SizeText.size(value)) (\(bytes(value)))"
    }

    /// "2:31", "1:02:03".
    public static func duration(_ seconds: Double) -> String {
        // A length no file has (not a number, infinite, negative or past a century) is said to be unknown.
        guard seconds.isFinite, seconds >= 0, seconds < 3_155_760_000, let total = Int(exactly: seconds.rounded())
        else { return pending }
        let (hours, minutes, rest) = (total / 3600, total / 60 % 60, total % 60)
        let tail = String(format: "%02d", rest)
        return hours > 0 ? "\(hours):\(String(format: "%02d", minutes)):\(tail)" : "\(minutes):\(tail)"
    }

    /// "18 KB (18,469 bytes), 20 KB on disk": what a Size's tooltip and Copy say.
    public static func sizeWithDisk(_ bytes: Int64, _ disk: Int64) -> String {
        "\(sizeWithBytes(bytes)), \(SizeText.size(disk)) on disk"
    }

    /// "4032 × 3024".
    public static func dimensions(_ width: Int, _ height: Int) -> String { "\(width) × \(height)" }

    /// "1/120 s", "0.4 s", "2.5 s": a fraction where a shutter speed is one, as cameras write it.
    public static func exposure(_ seconds: Double) -> String {
        guard seconds > 0, seconds.isFinite else { return pending }
        if seconds < 1 {
            let denominator = (1 / seconds).rounded()
            // A fraction of 2 or more: 0.995 s is "1 s", never "1/1 s".
            if denominator >= 2, seconds < 0.25 || abs(1 / seconds - denominator) < 0.01 * denominator {
                // A time too short for any shutter says what it is, rather than a fraction no number holds.
                guard denominator < 1e9, let whole = Int(exactly: denominator) else { return "\(seconds) s" }
                return "1/\(whole) s"
            }
        }
        return "\(decimal(seconds, digits: 1)) s"
    }

    /// `value` with at most `digits` decimals, none where they are zeros: "8", "1.8", "6.77".
    public static func decimal(_ value: Double, digits: Int) -> String {
        var text = JSString.toFixed(value, digits)
        if text.contains(".") {
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(".") { text.removeLast() }
        }
        return text == "-0" ? "0" : text
    }

    /// "f/8", "f/1.8".
    public static func fNumber(_ value: Double) -> String { "f/\(decimal(value, digits: 1))" }

    /// "50 mm", "6.8 mm".
    public static func focalLength(_ millimetres: Double) -> String { "\(decimal(millimetres, digits: 1)) mm" }

    /// "1/250 s · f/8 · ISO 200": what of the three the picture says. The Info panel, the viewer's info and the
    /// Previews view's captions all write it so.
    public static func exposureSettings(seconds: Double?, fNumber value: Double?, iso: Int?) -> String? {
        let parts = [
            seconds.flatMap { $0 > 0 && $0.isFinite ? exposure($0) : nil },
            value.flatMap { $0 > 0 && $0.isFinite ? fNumber($0) : nil },
            iso.flatMap { $0 > 0 ? "ISO \($0)" : nil },
        ]
        let said = parts.compactMap { $0 }
        return said.isEmpty ? nil : said.joined(separator: " · ")
    }

    /// EXIF's offset from UTC as a person reads it: "+03:00" is "UTC+3", "-05:30" "UTC−5:30", "+00:00" "UTC"; nil for
    /// anything else.
    public static func utcOffset(_ offset: String) -> String? {
        let bytes = Array(offset.utf8)
        guard bytes.count == 6, bytes[0] == UInt8(ascii: "+") || bytes[0] == UInt8(ascii: "-"),
            bytes[3] == UInt8(ascii: ":"), let hours = Int(String(decoding: bytes[1..<3], as: UTF8.self)),
            let minutes = Int(String(decoding: bytes[4..<6], as: UTF8.self)), hours <= 14, minutes < 60
        else { return nil }
        if hours == 0 && minutes == 0 { return "UTC" }
        let sign = bytes[0] == UInt8(ascii: "-") ? "\u{2212}" : "+"
        return "UTC\(sign)\(hours)" + (minutes == 0 ? "" : String(format: ":%02d", minutes))
    }

    /// The camera, as the Info panel and the viewer's info name it: the model, after the first word of its maker's
    /// name unless the model begins with it ("NIKON CORPORATION", "NIKON Z 6" reads "NIKON Z 6"; "RICOH IMAGING
    /// COMPANY, LTD.", "GR III" reads "RICOH GR III"), and an iPhone without "Apple".
    public static func camera(make: String?, model: String?) -> String? {
        func trimmed(_ text: String?) -> String? {
            let text = text?.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
            return text?.isEmpty == false ? text : nil
        }
        let make = trimmed(make)
        guard let model = trimmed(model) else { return make }
        guard let brand = make?.split(separator: " ").first.map(String.init) else { return model }
        if brand == "Apple" || model.lowercased().hasPrefix(brand.lowercased()) { return model }
        return "\(brand) \(model)"
    }

    /// "50 mm (75 mm equivalent)", and "50 mm" where that doesn't fit; one length alone where the two are the same or
    /// the picture gives only one ("75 mm equivalent" for the equivalent alone).
    public static func focalLengthTexts(_ focal: Double?, equivalent: Double?) -> (full: String, short: String)? {
        let focal = focal.flatMap { $0 > 0 && $0.isFinite ? $0 : nil }
        let equivalent = equivalent.flatMap { $0 > 0 && $0.isFinite ? $0 : nil }
        switch (focal, equivalent) {
        case (let focal?, let equivalent?):
            let short = focalLength(focal)
            let other = focalLength(equivalent)
            return other == short ? (short, short) : ("\(short) (\(other) equivalent)", short)
        case (let focal?, nil):
            let text = focalLength(focal)
            return (text, text)
        case (nil, let equivalent?):
            let text = "\(focalLength(equivalent)) equivalent"
            return (text, text)
        case (nil, nil):
            return nil
        }
    }

    /// Exposure compensation as cameras step it, in thirds and halves where it is one: "+2/3 EV", "−1 1/3 EV",
    /// "0 EV"; otherwise in tenths, "+0.7 EV".
    public static func exposureBias(_ ev: Double) -> String {
        let size = abs(ev)
        // Less than a camera's smallest step, a third, rounds to none: never "+0 EV". A value no camera writes
        // (infinite, or thousands of stops) is said as it is.
        guard ev.isFinite, size < 1000 else { return "\(ev) EV" }
        guard size >= 0.05 else { return "0 EV" }
        let sign = ev < 0 ? "\u{2212}" : "+"
        var whole = Int(size.rounded(.down))
        let fraction = size - Double(whole)
        var amount = decimal(size, digits: 1)
        for denominator in [2, 3] {
            var numerator = Int((fraction * Double(denominator)).rounded())
            guard abs(fraction - Double(numerator) / Double(denominator)) < 0.02 else { continue }
            if numerator == denominator {
                whole += 1
                numerator = 0
            }
            let part = numerator == 0 ? nil : "\(numerator)/\(denominator)"
            amount = [whole > 0 || part == nil ? "\(whole)" : nil, part].compactMap { $0 }.joined(separator: " ")
            break
        }
        return "\(sign)\(amount) EV"
    }

    /// EXIF's exposure program, in words; nil for "not defined" and a code EXIF doesn't name.
    public static func exposureProgram(_ code: Int) -> String? {
        let names = [
            1: "Manual", 2: "Program", 3: "Aperture priority", 4: "Shutter priority", 5: "Creative", 6: "Action",
            7: "Portrait", 8: "Landscape",
        ]
        return names[code]
    }

    /// EXIF's metering mode, in words; nil for "unknown".
    public static func meteringMode(_ code: Int) -> String? {
        let names = [
            1: "Average", 2: "Center-weighted", 3: "Spot", 4: "Multi-spot", 5: "Pattern", 6: "Partial", 255: "Other",
        ]
        return names[code]
    }

    /// The light EXIF says the white balance was set for: "Daylight", "Tungsten"; nil for "unknown".
    public static func lightSource(_ code: Int) -> String? {
        let names = [
            1: "Daylight", 2: "Fluorescent", 3: "Tungsten", 4: "Flash", 9: "Fine weather", 10: "Cloudy", 11: "Shade",
            12: "Daylight fluorescent", 13: "Day white fluorescent", 14: "Cool white fluorescent",
            15: "White fluorescent", 16: "Warm white fluorescent", 17: "Standard light A", 18: "Standard light B",
            19: "Standard light C", 20: "D55", 21: "D65", 22: "D75", 23: "D50", 24: "ISO studio tungsten",
            255: "Other",
        ]
        return names[code]
    }

    /// The white balance, with the light it was set for where the picture says: "Manual (Daylight)", and "Manual"
    /// where that doesn't fit.
    public static func whiteBalance(_ code: Int?, lightSource source: Int?) -> (full: String, short: String)? {
        let mode: String? =
            switch code {
            case 0: "Auto"
            case 1: "Manual"
            default: nil
            }
        let light = source.flatMap(lightSource)
        guard let main = mode ?? light else { return nil }
        guard mode != nil, let light else { return (main, main) }
        return ("\(main) (\(light))", main)
    }

    /// EXIF's flash bits in words: whether it fired, how it was set and red-eye reduction, or "No flash" for a camera
    /// without one. Its short form says only whether it fired.
    public static func flash(_ bits: Int) -> (full: String, short: String) {
        if bits & 0x20 != 0 { return ("No flash", "No flash") }
        let mode = bits >> 3 & 3
        guard bits & 1 == 1 else {
            switch mode {
            case 2: return ("Off", "Off")
            case 3: return ("Auto, did not fire", "Did not fire")
            default: return ("Did not fire", "Did not fire")
            }
        }
        let parts = ["Fired", mode == 3 ? "auto" : nil, bits & 0x40 != 0 ? "red-eye reduction" : nil]
        return (parts.compactMap { $0 }.joined(separator: ", "), "Fired")
    }

    /// What a picture's file holds: "Embedded JPEG 8192 × 5464 · RAW" for a camera RAW, "JPEG 8192 × 5464 · RAW" where
    /// that doesn't fit; "Thumbnail 160 × 120" for a picture with one of its own; nil for a picture with neither.
    public static func previews(isRaw: Bool, embedded: InfoDetails.Image.Size?) -> (full: String, short: String)? {
        let size = embedded.map { dimensions($0.width, $0.height) }
        guard isRaw else { return size.map { ("Thumbnail \($0)", "Thumbnail \($0)") } }
        guard let size else { return ("RAW", "RAW") }
        return ("Embedded JPEG \(size) · RAW", "JPEG \(size) · RAW")
    }

    /// "38.7223° N, 9.1393° W".
    public static func location(latitude: Double, longitude: Double) -> String {
        func part(_ value: Double, _ positive: String, _ negative: String) -> String {
            "\(JSString.toFixed(abs(value), 4))° \(value < 0 ? negative : positive)"
        }
        return "\(part(latitude, "N", "S")), \(part(longitude, "E", "W"))"
    }

    /// "8.4 Mbit/s".
    public static func bitRate(_ bitsPerSecond: Double) -> String {
        guard bitsPerSecond.isFinite, bitsPerSecond >= 0 else { return pending }
        if bitsPerSecond >= 1_000_000 { return "\(JSString.toFixed(bitsPerSecond / 1_000_000, 1)) Mbit/s" }
        return "\(Int((bitsPerSecond / 1000).rounded())) kbit/s"
    }

    /// "48 kHz, stereo".
    public static func audio(sampleRate: Double?, channels: Int?) -> String? {
        var parts: [String] = []
        if let sampleRate, sampleRate > 0 {
            let khz = sampleRate / 1000
            parts.append("\(JSString.toFixed(khz, khz.rounded() == khz ? 0 : 1)) kHz")
        }
        if let channels {
            parts.append(channels == 1 ? "mono" : channels == 2 ? "stereo" : "\(channels) channels")
        }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    /// "A4 · 210 × 297 mm", "Letter · 8.5 × 11 in": the page's paper where it is one, in the units of the region.
    public static func pageSize(width: Double, height: Double, locale: Locale = FormatLocale.current) -> String {
        let papers: [(String, Double, Double)] = [
            ("A3", 842, 1191), ("A4", 595, 842), ("A5", 420, 595), ("Letter", 612, 792), ("Legal", 612, 1008),
            ("Tabloid", 792, 1224),
        ]
        guard width.isFinite, height.isFinite, width > 0, height > 0, max(width, height) < 1e7 else { return pending }
        let short = min(width, height)
        let long = max(width, height)
        let paper = papers.first { abs($0.1 - short) <= 2 && abs($0.2 - long) <= 2 }?.0
        let size: String
        if locale.measurementSystem == .us {
            func inches(_ points: Double) -> String {
                let value = points / 72
                return JSString.toFixed(value, (value * 10).rounded() == value * 10 && value.rounded() == value ? 0 : 1)
            }
            size = "\(inches(width)) × \(inches(height)) in"
        } else {
            size = "\(Int((width / 72 * 25.4).rounded())) × \(Int((height / 72 * 25.4).rounded())) mm"
        }
        return paper.map { "\($0) · \(size)" } ?? size
    }

    /// What one of the three groups of the mode lets do: "Read & Write", "Read only", "Write only", "No Access".
    public static func privilege(_ mode: Int, shift: Int) -> String {
        let read = mode >> (shift + 2) & 1 == 1
        let write = mode >> (shift + 1) & 1 == 1
        return read && write ? "Read & Write" : read ? "Read only" : write ? "Write only" : "No Access"
    }

    /// The same in letters: "rw", "r", "w", "none".
    public static func privilegeLetters(_ mode: Int, shift: Int) -> String {
        let read = mode >> (shift + 2) & 1 == 1
        let write = mode >> (shift + 1) & 1 == 1
        return read && write ? "rw" : read ? "r" : write ? "w" : "none"
    }

    /// Who the owner or the group is and what it may do, in full: "demo (you) · Read & Write"; what it may do alone
    /// until the name is read.
    public static func access(_ name: String?, isYou: Bool, _ access: String) -> String {
        guard let name else { return access }
        return "\(name)\(isYou ? " (you)" : "") · \(access)"
    }

    /// The same on one line of the room `fits` says there is: in words, else in letters, else in letters with the
    /// name cut short at its end ("dem… (you) · rw"), to its first letter at the least.
    public static func access(
        _ name: String?, isYou: Bool, words: String, letters: String, fits: (String) -> Bool
    ) -> String {
        let full = access(name, isYou: isYou, words)
        if fits(full) { return full }
        let short = access(name, isYou: isYou, letters)
        guard let name, name.count > 1, !fits(short) else { return short }
        let tail = "\u{2026}\(isYou ? " (you)" : "") · \(letters)"
        let characters = Array(name)
        var low = 1
        var high = max(1, characters.count - 1)
        while low < high {
            let middle = (low + high + 1) / 2
            if fits(String(characters[..<middle]) + tail) { low = middle } else { high = middle - 1 }
        }
        return String(characters[..<low]) + tail
    }

    /// An extended attribute's name in words where it is one macOS or Finder keeps: "Quarantined", "Code signature";
    /// any other by its own name.
    public static func attribute(_ name: String) -> String {
        if name.hasPrefix("com.apple.cs.") { return "Code signature" }
        return attributeWords[name] ?? name
    }

    static let attributeWords: [String: String] = [
        "com.apple.quarantine": "Quarantined",
        "com.apple.metadata:kMDItemWhereFroms": "Downloaded from",
        "com.apple.metadata:kMDItemDownloadedDate": "Download date",
        "com.apple.metadata:_kMDItemUserTags": "Tags",
        "com.apple.metadata:kMDItemFinderComment": "Finder comment",
        "com.apple.FinderInfo": "Finder info",
        "com.apple.ResourceFork": "Resource fork",
        "com.apple.lastuseddate#PS": "Last opened date",
        "com.apple.TextEncoding": "Text encoding",
        "com.apple.macl": "App access",
        "com.apple.rootless": "Protected by macOS",
    ]

    /// The kinds of several items, the most first: "HEIF Image (9), QuickTime movie (2), Folder", and what stands for
    /// it where it doesn't fit on one line: "3 kinds".
    public static func kinds(_ labels: [String]) -> (full: String, short: String) {
        var order: [String] = []
        var counts: [String: Int] = [:]
        for label in labels {
            if counts[label] == nil { order.append(label) }
            counts[label, default: 0] += 1
        }
        let sorted = order.enumerated().sorted { a, b in
            let (ca, cb) = (counts[a.element] ?? 0, counts[b.element] ?? 0)
            return ca != cb ? ca > cb : a.offset < b.offset
        }.map(\.element)
        let full = sorted.map { counts[$0] == 1 ? $0 : "\($0) (\(FormatLocale.count(counts[$0] ?? 0)))" }
            .joined(separator: ", ")
        let short = order.count == 1 ? full : "\(FormatLocale.count(order.count)) kinds"
        return (full, short)
    }
}
