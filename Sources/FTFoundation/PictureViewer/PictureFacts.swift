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

    /// The camera, as the Info panel names it (`InfoText.camera`).
    public var camera: String? { InfoText.camera(make: make, model: model) }

    /// "1/250 s · f/8 · ISO 100", each part where the file has it, as the Info panel writes it.
    public var exposure: String? { InfoText.exposureSettings(seconds: exposureTime, fNumber: fNumber, iso: iso) }

    /// "50 mm (75 mm equivalent)", as the Info panel writes it.
    public var focal: String? { InfoText.focalLengthTexts(focalLength, equivalent: focalLength35)?.full }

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

    private static func trimmed(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters)),
            !text.isEmpty
        else { return nil }
        return text
    }
}
