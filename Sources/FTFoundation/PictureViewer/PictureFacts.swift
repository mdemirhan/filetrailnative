// What a picture's EXIF says of how it was taken, written as the viewer's info shows it
import Foundation

/// How a picture was taken, as its EXIF and TIFF fields tell it: the camera, the lens, the exposure, the focal length
/// and when. Each is nil where the picture doesn't say. The viewer writes them over the picture (I).
public struct PictureFacts: Equatable, Sendable {
    /// The camera's maker and model as the file writes them ("NIKON CORPORATION", "NIKON Z 6").
    public var make: String?
    public var model: String?
    public var lens: String?
    /// The shutter's time in seconds.
    public var exposureTime: Double?
    public var fNumber: Double?
    public var iso: Int?
    /// In millimetres, and its 35 mm equivalent where the file gives it.
    public var focalLength: Double?
    public var focalLength35: Double?
    /// When it was taken, as the camera's clock wrote it: "2026:05:01 10:20:30".
    public var taken: String?

    public init(
        make: String? = nil, model: String? = nil, lens: String? = nil, exposureTime: Double? = nil,
        fNumber: Double? = nil, iso: Int? = nil, focalLength: Double? = nil, focalLength35: Double? = nil,
        taken: String? = nil
    ) {
        self.make = make
        self.model = model
        self.lens = lens
        self.exposureTime = exposureTime
        self.fNumber = fNumber
        self.iso = iso
        self.focalLength = focalLength
        self.focalLength35 = focalLength35
        self.taken = taken
    }

    /// Nothing said of how it was taken: a screenshot, a drawing.
    public var isEmpty: Bool { self == PictureFacts() }

    /// "Canon EOS R5", "NIKON Z 6", "SONY ILCE-7M3": the model, after the maker's first word unless the model begins
    /// with it, so "NIKON CORPORATION" doesn't stand before every Nikon.
    public var camera: String? {
        let model = Self.trimmed(model)
        guard let brand = Self.trimmed(make)?.split(separator: " ").first.map(String.init) else { return model }
        guard let model else { return brand }
        return model.lowercased().hasPrefix(brand.lowercased()) ? model : "\(brand) \(model)"
    }

    /// "1/250 s · f/8 · ISO 100", each part where the file has it.
    public var exposure: String? {
        let parts = [exposureTime.map(Self.shutter), fNumber.map(Self.aperture), iso.map { "ISO \($0)" }]
        let shown = parts.compactMap { $0 }
        return shown.isEmpty ? nil : shown.joined(separator: " · ")
    }

    /// "35 mm", and "(52 mm in 35 mm)" after it where that differs.
    public var focal: String? {
        guard let focalLength, focalLength > 0 else { return nil }
        let own = Self.millimetres(focalLength)
        guard let full = focalLength35, full > 0, abs(full - focalLength) >= 0.5 else { return own }
        return "\(own) (\(Self.millimetres(full)) in 35 mm)"
    }

    /// When it was taken, as the Mac's region writes a date and a time; nil when the file doesn't say, or says
    /// something that isn't a date.
    public func takenText(_ dates: DateText = .shared) -> String? {
        takenDate.map { dates.dateTime($0) }
    }

    /// The camera's clock as a date in this Mac's time zone, as the camera wrote it without one.
    public var takenDate: Date? {
        guard let taken = Self.trimmed(taken) else { return nil }
        let parts = taken.split(whereSeparator: { ": -T".contains($0) }).compactMap { Int($0) }
        guard parts.count >= 6, parts[0] > 0, (1...12).contains(parts[1]), (1...31).contains(parts[2]),
            (0...23).contains(parts[3]), (0...59).contains(parts[4]), (0...60).contains(parts[5])
        else { return nil }
        let components = DateComponents(
            year: parts[0], month: parts[1], day: parts[2], hour: parts[3], minute: parts[4], second: parts[5])
        return Calendar(identifier: .gregorian).date(from: components)
    }

    /// "1/250 s" under a second, "1/3 s" rounded to the nearest fraction a camera has, "2 s" and "1.5 s" over.
    static func shutter(_ seconds: Double) -> String {
        guard seconds > 0 else { return "0 s" }
        if seconds >= 1 { return "\(Self.number(seconds)) s" }
        // A time a camera writes as a fraction (1/3 is 0.333…): the whole denominator nearest it.
        let denominator = (1 / seconds).rounded()
        if abs(1 / denominator - seconds) / seconds < 0.05 { return "1/\(Int(denominator)) s" }
        return "\(Self.number(seconds)) s"
    }

    /// "f/8", "f/2.8".
    static func aperture(_ value: Double) -> String { "f/\(Self.number(value))" }

    /// "35 mm", "4.2 mm" under 10 mm, where a tenth matters.
    static func millimetres(_ value: Double) -> String {
        value < 10 ? "\(Self.number((value * 10).rounded() / 10)) mm" : "\(Int(value.rounded())) mm"
    }

    /// A number with at most one decimal, and none for a whole one: "8", "2.8", "1.5".
    static func number(_ value: Double) -> String {
        let tenth = (value * 10).rounded() / 10
        return tenth == tenth.rounded() ? "\(Int(tenth))" : String(format: "%.1f", tenth)
    }

    private static func trimmed(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters)),
            !text.isEmpty
        else { return nil }
        return text
    }
}
