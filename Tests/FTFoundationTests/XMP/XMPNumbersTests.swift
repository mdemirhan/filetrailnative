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

    // The 0 a camera writes into its own pictures, with no date of an app's edit, rates nothing: a RawTherapee rank or
    // a sidecar's stars below it are the picture's. The picture's own 0 written by an app since, dated, unrates it.
    @Test func aCamerasZeroIsNoUnrating() throws {
        let camera = XMPFields([XMPProperty(namespace: XMPNamespace.xmp, name: "Rating", value: "0")])
        let rank = try #require(OtherSidecars.fields(name: "IMG.pp3", text: "[General]\nRank=3\n"))
        let raw = [
            XMPPacket(origin: .file, fields: camera), XMPPacket(origin: .sidecar("IMG.pp3"), fields: rank),
        ]
        #expect(XMPSummary(packets: raw, pictureName: "IMG.ARW", isRaw: true).rating == .stars(3))
        // A camera's JPEG, and a sidecar's stars with no date either.
        let stars = XMPFields([XMPProperty(namespace: XMPNamespace.xmp, name: "Rating", value: "4")])
        let jpeg = [XMPPacket(origin: .file, fields: camera), XMPPacket(origin: .sidecar("IMG.xmp"), fields: stars)]
        #expect(XMPSummary(packets: jpeg, pictureName: "IMG.JPG", isRaw: false).rating == .stars(4))
        // Unrated by an app since, in the picture itself: dated, it wins over the older sidecar's stars.
        let edited = XMPFields([
            XMPProperty(namespace: XMPNamespace.xmp, name: "Rating", value: "0"),
            XMPProperty(namespace: XMPNamespace.xmp, name: "MetadataDate", value: "2026-11-02T10:11:12Z"),
        ])
        let older = XMPFields([
            XMPProperty(namespace: XMPNamespace.xmp, name: "Rating", value: "4"),
            XMPProperty(namespace: XMPNamespace.xmp, name: "MetadataDate", value: "2025-01-01T10:00:00Z"),
        ])
        let unrated = [XMPPacket(origin: .file, fields: edited), XMPPacket(origin: .sidecar("IMG.xmp"), fields: older)]
        #expect(XMPSummary(packets: unrated, pictureName: "IMG.JPG", isRaw: false).rating == nil)
    }

    // A picture's own XMP with no date is what its camera wrote: a sidecar's word comes first, for a JPEG as for a
    // RAW, whatever stars the camera gave it. Dated, it is an app's since, and for a JPEG it wins over a sidecar with
    // no date; for a RAW the sidecar wins; both dated, the newer.
    @Test func aPicturesOwnUndatedXMPGivesWayToASidecar() {
        let camera = XMPFields([
            XMPProperty(namespace: XMPNamespace.xmp, name: "Rating", value: "2"),
            XMPProperty(namespace: XMPNamespace.dublinCore, name: "title", value: "Camera"),
        ])
        let sidecar = XMPFields([
            XMPProperty(namespace: XMPNamespace.xmp, name: "Rating", value: "5"),
            XMPProperty(namespace: XMPNamespace.dublinCore, name: "title", value: "Edited"),
        ])
        let packets = [
            XMPPacket(origin: .file, fields: camera), XMPPacket(origin: .sidecar("IMG.xmp"), fields: sidecar),
        ]
        for (name, isRaw) in [("IMG.JPG", false), ("IMG.HEIC", false), ("IMG.ARW", true)] {
            let summary = XMPSummary(packets: packets, pictureName: name, isRaw: isRaw)
            #expect(summary.rating == .stars(5), "\(name)")
            #expect(summary.title == "Edited" && summary.origins[.rating] == .sidecar("IMG.xmp"), "\(name)")
            #expect(summary.sources == [.sidecar("IMG.xmp"), .file], "\(name)")
            #expect(summary.dissenters == [.file], "\(name)")
        }
        let dated = XMPFields([
            XMPProperty(namespace: XMPNamespace.xmp, name: "Rating", value: "2"),
            XMPProperty(namespace: XMPNamespace.xmp, name: "MetadataDate", value: "2026-11-02T10:11:12Z"),
        ])
        let app = [XMPPacket(origin: .file, fields: dated), packets[1]]
        #expect(XMPSummary(packets: app, pictureName: "IMG.JPG", isRaw: false).rating == .stars(2))
        #expect(XMPSummary(packets: app, pictureName: "IMG.ARW", isRaw: true).rating == .stars(5))
        let newer = XMPFields([
            XMPProperty(namespace: XMPNamespace.xmp, name: "Rating", value: "5"),
            XMPProperty(namespace: XMPNamespace.xmp, name: "MetadataDate", value: "2026-12-01T10:00:00Z"),
        ])
        let both = [XMPPacket(origin: .file, fields: dated), XMPPacket(origin: .sidecar("IMG.xmp"), fields: newer)]
        #expect(XMPSummary(packets: both, pictureName: "IMG.JPG", isRaw: false).rating == .stars(5))
    }

    // A time zone offset no place has is no date, not one in this Mac's zone.
    @Test func anOffsetPastEighteenHoursIsNoDate() {
        #expect(XMPDate.parse("2026-11-02T10:11:12+25:00") == nil)
        #expect(XMPDate.parse("2026-11-02T10:11:12+01:00") != nil)
    }
}
