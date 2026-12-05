import Foundation
import Testing

@testable import FTFoundation

/// Which face ⇧Z takes in a picture shown with the guide (the owner, 2026-12-05): the face in the spot of the guide's,
/// else its own face at the walk's step, round its own faces, else none, the guide's spot.
struct FaceWalkTests {
    private func face(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat = 0.1) -> PictureFace {
        PictureFace(box: CGRect(x: x, y: y, width: width, height: width * 1.2))
    }

    // The owner's four: the guide with two faces walked left then right; a picture whose one face is elsewhere takes
    // it at every step; one whose face is in the guide's spot takes that; one with none takes nothing.
    @Test func everyPictureWithAFaceLandsOnOne() {
        let guideFaces = [face(0.2, 0.3), face(0.6, 0.3)]
        let manElsewhere = [face(0.8, 0.1)]
        let boyInTheMiddle = [face(0.21, 0.31)]
        for step in 0..<4 {
            let guide = guideFaces[PictureFaces.index(at: step, count: 2)!]
            #expect(PictureFaces.face(at: step, guideFace: guide, among: manElsewhere) == manElsewhere[0])
            #expect(PictureFaces.face(at: step, guideFace: guide, among: []) == nil)
        }
        // In the guide's spot at the first step: that face; at the second, the guide elsewhere: its own at the step.
        #expect(PictureFaces.face(at: 0, guideFace: guideFaces[0], among: boyInTheMiddle) == boyInTheMiddle[0])
        #expect(PictureFaces.face(at: 1, guideFace: guideFaces[1], among: boyInTheMiddle) == boyInTheMiddle[0])
    }

    // A burst where a face was missed in one frame: the same spot keeps the same person, where the counter alone would
    // have taken the next one; with no face in the spot, the picture's own at the step, round its faces.
    @Test func theSameSpotKeepsTheSamePersonThenTheStepTakesOver() {
        let three = [face(0.1, 0.4), face(0.4, 0.4), face(0.7, 0.4)]
        let leftMissed = [face(0.41, 0.41), face(0.71, 0.4)]
        #expect(PictureFaces.face(at: 1, guideFace: three[1], among: leftMissed) == leftMissed[0])
        #expect(PictureFaces.face(at: 2, guideFace: three[2], among: leftMissed) == leftMissed[1])
        // The left face, missed: the step, 0, round the two found.
        #expect(PictureFaces.face(at: 0, guideFace: three[0], among: leftMissed) == leftMissed[0])
        #expect(PictureFaces.face(at: 3, guideFace: three[0], among: leftMissed) == leftMissed[1])
        // A guide with no face: the step alone.
        #expect(PictureFaces.face(at: 1, guideFace: nil, among: three) == three[1])
        #expect(PictureFaces.face(at: -1, guideFace: nil, among: three) == three[2])
    }
}
