import Foundation
import Testing

@testable import FTFoundation

struct SeveralLayoutTests {
    private let wide = 3.0 / 2
    private let tall = 2.0 / 3
    /// The room the plan measured in: a pane's stage of 995 × 670 points, gaps of 8, captions of 22 below.
    private let room = CGSize(width: 995, height: 670)

    private func laid(_ aspects: [Double?], in room: CGSize? = nil) -> (places: [SeveralLayout.Place], rows: [Int]) {
        SeveralLayout.places(aspects: aspects, in: room ?? self.room, gap: 8, captionBelow: 22)
    }

    private func covered(_ places: [SeveralLayout.Place]) -> CGFloat {
        places.reduce(0) { $0 + $1.picture.width * $1.picture.height } / (room.width * room.height)
    }

    // A burst of six wide pictures is 3 × 2 in a wide pane and 2 × 3 in a tall one (one of two panes); pictures of one
    // shape come out as an even grid.
    @Test func sixWidePicturesAreThreeByTwoWideAndTwoByThreeTall() {
        let six = [Double?](repeating: wide, count: 6)
        #expect(SeveralLayout.places(aspects: six, in: CGSize(width: 1600, height: 900)).rows == [3, 3])
        #expect(SeveralLayout.places(aspects: six, in: CGSize(width: 800, height: 1000)).rows == [2, 2, 2])
        let places = laid(six).places
        #expect(Set(places.map { Int($0.picture.width.rounded()) }).count == 1, "every picture alike")
    }

    // "And N more…" last never has a row to itself, where it would take a row's room for a few words: eleven
    // portraits and it, in a wide pane, end with it beside the last of them.
    @Test func moreLastJoinsARow() {
        let items = [SeveralLayout.Item](repeating: .picture(aspect: 0.75), count: 11) + [.picture(aspect: 0.75)]
        let room = CGSize(width: 1640, height: 1000)
        let free = SeveralLayout.places(items: items, in: room, gap: 8, captionBelow: 22)
        let joined = SeveralLayout.places(items: items, in: room, gap: 8, captionBelow: 22, lastJoinsARow: true)
        #expect(joined.rows.last.map { $0 > 1 } == true, "\(joined.rows)")
        #expect(joined.rows.reduce(0, +) == 12 && joined.places.count == 12)
        // Unasked, the layout is free to put it anywhere.
        #expect(free.rows.reduce(0, +) == 12)
        // One item alone is laid out all the same.
        #expect(SeveralLayout.places(items: [.picture(aspect: 1)], in: room, lastJoinsARow: true).rows == [1])
    }

    // Two pictures side by side in a wide pane, one above the other in a tall one; two portraits side by side in a
    // square pane.
    @Test func twoPicturesFollowThePanesShape() {
        #expect(SeveralLayout.places(aspects: [wide, wide], in: CGSize(width: 1600, height: 600)).rows == [2])
        #expect(SeveralLayout.places(aspects: [wide, wide], in: CGSize(width: 600, height: 1200)).rows == [1, 1])
        #expect(SeveralLayout.places(aspects: [tall, tall], in: CGSize(width: 900, height: 900)).rows == [2])
    }

    // The owner's four (a portrait, a landscape and two portraits): rows of two and two, the landscape at the top right,
    // covering half the room, where rows all as tall as one another put the portrait alone on top and covered 39%.
    @Test func fourMixedAreTwoAndTwo() {
        let (places, rows) = laid([tall, wide, tall, tall])
        #expect(rows == [2, 2])
        #expect(places[1].picture.minY < places[2].picture.minY && places[1].picture.minX > places[0].picture.minX)
        #expect(covered(places) > 0.49)
    }

    // The owner's five: two and three, each picture as wide as its shape, covering 72% of the room (61% before).
    @Test func fiveMixedCoverMore() {
        let (places, rows) = laid([tall, wide, tall, tall, 1.52])
        #expect(rows == [2, 3])
        #expect(covered(places) > 0.70)
    }

    // A landscape, a portrait and a landscape: one above two, the smallest picture larger than in one row.
    @Test func threeMixedAreOneAboveTwo() {
        let (places, rows) = laid([wide, tall, wide])
        #expect(rows == [1, 2])
        #expect(covered(places) > 0.55)
    }

    // Twelve of mixed shapes fill the room far more than equal places did (84% against 63%).
    @Test func twelveMixedFillTheRoom() {
        let shapes: [Double?] = [wide, wide, tall, wide, tall, tall, wide, wide, wide, tall, wide, wide]
        let (places, rows) = laid(shapes)
        #expect(rows == [4, 4, 4])
        #expect(covered(places) > 0.80)
    }

    // In each row with no room to spare across, the smallest picture is as large as every other row's smallest: the
    // rows share the height so that none is left with a picture smaller than it needs to be.
    @Test func rowsShareTheHeightByTheirSmallestPicture() {
        let (places, rows) = laid([wide, tall, wide, wide, tall])
        var start = 0
        var smallest: [CGFloat] = []
        for count in rows {
            let row = places[start..<(start + count)]
            let width = row.reduce(0) { $0 + $1.picture.width } + CGFloat(count - 1) * 8
            if width < room.width - 1 {
                smallest.append(row.map { $0.picture.width * $0.picture.height }.min() ?? 0)
            }
            start += count
        }
        if let first = smallest.first {
            #expect(smallest.allSatisfy { abs($0 - first) <= first * 0.01 }, "\(smallest)")
        }
    }

