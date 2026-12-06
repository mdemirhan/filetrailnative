import CoreGraphics
import FTFoundation
import Testing

/// A pointer's places: a box with a hole in it.
struct PointerRectsTests {
    // The bands above, below and beside a hole cover the box but the hole; a hole that misses leaves the box whole, one
    // that covers it leaves nothing, and none leaves it as it is.
    @Test func aHoleIsLeftOutOfTheBox() {
        let box = CGRect(x: 0, y: 0, width: 100, height: 80)
        let bands = PointerRects.rects(box, without: CGRect(x: 70, y: 10, width: 20, height: 20))
        #expect(
            bands == [
                CGRect(x: 0, y: 0, width: 100, height: 10), CGRect(x: 0, y: 30, width: 100, height: 50),
                CGRect(x: 0, y: 10, width: 70, height: 20), CGRect(x: 90, y: 10, width: 10, height: 20),
            ])
        let covered = bands.reduce(CGFloat(0)) { $0 + $1.width * $1.height }
        #expect(covered == CGFloat(100 * 80 - 20 * 20), "\(covered)")
        // At the corner, past the box's edge: only what is inside is cut.
        #expect(
            PointerRects.rects(box, without: CGRect(x: 90, y: -5, width: 20, height: 15))
                == [CGRect(x: 0, y: 10, width: 100, height: 70), CGRect(x: 0, y: 0, width: 90, height: 10)])
        #expect(PointerRects.rects(box, without: CGRect(x: 200, y: 0, width: 5, height: 5)) == [box])
        #expect(PointerRects.rects(box, without: box.insetBy(dx: -1, dy: -1)).isEmpty)
        #expect(PointerRects.rects(box, without: nil) == [box])
        #expect(PointerRects.rects(.zero, without: nil).isEmpty)
    }
}
