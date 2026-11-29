// The Previews view's camera RAWs: read by ImageIO, from the JPEG each holds when it is large enough and from the
// sensor's data otherwise; everything else by Quick Look
import CoreGraphics
import FTFoundation
import FTTestSupport
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import FTFileSystem

@Suite struct RawPreviewRendererTests {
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

    // A RAW whose own JPEG is large enough is read from it, at the size asked; asked larger than that JPEG, from the
    // sensor's data. Quick Look is never asked.
    @Test func aRawIsReadFromItsOwnJPEGWhenItIsLargeEnough() async throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let path = root.appending("DSC_0001.dng")
        try dng(
            path, width: 1000, height: 750, preview: try jpegData(width: 500, height: 375), previewWidth: 500,
            previewHeight: 375)
        let quickLook = Asked()
        let renderer = RawPreviewRenderer(quickLook: quickLook)
        let small = try #require(await renderer.renderThumbnail(path: path.path, size: 400))
        #expect(small.image.size == CGSize(width: 400, height: 300))
        #expect(small.isOpaque && small.averageColor != nil)
        let large = try #require(await renderer.renderThumbnail(path: path.path, size: 1000))
        #expect(large.image.size == CGSize(width: 1000, height: 750))
        #expect(quickLook.paths.isEmpty)
    }

    // The RAW's own JPEG is taken when it has nine tenths of the pixels across asked for: 500 across serves 555
    // (4,995 tenths), not 556; then the sensor's data is read, at the size asked. Asked past the RAW's own size, the
    // JPEG is measured against the RAW's size.
    @Test func theOwnJPEGServesUpToNineTenthsOfTheSizeAsked() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let path = root.appending("DSC_0002.dng")
        try dng(
            path, width: 1000, height: 750, preview: try jpegData(width: 500, height: 375), previewWidth: 500,
            previewHeight: 375)
        let own = try #require(RawPreviewRenderer.embedded(path, side: 555))
        #expect(own.width == 500)
        #expect(RawPreviewRenderer.embedded(path, side: 556) == nil)
        let sensor = try #require(RawPreviewRenderer.sensor(path, side: 556))
        #expect(sensor.width == 556)
        // A small RAW whose JPEG is as large as it is.
        let small = root.appending("DSC_0003.dng")
        try dng(
            small, width: 520, height: 390, preview: try jpegData(width: 480, height: 360), previewWidth: 480,
            previewHeight: 360)
        #expect(RawPreviewRenderer.embedded(small, side: 4000)?.width == 480)
    }

    // A JPEG, a text file and a RAW ImageIO can't read go to Quick Look.
    @Test func anythingElseGoesToQuickLook() async throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let photo = root.appending("photo.jpg")
        let notes = root.appending("notes.txt")
        let broken = root.appending("broken.cr3")
        try jpegData(width: 40, height: 30).write(to: photo)
        try Data("text".utf8).write(to: notes)
        try Data("not a picture".utf8).write(to: broken)
        let quickLook = Asked()
        let renderer = RawPreviewRenderer(quickLook: quickLook)
        for path in [photo, notes, broken] {
            #expect(await renderer.renderThumbnail(path: path.path, size: 256) == nil)
        }
        #expect(quickLook.paths == [photo.path, notes.path, broken.path])
        #expect(RawPreviewRenderer.isRaw(extension: "CR3") && RawPreviewRenderer.isRaw(extension: "dng"))
        #expect(!RawPreviewRenderer.isRaw(extension: "jpg") && !RawPreviewRenderer.isRaw(extension: ""))
    }
}
