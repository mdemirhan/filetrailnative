// Zoom to Next Face: the faces' order, the walk through them, and where each picture of Compare is centered
import Foundation
import Testing

@testable import FTFoundation

struct PictureFacesTests {
    private func face(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, eyes: CGPoint? = nil) -> PictureFace {
        PictureFace(box: CGRect(x: x, y: y, width: width, height: width * 1.2), eyes: eyes)
    }

    // Left to right by their middles, whatever order they were found in.
    @Test func facesGoLeftToRight() {
        let found = [face(0.7, 0.2, 0.1), face(0.1, 0.4, 0.1), face(0.4, 0.3, 0.1)]
        #expect(PictureFaces.ordered(found).map(\.box.minX) == [0.1, 0.4, 0.7])
    }

    // One above another, nearer across than half the wider one's width: the largest first, then on to the right.
    @Test func aLargerFaceAboveOrBelowAnotherComesFirst() {
        let small = face(0.42, 0.1, 0.08)
        let large = face(0.40, 0.5, 0.14)
        let right = face(0.8, 0.3, 0.1)
        #expect(PictureFaces.ordered([small, right, large]) == [large, small, right])
        // Apart by more than half the wider one's width: left to right, the size aside.
        let apart = face(0.6, 0.5, 0.2)
        #expect(PictureFaces.ordered([apart, small]) == [small, apart])
    }

    // From none to the first, or back to the last; on round from the last to the first and back; no face, none.
    @Test func theWalkGoesRound() {
        #expect(PictureFaces.step(from: nil, by: 1, count: 3) == 0)
        #expect(PictureFaces.step(from: nil, by: -1, count: 3) == 2)
        #expect(PictureFaces.step(from: 0, by: 1, count: 3) == 1)
        #expect(PictureFaces.step(from: 2, by: 1, count: 3) == 0)
        #expect(PictureFaces.step(from: 0, by: -1, count: 3) == 2)
        #expect(PictureFaces.step(from: 1, by: -1, count: 3) == 0)
        #expect(PictureFaces.step(from: 0, by: 1, count: 1) == 0)
        // A rank past the faces found (a candidate with fewer) starts again.
        #expect(PictureFaces.step(from: 4, by: 1, count: 3) == 0)
        #expect(PictureFaces.step(from: nil, by: 1, count: 0) == nil)
    }

    // A face is shown at the zoom the picture has; fitted, at the one last used for faces, else 100%.
    @Test func aFaceIsShownAtTheZoomChosen() {
        #expect(PictureFaces.scale(zoomed: 0.5, remembered: 2) == 0.5)
        #expect(PictureFaces.scale(zoomed: nil, remembered: 2) == 2)
        #expect(PictureFaces.scale(zoomed: nil, remembered: nil) == 1)
    }

    // Centered on the eyes where they were found, else the face's middle; in the picture as it shows, turned.
    @Test func aFaceIsCenteredOnItsEyesTurnedAsThePictureShows() {
        let withEyes = face(0.2, 0.2, 0.2, eyes: CGPoint(x: 0.3, y: 0.28))
        #expect(PictureFaces.middle(of: withEyes, turned: PictureRotation()) == CGPoint(x: 0.3, y: 0.28))
        let without = face(0.2, 0.2, 0.2)
        let middle = PictureFaces.middle(of: without, turned: PictureRotation())
        #expect(abs(middle.x - 0.3) < 1e-9 && abs(middle.y - 0.32) < 1e-9)
        // A quarter right: the top left goes to the top right.
        let right = PictureFaces.middle(of: withEyes, turned: PictureRotation(quarters: 1))
        #expect(abs(right.x - 0.72) < 1e-9 && abs(right.y - 0.3) < 1e-9)
        // Turned back, it is the face's point again.
        for quarters in 0..<4 {
            let rotation = PictureRotation(quarters: quarters)
            let back = rotation.upright(rotation.shown(withEyes.target))
            #expect(abs(back.x - 0.3) < 1e-9 && abs(back.y - 0.28) < 1e-9)
        }
    }

    // In Compare each picture is centered on its own face of the same rank: the subject that moved lines up, and the
    // difference is kept as they move together.
    @Test func compareCentersEachPictureOnItsOwnFace() {
        let select = PictureFaces.middle(of: face(0.3, 0.2, 0.1, eyes: CGPoint(x: 0.35, y: 0.25)), turned: .init())
        let candidate = PictureFaces.middle(of: face(0.36, 0.22, 0.1, eyes: CGPoint(x: 0.41, y: 0.27)), turned: .init())
        var links = PictureLinks(count: 2)
        links.placed([select, candidate])
        #expect(links.isUnlinked)
        let moved = links.middle(of: 1, whenMoved: 0, to: CGPoint(x: 0.45, y: 0.25))
        #expect(abs(moved.x - 0.51) < 1e-9 && abs(moved.y - 0.27) < 1e-9)
    }
}
