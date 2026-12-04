import FTFoundation
import FTTestSupport
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import FTFileSystem

struct XMPLookupTests {
    private func sidecar(_ url: URL, _ attributes: String) throws {
        let packet = """
            <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
            <rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/"
             xmlns:tiff="http://ns.adobe.com/tiff/1.0/" \(attributes)/>
            </rdf:RDF></x:xmpmeta>
            """
        try Data(packet.utf8).write(to: url)
    }

    // A picture's sidecars are found beside it by the names the folder pairs them by: its whole name's, then its
    // name's without the extension; a sidecar of another picture isn't.
    @Test func aPicturesSidecarsAreFoundByName() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let raw = root.appending("IMG_0138.ARW")
        #expect(TestPictures.write(raw.path, type: UTType.jpeg.identifier, width: 60, height: 40))
        #expect(XMPLookup.sidecars(ofPicture: raw.path).isEmpty)
        try sidecar(root.appending("IMG_0138.xmp"), #"xmp:Rating="2""#)
        try sidecar(root.appending("IMG_0138.ARW.xmp"), #"xmp:Rating="4""#)
        try sidecar(root.appending("IMG_0139.xmp"), #"xmp:Rating="5""#)
        #expect(
            XMPLookup.sidecars(ofPicture: raw.path).map { NodePath.basename($0) } == [
                "IMG_0138.ARW.xmp", "IMG_0138.xmp",
            ])
        #expect(XMPLookup.sidecars(ofPicture: root.appending("noextension").path).isEmpty)
    }

    // The summary puts the sidecars and the picture's own XMP together; the turn is a RAW's alone.
    @Test func theSummaryAndTheTurnOfAPicture() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let raw = root.appending("IMG_0140.ARW")
        let jpeg = root.appending("IMG_0140.jpg")
        #expect(TestPictures.write(raw.path, type: UTType.jpeg.identifier, width: 60, height: 40))
        #expect(TestPictures.write(jpeg.path, type: UTType.jpeg.identifier, width: 60, height: 40))
        #expect(XMPLookup.summary(ofPicture: raw.path) == nil && XMPLookup.turn(ofPicture: raw.path) == nil)
        try sidecar(root.appending("IMG_0140.xmp"), #"xmp:Rating="3" xmp:Label="Green" tiff:Orientation="8""#)
        let summary = try #require(XMPLookup.summary(ofPicture: raw.path))
        #expect(summary.rating == .stars(3) && summary.labels.map(\.color) == [.green] && summary.orientation == 8)
        #expect(summary.origins[.rating] == .sidecar("IMG_0140.xmp"))
        #expect(XMPLookup.turn(ofPicture: raw.path) == 8)
        // The JPEG of the same name shares the sidecar's rating, but not its turn.
        #expect(XMPLookup.summary(ofPicture: jpeg.path)?.rating == .stars(3))
        #expect(XMPLookup.turn(ofPicture: jpeg.path) == nil)
    }

    // A sidecar is read again once it changed, and not before: the Icons view's version of a RAW's picture carries the
    // turn, so a sidecar rewritten with the same turn makes nothing again and a new turn does.
    @Test func aSidecarIsReadAgainOnlyWhenItChanged() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let raw = root.appending("IMG_0141.ARW")
        #expect(TestPictures.write(raw.path, type: UTType.jpeg.identifier, width: 60, height: 40))
        let xmp = root.appending("IMG_0141.xmp")
        try sidecar(xmp, #"tiff:Orientation="6" xmp:Rating="1""#)
        let first = try #require(SidecarTurnedRenderer.version(ofPath: raw.path))
        #expect(first.hasSuffix(":turn6"))
        // Rewritten with another rating and the same turn, as Lightroom does: the same version.
        try sidecar(xmp, #"tiff:Orientation="6" xmp:Rating="2""#)
        #expect(SidecarTurnedRenderer.version(ofPath: raw.path) == first)
        #expect(XMPLookup.summary(ofPicture: raw.path)?.rating == .stars(2))
        try sidecar(xmp, #"tiff:Orientation="3""#)
        #expect(SidecarTurnedRenderer.version(ofPath: raw.path)?.hasSuffix(":turn3") == true)
        try FileManager.default.removeItem(at: xmp)
        #expect(SidecarTurnedRenderer.version(ofPath: raw.path) == FileThumbnailService.fileVersion(ofPath: raw.path))
    }
}
