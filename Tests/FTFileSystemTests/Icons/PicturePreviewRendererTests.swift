// The Previews view's pictures: every picture ImageIO reads is read by it, from what the file holds of itself when
// that is large enough and from its image otherwise, and kept on disk; everything else, and a file in iCloud only,
// by Quick Look
import CoreGraphics
import FTFoundation
import FTTestSupport
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import FTFileSystem

@Suite struct PicturePreviewRendererTests {
    /// Stands for Quick Look: notes the files asked of it and has no picture.
    private final class Asked: ThumbnailRendering, @unchecked Sendable {
        private let lock = NSLock()
        private var asked: [String] = []
        var paths: [String] { lock.withLock { asked } }

        func renderThumbnail(path: String, size: Int) async -> ThumbnailPicture? {
            lock.withLock { asked.append(path) }
            return nil
        }
    }

    private func jpegData(width: Int, height: Int) throws -> Data {
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 0.2, green: 0.5, blue: 0.8, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let data = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    /// A DNG as a camera writes one: `preview` (a JPEG) in its first directory, and a 16-bit Bayer image `width` by
    /// `height` in a directory under it.
    private func dng(_ url: URL, width: Int, height: Int, preview: Data, previewWidth: Int, previewHeight: Int) throws {
        typealias Entry = (tag: UInt16, type: UInt16, values: [UInt32])
        let short: UInt16 = 3
        let long: UInt16 = 4
        let byte: UInt16 = 1
        func ifd(_ entries: [Entry], at offset: Int) -> Data {
            var head = Data()
            var extra = Data()
            let sorted = entries.sorted { $0.tag < $1.tag }
            let extraAt = offset + 2 + sorted.count * 12 + 4
            func append<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
                withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
            }
            append(UInt16(sorted.count), to: &head)
            for entry in sorted {
                var values = Data()
                for value in entry.values {
                    switch entry.type {
                    case short: append(UInt16(value), to: &values)
                    case byte: values.append(UInt8(value))
                    default: append(value, to: &values)
                    }
                }
                append(entry.tag, to: &head)
                append(entry.type, to: &head)
                append(UInt32(entry.values.count), to: &head)
                if values.count <= 4 {
                    head.append(values + Data(count: 4 - values.count))
                } else {
                    append(UInt32(extraAt + extra.count), to: &head)
                    extra.append(values)
                    if extra.count % 2 == 1 { extra.append(0) }
                }
            }
            append(UInt32(0), to: &head)
            return head + extra
        }
        let raw = Data(count: width * height * 2)
        func first(jpegAt: Int, rawIFDAt: Int) -> [Entry] {
            [
                (254, long, [1]), (256, long, [UInt32(previewWidth)]), (257, long, [UInt32(previewHeight)]),
                (258, short, [8, 8, 8]), (259, short, [7]), (262, short, [6]), (274, short, [1]), (277, short, [3]),
                (273, long, [UInt32(jpegAt)]), (279, long, [UInt32(preview.count)]), (330, long, [UInt32(rawIFDAt)]),
                (50706, byte, [1, 4, 0, 0]), (50707, byte, [1, 1, 0, 0]),
            ]
        }
        func sensor(rawAt: Int) -> [Entry] {
            [
                (254, long, [0]), (256, long, [UInt32(width)]), (257, long, [UInt32(height)]), (258, short, [16]),
                (259, short, [1]), (262, short, [32803]), (277, short, [1]), (278, long, [UInt32(height)]),
                (273, long, [UInt32(rawAt)]), (279, long, [UInt32(raw.count)]), (33421, short, [2, 2]),
                (33422, byte, [0, 1, 1, 2]), (50717, long, [65535]),
            ]
        }
        let firstSize = ifd(first(jpegAt: 0, rawIFDAt: 0), at: 8).count
        let rawIFDAt = 8 + firstSize + firstSize % 2
        let sensorSize = ifd(sensor(rawAt: 0), at: rawIFDAt).count
        let jpegAt = rawIFDAt + sensorSize + sensorSize % 2
        let rawAt = jpegAt + preview.count + preview.count % 2
        var file = Data([0x49, 0x49, 0x2A, 0, 8, 0, 0, 0])
        file.append(ifd(first(jpegAt: jpegAt, rawIFDAt: rawIFDAt), at: 8))
        file.append(Data(count: rawIFDAt - file.count))
        file.append(ifd(sensor(rawAt: rawAt), at: rawIFDAt))
        file.append(Data(count: jpegAt - file.count))
        file.append(preview)
        file.append(Data(count: rawAt - file.count))
        file.append(raw)
        try file.write(to: url)
    }

