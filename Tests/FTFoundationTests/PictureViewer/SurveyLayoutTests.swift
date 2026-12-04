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
