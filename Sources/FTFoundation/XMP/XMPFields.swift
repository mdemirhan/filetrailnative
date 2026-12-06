// What a picture's XMP says that the app shows: its rating, its label, its turn, its keywords and the like
import Foundation

/// One property of an XMP packet, by its namespace's URI and its name, whatever prefix the app that wrote it chose. A
/// simple value is one string; an array (bag or seq) its items in order; a language alternative its default first.
public struct XMPProperty: Equatable, Sendable {
    public var namespace: String
    public var name: String
    public var values: [String]

    public init(namespace: String, name: String, values: [String]) {
        self.namespace = namespace
        self.name = name
        self.values = values
    }

    public init(namespace: String, name: String, value: String) {
        self.init(namespace: namespace, name: name, values: [value])
    }

    /// The value of a simple property, trimmed; nil when empty.
    var text: String? {
        guard let first = values.first?.trimmingCharacters(in: .whitespacesAndNewlines), !first.isEmpty else {
            return nil
        }
        return first
    }
}

/// The namespaces read.
public enum XMPNamespace {
    public static let xmp = "http://ns.adobe.com/xap/1.0/"
    public static let tiff = "http://ns.adobe.com/tiff/1.0/"
    public static let dublinCore = "http://purl.org/dc/elements/1.1/"
    public static let photoshop = "http://ns.adobe.com/photoshop/1.0/"
    public static let lightroom = "http://ns.adobe.com/lightroom/1.0/"
    public static let cameraRaw = "http://ns.adobe.com/camera-raw-settings/1.0/"
    public static let microsoftPhoto = "http://ns.microsoft.com/photo/1.0/"
    public static let darktable = "http://darktable.sf.net/"
    public static let digiKam = "http://www.digikam.org/ns/1.0/"
}

/// A picture's rating as the apps that cull write it: one to five stars, or Rejected. No rating is nil.
public enum XMPRating: Equatable, Hashable, Sendable, Comparable {
    case rejected
    case stars(Int)

    /// The rating kept in a byte: −1 Rejected, 1 to 5 the stars, 0 none.
    public init?(byte: Int8) {
        switch byte {
        case -1: self = .rejected
        case 1...5: self = .stars(Int(byte))
        default: return nil
        }
    }

    public var byte: Int8 {
        switch self {
        case .rejected: -1
        case .stars(let count): Int8(count)
        }
    }

    /// The stars drawn: "★★★", or "✕" for Rejected.
    public var stars: String {
        switch self {
        case .rejected: "\u{2715}"
        case .stars(let count): String(repeating: "\u{2605}", count: count)
        }
    }

    /// The stars where there is no room for them all: "★4"; "✕" for Rejected.
    public var short: String {
        switch self {
        case .rejected: "\u{2715}"
        case .stars(let count): "\u{2605}\(count)"
        }
    }

    /// What the Info panel and VoiceOver say: "4 stars", "1 star", "Rejected".
    public var spoken: String {
        switch self {
        case .rejected: "Rejected"
        case .stars(let count): count == 1 ? "1 star" : "\(count) stars"
        }
    }

    public static func < (lhs: XMPRating, rhs: XMPRating) -> Bool { lhs.byte < rhs.byte }
}

/// A color label as the apps that cull write it: one of the colors their lists name, or a name no list knows, shown
/// grey with its name.
public struct XMPLabel: Equatable, Hashable, Sendable {
    public enum Color: String, Equatable, Hashable, Sendable, CaseIterable {
        case red, orange, yellow, green, blue, purple, pink, grey
    }

    /// The color drawn.
    public var color: Color
    /// The name as the file has it ("Red", "Select", "To Do"); the color's own name for a label written as a number.
    public var name: String

    public init(color: Color, name: String) {
        self.color = color
        self.name = name
    }

