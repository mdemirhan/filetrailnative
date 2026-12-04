// A picture's rows in the Info panel, each of its fields' words, the section's place for every kind of item, and the
// fields All Metadata… lists
import FTTestSupport
import Foundation
import Testing

@testable import FTFoundation

@Suite("info panel pictures")
struct InfoImageTests {
    static let dates = InfoPanelModelTests.dates

    static func item(_ name: String, kind: EntryKind = .file) -> InfoItem {
        var item = InfoPanelModelTests.file()
        item.name = name
        item.path = "/Users/demo/\(name)"
        item.fileExtension = (name as NSString).pathExtension
        item.kind = kind
        return item
    }

    static func content(_ item: InfoItem, _ details: InfoDetails? = nil, root: Bool = false)
        -> InfoPanelModel.ItemContent
    {
        InfoPanelModel.itemContent(
            item: item, pending: false, volume: nil, isVolumeRoot: root, hasFolderSize: false, folderSize: nil,
            opensWith: .hidden, dates: dates, details: details.map { .read($0) } ?? .pending)
    }

    /// A picture's EXIF as a camera gives it.
    static var camera: InfoDetails.Image {
        var image = InfoDetails.Image()
        image.width = 8192
        image.height = 5464
        image.colorProfile = "Display P3"
        image.bitsPerChannel = 16
        image.camera = "FUJIFILM X-T5"
        image.lens = "XF35mmF1.4 R"
        image.focalLength = 35
        image.focalLength35mm = 53
        image.exposureSeconds = 1.0 / 250
        image.fNumber = 8
        image.iso = 200
        image.exposureBias = -2.0 / 3
        image.exposureProgram = 3
        image.meteringMode = 5
        image.whiteBalance = 1
        image.lightSource = 1
        image.flash = 16
        image.taken = ISODateForTests.date("2026-11-24T09:12:03.000Z")
        image.latitude = 38.7223
        image.longitude = -9.1393
        image.isRaw = true
        image.embedded = .init(width: 8192, height: 5464)
        image.readFromFile = true
        return image
    }

    // MARK: The words of each field

    @Test func exposureTimesAreWrittenAsCamerasWriteThem() {
        #expect(InfoText.exposure(1.0 / 250) == "1/250 s")
        #expect(InfoText.exposure(1.0 / 3) == "1/3 s")
        #expect(InfoText.exposure(0.5) == "1/2 s")
        #expect(InfoText.exposure(0.4) == "0.4 s")
        #expect(InfoText.exposure(2.5) == "2.5 s")
        #expect(InfoText.exposure(30) == "30 s")
        #expect(InfoText.exposure(0) == "—")
        // Just under a second is a second, not "1/1 s"; a time that isn't a number is unknown.
        #expect(InfoText.exposure(0.995) == "1 s")
        #expect(InfoText.exposure(0.5) == "1/2 s")
        #expect(InfoText.exposure(.infinity) == "—")
        #expect(InfoText.exposure(.nan) == "—")
        #expect(InfoText.exposureSettings(seconds: .infinity, fNumber: .infinity, iso: 100) == "ISO 100")
        #expect(InfoText.focalLengthTexts(.infinity, equivalent: nil) == nil)
    }

    @Test func apertureFocalLengthAndTheThreeTogether() {
        #expect(InfoText.fNumber(8) == "f/8")
        #expect(InfoText.fNumber(1.8) == "f/1.8")
        #expect(InfoText.fNumber(5.6) == "f/5.6")
        #expect(InfoText.focalLength(50) == "50 mm")
        #expect(InfoText.focalLength(6.765) == "6.8 mm")
        #expect(InfoText.exposureSettings(seconds: 0.004, fNumber: 8, iso: 100) == "1/250 s · f/8 · ISO 100")
        #expect(InfoText.exposureSettings(seconds: nil, fNumber: 2.8, iso: nil) == "f/2.8")
        #expect(InfoText.exposureSettings(seconds: nil, fNumber: nil, iso: nil) == nil)
    }

