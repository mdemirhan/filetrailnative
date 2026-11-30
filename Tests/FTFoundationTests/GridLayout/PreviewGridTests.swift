// The Previews view's places: Grid's squares and Rows' rows filled to the pane's width, captions under and over,
// groups, the keys and drag-to-select
import FTTestSupport
import Testing

@testable import FTFoundation

struct PreviewGridTests {
    private func metrics(
        _ layout: PreviewsLayout, size: Double = 160, caption: PreviewCaption = .name,
        place: PreviewCaptionPlace = .under, header: Double = 40
    ) -> PreviewPlaces.Metrics {
        PreviewPlaces.Metrics(size: size, layout: layout, caption: caption, captionPlace: place, headerExtent: header)
    }

    private let padding = PreviewPlaces.paddingInline
    private let gap = PreviewPlaces.gap

    // MARK: Grid

    // A pane 1000 wide holds five places of 160 a row; the columns share the width, each place in the middle of its
    // own, and a row is the place and the caption under it.
    @Test func gridPlacesAreSquaresOfTheSizeInColumnsThatShareThePanesWidth() throws {
        let places = PreviewPlaces(metrics: metrics(.grid), width: 1000, aspects: Array(repeating: nil, count: 12))
        #expect(places.gridColumns == 5)
        #expect(places.rows.map(\.items) == [0..<5, 5..<10, 10..<12])
        let pitch = (1000 - padding * 2 + gap) / 5
        for index in 0..<12 {
            let place = try #require(places.place(ofItem: index))
            #expect(place.width == 160)
            let column = Double(index % 5)
            #expect(place.x == (padding + column * pitch + (pitch - gap - 160) / 2).rounded())
        }
        let extent = 160 + PreviewPlaces.captionGap + PreviewPlaces.nameLineHeight
        #expect(places.place(ofItem: 0)?.height == extent)
        #expect(places.rows[1].top == PreviewPlaces.paddingTop + extent + gap)
        #expect(places.contentHeight == PreviewPlaces.paddingTop + 3 * extent + 2 * gap + PreviewPlaces.paddingBottom)
    }

