// What the sidecars other than XMP say: RawTherapee's rank and label, the editing apps' files, a drone's flight log
import Foundation

/// The sidecars of other apps, read only: a `.pp3`'s rank and color label (RawTherapee), the app a `.aae`, `.dop`,
/// `.on1`, `.cos` or `.acr` beside a picture says edited it, and a `.srt` flight log's first position for its movie.
public enum OtherSidecars {
    /// The extensions read for a picture, besides `xmp`, in the order they are looked for.
    public static let pictureExtensions = ["pp3", "aae", "dop", "on1", "cos", "acr"]

    /// Whether a sidecar with `fileExtension` is read for what it says (a `.pp3`): the editing apps' files are only
    /// named.
    public static func readsText(extension fileExtension: String) -> Bool {
        fileExtension.lowercased() == "pp3"
    }

    /// The app whose edits a sidecar with `fileExtension` holds, as the Info panel names it; nil for any other.
    public static func editingApp(extension fileExtension: String) -> String? {
        switch fileExtension.lowercased() {
        case "aae": "Photos"
        case "dop": "DxO PhotoLab"
        case "on1": "ON1 Photo RAW"
        case "cos": "Capture One"
        case "acr": "Adobe Camera Raw"
        default: nil
        }
    }

    /// What the sidecar named `name` with `text` in it says, as the fields an XMP packet has: a `.pp3`'s rating and
    /// label, an editing app's file's edits; nil for a sidecar that says nothing read here.
    public static func fields(name: String, text: String?) -> XMPFields? {
        let fileExtension = (name as NSString).pathExtension.lowercased()
        if readsText(extension: fileExtension) {
            guard let text else { return nil }
            let profile = RawTherapeeProfile(text)
            var fields = XMPFields()
            fields.rating = profile.rating
            fields.labels = profile.label.map { [$0] } ?? []
            return fields.isEmpty ? nil : fields
        }
        guard let app = editingApp(extension: fileExtension) else { return nil }
        var fields = XMPFields()
        fields.hasDevelopSettings = true
        fields.creatorTool = app
        return fields
    }
}

/// A RawTherapee processing profile's `[General]` section: `Rank`, 0 to 5 stars (0, none), and `ColorLabel`, 0 for
/// none, then red, yellow, green, blue and purple.
public struct RawTherapeeProfile: Equatable, Sendable {
    public var rating: XMPRating?
    public var label: XMPLabel?

    public init(_ text: String) {
        var inGeneral = false
        for raw in text.split(whereSeparator: \.isNewline) {
            // A byte order mark before the first line, as an editor on Windows may leave, is no part of it.
            let line = raw.trimmingCharacters(in: Self.blank)
            if line.hasPrefix("[") {
                inGeneral = line == "[General]"
                continue
            }
            guard inGeneral, let equals = line.firstIndex(of: "=") else { continue }
            let key = line[..<equals].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: equals)...].trimmingCharacters(in: .whitespaces)
            guard let number = Int(value) else { continue }
            switch key {
            case "Rank" where (1...5).contains(number): rating = .stars(number)
            case "ColorLabel":
                let colors: [XMPLabel.Color] = [.red, .yellow, .green, .blue, .purple]
                if (1...colors.count).contains(number) {
                    let color = colors[number - 1]
                    label = XMPLabel(color: color, name: color.title)
                }
            default: break
            }
        }
    }

    private static let blank = CharacterSet.whitespaces.union(CharacterSet(charactersIn: "\u{FEFF}"))
}

/// A drone's flight log beside its movie (DJI's `.srt`): where the movie began, from the log's first position.
public enum FlightLog {
    /// The first latitude and longitude the log gives, in any of the forms DJI's drones write: `[latitude: 22.5]
    /// [longitude: 113.9]` (`longtitude` on some), `GPS(113.9,22.5,…)` with the longitude first, or `GPS: 22.5,
    /// 113.9`; nil where it gives none, or none on Earth.
    public static func firstPlace(_ text: String) -> (latitude: Double, longitude: Double)? {
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = String(raw)
            if let latitude = number(after: ["latitude"], in: line),
                let longitude = number(after: ["longitude", "longtitude"], in: line),
                let place = valid(latitude, longitude)
            {
                return place
            }
            if let range = line.range(of: "GPS(") {
                let inside = line[range.upperBound...].prefix { $0 != ")" }
                let parts = inside.split(separator: ",").compactMap { leadingNumber($0) }
                if parts.count >= 2, let place = valid(parts[1], parts[0]) { return place }
            }
            if let range = line.range(of: "GPS:") {
                let parts = line[range.upperBound...].split(separator: ",").prefix(2).compactMap { leadingNumber($0) }
                if parts.count == 2, let place = valid(parts[0], parts[1]) { return place }
            }
        }
        return nil
    }

    /// A place on Earth, and not the 0, 0 a drone writes before it has found its position.
    private static func valid(_ latitude: Double, _ longitude: Double) -> (latitude: Double, longitude: Double)? {
        guard abs(latitude) <= 90, abs(longitude) <= 180, latitude != 0 || longitude != 0 else { return nil }
        return (latitude, longitude)
    }

    /// The number after `keys` and a colon in `line` ("latitude : 22.5", "latitude: 22.5").
    private static func number(after keys: [String], in line: String) -> Double? {
        for key in keys {
            guard let range = line.range(of: key, options: .caseInsensitive) else { continue }
            let rest = line[range.upperBound...].drop { $0 == " " }
            guard rest.first == ":" else { continue }
            if let value = leadingNumber(rest.dropFirst()) { return value }
        }
        return nil
    }

    /// The number `text` begins with, spaces before it passed over, signed or not; what follows it (a unit, a bracket)
    /// is no part of it.
    private static func leadingNumber(_ text: Substring) -> Double? {
        let rest = text.drop { $0 == " " }
        var digits = rest.prefix { $0.isNumber || $0 == "." || $0 == "-" || $0 == "+" }
        if digits.first == "+" { digits = digits.dropFirst() }
        return Double(digits)
    }
}