    @Test func focalLengthSaysItsEquivalentWhereItDiffers() {
        let both = InfoText.focalLengthTexts(35, equivalent: 53)
        #expect(both?.full == "35 mm (53 mm equivalent)" && both?.short == "35 mm")
        #expect(InfoText.focalLengthTexts(50, equivalent: 50)?.full == "50 mm")
        #expect(InfoText.focalLengthTexts(50, equivalent: nil)?.full == "50 mm")
        #expect(InfoText.focalLengthTexts(nil, equivalent: 26)?.full == "26 mm equivalent")
        #expect(InfoText.focalLengthTexts(0, equivalent: 0) == nil)
    }

    @Test func compensationIsInThirdsAndHalves() {
        #expect(InfoText.exposureBias(0) == "0 EV")
        #expect(InfoText.utcOffset("+03:00") == "UTC+3" && InfoText.utcOffset("-05:30") == "UTC\u{2212}5:30")
        #expect(InfoText.utcOffset("+00:00") == "UTC" && InfoText.utcOffset("3:00") == nil)
        // Less than a third of a stop is none, never "+0 EV".
        #expect(InfoText.exposureBias(0.01) == "0 EV" && InfoText.exposureBias(-0.04) == "0 EV")
        #expect(InfoText.exposureBias(.infinity) == "inf EV")
        #expect(InfoText.exposureBias(-2.0 / 3) == "\u{2212}2/3 EV")
        #expect(InfoText.exposureBias(1.0 / 3) == "+1/3 EV")
        #expect(InfoText.exposureBias(4.0 / 3) == "+1 1/3 EV")
        #expect(InfoText.exposureBias(-0.5) == "\u{2212}1/2 EV")
        #expect(InfoText.exposureBias(1) == "+1 EV")
        #expect(InfoText.exposureBias(-2) == "\u{2212}2 EV")
        #expect(InfoText.exposureBias(0.7) == "+0.7 EV")
        #expect(InfoText.exposureBias(0.99) == "+1 EV")
    }

    @Test func modesAreInWords() {
        #expect(InfoText.exposureProgram(1) == "Manual")
        #expect(InfoText.exposureProgram(3) == "Aperture priority")
        #expect(InfoText.exposureProgram(4) == "Shutter priority")
        #expect(InfoText.exposureProgram(0) == nil)
        #expect(InfoText.meteringMode(5) == "Pattern")
        #expect(InfoText.meteringMode(2) == "Center-weighted")
        #expect(InfoText.meteringMode(0) == nil)
        #expect(InfoText.lightSource(10) == "Cloudy")
        #expect(InfoText.lightSource(0) == nil)
    }

    @Test func whiteBalanceSaysTheLightWhereItIsKnown() {
        #expect(InfoText.whiteBalance(0, lightSource: nil)! == ("Auto", "Auto"))
        #expect(InfoText.whiteBalance(1, lightSource: 1)! == ("Manual (Daylight)", "Manual"))
        #expect(InfoText.whiteBalance(1, lightSource: 0)! == ("Manual", "Manual"))
        #expect(InfoText.whiteBalance(nil, lightSource: 3)! == ("Tungsten", "Tungsten"))
        #expect(InfoText.whiteBalance(nil, lightSource: nil) == nil)
    }

    @Test func flashSaysWhetherItFiredAndHow() {
        #expect(InfoText.flash(0x00) == ("Did not fire", "Did not fire"))
        #expect(InfoText.flash(0x01) == ("Fired", "Fired"))
        #expect(InfoText.flash(0x10) == ("Off", "Off"))
        #expect(InfoText.flash(0x18) == ("Auto, did not fire", "Did not fire"))
        #expect(InfoText.flash(0x19) == ("Fired, auto", "Fired"))
        #expect(InfoText.flash(0x59) == ("Fired, auto, red-eye reduction", "Fired"))
        #expect(InfoText.flash(0x20) == ("No flash", "No flash"))
    }

