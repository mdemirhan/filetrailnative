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
}
