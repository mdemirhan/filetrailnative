// Pictures moved together and one on its own: each picture's place through a linked move, an ⌥-move and a zoom
import Foundation
import Testing

@testable import FTFoundation

struct PictureLinksTests {
    private func near(_ point: CGPoint, _ x: CGFloat, _ y: CGFloat) -> Bool {
        abs(point.x - x) < 1e-9 && abs(point.y - y) < 1e-9
    }

    // Linked, each shows the same part of itself.
    @Test func linkedPicturesShowTheSamePart() {
        let links = PictureLinks(count: 2)
        #expect(!links.isUnlinked)
        #expect(near(links.middle(of: 1, whenMoved: 0, to: CGPoint(x: 0.3, y: 0.6)), 0.3, 0.6))
        #expect(near(links.middle(of: 0, whenMoved: 1, to: CGPoint(x: 0.7, y: 0.2)), 0.7, 0.2))
    }

    // One moved on its own keeps the difference as they move together, either one moving; linked again, none.
    @Test func oneMovedAloneKeepsTheDifference() {
        var links = PictureLinks(count: 2)
        links.movedAlone(1, to: CGPoint(x: 0.55, y: 0.48), beside: 0, at: CGPoint(x: 0.5, y: 0.5))
        #expect(links.isUnlinked)
        #expect(near(links.middle(of: 1, whenMoved: 0, to: CGPoint(x: 0.3, y: 0.3)), 0.35, 0.28))
        #expect(near(links.middle(of: 0, whenMoved: 1, to: CGPoint(x: 0.35, y: 0.28)), 0.3, 0.3))
        // Moved alone again: the difference from the other where it is now.
        links.movedAlone(1, to: CGPoint(x: 0.4, y: 0.28), beside: 0, at: CGPoint(x: 0.3, y: 0.3))
        #expect(near(links.middle(of: 1, whenMoved: 0, to: CGPoint(x: 0.3, y: 0.3)), 0.4, 0.28))
        // The other moved alone in turn: its difference is taken from the first where it is.
        links.movedAlone(0, to: CGPoint(x: 0.32, y: 0.3), beside: 1, at: CGPoint(x: 0.4, y: 0.28))
        #expect(near(links.middle(of: 1, whenMoved: 0, to: CGPoint(x: 0.32, y: 0.3)), 0.4, 0.28))
        // A zoom (Z, fit, another candidate, ⌥Z) links them again.
        links.relink()
        #expect(!links.isUnlinked)
        #expect(near(links.middle(of: 1, whenMoved: 0, to: CGPoint(x: 0.3, y: 0.3)), 0.3, 0.3))
    }

    // Survey's pictures: each keeps its own difference, and one taken out takes its own with it.
    @Test func manyPicturesEachKeepTheirOwn() {
        var links = PictureLinks(count: 3)
        links.movedAlone(2, to: CGPoint(x: 0.6, y: 0.5), beside: 0, at: CGPoint(x: 0.5, y: 0.5))
        #expect(near(links.middle(of: 2, whenMoved: 0, to: CGPoint(x: 0.2, y: 0.2)), 0.3, 0.2))
        #expect(near(links.middle(of: 1, whenMoved: 2, to: CGPoint(x: 0.3, y: 0.2)), 0.2, 0.2))
        links.remove(at: 1)
        #expect(links.offsets.count == 2)
        #expect(near(links.middle(of: 1, whenMoved: 0, to: CGPoint(x: 0.2, y: 0.2)), 0.3, 0.2))
        // Out of range: the middle as moved.
        #expect(near(links.middle(of: 5, whenMoved: 0, to: CGPoint(x: 0.2, y: 0.2)), 0.2, 0.2))
        // The one left behind taken out: the two left have the same offset, and move as linked.
        #expect(links.isUnlinked)
        links.remove(at: 0)
        #expect(!links.isUnlinked)
    }
}
