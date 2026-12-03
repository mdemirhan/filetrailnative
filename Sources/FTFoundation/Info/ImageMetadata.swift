import Foundation

/// A value of a picture's metadata as ImageIO gives it, kept as plain values so it can be sent between threads.
public indirect enum MetadataValue: Equatable, Sendable {
    case text(String)
    case integer(Int)
    case number(Double)
    case flag(Bool)
    case list([MetadataValue])
    /// A dictionary within a dictionary, its keys in ImageIO's names.
    case group([String: MetadataValue])
    /// Bytes, said by how many there are.
    case bytes(Int)
}

/// Every field ImageIO reads of a picture, for All Metadata…: grouped by where the file keeps it (EXIF, TIFF, GPS,
/// IPTC and the rest), maker's notes left out, each field named and its value written as people read it.
public struct ImageMetadata: Equatable, Sendable {
    public struct Field: Equatable, Sendable {
        /// ImageIO's own name, the field's tooltip.
        public var key: String
        public var name: String
        public var value: String

        public init(key: String, name: String, value: String) {
            self.key = key
            self.name = name
            self.value = value
        }
    }

    public struct Group: Equatable, Sendable {
        public var name: String
        public var fields: [Field]

        public init(name: String, fields: [Field]) {
            self.name = name
            self.fields = fields
        }

        /// What a Copy of the whole group copies: a "Name: value" line for each field.
        public var text: String { fields.map { "\($0.name): \($0.value)" }.joined(separator: "\n") }
    }

    public var groups: [Group]

    public init(groups: [Group]) {
        self.groups = groups
    }

    public var fieldCount: Int { groups.reduce(0) { $0 + $1.fields.count } }

    /// The fields `query` finds, in their groups and their order, a group with none found left out: every word of
    /// `query` (split at white space) is in the field's name, its ImageIO name, its value or its group's name, case and
    /// accents aside. A query of no words finds every field.
    public func matching(_ query: String) -> ImageMetadata {
        let words = query.split(whereSeparator: \.isWhitespace).map { Self.folded(String($0)) }
        guard !words.isEmpty else { return self }
        return ImageMetadata(
            groups: groups.compactMap { group in
                let groupName = Self.folded(group.name)
                let fields = group.fields.filter { field in
                    let text = [groupName, Self.folded(field.name), Self.folded(field.key), Self.folded(field.value)]
                    return words.allSatisfy { word in text.contains { $0.contains(word) } }
                }
                return fields.isEmpty ? nil : Group(name: group.name, fields: fields)
            })
    }

