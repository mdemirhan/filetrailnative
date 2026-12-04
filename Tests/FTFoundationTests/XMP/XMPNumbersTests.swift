// The numbers an XMP's fields hold, read whatever a file says, never past what an Int holds
import Foundation
import Testing

@testable import FTFoundation

struct XMPNumbersTests {
    // A rating as apps write it, a fraction rounded, and numbers past the ends taken as the end they are past.
    @Test func aRatingIsReadWhateverNumberItHolds() {
        #expect(XMPFields.rating(xmp: "3") == .stars(3))
        #expect(XMPFields.rating(xmp: "3.0") == .stars(3))
        #expect(XMPFields.rating(xmp: "-1") == .rejected)
        #expect(XMPFields.rating(xmp: "0") == nil)
        #expect(XMPFields.rating(xmp: "1e20") == .stars(5))
        #expect(XMPFields.rating(xmp: "-1e20") == .rejected)
        #expect(XMPFields.rating(xmp: "nan") == nil && XMPFields.rating(xmp: "inf") == nil)
        #expect(XMPFields.rating(xmp: "three") == nil)
    }

    // A whole number, or nil where it isn't one or no Int holds it: a file can't make the reading trap.
    @Test func aWholeNumberIsNilPastWhatAnIntHolds() {
        #expect(XMPFields.integer("6") == 6 && XMPFields.integer(" 8 ") == 8 && XMPFields.integer("6.0") == 6)
        #expect(XMPFields.integer("1e20") == nil && XMPFields.integer("-1e300") == nil)
        #expect(XMPFields.integer("inf") == nil && XMPFields.integer("x") == nil)
        #expect(XMPFields.rating(microsoft: "1e20") == nil)
        #expect(XMPFields.rating(microsoft: "75") == .stars(4))
    }

    // Rating 0 says the picture has no rating: it wins over an older packet's stars, and over Windows' rating in the
    // same packet, as a rating would.
    @Test func anUnratingWinsAsARatingWould() {
        let unrated = XMPFields([
            XMPProperty(namespace: XMPNamespace.xmp, name: "Rating", value: "0"),
            XMPProperty(namespace: XMPNamespace.microsoftPhoto, name: "Rating", value: "75"),
        ])
        #expect(unrated.rating == nil && unrated.saysUnrated)
        let stars = XMPFields([XMPProperty(namespace: XMPNamespace.xmp, name: "Rating", value: "3")])
        let packets = [
            XMPPacket(origin: .sidecar("IMG.xmp"), fields: unrated), XMPPacket(origin: .file, fields: stars),
        ]
        let summary = XMPSummary(packets: packets, pictureName: "IMG.ARW", isRaw: true)
        #expect(summary.rating == nil && summary.disagreements.contains(.rating))
        // Without the unrating, the file's stars.
        let silent = [XMPPacket(origin: .sidecar("IMG.xmp"), fields: XMPFields()), packets[1]]
        #expect(XMPSummary(packets: silent, pictureName: "IMG.ARW", isRaw: true).rating == .stars(3))
    }

    // A time zone offset no place has is no date, not one in this Mac's zone.
    @Test func anOffsetPastEighteenHoursIsNoDate() {
        #expect(XMPDate.parse("2026-11-02T10:11:12+25:00") == nil)
        #expect(XMPDate.parse("2026-11-02T10:11:12+01:00") != nil)
    }
}
