// What the Info panel reads of a picture's own file: a JPEG's, a HEIC's and a camera RAW's EXIF, what else each file
// holds, the rows they give, and the fields All Metadata… lists
import FTFoundation
import FTTestSupport
import Foundation
import ImageIO
import Testing

@testable import FTFileSystem

@Suite("picture details")
struct PictureDetailsTests {
    // In the Mac's own time zone, which a time taken without its offset is read in.
    static let dates = DateText(locale: Locale(identifier: "en_US"), timeZone: .current)

    /// The Image rows the panel gives the picture at `path`, as "Label: value" lines, what fits first.
    static func rows(_ path: String) throws -> [String] {
        let details = try #require(InfoDetailsReader.read(path))
        let name = (path as NSString).lastPathComponent
        let item = InfoItem(
            path: path, name: name, fileExtension: (name as NSString).pathExtension, kind: .file, kindLabel: "Image",
            createdAt: nil, modifiedAt: nil, sizeBytes: 1, sizeStatus: .ready, permissionMode: 0o644)
        let content = InfoPanelModel.itemContent(
            item: item, pending: false, volume: nil, isVolumeRoot: false, hasFolderSize: false, folderSize: nil,
            opensWith: .hidden, dates: dates, details: .read(details))
        #expect(content.section(.image)?.allMetadata == true)
        return (content.section(.image)?.rows ?? []).map { "\($0.label): \($0.textToCopy)" }
    }

    /// The rows of the camera's EXIF that every one of the three files gives alike.
    static let cameraRows = [
        "Camera: FUJIFILM X-T5", "Lens: XF35mmF1.4 R", "Focal Length: 50 mm (75 mm equivalent)",
        "Exposure: 1/250 s · f/8 · ISO 200", "Compensation: \u{2212}2/3 EV", "Mode: Aperture priority",
        "Metering: Pattern",
    ]