    /// Counts what ImageIO is asked, reading as the app does.
    private final class Counted: @unchecked Sendable {
        private let lock = NSLock()
        private var embeddedCalls: [String] = []
        private var decodedCalls: [String] = []
        var embedded: [String] { lock.withLock { embeddedCalls } }
        var decoded: [String] { lock.withLock { decodedCalls } }
        var total: Int { lock.withLock { embeddedCalls.count + decodedCalls.count } }

        var reader: PicturePreviewRenderer.Reader {
            PicturePreviewRenderer.Reader(
                embedded: { url, side, turn in
                    self.lock.withLock { self.embeddedCalls.append(url.lastPathComponent) }
                    return PicturePreviewRenderer.embedded(url, side: side, turn: turn)
                },
                decoded: { url, side, turn in
                    self.lock.withLock { self.decodedCalls.append(url.lastPathComponent) }
                    return PicturePreviewRenderer.decoded(url, side: side, turn: turn)
                })
        }
    }

    // A RAW whose own JPEG is large enough is read from it, at the cache's step at or above the size asked (512 for
    // 400); asked larger than that JPEG, from the sensor's data, never larger than the RAW. Quick Look is never asked.
    @Test func aRawIsReadFromItsOwnJPEGWhenItIsLargeEnough() async throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let path = root.appending("DSC_0001.dng")
        try dng(
            path, width: 1000, height: 750, preview: try jpegData(width: 500, height: 375), previewWidth: 500,
            previewHeight: 375)
        let quickLook = Asked()
        let renderer = PicturePreviewRenderer(quickLook: quickLook)
        let small = try #require(await renderer.renderThumbnail(path: path.path, size: 400))
        #expect(small.image.size == CGSize(width: 500, height: 375))
        #expect(small.isOpaque && small.averageColor != nil)
        let large = try #require(await renderer.renderThumbnail(path: path.path, size: 1000))
        #expect(large.image.size == CGSize(width: 1000, height: 750))
        #expect(quickLook.paths.isEmpty)
    }

    // The file's own picture is taken when it has nine tenths of the pixels across asked for: 500 across serves 555
    // (4,995 tenths), not 556; then the image itself is read, at the size asked. Asked past the RAW's own size, the
    // JPEG is measured against the RAW's size.
    @Test func theOwnJPEGServesUpToNineTenthsOfTheSizeAsked() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let path = root.appending("DSC_0002.dng")
        try dng(
            path, width: 1000, height: 750, preview: try jpegData(width: 500, height: 375), previewWidth: 500,
            previewHeight: 375)
        let own = try #require(PicturePreviewRenderer.embedded(path, side: 555))
        #expect(own.width == 500)
        #expect(PicturePreviewRenderer.embedded(path, side: 556) == nil)
        let sensor = try #require(PicturePreviewRenderer.decoded(path, side: 556))
        #expect(sensor.width == 556)
        // A small RAW whose JPEG is as large as it is.
        let small = root.appending("DSC_0003.dng")
        try dng(
            small, width: 520, height: 390, preview: try jpegData(width: 480, height: 360), previewWidth: 480,
            previewHeight: 360)
        #expect(PicturePreviewRenderer.embedded(small, side: 4000)?.width == 480)
    }

    // A JPEG, a HEIC and a DNG are read by ImageIO, at the step of the size asked: the JPEG's own thumbnail of 160
    // pixels is too small for 256, so its image is decoded; the HEIC's own of 400 serves 256. A PDF, a text file and
    // a RAW ImageIO can't read are Quick Look's, the RAW once ImageIO found nothing in it.
    @Test func picturesAreReadByImageIOAndTheRestByQuickLook() async throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let photo = root.appending("photo.jpg")
        let heic = root.appending("photo.heic")
        let raw = root.appending("DSC_0004.dng")
        let pdf = root.appending("page.pdf")
        let notes = root.appending("notes.txt")
        let broken = root.appending("broken.cr3")
        #expect(
            TestPictures.write(
                photo.path, type: UTType.jpeg.identifier, width: 1200, height: 800,
                properties: [kCGImageDestinationEmbedThumbnail: true]))
        #expect(
            TestPictures.write(heic.path, type: UTType.heic.identifier, width: 1200, height: 800, thumbnail: true))
        try dng(
            raw, width: 1000, height: 750, preview: try jpegData(width: 500, height: 375), previewWidth: 500,
            previewHeight: 375)
        let page = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 200, height: 300)
        let consumer = try #require(CGDataConsumer(data: page))
        let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        context.endPDFPage()
        context.closePDF()
        try (page as Data).write(to: pdf)
        try Data("text".utf8).write(to: notes)
        try Data("not a picture".utf8).write(to: broken)
        let quickLook = Asked()
        let counted = Counted()
        let renderer = PicturePreviewRenderer(quickLook: quickLook, reader: counted.reader)
        let jpeg = try #require(await renderer.renderThumbnail(path: photo.path, size: 256))
        #expect(jpeg.image.size == CGSize(width: 256, height: 171))
        let heicPicture = try #require(await renderer.renderThumbnail(path: heic.path, size: 256))
        #expect(max(heicPicture.image.size.width, heicPicture.image.size.height) >= 230)
        #expect(await renderer.renderThumbnail(path: raw.path, size: 256) != nil)
        #expect(counted.decoded == ["photo.jpg"])
        #expect(counted.embedded == ["photo.jpg", "photo.heic", "DSC_0004.dng"])
        for path in [pdf, notes, broken] {
            #expect(await renderer.renderThumbnail(path: path.path, size: 256) == nil)
        }
        #expect(quickLook.paths == [pdf.path, notes.path, broken.path])
        #expect(counted.embedded.last == "broken.cr3" && counted.decoded.last == "broken.cr3")
        #expect(
            PicturePreviewRenderer.isPicture(extension: "JPG") && PicturePreviewRenderer.isPicture(extension: "dng"))
        #expect(
            PicturePreviewRenderer.isPicture(extension: "heic") && PicturePreviewRenderer.isPicture(extension: "gif"))
        for other in ["pdf", "txt", "mov", "svg", "icns", "ico", ""] {
            #expect(!PicturePreviewRenderer.isPicture(extension: other), "\(other)")
        }
        #expect(PicturePreviewRenderer.isRaw(extension: "CR3") && !PicturePreviewRenderer.isRaw(extension: "jpg"))
    }

    // A file whose data is in iCloud only is Quick Look's: ImageIO isn't asked, as it would download it, and the disk
    // cache is neither read nor written. (Such a file can't be made by a test: the check is stood in for.)
    @Test func aFileInICloudOnlyIsQuickLooksAndNeverCached() async throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let photo = root.appending("photo.jpg")
        #expect(TestPictures.write(photo.path, type: UTType.jpeg.identifier, width: 600, height: 400))
        let cache = PreviewDiskCache(directory: DiskPath(root.appending("cache").path), limit: 1 << 30)
        let quickLook = Asked()
        let counted = Counted()
        let renderer = PicturePreviewRenderer(
            quickLook: quickLook, diskCache: cache, reader: counted.reader, inCloudOnly: { _ in true })
        #expect(await renderer.renderThumbnail(path: photo.path, size: 256) == nil)
        cache.waitForWork()
        #expect(quickLook.paths == [photo.path])
        #expect(counted.total == 0)
        #expect(!FileManager.default.fileExists(atPath: root.appending("cache").path))
    }

    // The disk cache is read before ImageIO is asked: the first look makes the picture and writes it, the second reads
    // it back without ImageIO, the same size and color.
    @Test func aPictureKeptOnDiskIsReadBackWithoutImageIO() async throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let photo = root.appending("photo.jpg")
        #expect(TestPictures.write(photo.path, type: UTType.jpeg.identifier, width: 1200, height: 800))
        let cache = PreviewDiskCache(directory: DiskPath(root.appending("cache").path), limit: 1 << 30)
        let counted = Counted()
        let renderer = PicturePreviewRenderer(quickLook: Asked(), diskCache: cache, reader: counted.reader)
        let made = try #require(await renderer.renderThumbnail(path: photo.path, size: 700))
        #expect(made.image.size == CGSize(width: 768, height: 512))
        cache.waitForWork()
        #expect(counted.total == 2)
        let kept = try #require(await renderer.renderThumbnail(path: photo.path, size: 700))
        #expect(counted.total == 2)
        #expect(kept.image.size == made.image.size)
        #expect(kept.isOpaque && kept.averageColor == made.averageColor)
    }

    // A RAW a sidecar turns is made turned, and kept on disk with its turn: read back while the turn stands, made again
    // when the turn changes, and made upright again when the sidecar turns it back. A picture no sidecar turns is made
    // as its own orientation says.
    @Test func aRAWsSidecarTurnIsMadeAndKeptWithIt() async throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        // A camera's RAW stands as a JPEG's bytes under its name.
        let raw = root.appending("IMG_0138.ARW")
        #expect(TestPictures.write(raw.path, type: UTType.jpeg.identifier, width: 1200, height: 800))
        let cache = PreviewDiskCache(directory: DiskPath(root.appending("cache").path), limit: 1 << 30)
        let counted = Counted()
        let turns = SidecarTurns()
        let renderer = PicturePreviewRenderer(
            quickLook: Asked(), diskCache: cache, reader: counted.reader, turn: { turns.turn(ofPath: $0) })
        let upright = try #require(await renderer.renderThumbnail(path: raw.path, size: 700))
        #expect(upright.image.size == CGSize(width: 768, height: 512))
        cache.waitForWork()
        let madeUpright = counted.total

        turns.set(6, forPath: raw.path)
        let turned = try #require(await renderer.renderThumbnail(path: raw.path, size: 700))
        #expect(turned.image.size == CGSize(width: 512, height: 768))
        #expect(counted.total > madeUpright, "a new turn is made again")
        cache.waitForWork()
        let madeTurned = counted.total
        let keptTurned = try #require(await renderer.renderThumbnail(path: raw.path, size: 700))
        #expect(keptTurned.image.size == CGSize(width: 512, height: 768))
        #expect(counted.total == madeTurned, "the same turn is read back from disk")

        turns.set(nil, forPath: raw.path)
        let back = try #require(await renderer.renderThumbnail(path: raw.path, size: 700))
        #expect(back.image.size == CGSize(width: 768, height: 512))
        #expect(counted.total > madeTurned)
    }

    /// A picture of one colour given in `space`, written as `type` (a JPEG or a PNG) with that space's profile.
    private func writeColor(_ url: URL, type: UTType, space: CGColorSpace, _ components: [CGFloat]) throws {
        let context = try #require(
            CGContext(
                data: nil, width: 320, height: 200, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(try #require(CGColor(colorSpace: space, components: components + [1])))
        context.fill(CGRect(x: 0, y: 0, width: 320, height: 200))
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(
            destination, try #require(context.makeImage()),
            [kCGImageDestinationLossyCompressionQuality: 1.0] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
    }

    /// The middle pixel's red, green and blue, 0 to 255, of a picture laid out as the renderer makes them (blue, green,
    /// red, then alpha or nothing).
    private func middle(_ image: CGImage) throws -> [Int] {
        let data = try #require(image.dataProvider?.data) as Data
        let at = (image.height / 2) * image.bytesPerRow + (image.width / 2) * 4
        return [Int(data[at + 2]), Int(data[at + 1]), Int(data[at])]
    }

    /// `components` in `space` as ColorSync gives them in `target`, 0 to 255.
    private func matched(_ components: [CGFloat], from space: CGColorSpace, to target: CGColorSpace) throws -> [Int] {
        let color = try #require(CGColor(colorSpace: space, components: components + [1]))
        let converted = try #require(color.converted(to: target, intent: .defaultIntent, options: nil))
        return (converted.components ?? []).prefix(3).map { Int(($0 * 255).rounded()) }
    }

    private func near(_ left: [Int], _ right: [Int], within levels: Int = 2) -> Bool {
        left.count == 3 && right.count == 3 && zip(left, right).allSatisfy { abs($0 - $1) <= levels }
    }

    // A picture is made in the screen's colour space, its bytes as Core Animation draws them, so nothing is converted
    // on the main thread: an Adobe RGB JPEG and a Display P3 PNG drawn for an sRGB screen have the colours ColorSync
    // gives in sRGB, within two levels, and their average colours too; for a P3 screen the P3 picture keeps its own.
    @Test func picturesAreMadeInTheScreensColorSpace() async throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let srgb = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let p3 = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        let adobe = try #require(CGColorSpace(name: CGColorSpace.adobeRGB1998))
        let adobeFile = root.appending("adobe.jpg")
        let p3File = root.appending("p3.png")
        let adobeColor: [CGFloat] = [0.25, 0.6, 0.35]
        let p3Color: [CGFloat] = [0.8, 0.3, 0.2]
        try writeColor(adobeFile, type: .jpeg, space: adobe, adobeColor)
        try writeColor(p3File, type: .png, space: p3, p3Color)
        for (file, space, color) in [(adobeFile, adobe, adobeColor), (p3File, p3, p3Color)] {
            let renderer = PicturePreviewRenderer(quickLook: Asked(), colorSpace: { srgb })
            let picture = try #require(await renderer.renderThumbnail(path: file.path, size: 256))
            let image = try #require(picture.image.cgImage(forProposedRect: nil, context: nil, hints: nil))
            #expect(image.colorSpace.map { CFEqual($0, srgb) } == true)
            #expect(image.bitmapInfo.contains(.byteOrder32Little) && image.alphaInfo == .noneSkipFirst)
            let expected = try matched(color, from: space, to: srgb)
            #expect(near(try middle(image), expected), "\(file.lastPathComponent)")
            let average = try #require(picture.averageColor)
            #expect(near([Int(average.red), Int(average.green), Int(average.blue)], expected))
        }
        let onP3 = PicturePreviewRenderer(quickLook: Asked(), colorSpace: { p3 })
        let picture = try #require(await onP3.renderThumbnail(path: p3File.path, size: 256))
        let image = try #require(picture.image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(image.colorSpace.map { CFEqual($0, p3) } == true)
        #expect(near(try middle(image), p3Color.map { Int(($0 * 255).rounded()) }, within: 1))
    }

    // A picture read back from the disk cache is drawn in the screen's space as it is then, which may not be the one
    // it was made in.
    @Test func aPictureKeptOnDiskIsDrawnInTheScreensSpaceOfNow() async throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let srgb = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let p3 = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        let adobe = try #require(CGColorSpace(name: CGColorSpace.adobeRGB1998))
        let file = root.appending("adobe.jpg")
        try writeColor(file, type: .jpeg, space: adobe, [0.25, 0.6, 0.35])
        let cache = PreviewDiskCache(directory: DiskPath(root.appending("cache").path), limit: 1 << 30)
        let counted = Counted()
        let made = PicturePreviewRenderer(
            quickLook: Asked(), diskCache: cache, reader: counted.reader, colorSpace: { srgb })
        _ = await made.renderThumbnail(path: file.path, size: 256)
        cache.waitForWork()
        let read = PicturePreviewRenderer(
            quickLook: Asked(), diskCache: cache, reader: counted.reader, colorSpace: { p3 })
        let picture = try #require(await read.renderThumbnail(path: file.path, size: 256))
        #expect(counted.decoded.count == 1)
        let image = try #require(picture.image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(image.colorSpace.map { CFEqual($0, p3) } == true)
        // Made for sRGB, whose gamut its red is outside of, then kept as a JPEG at 0.8 and matched to P3: within a few
        // levels of ColorSync's colour taken to sRGB, then to P3.
        let shown = try middle(image)
        let inSRGB = try matched([0.25, 0.6, 0.35], from: adobe, to: srgb).map { CGFloat(min(255, max(0, $0))) / 255 }
        let expected = try matched(inSRGB, from: srgb, to: p3)
        #expect(near(shown, expected, within: 3), "\(shown) \(expected)")
    }
}