    /// The label `xmp:Label` names: Lightroom's colors in its languages and Bridge's names map to their color; any
    /// other name is grey.
    public init(named name: String) {
        self.init(color: Self.colorsByName[Self.key(name)] ?? .grey, name: name)
    }

    private static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).folding(
            options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    /// Lightroom's five colors in the languages it is sold in, Bridge's names for them, and Capture One's orange and
    /// pink.
    private static let colorsByName: [String: Color] = {
        var names: [Color: [String]] = [
            .red: [
                "Red", "Select", "Rot", "Rouge", "Rojo", "Rosso", "Rood", "Vermelho", "Röd", "Rød", "Punainen",
                "Czerwony", "Красный", "赤", "红色", "紅色", "빨간색",
            ],
            .yellow: [
                "Yellow", "Second", "Gelb", "Jaune", "Amarillo", "Giallo", "Geel", "Amarelo", "Gul", "Keltainen",
                "Żółty", "Желтый", "Жёлтый", "黄", "黄色", "黃色", "노란색",
            ],
            .green: [
                "Green", "Approved", "Grün", "Vert", "Verde", "Groen", "Grön", "Grøn", "Vihreä", "Zielony",
                "Зеленый", "Зелёный", "緑", "绿色", "綠色", "녹색",
            ],
            .blue: [
                "Blue", "Review", "Blau", "Bleu", "Azul", "Blu", "Blauw", "Blå", "Sininen", "Niebieski", "Синий",
                "青", "蓝色", "藍色", "파란색",
            ],
            .purple: [
                "Purple", "To Do", "Lila", "Violet", "Púrpura", "Morado", "Viola", "Paars", "Roxo", "Violett",
                "Purppura", "Fioletowy", "Фиолетовый", "紫", "紫色", "자주색",
            ],
        ]
        names[.orange] = ["Orange"]
        names[.pink] = ["Pink"]
        var map: [String: Color] = [:]
        for (color, list) in names { for name in list { map[key(name)] = color } }
        return map
    }()

    /// darktable's color labels, by number.
    static func darktable(_ number: Int) -> XMPLabel? {
        let colors: [Color] = [.red, .yellow, .green, .blue, .purple]
        guard colors.indices.contains(number) else { return nil }
        return XMPLabel(color: colors[number], name: colors[number].title)
    }

    /// digiKam's color label, by number; 0 is none.
    static func digiKam(_ number: Int) -> XMPLabel? {
        let colors: [Int: Color] = [1: .red, 2: .orange, 3: .yellow, 4: .green, 5: .blue, 6: .purple, 7: .grey]
        guard let color = colors[number] else { return nil }
        return XMPLabel(color: color, name: color.title)
    }
}

extension XMPLabel.Color {
    /// The color's name in the Info panel.
    public var title: String {
        switch self {
        case .red: "Red"
        case .orange: "Orange"
        case .yellow: "Yellow"
        case .green: "Green"
        case .blue: "Blue"
        case .purple: "Purple"
        case .pink: "Pink"
        case .grey: "Grey"
        }
    }
}

/// What one XMP packet says, of what the app shows. Nil or empty where it says nothing.
public struct XMPFields: Equatable, Sendable {
    public var rating: XMPRating?
    /// It says the picture has no rating (`xmp:Rating` 0): an unrating, which wins over an older packet's stars as a
    /// rating would.
    public var saysUnrated = false
    /// The labels, in order: one from `xmp:Label` or digiKam, several from darktable.
    public var labels: [XMPLabel] = []
    /// The turn, an EXIF orientation 1 to 8.
    public var orientation: UInt8?
    public var keywords: [String] = []
    /// Lightroom's keywords with their parents, "Places|Portugal|Lisbon".
    public var hierarchicalKeywords: [String] = []
    public var title: String?
    public var caption: String?
    public var creators: [String] = []
    public var copyright: String?
    /// When the metadata was last changed, by the app that wrote it.
    public var metadataDate: Date?
    /// The extension of the picture a sidecar is for, lowercased ("arw"), where it says.
    public var sidecarForExtension: String?
    /// The app that last wrote it, as it names itself.
    public var creatorTool: String?
    /// Whether it carries Camera Raw's or Lightroom's develop settings. The settings themselves are read only where
    /// Use Saved Edits asks for a RAW's (`SavedEditsLookup`).
    public var hasDevelopSettings = false