    // A JPEG from a camera: its EXIF, row by row, and the thumbnail it keeps of itself.
    @Test func aJPEGGivesItsEXIFAndItsThumbnail() throws {
        try withTemporaryDirectory { folder in
            let path = folder.appending("DSCF0001.JPG").path
            #expect(
                TestPictures.write(
                    path, type: "public.jpeg", width: 640, height: 480, properties: TestPictures.cameraProperties,
                    thumbnail: true))
            let rows = try Self.rows(path)
            #expect(
                rows
                    == ["Dimensions: 640 × 480 (0.3 MP)", "Color: sRGB IEC61966-2.1 · 8-bit"] + Self.cameraRows + [
                        "White Balance: Manual (Daylight)", "Flash: Off", "Taken: Nov 24, 2026, 9:12 AM",
                        "Location: 38.7223° N, 9.1393° W", "Previews: Thumbnail 160 × 120",
                    ])
            let image = try #require(InfoDetailsReader.read(path)?.image)
            #expect(!image.isRaw)
        }
    }

    // A JPEG without a thumbnail of its own has no Previews, and nothing decodes the picture to find out.
    @Test func aJPEGWithoutAThumbnailHasNoPreviews() throws {
        try withTemporaryDirectory { folder in
            let path = folder.appending("plain.jpg").path
            #expect(TestPictures.write(path, type: "public.jpeg", width: 64, height: 48))
            let image = try #require(InfoDetailsReader.read(path)?.image)
            #expect(image.embedded == nil)
            #expect(try Self.rows(path) == ["Dimensions: 64 × 48 (0.0 MP)", "Color: sRGB IEC61966-2.1 · 8-bit"])
        }
    }

    // A HEIC: its EXIF and the thumbnail its file holds, which ImageIO says without decoding it.
    @Test func aHEICGivesItsEXIFAndItsThumbnail() throws {
        try withTemporaryDirectory { folder in
            let path = folder.appending("IMG_0001.HEIC").path
            #expect(
                TestPictures.write(
                    path, type: "public.heic", width: 640, height: 480, properties: TestPictures.cameraProperties,
                    thumbnail: true))
            let rows = try Self.rows(path)
            #expect(Array(rows.dropFirst(2).prefix(Self.cameraRows.count)) == Self.cameraRows)
            #expect(rows.contains("Taken: Nov 24, 2026, 9:12 AM"))
            #expect(rows.last?.hasPrefix("Previews: Thumbnail ") == true)
            let image = try #require(InfoDetailsReader.read(path)?.image)
            #expect(!image.isRaw)
            #expect((image.embedded?.width ?? 0) > 0)
        }
    }

    // A camera RAW: ImageIO reads its EXIF as a JPEG's, and says what its embedded JPEG is from the file's own
    // directory, without decoding it.
    @Test func aRAWGivesItsEXIFAndItsEmbeddedJPEG() throws {
        try withTemporaryDirectory { folder in
            let path = folder.appending("DSCF0001.DNG").path
            try TestPictures.writeDNG(path, preview: (480, 320))
            let image = try #require(InfoDetailsReader.read(path)?.image)
            #expect(image.isRaw)
            #expect(image.embedded == InfoDetails.Image.Size(width: 480, height: 320))
            let rows = try Self.rows(path)
            #expect(rows.first == "Dimensions: 640 × 480 (0.3 MP)")
            #expect(Array(rows.dropFirst(2).prefix(Self.cameraRows.count)) == Self.cameraRows)
            #expect(
                Array(rows.suffix(4)) == [
                    "White Balance: Auto", "Flash: Off", "Taken: Nov 24, 2026, 9:12 AM",
                    "Previews: Embedded JPEG 480 × 320 · RAW",
                ])
        }
    }

    // All Metadata… lists every group the file has, the maker's notes left out, each value as people read it.
    @Test func allMetadataListsTheFilesFields() throws {
        try withTemporaryDirectory { folder in
            let path = folder.appending("a.jpg").path
            #expect(
                TestPictures.write(
                    path, type: "public.jpeg", width: 64, height: 48, properties: TestPictures.cameraProperties))
            let metadata = try #require(ImageMetadataReader.read(path, dates: Self.dates))
            let names = metadata.groups.map(\.name)
            #expect(Array(names.prefix(6)) == ["Image", "EXIF", "TIFF", "GPS", "IPTC", "JFIF"])
            func value(_ group: String, _ key: String) -> String? {
                metadata.groups.first { $0.name == group }?.fields.first { $0.key == key }?.value
            }
            #expect(value("EXIF", "ExposureTime") == "1/250 s")
            #expect(value("EXIF", "DateTimeOriginal") == "Nov 24, 2026, 9:12:03 AM")
            #expect(value("TIFF", "Model") == "X-T5")
            #expect(value("GPS", "LatitudeRef") == "N")
            #expect(value("IPTC", "Keywords") == "harbour, boats")
            #expect(value("Image", "PixelWidth") == "64")
            // A RAW's too, its DNG fields among them.
            let raw = folder.appending("b.dng").path
            try TestPictures.writeDNG(raw)
            let rawMetadata = try #require(ImageMetadataReader.read(raw, dates: Self.dates))
            #expect(rawMetadata.groups.contains { $0.name == "DNG" })
            #expect(ImageMetadataReader.read(folder.appending("missing.jpg").path) == nil)
        }
    }

    // After ImageIO's groups, the picture's XMP by namespace: its own, without the EXIF and TIFF ImageIO fills it with
    // (their groups show them), then its sidecar's, every namespace the sidecar has.
    @Test func allMetadataListsTheXMPByNamespace() throws {
        try withTemporaryDirectory { folder in
            let path = folder.appending("a.jpg").path
            #expect(
                TestPictures.write(
                    path, type: "public.jpeg", width: 64, height: 48, properties: TestPictures.cameraProperties))
            let packet = """
                <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
                <rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/"
                 xmlns:crs="http://ns.adobe.com/camera-raw-settings/1.0/" xmlns:tiff="http://ns.adobe.com/tiff/1.0/"
                 xmlns:dc="http://purl.org/dc/elements/1.1/"
                 xmp:Rating="4" crs:Exposure2012="+0.35" tiff:Orientation="6">
                <dc:subject><rdf:Bag><rdf:li>Lisbon</rdf:li><rdf:li>Tram</rdf:li></rdf:Bag></dc:subject>
                </rdf:Description></rdf:RDF></x:xmpmeta>
                """
            try Data(packet.utf8).write(to: folder.appending("a.xmp"))
            let metadata = try #require(ImageMetadataReader.read(path, dates: Self.dates))
            func value(_ group: String, _ key: String) -> String? {
                metadata.groups.first { $0.name == group }?.fields.first { $0.key == key }?.value
            }
            #expect(value("a.xmp \u{00B7} Basic", "xmp:Rating") == "4")
            #expect(value("a.xmp \u{00B7} Camera Raw", "crs:Exposure2012") == "+0.35")
            #expect(value("a.xmp \u{00B7} Dublin Core", "dc:subject") == "Lisbon, Tram")
            #expect(value("a.xmp \u{00B7} TIFF", "tiff:Orientation") == "6")
            let names = metadata.groups.map(\.name)
            #expect(!names.contains("XMP \u{00B7} EXIF") && !names.contains("XMP \u{00B7} TIFF"))
            // ImageIO's own namespace, which no file holds, isn't listed; names are capitalized.
            #expect(!names.contains { $0.contains("ns.apple.com") })
            #expect(metadata.groups.first { $0.name == "a.xmp \u{00B7} Dublin Core" }?.fields.first?.name == "Subject")
            // The sidecar's groups come after ImageIO's and the picture's own.
            let first = try #require(names.firstIndex { $0.hasPrefix("a.xmp") })
            #expect(names[..<first].contains("EXIF") && names[first...].allSatisfy { $0.hasPrefix("a.xmp") })

            // A sidecar that says it is the RAW's isn't the JPEG's: none of its groups; saying it is the JPEG's, it is.
            func say(_ ext: String) throws {
                let named = packet.replacingOccurrences(
                    of: #"xmp:Rating="4""#,
                    with: #"xmp:Rating="4" xmlns:photoshop="http://ns.adobe.com/photoshop/1.0/" "#
                        + #"photoshop:SidecarForExtension="\#(ext)""#)
                try Data(named.utf8).write(to: folder.appending("a.xmp"))
            }
            try say("ARW")
            let other = try #require(ImageMetadataReader.read(path, dates: Self.dates))
            #expect(!other.groups.contains { $0.name.hasPrefix("a.xmp") })
            try say("JPG")
            let own = try #require(ImageMetadataReader.read(path, dates: Self.dates))
            #expect(own.groups.contains { $0.name == "a.xmp \u{00B7} Basic" })
        }
    }

    // ImageIO's values are kept as plain ones: whole numbers, decimals, yes or no, lists, dictionaries and bytes.
    @Test func imageIOsValuesAreKeptPlain() {
        #expect(ImageMetadataReader.value(NSNumber(value: 3)) == .integer(3))
        #expect(ImageMetadataReader.value(NSNumber(value: 0.25)) == .number(0.25))
        #expect(ImageMetadataReader.value(kCFBooleanTrue as Any) == .flag(true))
        #expect(ImageMetadataReader.value("a") == .text("a"))
        #expect(ImageMetadataReader.value([1, "b"] as [Any]) == .list([.integer(1), .text("b")]))
        #expect(ImageMetadataReader.value(["k": 2] as [String: Any]) == .group(["k": .integer(2)]))
        #expect(ImageMetadataReader.value(Data([1, 2])) == .bytes(2))
    }

    // MARK: A JPEG's thumbnail, from its header

    /// A JPEG's first bytes: its start, an EXIF segment of `tiff`, and the start of its picture.
    static func jpeg(exif tiff: [UInt8]) -> Data {
        let segment = Array("Exif".utf8) + [0, 0] + tiff
        let length = segment.count + 2
        return Data([0xFF, 0xD8, 0xFF, 0xE1, UInt8(length >> 8), UInt8(length & 0xFF)] + segment + [0xFF, 0xDA])
    }

    /// A big-endian TIFF whose second directory has `entries` (tag, type, value), and `tail` after it.
    static func tiff(_ entries: [(UInt16, UInt16, UInt32)], tail: [UInt8] = []) -> [UInt8] {
        func be16(_ value: UInt16) -> [UInt8] { [UInt8(value >> 8), UInt8(value & 0xFF)] }
        func be32(_ value: UInt32) -> [UInt8] { be16(UInt16(value >> 16)) + be16(UInt16(value & 0xFFFF)) }
        // The header, then an empty first directory at 8 pointing at the second, at 14.
        var bytes: [UInt8] = [0x4D, 0x4D, 0, 42] + be32(8) + be16(0) + be32(14)
        bytes += be16(UInt16(entries.count))
        for (tag, type, value) in entries {
            bytes += be16(tag) + be16(type) + be32(1)
            bytes += type == 3 ? be16(UInt16(value)) + [0, 0] : be32(value)
        }
        return bytes + be32(0) + tail
    }

    @Test func aJPEGsThumbnailIsReadFromItsHeader() {
        // Stored as it is: its own width and height.
        #expect(
            JPEGThumbnail.size(inJPEG: Self.jpeg(exif: Self.tiff([(0x0100, 3, 160), (0x0101, 3, 120)])))
                == InfoDetails.Image.Size(width: 160, height: 120))
        // A JPEG: the size its frame says. The thumbnail starts after the directory: 14 + 2 + 2 × 12 + 4.
        let thumbnail: [UInt8] = [0xFF, 0xD8, 0xFF, 0xC0, 0, 17, 8, 0, 90, 0, 160, 3]
        let offset = UInt32(14 + 2 + 2 * 12 + 4)
        let compressed = Self.tiff([(0x0201, 4, offset), (0x0202, 4, UInt32(thumbnail.count))], tail: thumbnail)
        #expect(
            JPEGThumbnail.size(inJPEG: Self.jpeg(exif: compressed)) == InfoDetails.Image.Size(width: 160, height: 90))
    }

    // Nothing in a header is trusted: what points past what was read, or says nothing, gives no size.
    @Test func aBrokenHeaderGivesNoThumbnail() {
        #expect(JPEGThumbnail.size(inJPEG: Data()) == nil)
        #expect(JPEGThumbnail.size(inJPEG: Data([0x89, 0x50, 0x4E, 0x47])) == nil)
        #expect(JPEGThumbnail.size(inJPEG: Self.jpeg(exif: Self.tiff([]))) == nil)
        #expect(JPEGThumbnail.size(inJPEG: Self.jpeg(exif: Self.tiff([(0x0201, 4, 4000), (0x0202, 4, 500)]))) == nil)
        #expect(JPEGThumbnail.size(inJPEG: Self.jpeg(exif: [0x4D, 0x4D, 0, 42, 0xFF, 0xFF, 0xFF, 0x00])) == nil)
        // A segment longer than the bytes there are.
        #expect(JPEGThumbnail.size(inJPEG: Data([0xFF, 0xD8, 0xFF, 0xE1, 0xFF, 0xFF, 0x45])) == nil)
        // The picture's data before any EXIF.
        #expect(JPEGThumbnail.size(inJPEG: Data([0xFF, 0xD8, 0xFF, 0xDA, 0, 2, 0xFF, 0xE1])) == nil)
    }
}