    /// A text as a filter compares it: case and accents aside, the same in every language.
    private static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    /// The groups of `properties`, ImageIO's dictionary of a picture's properties: the plain values first, as Image,
    /// then EXIF, EXIF Aux, TIFF, GPS, IPTC and DNG, then any other A to Z. A maker's own notes (`{MakerCanon}`) are
    /// left out: their fields are the maker's and mostly numbers no one can read.
    public init(properties: [String: MetadataValue], dates: DateText = .shared) {
        var image: [Field] = []
        var groups: [Group] = []
        for (key, value) in properties {
            if key.hasPrefix("{"), key.hasSuffix("}"), case .group(let fields) = value {
                guard !key.hasPrefix("{Maker") else { continue }
                let name = Self.groupName(key)
                let list = Self.fields(fields, in: key, dates: dates)
                if !list.isEmpty { groups.append(Group(name: name, fields: list)) }
            } else {
                image += Self.fields([key: value], in: "", dates: dates)
            }
        }
        let order = ["EXIF", "EXIF Aux", "TIFF", "GPS", "IPTC", "DNG"]
        groups.sort { a, b in
            let (ia, ib) = (order.firstIndex(of: a.name) ?? order.count, order.firstIndex(of: b.name) ?? order.count)
            return ia != ib ? ia < ib : a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
        if !image.isEmpty { groups.insert(Group(name: "Image", fields: Self.sorted(image)), at: 0) }
        self.groups = groups
    }

    static let groupNames = [
        "{Exif}": "EXIF", "{ExifAux}": "EXIF Aux", "{TIFF}": "TIFF", "{GPS}": "GPS", "{IPTC}": "IPTC", "{DNG}": "DNG",
        "{JFIF}": "JFIF", "{PNG}": "PNG", "{GIF}": "GIF", "{HEIF}": "HEIF", "{HEICS}": "HEIF Sequence",
        "{8BIM}": "Photoshop", "{CIFF}": "CIFF", "{WebP}": "WebP", "{OpenEXR}": "OpenEXR", "{TGA}": "TGA",
        "{AVIS}": "AVIF Sequence", "{Raw}": "RAW",
    ]

    /// "{Exif}" reads "EXIF"; a dictionary the app doesn't name, by its own name without its braces.
    static func groupName(_ key: String) -> String {
        groupNames[key] ?? String(key.dropFirst().dropLast())
    }

    private static func sorted(_ fields: [Field]) -> [Field] {
        fields.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The fields of one dictionary, A to Z; a dictionary inside it as fields named "Outer › Inner".
    private static func fields(_ values: [String: MetadataValue], in group: String, dates: DateText) -> [Field] {
        var list: [Field] = []
        func add(_ key: String, _ name: String, _ value: MetadataValue) {
            if case .group(let inner) = value {
                for (innerKey, innerValue) in inner {
                    add("\(key).\(innerKey)", "\(name) \u{203A} \(fieldName(innerKey))", innerValue)
                }
                return
            }
            let text = Self.text(value, key: key, group: group, dates: dates)
            if !text.isEmpty { list.append(Field(key: key, name: name, value: text)) }
        }
        for (key, value) in values { add(key, fieldName(key), value) }
        return sorted(list)
    }

    // MARK: Names

    /// Names whose words splitting alone gets wrong.
    static let fieldNames = [
        "FNumber": "F-Number", "FocalLenIn35mmFilm": "Focal Length in 35 mm Film", "ExifVersion": "EXIF Version",
        "FlashPixVersion": "FlashPix Version", "Depth": "Bit Depth", "ExposureBiasValue": "Exposure Bias",
    ]

    /// ImageIO's name in words: "ExposureTime" reads "Exposure Time", "ISOSpeedRatings" "ISO Speed Ratings",
    /// "PixelXDimension" "Pixel X Dimension".
    public static func fieldName(_ key: String) -> String {
        if let name = fieldNames[key] { return name }
        let characters = Array(key)
        var words = ""
        for (index, character) in characters.enumerated() {
            if index > 0 {
                let before = characters[index - 1]
                let after = index + 1 < characters.count ? characters[index + 1] : nil
                let startsWord =
                    (character.isUppercase && (before.isLowercase || before.isNumber))
                    || (character.isUppercase && before.isUppercase && after?.isLowercase == true)
                    || (character.isNumber && before.isLetter)
                if startsWord, before != " ", before != "_" { words.append(" ") }
            }
            words.append(character == "_" ? " " : character)
        }
        return words
    }

    // MARK: Values

    /// The fields a value is written for by what it means: an exposure as "1/250 s", a mode in words.
    private static func text(_ value: MetadataValue, key: String, group: String, dates: DateText) -> String {
        let number: Double? =
            switch value {
            case .integer(let integer): Double(integer)
            case .number(let double): double
            case .list(let items) where items.count == 1:
                if case .integer(let integer) = items[0] { Double(integer) } else { nil }
            default: nil
            }
        let code = number.flatMap { Int(exactly: $0) }
        let isExif = group == "{Exif}" || group == "{ExifAux}"
        switch key {
        // Only a value a camera could have is written in its way: 0 (unknown to the camera) shows as the number it
        // is, not as "—" or "f/0".
        case "ExposureTime" where isExif: if let number, number > 0 { return InfoText.exposure(number) }
        case "FNumber" where isExif: if let number, number > 0, number.isFinite { return InfoText.fNumber(number) }
        case "FocalLength" where isExif, "FocalLenIn35mmFilm" where isExif:
            if let number, number > 0, number.isFinite { return InfoText.focalLength(number) }
        case "ExposureBiasValue" where isExif: if let number { return InfoText.exposureBias(number) }
        case "ExposureProgram" where isExif: if let code, let words = InfoText.exposureProgram(code) { return words }
        case "MeteringMode" where isExif: if let code, let words = InfoText.meteringMode(code) { return words }
        case "LightSource" where isExif: if let code, let words = InfoText.lightSource(code) { return words }
        case "Flash" where isExif: if let code { return InfoText.flash(code).full }
        case "WhiteBalance" where isExif:
            if let code, let words = InfoText.whiteBalance(code, lightSource: nil)?.full { return words }
        case "ExposureMode" where isExif:
            if let code, let words = [0: "Auto", 1: "Manual", 2: "Auto bracket"][code] { return words }
        case "SceneCaptureType" where isExif:
            if let code, let words = [0: "Standard", 1: "Landscape", 2: "Portrait", 3: "Night"][code] { return words }
        case "ColorSpace" where isExif:
            if let code, let words = [1: "sRGB", 65535: "Uncalibrated"][code] { return words }
        case "Orientation": if let code, let words = orientations[code] { return words }
        case "ResolutionUnit":
            if let code, let words = [1: "None", 2: "Inches", 3: "Centimetres"][code] { return words }
        case "Latitude" where group == "{GPS}", "Longitude" where group == "{GPS}",
            "DestLatitude" where group == "{GPS}",
            "DestLongitude" where group == "{GPS}":
            if let number { return "\(InfoText.decimal(number, digits: 6))°" }
        case "Altitude" where group == "{GPS}": if let number { return "\(InfoText.decimal(number, digits: 1)) m" }
        default: break
        }
        if case .list(let items) = value, key.hasSuffix("Version"),
            items.allSatisfy({ if case .integer = $0 { true } else { false } })
        {
            // "2, 3, 2" is version 2.3.2.
            return items.map { plain($0, dates: dates) }.joined(separator: ".")
        }
        return plain(value, dates: dates)
    }

    static let orientations = [
        1: "Normal", 2: "Mirrored", 3: "Rotated 180°", 4: "Mirrored, rotated 180°", 5: "Mirrored, rotated 90° left",
        6: "Rotated 90° right", 7: "Mirrored, rotated 90° right", 8: "Rotated 90° left",
    ]

    /// A value with no meaning of its own known: a number with what decimals it has (four at most), a list joined
    /// with commas, an EXIF date ("2026:11:24 09:12:03") in the app's own way of writing a time, as it was written.
    static func plain(_ value: MetadataValue, dates: DateText) -> String {
        switch value {
        case .text(let text):
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
            return exifDate(trimmed, timeZone: dates.timeZone).map(dates.dateTimeToTheSecond) ?? trimmed
        case .integer(let integer): return "\(integer)"
        case .number(let number): return InfoText.decimal(number, digits: 4)
        case .flag(let flag): return flag ? "Yes" : "No"
        case .list(let items):
            return items.map { plain($0, dates: dates) }.filter { !$0.isEmpty }.joined(separator: ", ")
        case .group(let fields):
            return fields.keys.sorted().map { "\(fieldName($0)): \(plain(fields[$0] ?? .text(""), dates: dates))" }
                .joined(separator: ", ")
        case .bytes(let count): return "\(FormatLocale.count(count)) \(count == 1 ? "byte" : "bytes")"
        }
    }

    /// An EXIF or TIFF date, "2026:11:24 09:12:03", read in the zone it is written in, so it is shown as the camera's
    /// clock said it.
    static func exifDate(_ text: String, timeZone: TimeZone) -> Date? {
        guard text.count == 19, text.dropFirst(4).first == ":", text.dropFirst(10).first == " " else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.date(from: text)
    }
}
