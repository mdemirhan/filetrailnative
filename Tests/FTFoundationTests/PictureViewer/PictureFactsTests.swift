// How the viewer writes what a picture's EXIF says of how it was taken
import Foundation
import Testing

@testable import FTFoundation

@Suite struct PictureFactsTests {
    // The camera is its model, after the maker's first word unless the model begins with it.
    @Test(arguments: [
        ("Canon", "Canon EOS R5", "Canon EOS R5"), ("NIKON CORPORATION", "NIKON Z 6", "NIKON Z 6"),
        ("SONY", "ILCE-7M3", "SONY ILCE-7M3"), ("FUJIFILM", "X-T4", "FUJIFILM X-T4"),
        ("Apple", "iPhone 15 Pro", "Apple iPhone 15 Pro"), ("RICOH IMAGING COMPANY, LTD.", "GR III", "RICOH GR III"),
        ("  Leica Camera AG ", " M11 ", "Leica M11"),
    ])
    func theCameraIsTheModelAfterTheMakersName(_ make: String, _ model: String, _ camera: String) {
        #expect(PictureFacts(make: make, model: model).camera == camera)
    }

    @Test func aCameraWithoutAModelOrAMakerIsWhatIsKnown() {
        #expect(PictureFacts(make: "Canon").camera == "Canon")
        #expect(PictureFacts(model: "EOS R5").camera == "EOS R5")
        #expect(PictureFacts(make: " ", model: "").camera == nil)
        #expect(PictureFacts().isEmpty && !PictureFacts(iso: 100).isEmpty)
    }

    // The shutter as a camera writes it: a fraction under a second, seconds over.
    @Test(
        arguments: [
            (1.0 / 250, "1/250 s"), (1.0 / 8000, "1/8000 s"), (1.0 / 3, "1/3 s"), (0.3, "0.3 s"), (1.0, "1 s"),
            (2.5, "2.5 s"), (30.0, "30 s"), (0.0, "0 s"),
        ] as [(Double, String)])
    func theShutterIsAFractionUnderASecond(_ seconds: Double, _ text: String) {
        #expect(PictureFacts.shutter(seconds) == text)
    }

    @Test func theExposureJoinsWhatTheFileHas() {
        let full = PictureFacts(exposureTime: 1.0 / 250, fNumber: 8, iso: 100)
        #expect(full.exposure == "1/250 s · f/8 · ISO 100")
        #expect(PictureFacts(fNumber: 2.8).exposure == "f/2.8")
        #expect(PictureFacts(fNumber: 1.4, iso: 3200).exposure == "f/1.4 · ISO 3200")
        #expect(PictureFacts().exposure == nil)
    }

    // The focal length, with its 35 mm equivalent where it differs.
    @Test func theFocalLengthSaysItsFullFrameEquivalent() {
        #expect(PictureFacts(focalLength: 35).focal == "35 mm")
        #expect(PictureFacts(focalLength: 35, focalLength35: 35).focal == "35 mm")
        #expect(PictureFacts(focalLength: 6.86, focalLength35: 24).focal == "6.9 mm (24 mm in 35 mm)")
        #expect(PictureFacts(focalLength: 0).focal == nil)
        #expect(PictureFacts().focal == nil)
    }

    // When it was taken, as the camera's clock wrote it, in the Mac's region's way.
    @Test func theTimeTakenIsReadFromTheCamerasClock() throws {
        let facts = PictureFacts(taken: "2026:05:01 10:20:30")
        let date = try #require(facts.takenDate)
        let parts = Calendar(identifier: .gregorian).dateComponents(
            [.year, .month, .day, .hour, .minute, .second], from: date)
        #expect(parts.year == 2026 && parts.month == 5 && parts.day == 1)
        #expect(parts.hour == 10 && parts.minute == 20 && parts.second == 30)
        let dates = DateText(locale: Locale(identifier: "en_US"), timeZone: .current)
        #expect(facts.takenText(dates) == "May 1, 2026, 10:20 AM")
        for nonsense in ["", "0000:00:00 00:00:00", "2026:13:01 10:20:30", "yesterday", "2026:05:01"] {
            #expect(PictureFacts(taken: nonsense).takenDate == nil, "\(nonsense)")
        }
    }
}
