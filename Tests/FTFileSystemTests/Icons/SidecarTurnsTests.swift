import CoreGraphics
import FTFoundation
import FTTestSupport
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import FTFileSystem

struct SidecarTurnsTests {
    /// A picture 6 by 4 whose four corners are red, green, blue and white (top left, top right, bottom left, bottom
    /// right), the rest black.
    private func corners() throws -> CGImage {
        let context = try #require(
            CGContext(
                data: nil, width: 6, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 6, height: 4))
        // Core Graphics' y goes up: the top row is y = 3.
        for (x, y, color) in [(0, 3, (1.0, 0.0, 0.0)), (5, 3, (0, 1, 0)), (0, 0, (0, 0, 1)), (5, 0, (1, 1, 1))] {
            context.setFillColor(CGColor(srgbRed: color.0, green: color.1, blue: color.2, alpha: 1))
            context.fill(CGRect(x: x, y: y, width: 1, height: 1))
        }
        return try #require(context.makeImage())
    }

    /// The colors of the corners of `image`, top left, top right, bottom left, bottom right, each as "rgb" in 0 and 1.
    private func cornerColors(_ image: CGImage) throws -> [String] {
        let (width, height) = (image.width, image.height)
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let data = try #require(context.data).assumingMemoryBound(to: UInt8.self)
        // The bitmap's first row is the picture's top.
        func color(_ x: Int, _ y: Int) -> String {
            let pixel = data + (y * width + x) * 4
            return (0..<3).map { pixel[$0] > 127 ? "1" : "0" }.joined()
        }
        return [color(0, 0), color(width - 1, 0), color(0, height - 1), color(width - 1, height - 1)]
    }

    // Each of the eight orientations turns a picture as ImageIO's own transform turns a file of that orientation.
    @Test func eachOrientationTurnsAsImageIODoes() throws {
        let image = try corners()
        let root = try TemporaryDirectory()
        defer { root.remove() }
        for orientation in 1...8 {
            let url = root.appending("o\(orientation).png")
            let destination = try #require(
                CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(
                destination, image, [kCGImagePropertyOrientation: orientation] as CFDictionary)
            #expect(CGImageDestinationFinalize(destination))
            let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
            let byImageIO = try #require(
                CGImageSourceCreateThumbnailAtIndex(
                    source, 0,
                    [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 6,
                    ] as CFDictionary))
            let turned = try #require(PictureTurn.turned(image, orientation: UInt8(orientation)))
            #expect((turned.width, turned.height) == (byImageIO.width, byImageIO.height), "orientation \(orientation)")
            #expect(try cornerColors(turned) == cornerColors(byImageIO), "orientation \(orientation)")
        }
        #expect(PictureTurn.turned(image, orientation: 0) == nil && PictureTurn.turned(image, orientation: 9) == nil)
    }

    // A turn is taken in once: set again to the same, it says nothing changed; nil forgets it.
    @Test func aTurnIsKeptByPathAndSaysWhenItChanges() {
        let turns = SidecarTurns()
        #expect(turns.turn(ofPath: "/f/IMG_1.ARW") == nil)
        #expect(turns.set(6, forPath: "/f/IMG_1.ARW"))
        #expect(!turns.set(6, forPath: "/f/IMG_1.ARW"))
        #expect(turns.turn(ofPath: "/f/IMG_1.ARW") == 6)
        #expect(turns.set(8, forPath: "/f/IMG_1.ARW") && turns.turn(ofPath: "/f/IMG_1.ARW") == 8)
        #expect(turns.set(nil, forPath: "/f/IMG_1.ARW") && turns.turn(ofPath: "/f/IMG_1.ARW") == nil)
        #expect(!turns.set(0, forPath: "/f/IMG_2.ARW") && turns.turn(ofPath: "/f/IMG_2.ARW") == nil)
    }
}
