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

    // A DNG turned since in itself, its own XMP newer than its sidecar's, isn't turned by the sidecar: the turn the
    // Icons view, the filmstrip and Info's picture draw by is the one the facts and Info's rows say (`XMPSummary`).
    // Its own XMP older, the sidecar's turn holds.
    @Test func aDNGsNewerOwnXMPOutweighsItsSidecarsTurn() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let dng = root.appending("IMG_0160.DNG")
        func write(date: String) throws {
            let metadata = CGImageMetadataCreateMutable()
            #expect(CGImageMetadataSetValueWithPath(metadata, nil, "xmp:MetadataDate" as CFString, date as CFString))
            let context = try #require(
                CGContext(
                    data: nil, width: 8, height: 6, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            let image = try #require(context.makeImage())
            let destination = try #require(
                CGImageDestinationCreateWithURL(dng as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
            CGImageDestinationAddImageAndMetadata(destination, image, metadata, nil)
            #expect(CGImageDestinationFinalize(destination))
        }
        try write(date: "2026-12-01T10:00:00Z")
        try sidecar(root.appending("IMG_0160.xmp"), #"tiff:Orientation="6" xmp:MetadataDate="2026-01-01T10:00:00Z""#)
        #expect(XMPLookup.summary(ofPicture: dng.path)?.orientation == nil)
        #expect(XMPLookup.turn(ofPicture: dng.path) == nil)
        try write(date: "2025-01-01T10:00:00Z")
        #expect(XMPLookup.summary(ofPicture: dng.path)?.orientation == 6)
        #expect(XMPLookup.turn(ofPicture: dng.path) == 6)
    }

    // A RAW of a folder a pane shows, whose listing gives it no XMP sidecar, isn't looked beside on disk for its turn:
    // a sidecar there that the listing doesn't know of yet goes unread until the folder's listing gives it, and is
    // read as ever once no pane shows the folder.
    @Test func aRAWWhoseFolderListingHasNoSidecarIsntLookedBeside() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let raw = root.appending("IMG_0150.ARW")
        let pane = NSObject()
        let owner = ObjectIdentifier(pane)
        defer { ListedXMPSidecars.left(by: owner) }
        #expect(TestPictures.write(raw.path, type: UTType.jpeg.identifier, width: 60, height: 40))
        ListedXMPSidecars.listed(root.path, pictures: [], by: owner)
        #expect(ListedXMPSidecars.hasSidecar(raw.path) == false)
        try sidecar(root.appending("IMG_0150.xmp"), #"tiff:Orientation="6""#)
        #expect(XMPLookup.turn(ofPicture: raw.path) == nil)
        ListedXMPSidecars.listed(root.path, pictures: [DiskPath(raw.path)], by: owner)
        #expect(ListedXMPSidecars.hasSidecar(raw.path) == true)
        #expect(XMPLookup.turn(ofPicture: raw.path) == 6)
        ListedXMPSidecars.left(by: owner)
        #expect(ListedXMPSidecars.hasSidecar(raw.path) == nil)
        #expect(XMPLookup.turn(ofPicture: raw.path) == 6)
    }

    // A folder two panes show is kept until both leave it; a pane that goes to another folder leaves the one before,
    // and what the folder's listing read last says is what holds.
    @Test func aFolderIsKeptWhileAPaneShowsIt() {
        let (first, second) = (NSObject(), NSObject())
        let (one, two) = (ObjectIdentifier(first), ObjectIdentifier(second))
        defer {
            ListedXMPSidecars.left(by: one)
            ListedXMPSidecars.left(by: two)
        }
        let picture = "/Shoot-\(UUID().uuidString)/IMG_0001.ARW"
        let folder = NodePath.dirname(picture)
        ListedXMPSidecars.listed(folder, pictures: [DiskPath(picture)], by: one)
        ListedXMPSidecars.listed(folder, pictures: [], by: two)
        #expect(ListedXMPSidecars.hasSidecar(picture) == false)
        ListedXMPSidecars.listed("/Elsewhere-\(UUID().uuidString)", pictures: [], by: one)
        #expect(ListedXMPSidecars.hasSidecar(picture) == false)
        ListedXMPSidecars.left(by: two)
        #expect(ListedXMPSidecars.hasSidecar(picture) == nil)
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

    // What a sidecar read said is kept by its path's bytes: asked for by another spelling of its name, which a disk
    // that keeps both would hold as another file, it is read for that spelling, never taken from the other's.
    @Test func aSidecarReadIsKeptByItsPathsBytes() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        // Spelled as written here: a URL made from a path spells its accents apart.
        let composed = root.path + "/caf\u{E9}.xmp"
        let decomposed = root.path + "/cafe\u{301}.xmp"
        let file = DiskPath(composed).url(isDirectory: false)
        try sidecar(file, #"xmp:Rating="1""#)
        var info = stat()
        #expect(stat(composed, &info) == 0)
        #expect(XMPLookup.cachedSidecar(composed)?.rating == .stars(1))
        // Rewritten under the same time and size: only a spelling never read before reads what it says now.
        try sidecar(file, #"xmp:Rating="2""#)
        var times = [info.st_atimespec, info.st_mtimespec]
        #expect(utimensat(AT_FDCWD, composed, &times, 0) == 0)
        #expect(XMPLookup.cachedSidecar(decomposed)?.rating == .stars(2))
        #expect(XMPLookup.cachedSidecar(composed)?.rating == .stars(1))
    }

    // The sidecars of other apps beside a picture: a RawTherapee profile's rank and label below an XMP's, and the app a
    // Photos adjustments file says edited it; a profile alone rates the picture, in the Previews views' facts too.
    @Test func otherAppsSidecarsAreReadBelowAnXMPs() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let raw = root.appending("IMG_0150.CR2")
        #expect(TestPictures.write(raw.path, type: UTType.jpeg.identifier, width: 60, height: 40))
        let profile = root.appending("IMG_0150.CR2.pp3")
        try Data("[Version]\nAppVersion=5.10\n\n[General]\nRank=2\nColorLabel=1\n".utf8).write(to: profile)
        try Data("<plist/>".utf8).write(to: root.appending("IMG_0150.AAE"))
        try Data("[General]\nRank=5\n".utf8).write(to: root.appending("IMG_0151.pp3"))
        #expect(
            XMPLookup.otherSidecars(ofPicture: raw.path).map { NodePath.basename($0) } == [
                "IMG_0150.CR2.pp3", "IMG_0150.AAE",
            ])
        let alone = try #require(XMPLookup.summary(ofPicture: raw.path))
        #expect(alone.rating == .stars(2) && alone.labels.map(\.color) == [.red] && alone.editedWith == "Photos")
        try sidecar(root.appending("IMG_0150.xmp"), #"xmp:Rating="4""#)
        let both = try #require(XMPLookup.summary(ofPicture: raw.path))
        #expect(both.rating == .stars(4) && both.labels.map(\.color) == [.red])
        // A profile too large to be one isn't read.
        try Data(count: XMPLookup.otherSidecarLimit + 1).write(to: profile)
        #expect(XMPLookup.otherSidecar(at: profile.path) == nil)
    }
}