    public init() {}

    public var isEmpty: Bool { self == XMPFields() }

    /// The fields of the properties of one packet.
    public init(_ properties: [XMPProperty]) {
        var microsoftRating: XMPRating?
        var rejectedByPick = false
        var label: XMPLabel?
        var darktableLabels: [XMPLabel] = []
        var digiKamLabel: XMPLabel?
        for property in properties {
            switch (property.namespace, property.name) {
            case (XMPNamespace.xmp, "Rating"):
                rating = property.text.flatMap(Self.rating(xmp:))
                saysUnrated = rating == nil && property.text.flatMap { Double($0)?.rounded() } == 0
            case (XMPNamespace.microsoftPhoto, "Rating"), (XMPNamespace.microsoftPhoto.dropSlash, "Rating"):
                microsoftRating = property.text.flatMap(Self.rating(microsoft:))
            case (XMPNamespace.digiKam, "PickLabel"):
                rejectedByPick = property.text.flatMap(Self.integer) == 1
            case (XMPNamespace.xmp, "Label"):
                label = property.text.map(XMPLabel.init(named:))
            case (XMPNamespace.darktable, "colorlabels"):
                darktableLabels = property.values.compactMap { Self.integer($0).flatMap(XMPLabel.darktable) }
            case (XMPNamespace.digiKam, "ColorLabel"):
                digiKamLabel = property.text.flatMap(Self.integer).flatMap(XMPLabel.digiKam)
            case (XMPNamespace.tiff, "Orientation"):
                orientation = property.text.flatMap(Self.integer).flatMap { (1...8).contains($0) ? UInt8($0) : nil }
            case (XMPNamespace.dublinCore, "subject"):
                keywords = Self.cleaned(property.values)
            case (XMPNamespace.lightroom, "hierarchicalSubject"):
                hierarchicalKeywords = Self.cleaned(property.values)
            case (XMPNamespace.dublinCore, "title"):
                title = property.text
            case (XMPNamespace.dublinCore, "description"):
                caption = property.text
            case (XMPNamespace.dublinCore, "creator"):
                creators = Self.cleaned(property.values)
            case (XMPNamespace.dublinCore, "rights"):
                copyright = property.text
            case (XMPNamespace.xmp, "MetadataDate"):
                metadataDate = property.text.flatMap { XMPDate.parse($0) }
            case (XMPNamespace.photoshop, "SidecarForExtension"):
                sidecarForExtension = property.text?.lowercased()
            case (XMPNamespace.xmp, "CreatorTool"):
                creatorTool = property.text
            case (XMPNamespace.cameraRaw, "HasSettings"):
                hasDevelopSettings = property.text?.lowercased() == "true"
            default:
                break
            }
        }
        // A rating of the XMP's own wins; Windows' is read where there is none, and digiKam's pick label rejects.
        if rating == nil, !saysUnrated { rating = microsoftRating }
        if rejectedByPick, rating == nil {
            rating = .rejected
            saysUnrated = false
        }
        labels = label.map { [$0] } ?? (darktableLabels.isEmpty ? digiKamLabel.map { [$0] } ?? [] : darktableLabels)
    }

    /// `xmp:Rating`: 1 to 5 stars, −1 Rejected, 0 none. A fraction is rounded, as some apps write "3.0"; a number past
    /// the ends is the end it is past.
    static func rating(xmp text: String) -> XMPRating? {
        guard let value = Double(text), value.isFinite else { return nil }
        let rounded = value.rounded()
        if rounded < 0 { return .rejected }
        return XMPRating(byte: Int8(min(rounded, 5)))
    }

