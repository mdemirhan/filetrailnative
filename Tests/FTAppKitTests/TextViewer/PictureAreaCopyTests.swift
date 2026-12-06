import CoreGraphics
import FTFileSystem
import FTFoundation
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import FTAppKit

/// What Select Area copies: the part of the file at its own pixels, cut where the file stores it and turned upright.
struct PictureAreaCopyTests {
    /// A picture `width` by `height` whose every pixel has its own color, from its place.
    private func numbered(width: Int, height: Int) throws -> CGImage {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let index = (y * width + x) * 4
                bytes[index] = UInt8(x * 20)
                bytes[index + 1] = UInt8(y * 30)
                bytes[index + 2] = UInt8((x + y) * 7)
            }
        }
        let provider = try #require(CGDataProvider(data: Data(bytes) as CFData))
        return try #require(
            CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    }

    /// Every pixel of `image`, drawn into the same kind of bitmap, so two pictures compare pixel by pixel.
    private func pixels(_ image: CGImage) throws -> [UInt8] {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(
            CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let data = try #require(context.data)
        return Array(
            UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: image.width * image.height * 4))
    }

    // For each EXIF orientation, the part cut where the file stores it and turned upright is the part of the picture
    // turned upright whole: the same pixels, without the whole being drawn anew.
    @Test func thePartCutWhereStoredIsThePartOfThePictureUpright() throws {
        let stored = try numbered(width: 7, height: 5)
        for orientation in 1...8 {
            let upright = try #require(PictureTurn.turned(stored, orientation: UInt8(orientation)))
            let size = CGSize(width: upright.width, height: upright.height)
            for rect in [
                CGRect(x: 1, y: 1, width: 2, height: 3), CGRect(origin: .zero, size: size),
                CGRect(x: size.width - 1, y: size.height - 1, width: 1, height: 1),
            ] {
                let expected = try #require(upright.cropping(to: rect))
                let cut = PictureAreaGeometry.storedRect(
                    ofUpright: rect, stored: CGSize(width: 7, height: 5), orientation: orientation)
                let part = try #require(stored.cropping(to: cut))
                let turned = try #require(PictureTurn.turned(part, orientation: UInt8(orientation)))
                #expect(turned.width == Int(rect.width) && turned.height == Int(rect.height), "\(orientation) \(rect)")
                #expect(try pixels(turned) == pixels(expected), "\(orientation) \(rect)")
            }
        }
        // An orientation the file shouldn't have is taken as upright.
        let rect = CGRect(x: 1, y: 2, width: 3, height: 1)
        #expect(
            PictureAreaGeometry.storedRect(ofUpright: rect, stored: CGSize(width: 7, height: 5), orientation: 0) == rect
        )
    }

    // A PNG's part is its own pixels, its colour space kept; turned as the Viewer shows it, the part turns too.
    @Test func aPictureIsCopiedAtItsOwnPixelsInItsOwnColorSpace() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "area-copy-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "p.png")
        let whole = try numbered(width: 7, height: 5)
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, whole, nil)
        #expect(CGImageDestinationFinalize(destination))
        let header = try #require(PictureReader.header(url, path: url.path))
        let rect = CGRect(x: 2, y: 1, width: 4, height: 3)
        let part = try #require(PictureAreaCopy.image(url, header: header, upright: rect, rotation: PictureRotation()))
        #expect(part.colorSpace?.name == CGColorSpace.sRGB)
        let wanted = try #require(whole.cropping(to: rect))
        #expect(try pixels(part) == pixels(wanted))
        let turned = try #require(
            PictureAreaCopy.image(url, header: header, upright: rect, rotation: PictureRotation(quarters: 1)))
        #expect(turned.width == 3 && turned.height == 4)
        let cropped = try #require(whole.cropping(to: rect))
        let expected = try #require(PictureTurn.turned(cropped, orientation: 6))
        #expect(try pixels(turned) == pixels(expected))
        let png = try #require(PictureAreaCopy.png(part))
        let read = try #require(
            CGImageSourceCreateWithData(png as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
        #expect(read.width == 4 && read.height == 3)
        #expect(PictureAreaCopy.orientation(PictureRotation(quarters: 3)) == 8)
    }
}
