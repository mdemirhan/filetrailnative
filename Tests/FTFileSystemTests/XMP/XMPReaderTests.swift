import FTFoundation
import FTTestSupport
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import FTFileSystem

struct XMPReaderTests {
    /// What a packet reads as, as the golden writes it: a rating as its stars or "rejected", a label as its color and
    /// its name.
    struct Reading: Codable, Equatable {
        var rating: Rating?
        var labels: [String]
        var orientation: Int?
        var keywords: [String]
        var hierarchicalKeywords: [String]
        var title: String?
        var caption: String?
        var creators: [String]
        var copyright: String?
        var sidecarForExtension: String?
        var hasDevelopSettings: Bool
        var creatorTool: String?

        enum Rating: Codable, Equatable {
            case stars(Int)
            case rejected

            init(from decoder: Decoder) throws {
                let container = try decoder.singleValueContainer()
                if let count = try? container.decode(Int.self) {
                    self = .stars(count)
                } else {
                    let text = try container.decode(String.self)
                    guard text == "rejected" else {
                        throw DecodingError.dataCorruptedError(in: container, debugDescription: text)
                    }
                    self = .rejected
                }
            }

            func encode(to encoder: Encoder) throws {
                var container = encoder.singleValueContainer()
                switch self {
                case .stars(let count): try container.encode(count)
                case .rejected: try container.encode("rejected")
                }
            }
        }

        init(_ fields: XMPFields) {
            rating = fields.rating.map {
                switch $0 {
                case .rejected: .rejected
                case .stars(let count): .stars(count)
                }
            }
            labels = fields.labels.map { "\($0.color.rawValue):\($0.name)" }
            orientation = fields.orientation.map(Int.init)
            keywords = fields.keywords
            hierarchicalKeywords = fields.hierarchicalKeywords
            title = fields.title
            caption = fields.caption
            creators = fields.creators
            copyright = fields.copyright
            sidecarForExtension = fields.sidecarForExtension
            hasDevelopSettings = fields.hasDevelopSettings
            creatorTool = fields.creatorTool
        }
    }

    // Each app's sidecar, as that app writes it, reads as the golden says.
    @Test func eachAppsSidecarReadsAsItsAppMeantIt() throws {
        let cases: [GoldenCase<String, Reading>] = try Golden.load(suite: "xmp-sidecars")
        #expect(cases.count >= 18)
        let report = Golden.mismatchReport(cases) { packet in
            Reading(XMPReader.fields(xmp: Data(packet.utf8)) ?? XMPFields())
        }
        #expect(report == nil, "\(report ?? "")")
    }

    // A sidecar on disk is read; one that isn't XMP, is empty, or is a folder reads as nothing.
    @Test func aSidecarOnDiskIsReadAndAnythingElseIsNot() throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let cases: [GoldenCase<String, Reading>] = try Golden.load(suite: "xmp-sidecars")
        let good = folder.url.appendingPathComponent("IMG_0001.xmp")
        try Data(cases[0].input.utf8).write(to: good)
        #expect(XMPReader.sidecar(at: good.path).map(Reading.init) == cases[0].output)

        let garbage = folder.url.appendingPathComponent("IMG_0002.xmp")
        try Data("not xmp at all \u{0} \u{1}".utf8).write(to: garbage)
        #expect(XMPReader.sidecar(at: garbage.path)?.isEmpty ?? true)
        let empty = folder.url.appendingPathComponent("IMG_0003.xmp")
        try Data().write(to: empty)
        #expect(XMPReader.sidecar(at: empty.path) == nil)
        let directory = folder.url.appendingPathComponent("IMG_0004.xmp")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        #expect(XMPReader.sidecar(at: directory.path) == nil)
        #expect(XMPReader.sidecar(at: folder.url.appendingPathComponent("missing.xmp").path) == nil)
    }

    // A picture's own XMP is read from the source opened for its header; a picture with none reads as nil.
    @Test func aPicturesOwnXMPIsReadFromItsSource() throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let tagged = folder.url.appendingPathComponent("tagged.jpg")
        let metadata = CGImageMetadataCreateMutable()
        #expect(CGImageMetadataSetValueWithPath(metadata, nil, "xmp:Rating" as CFString, "4" as CFString))
        #expect(CGImageMetadataSetValueWithPath(metadata, nil, "xmp:Label" as CFString, "Blue" as CFString))
        try writeJPEG(to: tagged, metadata: metadata)
        let plain = folder.url.appendingPathComponent("plain.jpg")
        try writeJPEG(to: plain, metadata: nil)

        let source = try #require(CGImageSourceCreateWithURL(tagged as CFURL, nil))
        let fields = try #require(XMPReader.embedded(in: source))
        #expect(fields.rating == XMPRating.stars(4))
        #expect(fields.labels == [XMPLabel(color: .blue, name: "Blue")])
        let plainSource = try #require(CGImageSourceCreateWithURL(plain as CFURL, nil))
        #expect(XMPReader.embedded(in: plainSource) == nil)
    }

    // A camera's picture whose EXIF ImageIO gives as XMP arrays of plain numbers (the ISO speeds, as a Sony's RAW
    // has) is read without taking a number for a tag: its rating is read, and nothing crashes.
    @Test func arraysOfPlainValuesAreRead() throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let url = folder.appending("camera.jpg")
        let context = try #require(
            CGContext(
                data: nil, width: 8, height: 6, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(
            destination, try #require(context.makeImage()),
            [
                kCGImagePropertyExifDictionary: [kCGImagePropertyExifISOSpeedRatings: [160, 320]],
                kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFMake: "SONY"],
            ] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let metadata = try #require(CGImageSourceCopyMetadataAtIndex(source, 0, nil))
        let iso = XMPReader.properties(of: metadata).first { $0.name == "ISOSpeedRatings" }
        #expect(iso?.values == ["160", "320"])
        #expect(XMPReader.embedded(in: source)?.rating == nil)
    }

    private func writeJPEG(to url: URL, metadata: CGImageMetadata?) throws {
        let context = try #require(
            CGContext(
                data: nil, width: 8, height: 6, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 8, height: 6))
        let image = try #require(context.makeImage())
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImageAndMetadata(destination, image, metadata, nil)
        #expect(CGImageDestinationFinalize(destination))
    }
}
