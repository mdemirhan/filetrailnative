import CoreGraphics
import FTFoundation
import Testing

/// Select Area's area: drawn, moved and resized in the picture's pixels, its handles, and where its size shows.
struct PictureAreaGeometryTests {
    private let picture = CGSize(width: 4000, height: 3000)

    // A drag draws the box between its ends, either way round, out to whole pixels and inside the picture; one that
    // holds less than a pixel inside it draws none.
    @Test func aDragDrawsWholePixelsInsideThePicture() {
        let rect = PictureAreaGeometry.drawn(
            from: CGPoint(x: 100.4, y: 200.6), to: CGPoint(x: 300.2, y: 400.1), in: picture)
        #expect(rect == CGRect(x: 100, y: 200, width: 201, height: 201))
        #expect(
            PictureAreaGeometry.drawn(from: CGPoint(x: 300.2, y: 400.1), to: CGPoint(x: 100.4, y: 200.6), in: picture)
                == rect)
        // Past the picture's edges: held at them.
        #expect(
            PictureAreaGeometry.drawn(from: CGPoint(x: -50, y: -20), to: CGPoint(x: 4500, y: 100), in: picture)
                == CGRect(x: 0, y: 0, width: 4000, height: 100))
        // A pixel at least each way; none from a drag wholly outside, a line, or a picture of no size.
        #expect(
            PictureAreaGeometry.drawn(from: CGPoint(x: 10.2, y: 10.2), to: CGPoint(x: 10.4, y: 10.4), in: picture)
                == CGRect(x: 10, y: 10, width: 1, height: 1))
        #expect(PictureAreaGeometry.drawn(from: CGPoint(x: -50, y: 5), to: CGPoint(x: -10, y: 50), in: picture) == nil)
        #expect(PictureAreaGeometry.drawn(from: CGPoint(x: 10, y: 5), to: CGPoint(x: 10, y: 50), in: picture) == nil)
        #expect(PictureAreaGeometry.drawn(from: .zero, to: CGPoint(x: 5, y: 5), in: .zero) == nil)
    }

    // A move goes by whole pixels and stops at the picture's edges, the area's size kept.
    @Test func aMoveIsHeldInsideThePicture() {
        let rect = CGRect(x: 100, y: 100, width: 500, height: 400)
        #expect(
            PictureAreaGeometry.moved(rect, by: CGSize(width: 10.6, height: -20.2), in: picture)
                == CGRect(x: 111, y: 80, width: 500, height: 400))
        #expect(
            PictureAreaGeometry.moved(rect, by: CGSize(width: -1000, height: 9000), in: picture)
                == CGRect(x: 0, y: 2600, width: 500, height: 400))
        let whole = CGRect(origin: .zero, size: picture)
        #expect(PictureAreaGeometry.moved(whole, by: CGSize(width: 50, height: 50), in: picture) == whole)
    }

    // A handle moves its edges to the pointer; dragged past the edge across from it, the area turns over and the
    // handle with it, a pixel always kept; the picture's edges hold it.
    @Test func aHandleResizesAndTurnsOverPastTheEdgeAcross() {
        let rect = CGRect(x: 100, y: 100, width: 500, height: 400)
        let corner = PictureAreaGeometry.resized(rect, by: .bottomRight, to: CGPoint(x: 900.4, y: 700.6), in: picture)
        #expect(corner.rect == CGRect(x: 100, y: 100, width: 800, height: 601) && corner.handle == .bottomRight)
        let edge = PictureAreaGeometry.resized(rect, by: .left, to: CGPoint(x: 50, y: 2000), in: picture)
        #expect(edge.rect == CGRect(x: 50, y: 100, width: 550, height: 400) && edge.handle == .left)
        // Past the right edge: the left edge becomes the right one.
        let over = PictureAreaGeometry.resized(rect, by: .left, to: CGPoint(x: 800, y: 0), in: picture)
        #expect(over.rect == CGRect(x: 600, y: 100, width: 200, height: 400) && over.handle == .right)
        // A corner past both edges across: the other corner.
        let both = PictureAreaGeometry.resized(rect, by: .topLeft, to: CGPoint(x: 700, y: 600), in: picture)
        #expect(both.rect == CGRect(x: 600, y: 500, width: 100, height: 100) && both.handle == .bottomRight)
        // Onto the edge across: a pixel kept.
        let thin = PictureAreaGeometry.resized(rect, by: .right, to: CGPoint(x: 100, y: 0), in: picture)
        #expect(thin.rect.width == 1 && thin.rect.minX >= 0)
        // Past the picture's edge: held there.
        let held = PictureAreaGeometry.resized(rect, by: .bottomRight, to: CGPoint(x: 9000, y: -40), in: picture)
        #expect(held.rect == CGRect(x: 100, y: 0, width: 3900, height: 100) && held.handle == .topRight)
    }

    // The corners always have handles; the middles of the edges only on an area long enough for them to stand apart.
    // A press finds the nearest handle within reach, a corner before an edge's middle.
    @Test func handlesAreFoundNearThePointer() {
        let large = CGRect(x: 0, y: 0, width: 200, height: 100)
        #expect(PictureAreaGeometry.handles(on: large).count == 8)
        let narrow = CGRect(x: 0, y: 0, width: 20, height: 100)
        #expect(
            Set(PictureAreaGeometry.handles(on: narrow)) == [
                .topLeft, .topRight, .bottomRight, .bottomLeft, .left, .right,
            ])
        #expect(PictureAreaGeometry.handle(at: CGPoint(x: 198, y: 99), on: large) == .bottomRight)
        #expect(PictureAreaGeometry.handle(at: CGPoint(x: 100, y: 3), on: large) == .top)
        #expect(PictureAreaGeometry.handle(at: CGPoint(x: 100, y: 50), on: large) == nil)
        #expect(PictureAreaGeometry.handle(at: CGPoint(x: 210, y: 50), on: large) == nil)
        // On a tiny area every handle is near: the corner wins.
        let tiny = CGRect(x: 0, y: 0, width: 4, height: 4)
        #expect(PictureAreaGeometry.handle(at: CGPoint(x: 2, y: 2), on: tiny)?.isCorner == true)
        #expect(PictureAreaHandle.topLeft.point(on: large) == .zero)
        #expect(PictureAreaHandle.bottom.point(on: large) == CGPoint(x: 100, y: 100))
    }

    // The size shows out from the corner being dragged, below and right of the bottom right corner at rest; where
    // that would be cut off by the view, inside the area; held in the view always.
    @Test func theSizeShowsBesideTheCornerAndStaysInView() {
        let label = CGSize(width: 100, height: 20)
        let view = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let area = CGRect(x: 200, y: 200, width: 300, height: 200)
        #expect(
            PictureAreaGeometry.labelOrigin(label: label, area: area, corner: nil, in: view, gap: 8)
                == CGPoint(x: 508, y: 408))
        #expect(
            PictureAreaGeometry.labelOrigin(label: label, area: area, corner: .topLeft, in: view, gap: 8)
                == CGPoint(x: 92, y: 172))
        // At the view's bottom right: inside the area, along the same corner.
        let corner = CGRect(x: 600, y: 500, width: 400, height: 300)
        #expect(
            PictureAreaGeometry.labelOrigin(label: label, area: corner, corner: nil, in: view, gap: 8)
                == CGPoint(x: 892, y: 772))
        // An area as large as the view: held inside it.
        let whole = PictureAreaGeometry.labelOrigin(label: label, area: view, corner: nil, in: view, gap: 8)
        #expect(view.insetBy(dx: 3, dy: 3).contains(CGRect(origin: whole, size: label)))
        #expect(PictureAreaGeometry.sizeText(CGSize(width: 3104, height: 2071)) == "3,104 × 2,071")
    }
}