    // A picture sits whole inside its square, standing on its foot in the middle across, as Finder sets icons on a
    // line, and every caption of a row is on one line under the squares, whatever the pictures' shapes.
    @Test func gridPicturesStandOnTheirSquaresFootWithTheRowsCaptionsOnOneLine() throws {
        let places = PreviewPlaces(metrics: metrics(.grid), width: 1000, aspects: [2, 0.5, nil])
        let place = try #require(places.place(ofItem: 0))
        let wide = try #require(places.picture(ofItem: 0))
        #expect(wide.width == 160 && wide.height == 80)
        #expect(wide.x == place.x && wide.maxY == place.y + 160)
        let tall = try #require(places.picture(ofItem: 1))
        #expect(tall.width == 80 && tall.height == 160 && tall.x == (places.place(ofItem: 1)?.x ?? 0) + 40)
        // A shape not known yet is the whole square.
        let unknown = try #require(places.picture(ofItem: 2))
        #expect(unknown.width == 160 && unknown.height == 160)
        let captions = try (0..<3).map { try #require(places.caption(ofItem: $0)) }
        #expect(Set(captions.map(\.y)).count == 1)
        #expect(captions[0].y == wide.maxY + PreviewPlaces.captionGap)
        #expect(captions[0].x == place.x && captions[0].width == place.width)
    }

    // In Rows a picture beyond the shapes laid out stands on its place's foot too, its caption on the row's line.
    @Test func rowsPicturesBeyondTheShapesStandOnTheirFoot() throws {
        let places = PreviewPlaces(metrics: metrics(.rows), width: 2400, aspects: [1.5, 20, 1.5])
        let panorama = try #require(places.picture(ofItem: 1))
        let room = try #require(places.pictureRoom(ofItem: 1))
        #expect(panorama.maxY == room.maxY && panorama.height < room.height)
        #expect(places.rows.count == 1)
        let captions = try (0..<3).map { try #require(places.caption(ofItem: $0)) }
        #expect(Set(captions.map(\.y)).count == 1)
    }

    // A caption over the picture takes no room of its own: it is over the picture's foot, as wide as the picture.
    @Test func aCaptionOverThePictureTakesNoRoomAndSitsOnItsFoot() throws {
        let places = PreviewPlaces(
            metrics: metrics(.grid, caption: .details, place: .over), width: 1000, aspects: [1.5, 1.5])
        #expect(places.place(ofItem: 0)?.height == 160)
        let picture = try #require(places.picture(ofItem: 0))
        let caption = try #require(places.caption(ofItem: 0))
        #expect(caption.maxY == picture.maxY - PreviewPlaces.overInset)
        #expect(caption.x == picture.x + PreviewPlaces.overInset)
        #expect(caption.width == picture.width - 2 * PreviewPlaces.overInset)
        #expect(caption.height == PreviewPlaces.nameLineHeight + PreviewPlaces.detailLineHeight)
        // No captions at all: none, and the place is the square.
        let none = PreviewPlaces(metrics: metrics(.grid, caption: .none), width: 1000, aspects: [1.5])
        #expect(none.caption(ofItem: 0) == nil && none.place(ofItem: 0)?.height == 160)
    }

    // A pane narrower than the size has one column, its place as wide as there is room.
    @Test func aPaneNarrowerThanTheSizeHasOnePlaceAsWideAsItsRoom() {
        let places = PreviewPlaces(metrics: metrics(.grid, size: 512), width: 300, aspects: [1, 1])
        #expect(places.gridColumns == 1)
        #expect(places.place(ofItem: 0)?.width == 300 - padding * 2)
        #expect(places.rows.count == 2)
    }

    // MARK: Rows

    /// Every full row ends at the pane's right padding, its pictures one gap apart, in the list's order.
    private func checkFills(_ places: PreviewPlaces, full rows: Range<Int>) throws {
        for number in rows {
            let row = places.rows[number]
            var left = padding
            for index in row.items {
                let place = try #require(places.place(ofItem: index))
                #expect(place.x == left)
                left = place.maxX + gap
            }
            #expect(left - gap == places.width - padding)
        }
    }

    // Photos of three by two at 160 in a pane 1000 wide: four fit with a row a point lower, three would make it a
    // third higher. Each row is filled to the pane's width, and the last keeps the height chosen.
    @Test func rowsAreFilledToThePanesWidthAndTheLastKeepsTheSize() throws {
        let places = PreviewPlaces(metrics: metrics(.rows), width: 1000, aspects: Array(repeating: 1.5, count: 10))
        #expect(places.rows.map(\.items) == [0..<4, 4..<8, 8..<10])
        #expect(places.rows[0].pictureHeight == 159)
        try checkFills(places, full: 0..<2)
        // The last row: 160 high, each picture its own width, from the left.
        #expect(places.rows[2].pictureHeight == 160)
        #expect(places.place(ofItem: 8)?.width == 240 && places.place(ofItem: 9)?.x == padding + 240 + gap)
        // In Rows a picture fills its place, as its place has its shape.
        #expect(
            places.picture(ofItem: 0)
                == GridRect(x: padding, y: places.rows[0].top, width: places.place(ofItem: 0)!.width, height: 159))
    }

    // Three pictures twice as wide as high nearly fill a pane 1000 wide at 160: the row grows a little to fill it,
    // where taking the fourth would shrink it by a quarter.
    @Test func aRowGrowsALittleWhereThatIsNearerThanShrinkingToTakeTheNextPicture() throws {
        let places = PreviewPlaces(metrics: metrics(.rows), width: 1000, aspects: Array(repeating: 2, count: 4))
        #expect(places.rows.map(\.items) == [0..<3, 3..<4])
        #expect(places.rows[0].pictureHeight == 160)
        try checkFills(places, full: 0..<1)
    }

    // Upright and wide pictures each take their own width in a row of one height.
    @Test func eachPictureInARowIsAsWideAsItsShapeSays() throws {
        let places = PreviewPlaces(
            metrics: metrics(.rows, caption: .none), width: 1000, aspects: [0.75, 1.5, 1, 0.5, 2])
        let row = places.rows[0]
        for index in row.items {
            let place = try #require(places.place(ofItem: index))
            let aspect = [0.75, 1.5, 1, 0.5, 2][index]
            // The widths make up what rounding the height to whole points left: within a point or two of the shape.
            #expect(abs(place.width - aspect * row.pictureHeight) <= 2 + aspect)
        }
    }

    // A file whose shape isn't known is a square; a panorama past the widest shape Rows lays out keeps a row of a
    // sensible height and is drawn whole inside its place.
    @Test func anUnknownShapeIsASquareAndAnExtremeOneIsDrawnWholeInsideItsPlace() throws {
        let square = PreviewPlaces(metrics: metrics(.rows), width: 1000, aspects: [nil])
        #expect(square.place(ofItem: 0)?.width == 160)
        let panorama = PreviewPlaces(metrics: metrics(.rows), width: 1600, aspects: [20, 1])
        let room = try #require(panorama.place(ofItem: 0))
        let picture = try #require(panorama.picture(ofItem: 0))
        // Laid out as eight times as wide as high, and the picture whole inside that.
        #expect(abs(room.width / panorama.rows[0].pictureHeight - 8) < 0.1)
        #expect(picture.width == room.width && picture.height < panorama.rows[0].pictureHeight)
    }

    // A caption under takes room below the picture in Rows too, as wide as the picture.
    @Test func aCaptionUnderIsBelowThePictureInRowsAsWideAsIt() throws {
        let places = PreviewPlaces(
            metrics: metrics(.rows, caption: .details), width: 1000, aspects: Array(repeating: 1.5, count: 5))
        let picture = try #require(places.picture(ofItem: 0))
        let caption = try #require(places.caption(ofItem: 0))
        #expect(caption.y == picture.maxY + PreviewPlaces.captionGap)
        #expect(caption.x == picture.x && caption.width == picture.width)
        #expect(places.rows[1].top == caption.maxY + gap)
    }

    // Any shapes, any width, any size: rows hold the items in order, each full row fills the pane, rows never meet,
    // and no picture goes past the pane's padding.
    @Test func randomShapesAlwaysFillTheirRowsInOrder() throws {
        var random = SeededGenerator(seed: 20_261_129)
        for _ in 0..<200 {
            let count = Int.random(in: 1...60, using: &random)
            let aspects: [Double?] = (0..<count).map { _ in
                Bool.random(using: &random) ? nil : Double.random(in: 0.1...12, using: &random)
            }
            let width = Double(Int.random(in: 200...2400, using: &random))
            let size = Double(Int.random(in: 8...64, using: &random) * 8)
            let places = PreviewPlaces(metrics: metrics(.rows, size: size), width: width, aspects: aspects)
            #expect(places.rows.flatMap { Array($0.items) } == Array(0..<count))
            try checkFills(places, full: 0..<(places.rows.count - 1))
            for (first, second) in zip(places.rows, places.rows.dropFirst()) {
                #expect(second.top >= first.top + first.pictureHeight + gap)
            }
            for index in 0..<count {
                let place = try #require(places.place(ofItem: index))
                #expect(place.x >= padding && place.maxX <= width - padding + 0.5)
            }
        }
    }

    // MARK: Rows settled

    // A row shows once its pictures' shapes are known and the next picture's, which it looked at: waiting at a row's
    // middle, it and every row after wait; at a row's first picture, the row before waits too, but not across a
    // group, whose last row looks at no picture after it. Nothing waits in Grid, or where no shape is to come.
    @Test func aRowIsSettledOnceItsShapesAndTheNextPicturesAreKnown() {
        let rows = PreviewPlaces(metrics: metrics(.rows), width: 1000, aspects: Array(repeating: 1.5, count: 10))
        #expect(rows.rows.map(\.items) == [0..<4, 4..<8, 8..<10])
        #expect(rows.settledEnd(firstWaiting: nil) == 10)
        #expect(rows.settledEnd(firstWaiting: 6) == 4)
        #expect(rows.settledEnd(firstWaiting: 9) == 8)
        #expect(rows.settledEnd(firstWaiting: 4) == 0)
        #expect(rows.settledEnd(firstWaiting: 8) == 4)
        #expect(rows.settledEnd(firstWaiting: 0) == 0)
        let grouped = PreviewPlaces(
            metrics: metrics(.rows), width: 1000, aspects: Array(repeating: 1.5, count: 10), groupCounts: [4, 6])
        #expect(grouped.rows.map(\.items) == [0..<4, 4..<8, 8..<10])
        #expect(grouped.settledEnd(firstWaiting: 4) == 4)
        let grid = PreviewPlaces(metrics: metrics(.grid), width: 1000, aspects: Array(repeating: nil, count: 10))
        #expect(grid.settledEnd(firstWaiting: 3) == 10)
    }

    // What makes a row safe to show: the rows before the settled end come out the same, place for place, whatever
    // shapes the pictures still to come turn out to have, grouped or not.
    @Test func theRowsBeforeTheSettledEndNeverMoveWhateverShapesCome() throws {
        var random = SeededGenerator(seed: 20_261_130)
        for _ in 0..<300 {
            let count = Int.random(in: 1...80, using: &random)
            let real: [Double?] = (0..<count).map { _ in
                Int.random(in: 0..<8, using: &random) == 0 ? nil : Double.random(in: 0.3...4, using: &random)
            }
            let waiting = Int.random(in: 0..<count, using: &random)
            let width = Double(Int.random(in: 300...2400, using: &random))
            let size = Double(Int.random(in: 8...48, using: &random) * 8)
            let groups: [Int]? =
                Bool.random(using: &random)
                ? nil
                : {
                    var left = count
                    var counts: [Int] = []
                    while left > 0 {
                        let next = min(left, Int.random(in: 1...20, using: &random))
                        counts.append(next)
                        left -= next
                    }
                    return counts
                }()
            // Before: the waiting picture and some after it not known yet.
            let before = real.enumerated().map { index, aspect in
                index == waiting || (index > waiting && Bool.random(using: &random)) ? nil : aspect
            }
            let shown = PreviewPlaces(
                metrics: metrics(.rows, size: size), width: width, aspects: before, groupCounts: groups)
            let end = shown.settledEnd(firstWaiting: waiting)
            #expect(end <= waiting)
            let after = PreviewPlaces(
                metrics: metrics(.rows, size: size), width: width, aspects: real, groupCounts: groups)
            for index in 0..<end {
                #expect(shown.place(ofItem: index) == after.place(ofItem: index), "item \(index) of \(count)")
                #expect(shown.picture(ofItem: index) == after.picture(ofItem: index))
            }
        }
    }

    // A picture whose shape came after its row was shown changes its own row alone. Narrower than its place, it takes
    // its width and the pictures after it in the row move left, the row ending short; the row keeps its height and
    // the other rows don't move.
    @Test func aLateNarrowerPictureTakesItsWidthAndTheRestOfItsRowMovesLeft() throws {
        var places = PreviewPlaces(
            metrics: metrics(.rows, caption: .none), width: 1000, aspects: [1, 1, 1, 1, 1, 1.5, 1.5, 1.5, 1.5])
        let before = places
        let row = try #require(places.row(ofItem: 1))
        let items = places.rows[row].items
        let width = try #require(places.place(ofItem: 1)?.width)
        let height = places.rows[row].pictureHeight
        let moved = places.settleLate(1, aspect: 0.5)
        #expect(moved == 1..<items.upperBound)
        let narrowed = try #require(places.place(ofItem: 1))
        // Half its square's width, as its row's widths were scaled to fill the pane.
        #expect(narrowed.width == (width * 0.5).rounded())
        let given = width - narrowed.width
        for item in items where item > 1 {
            #expect(places.place(ofItem: item)?.x == before.place(ofItem: item).map { $0.x - given })
            #expect(places.place(ofItem: item)?.width == before.place(ofItem: item)?.width)
        }
        #expect(places.place(ofItem: 0) == before.place(ofItem: 0))
        #expect(places.rows[row].pictureHeight == height)
        for item in items.upperBound..<9 { #expect(places.place(ofItem: item) == before.place(ofItem: item)) }
        #expect(places.contentHeight == before.contentHeight)
        #expect(places.aspect(ofItem: 1) == 0.5 && places.picture(ofItem: 1) == places.pictureRoom(ofItem: 1))
    }

    // As wide or wider than its place, a late picture keeps its place and is drawn whole inside it, standing on its
    // foot in the middle across; nothing else changes. A shape taken in later as a new layout would take it is laid
    // out by it again. In Grid, whose squares no shape moves, a late shape is only drawn by.
    @Test func aLateWiderPictureIsDrawnWholeInsideItsPlace() throws {
        var places = PreviewPlaces(metrics: metrics(.rows), width: 1000, aspects: Array(repeating: 1, count: 9))
        let before = places
        let room = try #require(places.pictureRoom(ofItem: 2))
        #expect(places.settleLate(2, aspect: 2) == 2..<3)
        #expect(places.place(ofItem: 2) == before.place(ofItem: 2))
        let picture = try #require(places.picture(ofItem: 2))
        #expect(picture.width == room.width && picture.height == (room.width / 2).rounded())
        #expect(picture.maxY == room.maxY && picture.x == room.x)
        #expect(places.aspect(ofItem: 2) == 2)
        for item in 0..<9 where item != 2 { #expect(places.place(ofItem: item) == before.place(ofItem: item)) }
        // The shape it was laid out by after all: drawn as it was.
        #expect(places.settleLate(2, aspect: 1) == 2..<3)
        #expect(places.picture(ofItem: 2) == room && places.aspect(ofItem: 2) == 1)
        places.settleLate(2, aspect: 2)
        places.reshape([(index: 2, aspect: 2)])
        #expect(places.picture(ofItem: 2) == places.pictureRoom(ofItem: 2))

        var grid = PreviewPlaces(metrics: metrics(.grid), width: 1000, aspects: [nil, nil])
        let square = grid.place(ofItem: 0)
        #expect(grid.settleLate(0, aspect: 2) == 0..<1)
        #expect(grid.place(ofItem: 0) == square && grid.picture(ofItem: 0)?.height == 80)
    }

    // MARK: New shapes

    // Shapes taken in a few at a time lay the places out exactly as a new layout of all the shapes would, in both
    // layouts, grouped or not, whatever the changes.
    @Test func newShapesTakenInLayOutAsANewLayoutWould() {
        var random = SeededGenerator(seed: 20_261_130)
        func shape() -> Double? { Bool.random(using: &random) ? nil : Double.random(in: 0.1...12, using: &random) }
        for _ in 0..<400 {
            let count = Int.random(in: 1...120, using: &random)
            var aspects: [Double?] = (0..<count).map { _ in shape() }
            let width = Double(Int.random(in: 200...2400, using: &random))
            let layout: PreviewsLayout = Int.random(in: 0..<4, using: &random) == 0 ? .grid : .rows
            let look = metrics(layout, size: Double(Int.random(in: 8...40, using: &random) * 8))
            var groupCounts: [Int]?
            if Bool.random(using: &random) {
                var left = count
                var counts: [Int] = []
                while left > 0 {
                    let next = min(left, Int.random(in: 0...30, using: &random))
                    counts.append(next)
                    left -= next
                }
                groupCounts = counts
            }
            var places = PreviewPlaces(metrics: look, width: width, aspects: aspects, groupCounts: groupCounts)
            for _ in 0..<3 {
                // A run of files read together, or a few anywhere.
                let changes: [(index: Int, aspect: Double?)]
                if Bool.random(using: &random) {
                    let start = Int.random(in: 0..<count, using: &random)
                    let end = min(count, start + Int.random(in: 1...20, using: &random))
                    changes = (start..<end).map { ($0, shape()) }
                } else {
                    changes = (0..<Int.random(in: 1...4, using: &random)).map { _ in
                        (Int.random(in: 0..<count, using: &random), shape())
                    }
                }
                for (index, aspect) in changes { aspects[index] = aspect }
                let before = places
                let laidOut = places.reshape(changes)
                let whole = PreviewPlaces(metrics: look, width: width, aspects: aspects, groupCounts: groupCounts)
                #expect(places == whole)
                // What is to be drawn again holds every item whose place or picture changed besides moving.
                for index in 0..<count {
                    guard let was = before.place(ofItem: index), let now = whole.place(ofItem: index),
                        let wasPicture = before.picture(ofItem: index), let nowPicture = whole.picture(ofItem: index)
                    else { continue }
                    let moved = now.y - was.y
                    let same =
                        was.x == now.x && was.width == now.width && was.height == now.height
                        && wasPicture.x == nowPicture.x && wasPicture.y + moved == nowPicture.y
                        && wasPicture.width == nowPicture.width && wasPicture.height == nowPicture.height
                    if !same { #expect(laidOut.contains(index)) }
                }
            }
        }
    }

    // A change far down a long folder of mixed shapes lays out the rows from it until they fall in step with those
    // laid out before, not the folder.
    @Test func aChangeLaysOutOnlyTheRowsItMoves() {
        var random = SeededGenerator(seed: 20_261_131)
        let aspects: [Double?] = (0..<10_000).map { _ in [1.5, 0.67, 1, 1.78][Int.random(in: 0..<4, using: &random)] }
        var places = PreviewPlaces(metrics: metrics(.rows), width: 1200, aspects: aspects)
        let laidOut = places.reshape([(index: 5_000, aspect: 3)])
        #expect(laidOut.lowerBound >= 4_980 && laidOut.upperBound < 9_000)
        var changed = aspects
        changed[5_000] = 3
        #expect(places == PreviewPlaces(metrics: metrics(.rows), width: 1200, aspects: changed))
        // In Grid a shape moves nothing: only the item changed is drawn again.
        var grid = PreviewPlaces(metrics: metrics(.grid), width: 1200, aspects: aspects)
        #expect(grid.reshape([(index: 5_000, aspect: 3)]) == 5_000..<5_001)
        #expect(grid.aspect(ofItem: 5_000) == 3)
        // The same shape again changes nothing.
        #expect(grid.reshape([(index: 5_000, aspect: 3)]).isEmpty)
    }

    // MARK: Rows' steps

    // In Rows, Make Bigger and Make Smaller step as Photos does, by the pictures a full row holds: about one fewer or
    // more each step, from the most at the smallest size to one at the largest, worked out from the whole folder's
    // shapes, so the steps are the same wherever the pane is scrolled and every step reaches the ends.
    @Test func rowsStepByThePicturesARow() throws {
        var random = SeededGenerator(seed: 20_261_201)
        let mixed: [Double?] = (0..<200).map { _ in [1.5, 0.67, 1.33, nil][Int.random(in: 0..<4, using: &random)] }
        let uniform: [Double?] = Array(repeating: 1.5, count: 200)
        for aspects in [uniform, mixed] {
            for width in [700.0, 1200, 2000] {
                let look = metrics(.rows)
                func perRow(_ size: Int) -> Double {
                    var sized = look
                    sized.size = Double(size)
                    let full = PreviewPlaces(metrics: sized, width: width, aspects: aspects).rows.dropLast()
                    return Double(full.reduce(0) { $0 + $1.items.count }) / Double(max(1, full.count))
                }
                func step(_ size: Int, bigger: Bool) -> Int {
                    PreviewPlaces.rowsSize(
                        after: size, bigger: bigger, aspects: aspects, width: width, sizes: 64...512, step: 8)
                }
                // From the smallest to the largest and back, by the same steps, the largest where a row holds the
                // fewest pictures the sizes allow.
                var up = [64]
                while let last = up.last, step(last, bigger: true) != last, up.count < 80 {
                    up.append(step(last, bigger: true))
                }
                let largest = try #require(up.last)
                #expect(up == up.sorted() && Set(up).count == up.count && up.allSatisfy { $0 % 8 == 0 })
                #expect(largest <= 512 && perRow(largest) - perRow(512) < 0.5)
                var down = [largest]
                while let last = down.last, last > 64, down.count < 80 { down.append(step(last, bigger: false)) }
                #expect(down.reversed() == up)
                // Each step takes about a picture out of every full row, never several at once.
                for (smaller, bigger) in zip(up, up.dropFirst()) where perRow(bigger) > 1.5 {
                    let change = perRow(smaller) - perRow(bigger)
                    #expect(change > 0 && change < 2.6, "\(smaller) → \(bigger) at \(width): \(change)")
                }
                // The order of the pictures, and so the part of the folder on screen, changes nothing.
                #expect(
                    PreviewPlaces.rowsSize(
                        after: 160, bigger: true, aspects: aspects.reversed(), width: width, sizes: 64...512, step: 8)
                        == step(160, bigger: true))
            }
        }
        // Pictures that all fit in one row go by points.
        let few: [Double?] = [1.5, 1.5]
        let next = PreviewPlaces.rowsSize(after: 160, bigger: true, aspects: few, width: 2000, sizes: 64...512, step: 8)
        #expect(next == 168)
    }

    // MARK: Groups

    // Each group has its header above its rows and starts a row of its own; the last row of each keeps the size.
    @Test func eachGroupStartsOnARowOfItsOwnUnderItsHeader() throws {
        let places = PreviewPlaces(
            metrics: metrics(.rows), width: 1000, aspects: Array(repeating: 1.5, count: 7), groupCounts: [2, 5])
        #expect(places.groups.map(\.items) == [0..<2, 2..<7])
        #expect(places.rows.map(\.items) == [0..<2, 2..<6, 6..<7])
        #expect(places.rows.map(\.group) == [0, 1, 1])
        #expect(places.groups[0].headerTop == PreviewPlaces.paddingTop)
        #expect(places.rows[0].top == PreviewPlaces.paddingTop + 40)
        #expect(places.rows[0].pictureHeight == 160)
        let second = places.groups[1]
        #expect(second.headerTop == places.groupEnd(0) + gap)
        #expect(places.rows[1].top == second.headerTop + 40)
        #expect(places.group(at: second.headerTop + 1) == 1 && places.group(at: 0) == 0)
        // What a stretch of the content shows.
        #expect(places.items(from: places.rows[1].top + 1, to: places.rows[1].top + 2) == 2..<6)
        #expect(places.items(from: 0, to: 1) == 0..<0 || places.items(from: 0, to: 1) == 0..<2)
        #expect(places.items(from: places.contentHeight + 10, to: places.contentHeight + 20).isEmpty)
    }

    // MARK: Keys

    // ↑ and ↓ go to the item of the row above or below whose middle is nearest across; ← and → to the next item.
    @Test func theArrowKeysGoToTheNearestItemOfTheNextRow() {
        // Row 0: three wide pictures; row 1: four upright ones.
        let aspects: [Double?] = [2, 2, 2] + Array(repeating: 0.75, count: 6)
        let places = PreviewPlaces(metrics: metrics(.rows), width: 1000, aspects: aspects)
        #expect(places.rows[0].items == 0..<3)
        // The middle wide picture is over the middle of the row below.
        let below = places.neighbor(of: 1, byLine: true, forward: true)
        let middle = places.place(ofItem: 1).map { $0.x + $0.width / 2 } ?? 0
        let found = below.flatMap { places.place(ofItem: $0) }
        #expect(found.map { $0.x <= middle && $0.maxX + gap >= middle } == true)
        #expect(places.neighbor(of: 0, byLine: true, forward: false) == nil)
        #expect(places.neighbor(of: 0, byLine: false, forward: true) == 1)
        #expect(places.neighbor(of: 0, byLine: false, forward: false) == nil)
        // A page goes as many rows on, stopping at the last.
        #expect(places.item(rows: 10, from: 0, forward: true).map { places.row(ofItem: $0) } == places.rows.count - 1)
    }

    // MARK: Drag-to-select

    // A box touches an item on its picture or on its caption under it; the gaps between touch none.
    @Test func aDragTouchesAPictureOrItsCaptionNotTheGaps() throws {
        let places = PreviewPlaces(metrics: metrics(.grid), width: 1000, aspects: [2, 2])
        let paths = ["a", "b"]
        let picture = try #require(places.picture(ofItem: 0))
        let caption = try #require(places.caption(ofItem: 0))
        func hit(_ left: Double, _ top: Double, _ right: Double, _ bottom: Double) -> [String] {
            places.hits(box: DragSelectionBox(left: left, top: top, right: right, bottom: bottom), entryPaths: paths)
                .map(\.path)
        }
        #expect(hit(picture.x + 2, picture.y + 2, picture.x + 4, picture.y + 4) == ["a"])
        #expect(hit(caption.x + 2, caption.y + 2, caption.x + 4, caption.y + 4) == ["a"])
        // Above the wide picture, in its square but where nothing is drawn.
        #expect(hit(picture.x + 2, picture.y - 10, picture.x + 4, picture.y - 5) == [])
        #expect(hit(0, 0, 1000, 400) == ["a", "b"])
    }

    // A picture thinner than its place can show, a strip a pixel across and hundreds long, is drawn two points across,
    // in the middle of its place, rather than none; one of a usual shape keeps its own.
    @Test func aPictureTooThinToShowIsTwoPointsAcross() {
        let room = GridRect(x: 10, y: 20, width: 160, height: 128)
        let tall = PreviewPlaces.fitted(aspect: 1.0 / 500, in: room)
        #expect(tall.width == 2 && tall.height == 128 && tall.x == 89 && tall.y == 20)
        let wide = PreviewPlaces.fitted(aspect: 500, in: room)
        #expect(wide.height == 2 && wide.width == 160 && wide.y == 83)
        let usual = PreviewPlaces.fitted(aspect: 1.5, in: room)
        #expect(usual.width == 160 && usual.height == 107)
    }
}