    // Every item is whole in the room, items don't meet, they read in their order, a picture keeps its shape, and a
    // caption below has its height under each.
    @Test func itemsFitTheRoomInTheirOrder() {
        for count in 1...SeveralLayout.most {
            for shapes in [
                [Double?](repeating: wide, count: count), (0..<count).map { $0 % 2 == 0 ? 0.7 : 1.6 },
                (0..<count).map { $0 % 3 == 0 ? 4.0 : 0.5 },
            ] {
                for size in [room, CGSize(width: 480, height: 900), CGSize(width: 1900, height: 400)] {
                    let (places, rows) = laid(shapes, in: size)
                    #expect(places.count == count && rows.reduce(0, +) == count)
                    let whole = CGRect(origin: .zero, size: size).insetBy(dx: -0.5, dy: -0.5)
                    for (index, place) in places.enumerated() {
                        #expect(whole.contains(place.cell))
                        #expect(place.cell.insetBy(dx: -0.5, dy: -0.5).contains(place.picture))
                        #expect(place.picture.maxY <= place.cell.maxY - 22 + 0.5)
                        let shape = Double(place.picture.width / place.picture.height)
                        #expect(abs(shape - (shapes[index] ?? 1)) < 0.01)
                        for other in places[(index + 1)...] {
                            #expect(!place.cell.insetBy(dx: 0.5, dy: 0.5).intersects(other.cell))
                            // Reading order: a later item is on a later row, or to the right on the same one.
                            #expect(
                                other.cell.minY > place.cell.maxY - 0.5
                                    || (abs(other.cell.minY - place.cell.minY) < 0.5
                                        && other.cell.minX > place.cell.minX)
                            )
                        }
                    }
                }
            }
        }
    }

    // An icon is drawn no larger than its side, on its row's line beside the pictures, and takes no more room: the
    // pictures have the rest.
    @Test func iconsStayAtTheirSideOnTheRowsLine() {
        let items: [SeveralLayout.Item] = [
            .picture(aspect: wide), .picture(aspect: tall), .picture(aspect: wide), .icon(side: 128),
            .icon(side: 128),
        ]
        let (places, rows) = SeveralLayout.places(items: items, in: room, gap: 8, captionBelow: 22)
        #expect(rows.reduce(0, +) == 5)
        for (item, place) in zip(items, places) where item == .icon(side: 128) {
            #expect(place.picture.width <= 128.5 && abs(place.picture.width - place.picture.height) < 0.5)
            // On the line: its foot where the pictures' feet are in its row.
            let row = zip(items, places).filter { abs($0.1.cell.minY - place.cell.minY) < 0.5 }
            for (other, neighbour) in row where other != item {
                #expect(abs(neighbour.picture.maxY - place.picture.maxY) < 0.5)
            }
        }
        // The pictures take more room than they would beside icons as large as a picture's place.
        let asPictures = SeveralLayout.places(
            items: items.map { $0 == .icon(side: 128) ? .picture(aspect: 1) : $0 }, in: room, gap: 8,
            captionBelow: 22
        ).places
        let pictures = { (places: [SeveralLayout.Place]) in
            places.prefix(3).reduce(CGFloat(0)) { $0 + $1.picture.width * $1.picture.height }
        }
        #expect(pictures(places) > pictures(asPictures))
    }

    // Icons alone are at their side in a row; more than a row's width holds go to more rows; a room too small for them
    // makes them smaller together, never past its edges.
    @Test func iconsAloneAreAtTheirSide() {
        let five = [SeveralLayout.Item](repeating: .icon(side: 128), count: 5)
        let (places, rows) = SeveralLayout.places(items: five, in: room, gap: 8, captionBelow: 22)
        #expect(rows == [5])
        #expect(places.allSatisfy { abs($0.picture.width - 128) < 0.5 })
        let twelve = [SeveralLayout.Item](repeating: .icon(side: 128), count: 12)
        let many = SeveralLayout.places(items: twelve, in: room, gap: 8, captionBelow: 22)
        #expect(many.rows.count == 2 && many.places.allSatisfy { abs($0.picture.width - 128) < 0.5 })
        let small = CGSize(width: 300, height: 200)
        let squeezed = SeveralLayout.places(items: twelve, in: small, gap: 8, captionBelow: 22).places
        #expect(squeezed.count == 12)
        let whole = CGRect(origin: .zero, size: small).insetBy(dx: -0.5, dy: -0.5)
        #expect(squeezed.allSatisfy { whole.contains($0.cell) && $0.picture.width < 128 })
    }

    // Nothing to lay out, or no room, lays out nothing; a shape that is none is taken as square.
    @Test func nothingOrNoRoomLaysOutNothing() {
        #expect(SeveralLayout.places(aspects: [], in: CGSize(width: 100, height: 100)).places.isEmpty)
        #expect(SeveralLayout.places(aspects: [1], in: .zero).places.isEmpty)
        let odd = SeveralLayout.places(aspects: [nil, 0, .infinity], in: CGSize(width: 900, height: 300)).places
        #expect(odd.count == 3 && odd.allSatisfy { abs($0.picture.width - $0.picture.height) < 0.5 })
        // A room shorter than the captions has no room for pictures.
        #expect(
            SeveralLayout.places(aspects: [wide], in: CGSize(width: 400, height: 10), captionBelow: 22).places.isEmpty)
    }

    @Test func theWaysOfPuttingItemsInRowsAreAllTried() {
        #expect(SeveralLayout.compositions(of: 3) == [[3], [1, 2], [2, 1], [1, 1, 1]])
        #expect(SeveralLayout.compositions(of: 6).count == 32)
        #expect(SeveralLayout.compositions(of: 12).count == 2048)
    }
}
