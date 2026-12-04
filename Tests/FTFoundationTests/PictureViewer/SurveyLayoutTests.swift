import Foundation
import Testing

@testable import FTFoundation

struct SurveyLayoutTests {
    private let wide = 3.0 / 2

    // A burst of six wide pictures is 3 × 2 in a wide pane and 2 × 3 in a tall one (one of two panes).
    @Test func sixWidePicturesAreThreeByTwoWideAndTwoByThreeTall() {
        let six = [Double?](repeating: wide, count: 6)
        #expect(SurveyLayout.places(aspects: six, in: CGSize(width: 1600, height: 900)).rows == [3, 3])
        #expect(SurveyLayout.places(aspects: six, in: CGSize(width: 800, height: 1000)).rows == [2, 2, 2])
    }

    // Two pictures side by side in a wide pane, one above the other in a tall one; two portraits side by side in a
    // square pane.
    @Test func twoPicturesFollowThePanesShape() {
        #expect(SurveyLayout.places(aspects: [wide, wide], in: CGSize(width: 1600, height: 600)).rows == [2])
        #expect(SurveyLayout.places(aspects: [wide, wide], in: CGSize(width: 600, height: 1200)).rows == [1, 1])
        #expect(SurveyLayout.places(aspects: [2.0 / 3, 2.0 / 3], in: CGSize(width: 900, height: 900)).rows == [2])
    }

    // Every picture is whole in its cell, cells don't meet, and the room holds them all; a caption below leaves its
    // height under each picture.
    @Test func picturesFitTheirCellsAndCellsTheRoom() {
        let room = CGSize(width: 1180, height: 760)
        for count in 2...6 {
            for shapes in [[Double?](repeating: wide, count: count), (0..<count).map { $0 % 2 == 0 ? 0.7 : 1.6 }] {
                let (places, rows) = SurveyLayout.places(aspects: shapes, in: room, gap: 8, captionBelow: 20)
                #expect(places.count == count && rows.reduce(0, +) == count)
                for (index, place) in places.enumerated() {
                    #expect(CGRect(origin: .zero, size: room).insetBy(dx: -0.5, dy: -0.5).contains(place.cell))
                    #expect(place.cell.insetBy(dx: -0.5, dy: -0.5).contains(place.picture))
                    #expect(place.picture.maxY <= place.cell.maxY - 20 + 0.5)
                    let shape = Double(place.picture.width / place.picture.height)
                    #expect(abs(shape - (shapes[index] ?? 1)) < 0.01)
                    for other in places[(index + 1)...] { #expect(!place.cell.intersects(other.cell)) }
                }
            }
        }
    }

    // Nothing to lay out, or no room, lays out nothing; a shape that is none is taken as square.
    @Test func nothingOrNoRoomLaysOutNothing() {
        #expect(SurveyLayout.places(aspects: [], in: CGSize(width: 100, height: 100)).places.isEmpty)
        #expect(SurveyLayout.places(aspects: [1], in: .zero).places.isEmpty)
        let odd = SurveyLayout.places(aspects: [nil, 0, .infinity], in: CGSize(width: 900, height: 300)).places
        #expect(odd.allSatisfy { abs($0.picture.width - $0.picture.height) < 0.5 })
    }

    @Test func theWaysOfPuttingPicturesInRowsAreAllTried() {
        #expect(SurveyLayout.compositions(of: 3) == [[3], [1, 2], [2, 1], [1, 1, 1]])
        #expect(SurveyLayout.compositions(of: 6).count == 32)
    }
}

struct SurveyStateTests {
    private let chosen = (1...9).map { "/s/\($0).jpg" }

    // The first six chosen show, the first active; the bar's count says how many were chosen.
    @Test func theFirstSixShowAndTheRestAreCounted() {
        let state = SurveyState(chosen: chosen)
        #expect(state.paths == Array(chosen.prefix(6)) && state.activePath == "/s/1.jpg")
        #expect(state.leftOut == 3 && state.chosenCount == 9)
    }

    // The arrows move the active picture, stopping at the ends; up and down go to the picture across in the next row.
    @Test func theArrowsMoveTheActivePicture() {
        var state = SurveyState(chosen: chosen)
        state.step(-1)
        #expect(state.active == 0)
        state.step(1)
        state.step(1)
        #expect(state.active == 2)
        state.stepRow(true, rows: [3, 3])
        #expect(state.active == 5)
        state.stepRow(true, rows: [3, 3])
        #expect(state.active == 5)
        state.activate(4)
        state.stepRow(false, rows: [3, 3])
        #expect(state.active == 1)
        // From the middle of a row of three to a row of two: the nearer place across.
        state.stepRow(true, rows: [3, 2])
        #expect(state.active == 3 || state.active == 4)
    }

    // Taking the active picture out makes the next active, or the one before at the end, down to none; one taken out
    // and put back (Undo of a Move to Trash) comes back to its place, active.
    @Test func takingOutAndPuttingBack() {
        var state = SurveyState(chosen: Array(chosen.prefix(4)))
        state.activate(1)
        #expect(state.takeOutActive() == "/s/2.jpg")
        #expect(state.paths == ["/s/1.jpg", "/s/3.jpg", "/s/4.jpg"] && state.activePath == "/s/3.jpg")
        state.activate(2)
        #expect(state.takeOutActive() == "/s/4.jpg")
        #expect(state.activePath == "/s/3.jpg")
        state.putBack("/s/2.jpg")
        #expect(state.paths == ["/s/1.jpg", "/s/2.jpg", "/s/3.jpg"] && state.activePath == "/s/2.jpg")
        // A file gone elsewhere goes too, the active one kept.
        state.takeOut("/s/1.jpg")
        #expect(state.paths == ["/s/2.jpg", "/s/3.jpg"] && state.activePath == "/s/2.jpg")
        state.takeOutActive()
        state.takeOutActive()
        #expect(state.paths.isEmpty && state.activePath == nil && state.takeOutActive() == nil)
        // Never put back what wasn't chosen.
        state.putBack("/elsewhere.jpg")
        #expect(state.paths.isEmpty)
    }
}
