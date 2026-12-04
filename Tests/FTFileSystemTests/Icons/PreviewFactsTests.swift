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
    /// A sidecar of `fields`, an XMP packet as Lightroom writes it.
    private func sidecar(_ url: URL, _ attributes: String) throws {
        let packet = """
            <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
            <rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/"
             xmlns:tiff="http://ns.adobe.com/tiff/1.0/" xmlns:photoshop="http://ns.adobe.com/photoshop/1.0/"
             \(attributes)/>
            </rdf:RDF></x:xmpmeta>
            """
        try Data(packet.utf8).write(to: url)
    }

    private func readFacts(_ path: String, sidecars: [URL]) -> PreviewFacts? {
        if case .facts(let facts) = PreviewFacts.find(path, sidecars: sidecars.map(\.path)) { return facts }
        return nil
    }

    // A RAW's sidecar gives it its rating and its turn: the turn takes the place of the RAW's own, so the shape is
    // the turned one. A picture with no sidecar and no XMP of its own has neither.
    @Test func aRAWsSidecarGivesItsRatingAndItsTurn() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        // A camera's RAW stands as a JPEG's bytes under its name: ImageIO reads the header whatever the name says.
        let raw = root.appending("IMG_0138.ARW")
        try jpeg(raw, width: 600, height: 400, properties: [kCGImagePropertyOrientation: 1])
        #expect(readFacts(raw.path, sidecars: [])?.rating == nil)
        #expect(readFacts(raw.path, sidecars: [])?.sidecarTurn == nil)
        let xmp = root.appending("IMG_0138.xmp")
        try sidecar(xmp, #"xmp:Rating="4" tiff:Orientation="6""#)
        let facts = try #require(readFacts(raw.path, sidecars: [xmp]))
        #expect(facts.rating == .stars(4) && facts.sidecarTurn == 6)
        #expect(facts.width == 400 && facts.height == 600)
        // Turned back upright in the sidecar: wide again, though the camera's own said nothing different.
        try sidecar(xmp, #"xmp:Rating="-1" tiff:Orientation="1""#)
        let upright = try #require(readFacts(raw.path, sidecars: [xmp]))
        #expect(upright.rating == .rejected && upright.sidecarTurn == 1 && upright.width == 600)
        // Each of the eight: 5 to 8 turn it a quarter.
        for orientation in 1...8 {
            try sidecar(xmp, "tiff:Orientation=\"\(orientation)\"")
            let shaped = try #require(readFacts(raw.path, sidecars: [xmp]))
            #expect(shaped.sidecarTurn == UInt8(orientation))
            #expect(shaped.width == (orientation >= 5 ? 400 : 600), "orientation \(orientation)")
        }
    }

    // A sidecar in iCloud only isn't read, which would download it: the RAW's own shape and exposure are its facts for
    // now, without the sidecar's stars and turn, and not final. Once the sidecar is on the Mac, the facts are whole.
    @Test func aSidecarInICloudOnlyGivesFactsForNow() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let raw = root.appending("IMG_0141.ARW")
        try jpeg(raw, width: 600, height: 400, properties: [kCGImagePropertyOrientation: 1])
        let xmp = root.appending("IMG_0141.xmp")
        try sidecar(xmp, #"xmp:Rating="4" tiff:Orientation="6""#)
        let cloud = PreviewFacts.find(raw.path, sidecars: [xmp.path], inCloudOnly: { $0.hasSuffix(".xmp") })
        guard case .forNow(let now) = cloud else {
            Issue.record("\(cloud)")
            return
        }
        #expect(now.width == 600 && now.height == 400 && now.rating == nil && now.sidecarTurn == nil)
        #expect(cloud.facts == now)
        let here = PreviewFacts.find(raw.path, sidecars: [xmp.path], inCloudOnly: { _ in false })
        guard case .facts(let whole) = here else {
            Issue.record("\(here)")
            return
        }
        #expect(whole.rating == .stars(4) && whole.width == 400)
    }

    // A sidecar only named, never read (an editing app's file, a camera's thumbnail or proxy), in iCloud only leaves the
    // facts whole: it says the same there as on the Mac. A `.pp3`, which is read, holds them back as an XMP does.
    @Test func aSidecarOnlyNamedInICloudLeavesTheFactsWhole() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let raw = root.appending("IMG_0142.ARW")
        try jpeg(raw, width: 600, height: 400, properties: [kCGImagePropertyOrientation: 1])
        let xmp = root.appending("IMG_0142.xmp")
        try sidecar(xmp, #"xmp:Rating="4""#)
        let named = ["IMG_0142.aae", "IMG_0142.acr", "IMG_0142.dop", "IMG_0142.on1", "IMG_0142.cos", "IMG_0142.THM"]
            .map { root.appending($0) }
        for file in named { try Data("x".utf8).write(to: file) }
        let sidecars = [xmp.path] + named.map(\.path)
        let found = PreviewFacts.find(raw.path, sidecars: sidecars, inCloudOnly: { !$0.hasSuffix(".xmp") })
        guard case .facts(let whole) = found else {
            Issue.record("\(found)")
            return
        }
        #expect(whole.rating == .stars(4))
        let profile = root.appending("IMG_0142.ARW.pp3")
        try Data("[General]\nRank=2\n".utf8).write(to: profile)
        let held = PreviewFacts.find(
            raw.path, sidecars: sidecars + [profile.path], inCloudOnly: { $0.hasSuffix(".pp3") })
        guard case .forNow = held else {
            Issue.record("\(held)")
            return
        }
    }

    // A JPEG's sidecar gives it its rating but never its turn: its own orientation is applied as ever.
    @Test func aJPEGsSidecarRatesItButDoesntTurnIt() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let picture = root.appending("IMG_0139.jpg")
        try jpeg(picture, width: 600, height: 400, properties: [kCGImagePropertyOrientation: 1])
        let xmp = root.appending("IMG_0139.xmp")
        try sidecar(xmp, #"xmp:Rating="2" tiff:Orientation="6""#)
        let facts = try #require(readFacts(picture.path, sidecars: [xmp]))
        #expect(facts.rating == .stars(2) && facts.sidecarTurn == nil && facts.width == 600)
    }

    // A sidecar that names another picture's extension is that picture's alone: the JPEG of a RAW and JPEG pair isn't
    // rated by the RAW's.
    @Test func aSidecarForAnotherExtensionIsLeftOut() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let picture = root.appending("IMG_0140.JPG")
        try jpeg(picture, width: 600, height: 400)
        let xmp = root.appending("IMG_0140.xmp")
        try sidecar(xmp, #"xmp:Rating="5" photoshop:SidecarForExtension="ARW""#)
        #expect(readFacts(picture.path, sidecars: [xmp])?.rating == nil)
        try sidecar(xmp, #"xmp:Rating="5" photoshop:SidecarForExtension="JPG""#)
        #expect(readFacts(picture.path, sidecars: [xmp])?.rating == .stars(5))
    }

    // A sidecar that can't be read, or isn't there any more, leaves the picture's facts as they are without it.
    @Test func aSidecarThatCantBeReadChangesNothing() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let raw = root.appending("IMG_0141.ARW")
        try jpeg(raw, width: 600, height: 400)
        let broken = root.appending("IMG_0141.xmp")
        try Data("<x:xmpmeta".utf8).write(to: broken)
        let facts = try #require(readFacts(raw.path, sidecars: [broken, root.appending("gone.xmp")]))
        #expect(facts.rating == nil && facts.sidecarTurn == nil && facts.width == 600)
    }

    // The sidecars' stamp changes with a sidecar's name, time or size, and is 0 for none.
    @Test func theSidecarsStampChangesWithAnySidecar() {
        func entry(_ name: String, _ modified: Int64, _ size: Int64) -> DirectoryEntry {
            DirectoryEntry(
                path: "/f/\(name)", name: name, fileExtension: "xmp", kind: .file, isHidden: false, isSymlink: false,
                sizeBytes: size, modifiedMs: modified)
        }
        let base = PreviewFacts.sidecarsStamp([entry("a.xmp", 1, 10)])
        #expect(PreviewFacts.sidecarsStamp([]) == 0 && base != 0)
        #expect(PreviewFacts.sidecarsStamp([entry("a.xmp", 1, 10)]) == base)
        #expect(PreviewFacts.sidecarsStamp([entry("a.xmp", 2, 10)]) != base)
        #expect(PreviewFacts.sidecarsStamp([entry("a.xmp", 1, 11)]) != base)
        #expect(PreviewFacts.sidecarsStamp([entry("b.xmp", 1, 10)]) != base)
        #expect(PreviewFacts.sidecarsStamp([entry("a.xmp", 1, 10), entry("a.acr", 1, 10)]) != base)
    }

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