    @Test func previewsSayWhatTheFileHolds() {
        let size = InfoDetails.Image.Size(width: 8192, height: 5464)
        #expect(
            InfoText.previews(isRaw: true, embedded: size)! == (
                "Embedded JPEG 8192 × 5464 · RAW", "JPEG 8192 × 5464 · RAW"
            ))
        #expect(InfoText.previews(isRaw: true, embedded: nil)! == ("RAW", "RAW"))
        #expect(
            InfoText.previews(isRaw: false, embedded: .init(width: 160, height: 120))?.full == "Thumbnail 160 × 120")
        #expect(InfoText.previews(isRaw: false, embedded: nil) == nil)
    }

    // MARK: The rows

    // A camera's picture: every row in the order Image has them, each value in its words, the long ones shortening.
    @Test func aCamerasPictureHasEveryRowInOrder() {
        var details = InfoDetails()
        details.image = Self.camera
        let content = Self.content(Self.item("DSCF0001.RAF"), details)
        #expect(
            InfoPanelModelTests.labels(content, .image) == [
                "Dimensions", "Color", "Camera", "Lens", "Focal Length", "Exposure", "Compensation", "Mode", "Metering",
                "White Balance", "Flash", "Taken", "Location", "Previews",
            ])
        func value(_ label: String) -> InfoValue? { InfoPanelModelTests.row(content, .image, label)?.value }
        #expect(value("Camera") == .text("FUJIFILM X-T5"))
        #expect(value("Lens") == .text("XF35mmF1.4 R"))
        #expect(value("Focal Length") == .fitting(full: "35 mm (53 mm equivalent)", shorter: ["35 mm"]))
        #expect(value("Exposure") == .text("1/250 s · f/8 · ISO 200"))
        #expect(value("Compensation") == .text("\u{2212}2/3 EV"))
        #expect(value("Mode") == .text("Aperture priority"))
        #expect(value("Metering") == .text("Pattern"))
        #expect(value("White Balance") == .fitting(full: "Manual (Daylight)", shorter: ["Manual"]))
        #expect(value("Flash") == .text("Off"))
        #expect(value("Taken") == .text("Nov 24, 2026, 9:12 AM"))
        // The offset the camera wrote, beside its clock, where there is room.
        var abroad = details
        abroad.image?.takenOffset = "-05:00"
        let withOffset = Self.content(Self.item("DSCF0001.RAF"), abroad)
        #expect(
            InfoPanelModelTests.row(withOffset, .image, "Taken")?.value
                == .fitting(full: "Nov 24, 2026, 9:12 AM (UTC\u{2212}5)", shorter: ["Nov 24, 2026, 9:12 AM"]))
        #expect(value("Location") == .text("38.7223° N, 9.1393° W"))
        #expect(
            value("Previews") == .fitting(full: "Embedded JPEG 8192 × 5464 · RAW", shorter: ["JPEG 8192 × 5464 · RAW"]))
        #expect(content.section(.image)?.allMetadata == true)

        // No compensation dialled in, as most cameras write: no row.
        details.image?.exposureBias = 0
        let none = Self.content(Self.item("DSCF0001.RAF"), details)
        #expect(!InfoPanelModelTests.labels(none, .image).contains("Compensation"))
    }

    // A picture with no EXIF (a screenshot) has only what every picture has.
    @Test func aPictureWithoutEXIFHasOnlyItsSizeAndColor() {
        var image = InfoDetails.Image()
        image.width = 1440
        image.height = 900
        image.colorModel = "RGB"
        image.readFromFile = true
        var details = InfoDetails()
        details.image = image
        let content = Self.content(Self.item("Screenshot.png"), details)
        #expect(InfoPanelModelTests.labels(content, .image) == ["Dimensions", "Color"])
        #expect(content.section(.image)?.allMetadata == true)
    }

    // All Metadata… reads the file: not until its details say ImageIO read its header, and never for a picture kept
    // only in the cloud.
    @Test func allMetadataEndsAPictureReadFromTheDisk() {
        let item = Self.item("a.jpg")
        #expect(Self.content(item).section(.image)?.allMetadata == false)
        var details = InfoDetails()
        #expect(Self.content(item, details).section(.image)?.allMetadata == false)
        // What Spotlight said of it, where ImageIO couldn't read it.
        details.image = Self.camera
        details.image?.readFromFile = false
        #expect(Self.content(item, details).section(.image)?.allMetadata == false)
        details.image = Self.camera
        #expect(Self.content(item, details).section(.image)?.allMetadata == true)
        details.more.cloud = .cloudOnly
        #expect(Self.content(item, details).section(.image)?.allMetadata == false)
        #expect(Self.content(Self.item("notes.md"), details).sections.allSatisfy { !$0.allMetadata })
    }

    // MARK: Where the section is

    // The section of what an item is comes after Dates and before Sharing & Permissions, for every kind that has one.
    @Test func theItemsOwnSectionComesAfterItsDates() {
        let kinds: [(String, EntryKind, InfoSection.ID)] = [
            ("a.jpg", .file, .image), ("b.CR3", .file, .image), ("c.nef", .file, .image), ("d.dng", .file, .image),
            ("e.heic", .file, .image), ("f.mov", .file, .movie), ("g.m4a", .file, .sound), ("h.pdf", .file, .document),
            ("i.docx", .file, .document), ("j.swift", .file, .text), ("Calc.app", .bundle, .application),
            ("k.dmg", .file, .diskImage), ("Mac.sparsebundle", .bundle, .diskImage),
        ]
        for (name, kind, id) in kinds {
            let ids = Self.content(Self.item(name, kind: kind)).sections.map(\.id)
            #expect(ids == [.general, .dates, id, .permissions, .more], "\(name)")
        }
        // A disk's Volume.
        let disk = Self.content(Self.item("Data", kind: .directory), root: true).sections.map(\.id)
        #expect(disk == [.general, .dates, .volume, .permissions, .more])
        // An item with none of its own, and a download, which comes after Sharing & Permissions.
        #expect(Self.content(Self.item("a.zip")).sections.map(\.id) == [.general, .dates, .permissions, .more])
        var details = InfoDetails()
        details.download = InfoDetails.Download(from: "https://example.com/a.jpg")
        let downloaded = Self.content(Self.item("a.jpg"), details).sections.map(\.id)
        #expect(downloaded == [.general, .dates, .image, .permissions, .downloaded, .more])
    }

    // A picture whose XMP says something has Rating & Keywords after Image: its rating, its label with its color where
    // its name isn't one, its keywords and the rest, the turn a sidecar gives a RAW, and where they came from, with the
    // fields its packets disagree on. A picture whose XMP says nothing has no such section.
    @Test func aPicturesXMPIsShownUnderRatingAndKeywords() {
        var details = InfoDetails()
        details.image = InfoDetails.Image()
        details.image?.readFromFile = true
        #expect(!Self.content(Self.item("IMG_0138.ARW"), details).sections.map(\.id).contains(.ratings))
        let sidecar = XMPPacket(
            origin: .sidecar("IMG_0138.xmp"),
            fields: XMPFields([
                XMPProperty(namespace: XMPNamespace.xmp, name: "Rating", value: "4"),
                XMPProperty(namespace: XMPNamespace.xmp, name: "Label", value: "Approved"),
                XMPProperty(namespace: XMPNamespace.tiff, name: "Orientation", value: "6"),
                XMPProperty(namespace: XMPNamespace.dublinCore, name: "subject", values: ["Lisbon", "Tram"]),
                XMPProperty(namespace: XMPNamespace.dublinCore, name: "rights", value: "© Ana"),
                XMPProperty(namespace: XMPNamespace.cameraRaw, name: "HasSettings", value: "True"),
                XMPProperty(
                    namespace: XMPNamespace.xmp, name: "CreatorTool",
                    value: "Adobe Photoshop Lightroom Classic 13.0 (Macintosh)"),
            ]))
        let own = XMPPacket(
            origin: .file, fields: XMPFields([XMPProperty(namespace: XMPNamespace.xmp, name: "Rating", value: "2")]))
        details.image?.xmp = XMPSummary(packets: [sidecar, own], pictureName: "IMG_0138.ARW", isRaw: true)
        let content = Self.content(Self.item("IMG_0138.ARW"), details)
        #expect(content.sections.map(\.id) == [.general, .dates, .image, .ratings, .permissions, .more])
        func value(_ label: String) -> InfoValue? { InfoPanelModelTests.row(content, .ratings, label)?.value }
        #expect(value("Rating") == .text("★★★★ (4 stars)"))
        #expect(value("Label") == .text("Approved (Green)"))
        #expect(value("Keywords") == .text("Lisbon, Tram"))
        #expect(value("Copyright") == .text("© Ana"))
        #expect(value("Edited") == .text("Adobe Photoshop Lightroom Classic"))
        #expect(value("Turned") == .text("A quarter right"))
        #expect(value("From") == .text("Sidecar IMG_0138.xmp (the file says otherwise on the rating)"))
        #expect(value("Title") == nil && value("Caption") == nil)

        // The file shows its title and still says otherwise on the rating: the notice says so.
        let titled = XMPPacket(
            origin: .file,
            fields: XMPFields([
                XMPProperty(namespace: XMPNamespace.xmp, name: "Rating", value: "2"),
                XMPProperty(namespace: XMPNamespace.dublinCore, name: "title", value: "Tram 28"),
            ]))
        details.image?.xmp = XMPSummary(packets: [sidecar, titled], pictureName: "IMG_0138.ARW", isRaw: true)
        let both = Self.content(Self.item("IMG_0138.ARW"), details)
        #expect(
            InfoPanelModelTests.row(both, .ratings, "From")?.value
                == .text("Sidecar IMG_0138.xmp, In the file (the file says otherwise on the rating)"))

        // Lightroom's keywords in their hierarchy alone: shown as such, not an empty section.
        let hierarchy = XMPPacket(
            origin: .sidecar("IMG_0138.xmp"),
            fields: XMPFields([
                XMPProperty(namespace: XMPNamespace.lightroom, name: "hierarchicalSubject", values: ["Places|Lisbon"])
            ]))
        details.image?.xmp = XMPSummary(packets: [hierarchy], pictureName: "IMG_0138.ARW", isRaw: true)
        let kept = Self.content(Self.item("IMG_0138.ARW"), details)
        #expect(InfoPanelModelTests.row(kept, .ratings, "Keywords")?.value == .text("Places \u{203A} Lisbon"))
        // Where they came from is said, as for any field shown; beside a packet with plain keywords, those are shown,
        // and from where they are.
        #expect(InfoPanelModelTests.row(kept, .ratings, "From")?.value == .text("Sidecar IMG_0138.xmp"))
        let plain = XMPPacket(
            origin: .file,
            fields: XMPFields([XMPProperty(namespace: XMPNamespace.dublinCore, name: "subject", values: ["Lisbon"])]))
        details.image?.xmp = XMPSummary(packets: [hierarchy, plain], pictureName: "IMG_0138.ARW", isRaw: true)
        let plainToo = Self.content(Self.item("IMG_0138.ARW"), details)
        #expect(InfoPanelModelTests.row(plainToo, .ratings, "Keywords")?.value == .text("Lisbon"))
        #expect(InfoPanelModelTests.row(plainToo, .ratings, "From")?.value == .text("In the file"))

        // Rejected, from the file alone, which a JPEG's own XMP wins.
        let rejected = XMPPacket(
            origin: .file, fields: XMPFields([XMPProperty(namespace: XMPNamespace.xmp, name: "Rating", value: "-1")]))
        details.image?.xmp = XMPSummary(packets: [rejected], pictureName: "a.jpg", isRaw: false)
        let jpeg = Self.content(Self.item("a.jpg"), details)
        #expect(InfoPanelModelTests.row(jpeg, .ratings, "Rating")?.value == .text("Rejected"))
        #expect(InfoPanelModelTests.row(jpeg, .ratings, "From")?.value == .text("In the file"))
    }

    // The folded sections are saved in the panel's order.
    @Test func theSectionsOrderIsThePanels() {
        #expect(
            InfoSection.ID.allCases == [
                .general, .dates, .image, .ratings, .movie, .sound, .document, .text, .application, .volume,
                .diskImage,
                .permissions, .downloaded, .more,
            ])
    }

    // MARK: All Metadata…

    static let properties: [String: MetadataValue] = [
        "PixelWidth": .integer(8192), "PixelHeight": .integer(5464), "Depth": .integer(16),
        "ProfileName": .text("Display P3"), "Orientation": .integer(6),
        "{Exif}": .group([
            "ExposureTime": .number(0.004), "FNumber": .number(8), "ISOSpeedRatings": .list([.integer(200)]),
            "ExposureBiasValue": .number(-2.0 / 3), "ExposureProgram": .integer(3), "MeteringMode": .integer(5),
            "Flash": .integer(16), "WhiteBalance": .integer(0), "FocalLength": .number(35),
            "FocalLenIn35mmFilm": .integer(53), "DateTimeOriginal": .text("2026:11:24 09:12:03"),
            "ExifVersion": .list([.integer(2), .integer(3), .integer(2)]), "LensModel": .text("XF35mmF1.4 R "),
            "LensSpecification": .list([.number(35), .number(35), .number(1.4), .number(1.4)]),
            "SubjectArea": .list([]),
        ]),
        "{TIFF}": .group(["Make": .text("FUJIFILM"), "Model": .text("X-T5"), "ResolutionUnit": .integer(2)]),
        "{GPS}": .group([
            "Latitude": .number(38.72231), "LatitudeRef": .text("N"), "Altitude": .number(12.25),
            "GPSVersion": .list([.integer(2), .integer(2), .integer(0), .integer(0)]),
        ]),
        "{IPTC}": .group(["Keywords": .list([.text("harbour"), .text("boats")]), "CopyrightNotice": .text("Demo")]),
        "{MakerFuji}": .group(["Version": .text("0130")]),
        "{PNG}": .group(["Gamma": .number(2.2)]),
        "{ExifAux}": .group(["SerialNumber": .text("12345"), "LensInfo": .bytes(16)]),
        "ContentLightLevelInfo": .group(["MaxContentLightLevel": .integer(203)]),
        "HasAlpha": .flag(false),
    ]

    // Every field, grouped by where the file keeps it, in a fixed order of groups and A to Z within each; the maker's
    // own notes left out.
    @Test func allMetadataGroupsTheFields() {
        let metadata = ImageMetadata(properties: Self.properties, dates: Self.dates)
        #expect(metadata.groups.map(\.name) == ["Image", "EXIF", "EXIF Aux", "TIFF", "GPS", "IPTC", "PNG"])
        let image = metadata.groups[0].fields.map(\.name)
        #expect(
            image == [
                "Bit Depth", "Content Light Level Info \u{203A} Max Content Light Level", "Has Alpha", "Orientation",
                "Pixel Height", "Pixel Width", "Profile Name",
            ])
        // An empty list says nothing, so it isn't listed.
        #expect(!metadata.groups[1].fields.contains { $0.key == "SubjectArea" })
        #expect(metadata.fieldCount == metadata.groups.reduce(0) { $0 + $1.fields.count })
    }

    // Each value as people read it: an exposure, a mode or a date in words, a number with its decimals, a list
    // joined, a version with dots.
    @Test func allMetadataWritesEachValueReadably() {
        let metadata = ImageMetadata(properties: Self.properties, dates: Self.dates)
        func value(_ group: String, _ key: String) -> String? {
            metadata.groups.first { $0.name == group }?.fields.first { $0.key == key }?.value
        }
        #expect(value("EXIF", "ExposureTime") == "1/250 s")
        #expect(value("EXIF", "FNumber") == "f/8")
        #expect(value("EXIF", "ISOSpeedRatings") == "200")
        #expect(value("EXIF", "ExposureBiasValue") == "\u{2212}2/3 EV")
        #expect(value("EXIF", "ExposureProgram") == "Aperture priority")
        #expect(value("EXIF", "MeteringMode") == "Pattern")
        #expect(value("EXIF", "Flash") == "Off")
        #expect(value("EXIF", "WhiteBalance") == "Auto")
        #expect(value("EXIF", "FocalLength") == "35 mm")
        #expect(value("EXIF", "FocalLenIn35mmFilm") == "53 mm")
        #expect(value("EXIF", "DateTimeOriginal") == "Nov 24, 2026, 9:12:03 AM")
        #expect(value("EXIF", "ExifVersion") == "2.3.2")
        #expect(value("EXIF", "LensModel") == "XF35mmF1.4 R")
        #expect(value("EXIF", "LensSpecification") == "35, 35, 1.4, 1.4")
        #expect(value("EXIF Aux", "LensInfo") == "16 bytes")
        #expect(value("TIFF", "ResolutionUnit") == "Inches")
        #expect(value("GPS", "Latitude") == "38.72231°")
        #expect(value("GPS", "Altitude") == "12.3 m")
        #expect(value("GPS", "GPSVersion") == "2.2.0.0")
        #expect(value("IPTC", "Keywords") == "harbour, boats")
        #expect(value("PNG", "Gamma") == "2.2")
        #expect(value("Image", "Orientation") == "Rotated 90° right")
        #expect(value("Image", "HasAlpha") == "No")
        #expect(value("Image", "PixelWidth") == "8192")
    }

    // A value no camera would write is shown as the number it is, never as "—", "f/0" or a crash: 0 for unknown, a
    // code too large for a whole number, an exposure too short for a fraction.
    @Test func allMetadataShowsAValueNoCameraWritesAsItIs() {
        let metadata = ImageMetadata(
            properties: [
                "{Exif}": .group([
                    "ExposureTime": .number(0), "FNumber": .number(0), "FocalLength": .integer(0),
                    "MeteringMode": .number(.infinity), "ExposureProgram": .number(1e30),
                ])
            ], dates: Self.dates)
        func value(_ key: String) -> String? {
            metadata.groups.first { $0.name == "EXIF" }?.fields.first { $0.key == key }?.value
        }
        #expect(value("ExposureTime") == "0")
        #expect(value("FNumber") == "0")
        #expect(value("FocalLength") == "0")
        #expect(value("MeteringMode") != nil)
        #expect(value("ExposureProgram") != nil)
        #expect(InfoText.exposure(1e-20) == "1e-20 s")
        #expect(InfoText.duration(.nan) == "—")
        #expect(InfoText.duration(.infinity) == "—")
        #expect(InfoText.duration(151) == "2:31")
        #expect(InfoText.bitRate(.nan) == "—")
        #expect(InfoText.pageSize(width: .infinity, height: 842) == "—")
        // Decimals round away from zero and carry past the sign; what isn't a number is said as JavaScript says it.
        #expect(JSString.toFixed(-9.96, 1) == "-10.0")
        #expect(JSString.toFixed(-0.04, 1) == "-0.0")
        #expect(JSString.toFixed(-0.0, 1) == "0.0")
        #expect(JSString.toFixed(2.25, 1) == "2.3")
        #expect(JSString.toFixed(.infinity, 2) == "Infinity")
        #expect(JSString.toFixed(.nan, 2) == "NaN")
        #expect(JSString.toFixed(1.5, -1) == "2")
        #expect(InfoText.decimal(-9.999_999_7, digits: 6) == "-10")
        #expect(InfoText.decimal(-0.04, digits: 1) == "0")
    }

    // A field is named in words from ImageIO's name, its own name its tooltip; a group's Copy is a line a field.
    @Test func allMetadataNamesTheFields() {
        #expect(ImageMetadata.fieldName("ExposureTime") == "Exposure Time")
        #expect(ImageMetadata.fieldName("ISOSpeedRatings") == "ISO Speed Ratings")
        #expect(ImageMetadata.fieldName("PixelXDimension") == "Pixel X Dimension")
        #expect(ImageMetadata.fieldName("DPIWidth") == "DPI Width")
        #expect(ImageMetadata.fieldName("FNumber") == "F-Number")
        #expect(ImageMetadata.fieldName("FocalLenIn35mmFilm") == "Focal Length in 35 mm Film")
        #expect(ImageMetadata.fieldName("GPSVersion") == "GPS Version")
        #expect(ImageMetadata.fieldName("SubsecTimeOriginal") == "Subsec Time Original")
        #expect(ImageMetadata.groupName("{Exif}") == "EXIF")
        #expect(ImageMetadata.groupName("{Mystery}") == "Mystery")
        let metadata = ImageMetadata(properties: Self.properties, dates: Self.dates)
        let tiff = metadata.groups.first { $0.name == "TIFF" }
        #expect(tiff?.text == "Make: FUJIFILM\nModel: X-T5\nResolution Unit: Inches")
        #expect(tiff?.fields.first?.key == "Make")
    }

    // All Metadata… names each namespace of a sidecar once: Lightroom's two EXIF namespaces are "EXIF" and "EXIF
    // Extended", in that order every time, and Microsoft Photo's is named however its last slash is written.
    @Test func eachXMPNamespaceHasAGroupOfItsOwnName() {
        let properties = [
            XMPProperty(namespace: "http://cipa.jp/exif/1.0/", name: "LensModel", value: "FE 24-70mm"),
            XMPProperty(namespace: "http://ns.adobe.com/exif/1.0/", name: "ExposureTime", value: "1/250"),
            XMPProperty(namespace: "http://ns.microsoft.com/photo/1.0", name: "Rating", value: "75"),
        ]
        for _ in 0..<20 {
            let names = ImageMetadata.xmpGroups(properties, from: .sidecar("IMG.xmp")).map(\.name)
            #expect(
                names == [
                    "IMG.xmp \u{00B7} EXIF", "IMG.xmp \u{00B7} EXIF Extended", "IMG.xmp \u{00B7} Microsoft Photo",
                ])
        }
        let fields = ImageMetadata.xmpGroups(properties, from: .sidecar("IMG.xmp")).flatMap(\.fields).map(\.key)
        #expect(fields.contains("MicrosoftPhoto:Rating") && fields.contains("exifEX:LensModel"))
    }

    // The turn a sidecar gives a picture comes with its content, so the panel's picture is drawn again by a new turn
    // though the file itself didn't change.
    @Test func theTurnASidecarGivesComesWithTheContent() {
        var details = InfoDetails()
        details.image = InfoDetails.Image()
        details.image?.readFromFile = true
        let turned = XMPPacket(
            origin: .sidecar("IMG_0138.xmp"),
            fields: XMPFields([XMPProperty(namespace: XMPNamespace.tiff, name: "Orientation", value: "6")]))
        details.image?.xmp = XMPSummary(packets: [turned], pictureName: "IMG_0138.ARW", isRaw: true)
        #expect(Self.content(Self.item("IMG_0138.ARW"), details).pictureTurn == 6)
        details.image?.xmp = nil
        #expect(Self.content(Self.item("IMG_0138.ARW"), details).pictureTurn == nil)
    }
}
