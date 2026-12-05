import Foundation
import Testing

@testable import FTFoundation

/// Which face ⇧Z takes in each picture walked (the owner, 2026-12-05): its own face at the walk's step, round its own
/// faces, whatever face the guide is on; none for a picture with none, which goes to the guide's spot.
struct FaceWalkTests {
    private func face(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat = 0.1) -> PictureFace {
        PictureFace(box: CGRect(x: x, y: y, width: width, height: width * 1.2))
    }

    // The owner's group shots: a guide with one face, the others with two, three and none. Every picture with more
    // than one face moves on at every step, round its own, though the guide stays on its one; the one with none never
    // takes one.
    @Test func everyPictureGoesRoundItsOwnFaces() {
        let guide = [face(0.45, 0.2)]
        let two = [face(0.2, 0.3), face(0.6, 0.3)]
        let three = [face(0.1, 0.4), face(0.44, 0.21), face(0.7, 0.4)]
        let shown = (0..<4).map { step in
            (
                PictureFaces.face(at: step, among: guide), PictureFaces.face(at: step, among: two),
                PictureFaces.face(at: step, among: three), PictureFaces.face(at: step, among: [])
            )
        }
        #expect(shown.allSatisfy { $0.0 == guide[0] && $0.3 == nil })
        #expect(shown.map(\.1) == [two[0], two[1], two[0], two[1]])
        #expect(shown.map(\.2) == [three[0], three[1], three[2], three[0]])
    }

    // Back from the start: the last face of each picture, then the one before it.
    @Test func backGoesRoundFromTheLast() {
        let three = [face(0.1, 0.4), face(0.4, 0.4), face(0.7, 0.4)]
        #expect(PictureFaces.face(at: -1, among: three) == three[2])
        #expect(PictureFaces.face(at: -2, among: three) == three[1])
        #expect(PictureFaces.face(at: -4, among: three) == three[2])
    }
}
