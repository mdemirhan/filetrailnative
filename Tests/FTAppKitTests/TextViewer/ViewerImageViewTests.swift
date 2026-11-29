// A picture the viewer draws, in a window never shown: the part made at its own pixels is drawn over the place of
// the picture it was made of, whatever the zoom, the place shown and the turn
import AppKit
import FTFoundation
import Testing

@testable import FTAppKit

@MainActor
@Suite struct ViewerImageViewTests {
    struct Color: Equatable, CustomStringConvertible {
        var red: Int, green: Int, blue: Int
        static let blue = Color(red: 0, green: 0, blue: 255)
        static let yellow = Color(red: 255, green: 255, blue: 0)
        static let red = Color(red: 255, green: 0, blue: 0)

        func near(_ other: Color) -> Bool {
            abs(red - other.red) < 40 && abs(green - other.green) < 40 && abs(blue - other.blue) < 40
        }

        var description: String { "(\(red), \(green), \(blue))" }
    }

    /// A picture `width` by `height`, its top half `top` and its bottom half `bottom` (upright).
    private func picture(width: Int, height: Int, top: Color, bottom: Color) throws -> CGImage {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        // A context's places run up from its foot.
        for (color, y) in [(bottom, 0), (top, height / 2)] {
            context.setFillColor(
                CGColor(
                    srgbRed: CGFloat(color.red) / 255, green: CGFloat(color.green) / 255,
                    blue: CGFloat(color.blue) / 255, alpha: 1))
            context.fill(CGRect(x: 0, y: y, width: width, height: height / 2))
        }
        return try #require(context.makeImage())
    }

    /// What a view draws, by its layers, kept with the memory it is read from.
    @MainActor
    final class Drawn {
        let context: CGContext
        let width: Int

        init(_ view: NSView) throws {
            width = Int(view.bounds.width)
            let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
            context = try #require(
                CGContext(
                    data: nil, width: width, height: Int(view.bounds.height), bitsPerComponent: 8,
                    bytesPerRow: width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            try #require(view.layer).render(in: context)
        }

        /// The color at `x` in row `row` of the memory, whose rows run from one end of the view to the other: which
        /// end is the top is left to the checks, which hold either way.
        func callAsFunction(_ x: Int, _ row: Int) -> Color {
            guard let data = context.data?.assumingMemoryBound(to: UInt8.self) else {
                return Color(red: 0, green: 0, blue: 0)
            }
            let offset = (row * width + x) * 4
            return Color(red: Int(data[offset]), green: Int(data[offset + 1]), blue: Int(data[offset + 2]))
        }
    }

    // The picture's top band made at its own pixels is drawn over the picture's top, not over its foot: scrolled to
    // the top, then to the foot, then the whole picture, the part made of the top stays over the top, and turned it
    // turns with the picture. Placed from the wrong end, a part made of one place showed over another, a band of the
    // picture shown twice, which no zoom or scroll took away.
    @Test func thePartMadeAtItsOwnPixelsIsDrawnWhereItWasMadeFrom() throws {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 300), styleMask: [.borderless], backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 300))
        container.wantsLayer = true
        window.contentView = container
        let view = ViewerImageView(frame: container.bounds)
        container.addSubview(view)
        let base = try picture(width: 200, height: 300, top: .blue, bottom: .yellow)
        view.show(
            DecodedPicture(image: base, isHDR: false), pixelSize: CGSize(width: 400, height: 600), kept: .none, scale: 1
        )
        container.layoutSubtreeIfNeeded()
        // The part: the top sixth of the picture, red, as if made at its own pixels.
        let part = try picture(width: 400, height: 100, top: .red, bottom: .red)
        view.setDetail(DecodedPicture(image: part, isHDR: false), rect: CGRect(x: 0, y: 0, width: 400, height: 100))
        func shown(scale: CGFloat, middle: CGFloat) throws -> Drawn {
            view.show(place: (scale, CGPoint(x: 0.5, y: middle)))
            container.layoutSubtreeIfNeeded()
            CATransaction.flush()
            return try Drawn(view)
        }
        // At 100% the picture is 400 by 600 points in a pane of 200 by 300. Scrolled to its top: the part at the end
        // of the pane that is the picture's top, blue at the other.
        let top = try shown(scale: 1, middle: 0)
        let ends = [top(100, 25), top(100, 275)]
        #expect(ends.filter { $0.near(.red) }.count == 1 && ends.contains { $0.near(.blue) }, "top: \(ends)")
        // Scrolled to its foot: yellow only, the part nowhere.
        let foot = try shown(scale: 1, middle: 1)
        for row in [25, 150, 275] { #expect(foot(100, row).near(.yellow), "foot \(row): \(foot(100, row))") }
        // At half size, all of it: the part beside blue, yellow at the other end.
        let whole = try shown(scale: 0.5, middle: 0.5)
        let (red, blue, yellow) = whole(100, 25).near(.red) ? (25, 100, 275) : (275, 200, 25)
        #expect(whole(100, red).near(.red), "whole: \(whole(100, red))")
        #expect(whole(100, blue).near(.blue), "whole: \(whole(100, blue))")
        #expect(whole(100, yellow).near(.yellow), "whole: \(whole(100, yellow))")
        // Turned a quarter right and fitted, the picture's top is on the right: the part is drawn there.
        view.rotation.turnRight()
        view.fitToPane()
        container.layoutSubtreeIfNeeded()
        CATransaction.flush()
        let turned = try Drawn(view)
        #expect(turned(175, 150).near(.red), "turned: \(turned(175, 150))")
        #expect(turned(30, 150).near(.yellow), "turned: \(turned(30, 150))")
    }
}
