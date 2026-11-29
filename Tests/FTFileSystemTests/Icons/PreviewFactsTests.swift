// What the Previews view reads of a picture before its preview: its shape upright, its exposure and its date, a
// PDF's pages; and the average color kept with each preview
import AppKit
import FTFoundation
import FTTestSupport
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import FTFileSystem

@MainActor @Suite struct PreviewFactsTests {
    /// A JPEG `width` by `height`, of one color, with `properties` (EXIF, orientation).
    private func jpeg(
        _ url: URL, width: Int, height: Int, color: CGColor = CGColor(srgbRed: 0.8, green: 0.2, blue: 0.1, alpha: 1),
        properties: [CFString: Any] = [:]
    ) throws {
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(color)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), properties as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
    }

    /// The facts read of the file at `path`; nil without them.
    private func readFacts(_ path: String) -> PreviewFacts? {
        if case .facts(let facts) = PreviewFacts.find(path) { return facts }
        return nil
    }

    @Test func aPicturesShapeExposureAndDateComeFromItsHeader() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let path = root.appending("a.jpg")
        try jpeg(
            path, width: 300, height: 200,
            properties: [
                kCGImagePropertyExifDictionary: [
                    kCGImagePropertyExifExposureTime: 1.0 / 250, kCGImagePropertyExifFNumber: 8.0,
                    kCGImagePropertyExifISOSpeedRatings: [100],
                    kCGImagePropertyExifDateTimeOriginal: "2026:10:14 09:12:30",
                    kCGImagePropertyExifOffsetTimeOriginal: "+00:00",
                ]
            ])
        let facts = try #require(readFacts(path.path))
        #expect(facts.width == 300 && facts.height == 200 && facts.aspect == 1.5)
        #expect(facts.exposure == "1/250 s · f/8 · ISO 100")
        // The camera's clock read on this Mac's, whatever offset it wrote.
        #expect(facts.dateTakenMs == DatesTaken.milliseconds(local: "2026-10-14T09:12:30"))
        #expect(facts.pages == nil)
    }

    // A picture turned a quarter by its orientation (a phone held upright) is shown, and laid out, the other way
    // round.
    @Test func anUprightPictureIsLaidOutUpright() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let path = root.appending("upright.jpg")
        try jpeg(path, width: 400, height: 300, properties: [kCGImagePropertyOrientation: 6])
        let facts = try #require(readFacts(path.path))
        #expect(facts.width == 300 && facts.height == 400)
        #expect(facts.exposure == nil && facts.dateTakenMs == nil)
    }

    @Test func aPDFHasItsFirstPagesShapeAndItsPages() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let path = root.appending("doc.pdf")
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        let context = try #require(CGContext(path as CFURL, mediaBox: &box, nil))
        for _ in 0..<3 {
            context.beginPDFPage(nil)
            context.endPDFPage()
        }
        context.closePDF()
        let facts = try #require(readFacts(path.path))
        #expect(facts.width == 612 && facts.height == 792 && facts.pages == 3)
    }

    // Only pictures and PDFs are read; a file that isn't what its extension says, or isn't there, has none.
    @Test func otherFilesHaveNoFacts() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        try Data("text".utf8).write(to: root.appending("notes.txt"))
        try Data("not a picture".utf8).write(to: root.appending("broken.jpg"))
        #expect(PreviewFacts.kind(ofExtension: "txt") == nil && PreviewFacts.kind(ofExtension: "") == nil)
        #expect(PreviewFacts.kind(ofExtension: "JPG") == .picture && PreviewFacts.kind(ofExtension: "pdf") == .pdf)
        #expect(PreviewFacts.kind(ofExtension: "cr3") == .picture)
        #expect(PreviewFacts.find(root.appending("notes.txt").path) == .none)
        #expect(PreviewFacts.find(root.appending("broken.jpg").path) == .none)
        #expect(PreviewFacts.find(root.appending("missing.jpg").path) == .none)
    }

    // An opaque picture's average color is three bytes worked out from a small copy; one with transparency has none.
    @Test func anOpaquePictureHasItsAverageColor() throws {
        let side = 64
        let context = try #require(
            CGContext(
                data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        // Half red, half blue: their average.
        context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side / 2, height: side))
        context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
        context.fill(CGRect(x: side / 2, y: 0, width: side / 2, height: side))
        let image = try #require(context.makeImage())
        let color = try #require(PictureColor.average(of: image))
        #expect(abs(Int(color.red) - 127) <= 2 && color.green == 0 && abs(Int(color.blue) - 127) <= 2)
        context.clear(CGRect(x: 0, y: 0, width: side, height: side))
        #expect(PictureColor.average(of: try #require(context.makeImage())) == nil)
    }
}