    /// Windows' `MicrosoftPhoto:Rating`, 1 to 99: 1, 25, 50, 75 and 99 for one to five stars.
    static func rating(microsoft text: String) -> XMPRating? {
        guard let value = integer(text), value > 0 else { return nil }
        switch value {
        case ..<13: return .stars(1)
        case ..<38: return .stars(2)
        case ..<63: return .stars(3)
        case ..<88: return .stars(4)
        default: return .stars(5)
        }
    }

    /// A whole number as an XMP writes one ("3", "3.0"); nil for one that isn't, or that no Int holds ("1e20").
    static func integer(_ text: String) -> Int? {
        Int(text.trimmingCharacters(in: .whitespaces)) ?? Double(text).flatMap { Int(exactly: $0.rounded(.towardZero)) }
    }

    private static func cleaned(_ values: [String]) -> [String] {
        values.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
}

extension String {
    /// Windows writes its namespace with and without the closing slash.
    fileprivate var dropSlash: String { hasSuffix("/") ? String(dropLast()) : self }
}

/// XMP's dates: ISO 8601, to the year, the month, the day, the minute, the second or a fraction, with or without a
/// time zone (one without is taken as the Mac's). Read by hand: a folder's sidecars are many, and a formatter each is
/// slow.
public enum XMPDate {
    public static func parse(_ text: String, timeZone: TimeZone = .current) -> Date? {
        var scanner = Array(text.trimmingCharacters(in: .whitespaces).utf8)[...]
        func number(_ digits: Int) -> Int? {
            guard scanner.count >= digits else { return nil }
            var value = 0
            for byte in scanner.prefix(digits) {
                guard byte >= 0x30, byte <= 0x39 else { return nil }
                value = value * 10 + Int(byte - 0x30)
            }
            scanner = scanner.dropFirst(digits)
            return value
        }
        func take(_ character: Character) -> Bool {
            guard scanner.first == character.asciiValue else { return false }
            scanner = scanner.dropFirst()
            return true
        }
        guard let year = number(4) else { return nil }
        var parts = DateComponents(year: year, month: 1, day: 1, hour: 0, minute: 0, second: 0)
        var zone: TimeZone?
        if take("-") {
            guard let month = number(2), (1...12).contains(month) else { return nil }
            parts.month = month
            if take("-") {
                guard let day = number(2), (1...31).contains(day) else { return nil }
                parts.day = day
                if take("T") {
                    guard let hour = number(2), take(":"), let minute = number(2), hour < 24, minute < 60 else {
                        return nil
                    }
                    parts.hour = hour
                    parts.minute = minute
                    if take(":") {
                        guard let second = number(2), second < 61 else { return nil }
                        parts.second = second
                        if take(".") {
                            var fraction = 0.0
                            var scale = 0.1
                            while let byte = scanner.first, byte >= 0x30, byte <= 0x39 {
                                fraction += Double(byte - 0x30) * scale
                                scale /= 10
                                scanner = scanner.dropFirst()
                            }
                            parts.nanosecond = Int(fraction * 1_000_000_000)
                        }
                    }
                    if take("Z") {
                        zone = TimeZone(secondsFromGMT: 0)
                    } else if let sign = scanner.first, sign == UInt8(ascii: "+") || sign == UInt8(ascii: "-") {
                        scanner = scanner.dropFirst()
                        guard let hours = number(2) else { return nil }
                        _ = take(":")
                        let minutes = number(2) ?? 0
                        let seconds = (hours * 3600 + minutes * 60) * (sign == UInt8(ascii: "-") ? -1 : 1)
                        // An offset no place has (past 18 hours) is no date, not one in this Mac's zone.
                        guard let offset = TimeZone(secondsFromGMT: seconds) else { return nil }
                        zone = offset
                    }
                }
            }
        }
        guard scanner.isEmpty else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone ?? timeZone
        return calendar.date(from: parts)
    }
}
