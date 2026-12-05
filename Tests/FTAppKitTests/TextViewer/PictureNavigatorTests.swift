// The navigator over a zoomed picture, in a window never shown: its overview's shape, the mark of the part on screen
// from the zoom, the place and the turn, and a place in the overview back to a place of the picture, at its edges too
import AppKit
import FTFoundation
import Testing

@testable import FTAppKit

@MainActor
@Suite struct PictureNavigatorTests {
    private typealias Geometry = PictureNavigatorGeometry

    private func near(_ a: CGRect, _ b: CGRect, _ tolerance: CGFloat = 0.002) -> Bool {
        abs(a.minX - b.minX) < tolerance && abs(a.minY - b.minY) < tolerance && abs(a.width - b.width) < tolerance
            && abs(a.height - b.height) < tolerance
    }

    private func near(_ a: CGPoint, _ b: CGPoint, _ tolerance: CGFloat = 0.5) -> Bool {
        abs(a.x - b.x) < tolerance && abs(a.y - b.y) < tolerance
    }

    // The overview has the picture's shape as it shows, its longest side 176 points, less in a small pane, and none in
    // a pane too small for one.
    @Test func theOverviewHasThePicturesShapeAndRoom() {
        #expect(
            Geometry.overviewSize(shown: CGSize(width: 6000, height: 4000), room: CGSize(width: 1400, height: 900))
                == CGSize(width: 176, height: 117))
        #expect(
            Geometry.overviewSize(shown: CGSize(width: 4000, height: 6000), room: CGSize(width: 1400, height: 900))
                == CGSize(width: 117, height: 176))
        // A pane 400 points high: the overview a third of it at most.
        #expect(
            Geometry.overviewSize(shown: CGSize(width: 3000, height: 3000), room: CGSize(width: 900, height: 400))
                == CGSize(width: 120, height: 120))
        #expect(
            Geometry.overviewSize(shown: CGSize(width: 3000, height: 2000), room: CGSize(width: 900, height: 250))
                == nil)
        #expect(Geometry.overviewSize(shown: .zero, room: CGSize(width: 1400, height: 900)) == nil)
        // The panel has the room around it.
        #expect(
            PictureNavigatorView.panelSize(
                shown: CGSize(width: 6000, height: 4000), room: CGSize(width: 1400, height: 900))
                == CGSize(width: 188, height: 129))
    }

    // The mark is the part on screen as a share of the picture; where the pane is larger than the picture one way it
    // spans the picture that way.
    @Test func theMarkIsThePartOnScreen() {
        let canvas = CGSize(width: 4000, height: 2000)
        #expect(
            near(
                Geometry.share(visible: CGRect(x: 1000, y: 500, width: 1000, height: 500), canvas: canvas),
                CGRect(x: 0.25, y: 0.25, width: 0.25, height: 0.25)))
        // Taller than the picture: centred, the whole height.
        #expect(
            near(
                Geometry.share(visible: CGRect(x: 2000, y: -500, width: 1000, height: 3000), canvas: canvas),
                CGRect(x: 0.5, y: 0, width: 0.25, height: 1)))
        #expect(Geometry.share(visible: CGRect(x: 0, y: 0, width: 10, height: 10), canvas: .zero) == .zero)
        #expect(
            Geometry.mark(share: CGRect(x: 0.25, y: 0.5, width: 0.5, height: 0.25), in: CGSize(width: 176, height: 88))
                == CGRect(x: 44, y: 44, width: 88, height: 22))
    }

    // Pictures shown together share one longest side: 30% of the smallest place's shorter side, at least 56 and at
    // most 120 points; none where the smallest place can't hold 56 in 45% of its shorter side. Each overview keeps
    // its picture's shape at that side.
    @Test func picturesShownTogetherShareOneSize() {
        #expect(Geometry.sharedLongest(smallestSide: 300) == 90)
        #expect(Geometry.sharedLongest(smallestSide: 1000) == 120)
        #expect(Geometry.sharedLongest(smallestSide: 150) == 56, "30% would be 45: the shortest")
        #expect(Geometry.sharedLongest(smallestSide: 120) == nil, "56 is more than 45% of 120")
        #expect(Geometry.sharedLongest(smallestSide: 0) == nil)
        #expect(
            Geometry.overviewSize(shown: CGSize(width: 6000, height: 4000), longest: 90)
                == CGSize(width: 90, height: 60))
        #expect(
            Geometry.overviewSize(shown: CGSize(width: 4000, height: 6000), longest: 90)
                == CGSize(width: 60, height: 90))
    }

    // A place in the overview gives the place of the picture to show, held where the mark was taken, and never past
    // the picture's edges.
    @Test func aPlaceInTheOverviewMovesThePictureThereWithinItsEdges() {
        let size = CGSize(width: 160, height: 80)
        // A click beside the mark brings its middle there.
        #expect(near(Geometry.middle(pointer: CGPoint(x: 40, y: 20), grab: .zero, in: size), CGPoint(x: 0.25, y: 0.25)))
        // Held 10 points right of its middle: the middle stays 10 points left of the pointer.
        #expect(
            near(
                Geometry.middle(pointer: CGPoint(x: 90, y: 40), grab: CGPoint(x: 10, y: 0), in: size),
                CGPoint(x: 0.5, y: 0.5)))
        let canvas = CGSize(width: 4000, height: 2000)
        let visible = CGSize(width: 1000, height: 500)
        #expect(
            near(
                Geometry.origin(middle: CGPoint(x: 0.5, y: 0.5), canvas: canvas, visible: visible),
                CGPoint(x: 1500, y: 750)))
        // Past the edges: held at them.
        #expect(
            near(
                Geometry.origin(middle: CGPoint(x: -1, y: 2), canvas: canvas, visible: visible), CGPoint(x: 0, y: 1500))
        )
        #expect(
            near(
                Geometry.origin(middle: CGPoint(x: 0.99, y: 0.01), canvas: canvas, visible: visible),
                CGPoint(x: 3000, y: 0)))
        // A pane taller than the picture keeps it in the middle that way.
        #expect(
            near(
                Geometry.origin(
                    middle: CGPoint(x: 0.1, y: 0.9), canvas: canvas, visible: CGSize(width: 1000, height: 3000)),
                CGPoint(x: 0, y: -500)))
    }

    /// A picture `width` by `height`, its top half `top` and its bottom half `bottom` (upright), as sRGB.
    private func picture(width: Int, height: Int, top: CGColor, bottom: CGColor) throws -> CGImage {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        // A context's places run up from its foot.
        context.setFillColor(bottom)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height / 2))
        context.setFillColor(top)
        context.fill(CGRect(x: 0, y: height / 2, width: width, height: height / 2))
        return try #require(context.makeImage())
    }

    /// A panel in a window never shown, `width` by `height` points, its picture shown at `scale`.
    private func panel(width: CGFloat, height: CGFloat, image: CGImage, pixels: CGSize, scale: CGFloat) -> (
        PicturePanel, NSWindow
    ) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height), styleMask: [.borderless],
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let panel = PicturePanel(frame: NSRect(x: 0, y: 0, width: width, height: height))
        panel.wantsLayer = true
        // Scrollers over the picture, whatever the Mac's setting, so the pane's size is what shows.
        panel.imageView.scrollerStyle = .overlay
        window.contentView = panel
        panel.imageView.show(DecodedPicture(image: image, isHDR: false), pixelSize: pixels, kept: .none, scale: scale)
        panel.layoutSubtreeIfNeeded()
        return (panel, window)
    }

    /// Shows the navigator for what the panel's picture shows now, as the picture's slot does.
    private func follow(_ panel: PicturePanel, _ image: CGImage) {
        let view = panel.imageView
        panel.showNavigator(image, shown: view.shownSize, rotation: view.rotation, share: view.visibleShare)
        panel.layoutSubtreeIfNeeded()
    }

    // The mark follows the zoom, the place and the turn, and the overview shows the picture drawn, turned; a place
    // taken in the overview moves the picture there, held at its edges.
    @Test func theMarkFollowsTheZoomThePlaceAndTheTurn() throws {
        let blue = CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)
        let yellow = CGColor(srgbRed: 1, green: 1, blue: 0, alpha: 1)
        let image = try picture(width: 400, height: 200, top: blue, bottom: yellow)
        let (panel, window) = panel(
            width: 800, height: 600, image: image, pixels: CGSize(width: 4000, height: 2000), scale: 1)
        defer { window.close() }
        let view = panel.imageView
        #expect(view.isLargerThanPane)
        // At 100%, the middle: the pane's 800 by 600 of 4000 by 2000.
        view.show(place: (1, CGPoint(x: 0.5, y: 0.5)))
        follow(panel, image)
        let navigator = panel.navigator
        #expect(!navigator.isHidden && navigator.image === image)
        #expect(navigator.frame.origin == CGPoint(x: 12, y: 12))
        #expect(navigator.overviewSize == CGSize(width: 176, height: 88))
        #expect(near(view.visibleShare, CGRect(x: 0.4, y: 0.35, width: 0.2, height: 0.3)))
        let mark = navigator.markRect
        #expect(abs(mark.midX - 88) < 1 && abs(mark.midY - 44) < 1 && abs(mark.width - 35.2) < 1, "\(mark)")

        // At 200%, the top left: the mark at the overview's top left, half as large.
        view.show(place: (2, CGPoint(x: 0, y: 0)))
        follow(panel, image)
        #expect(near(view.visibleShare, CGRect(x: 0, y: 0, width: 0.1, height: 0.15)))
        #expect(navigator.markRect.origin == .zero, "\(navigator.markRect)")

        // A place taken in the overview: the picture's middle there, and past its edge, at the edge.
        view.move(middle: CGPoint(x: 0.75, y: 0.5))
        #expect(near(view.visibleShare, CGRect(x: 0.7, y: 0.425, width: 0.1, height: 0.15)))
        view.move(middle: CGPoint(x: 1.5, y: -1))
        #expect(near(view.visibleShare, CGRect(x: 0.9, y: 0, width: 0.1, height: 0.15)))

        // Turned a quarter right: the overview stands on its end, and the picture's top, blue, is at its right.
        view.rotation.turnRight()
        view.show(place: (1, CGPoint(x: 0.5, y: 0.5)))
        follow(panel, image)
        #expect(navigator.overviewSize == CGSize(width: 88, height: 176))
        #expect(view.shownSize == CGSize(width: 2000, height: 4000))
        #expect(near(view.visibleShare, CGRect(x: 0.3, y: 0.425, width: 0.4, height: 0.15)))
        CATransaction.flush()
        let drawn = try Drawn(navigator)
        let inset = Int(PictureNavigatorView.inset)
        // Both outside the mark, so dimmed to half.
        let right = drawn(inset + 80, inset + 88)
        let left = drawn(inset + 8, inset + 88)
        #expect(right.blue > 0.35 && right.red < 0.15 && right.green < 0.15, "right: \(right)")
        #expect(left.red > 0.35 && left.green > 0.35 && left.blue < 0.15, "left: \(left)")
    }

    // In Compare the navigator sits under the picture's caption; in a pane too small it has none.
    @Test func theNavigatorSitsUnderTheCaptionAndNotInASmallPane() throws {
        let grey = CGColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 1)
        let image = try picture(width: 300, height: 200, top: grey, bottom: grey)
        let (panel, window) = panel(
            width: 600, height: 500, image: image, pixels: CGSize(width: 3000, height: 2000), scale: 1)
        defer { window.close() }
        panel.caption.stringValue = "Select: a.jpg"
        panel.caption.isHidden = false
        panel.layoutSubtreeIfNeeded()
        follow(panel, image)
        #expect(panel.navigator.frame.minY == panel.caption.frame.maxY + 8)
        #expect(!panel.navigator.isHidden)

        window.setContentSize(NSSize(width: 600, height: 230))
        panel.frame = NSRect(x: 0, y: 0, width: 600, height: 230)
        panel.layoutSubtreeIfNeeded()
        follow(panel, image)
        #expect(panel.navigator.isHidden && panel.navigator.image == nil)
    }

    /// What a view draws, by its layers, as shares of full color; which end of a column is its top is left to the
    /// checks, which read the middle row.
    @MainActor
    final class Drawn {
        let context: CGContext
        let width: Int
        let height: Int

        init(_ view: NSView) throws {
            width = Int(view.bounds.width)
            height = Int(view.bounds.height)
            let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
            context = try #require(
                CGContext(
                    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            try #require(view.layer).render(in: context)
        }

        struct Color: CustomStringConvertible {
            var red: Double, green: Double, blue: Double
            var description: String { String(format: "(%.2f, %.2f, %.2f)", red, green, blue) }
        }

        func callAsFunction(_ x: Int, _ y: Int) -> Color {
            guard let data = context.data?.assumingMemoryBound(to: UInt8.self) else {
                return Color(red: 0, green: 0, blue: 0)
            }
            let offset = (y * width + x) * 4
            return Color(
                red: Double(data[offset]) / 255, green: Double(data[offset + 1]) / 255,
                blue: Double(data[offset + 2]) / 255)
        }
    }
}
