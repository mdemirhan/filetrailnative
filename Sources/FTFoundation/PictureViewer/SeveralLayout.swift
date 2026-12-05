// Several items shown together: balanced rows, the way whose smallest picture is largest
import Foundation

/// Where several items go in a room (the owner, 2026-12-05, `docs/plans/viewer-shows-the-selection.md`, "The
/// layout"): every way of putting them in rows, in their order, is tried. In each, a picture is as wide as its shape
/// at its row's height, an icon no larger than its side, and each row has its own height, set so the smallest picture
/// is as large as it can be. The way whose smallest picture is largest is taken; of those alike, the one covering most
/// of the room, then the one of fewest rows, then the one whose rows are most even in count, then the first.
///
/// Replaced rows all as tall as one another with every place in a row as wide as the others, which put a portrait in
/// half a row's width and took the first of two ways alike on their smallest picture, however much room it left.
///
/// It runs at every layout of the stage, a window's live resize too: each way is judged with sums worked out once for
/// every run of items, and places are made only for the way taken.
public enum SeveralLayout {
    /// The most places shown together (`SeveralState.places`).
    public static let most = SeveralState.places
    /// The largest an icon is drawn, for an item that has nothing to draw but its icon (the owner, 2026-12-05).
    public static let iconSide: CGFloat = 128
    /// The most room "and N more…" takes across: a few words, laid out as an icon is, so it takes no picture's share of
    /// the room; they show in the middle of its place, on two lines where the place is narrow.
    public static let moreSide: CGFloat = 160

    /// What an item needs of its place.
    public enum Item: Equatable, Sendable {
        /// Drawn as large as its place allows, at its shape: width over height, nil taken as square.
        case picture(aspect: Double?)
        /// An icon, a square drawn no larger than `side` points, on its row's line.
        case icon(side: CGFloat)
    }

    /// An item's place, and the item in it, from the room's top left.
    public struct Place: Equatable, Sendable {
        /// The room the item has, its caption below included.
        public var cell: CGRect
        /// The item itself: a picture fills its cell above the caption; an icon sits at the cell's foot, centered.
        public var picture: CGRect
    }

    /// The places of pictures of `aspects` (width over height, each above 0; nil taken as square) in `room`.
    public static func places(
        aspects: [Double?], in room: CGSize, gap: CGFloat = 8, captionBelow: CGFloat = 0
    ) -> (places: [Place], rows: [Int]) {
        places(items: aspects.map { .picture(aspect: $0) }, in: room, gap: gap, captionBelow: captionBelow)
    }

    /// The places of `items` in `room`, `gap` points apart, each with `captionBelow` points under it for a caption;
    /// how many items in each row is in `rows`, top to bottom. `lastJoinsARow`: the last item never has a row to itself
    /// ("and N more…", which says what isn't shown and would leave a row of room for a few words).
    public static func places(
        items: [Item], in room: CGSize, gap: CGFloat = 8, captionBelow: CGFloat = 0, lastJoinsARow: Bool = false
    ) -> (places: [Place], rows: [Int]) {
        guard !items.isEmpty, room.width > 0, room.height > 0, room.width.isFinite, room.height.isFinite else {
            return ([], [])
        }
        let gap = gap.isFinite ? max(0, gap) : 0
        let captionBelow = captionBelow.isFinite ? max(0, captionBelow) : 0
        let runs = Runs(items.map(Shape.init), width: room.width, gap: gap)
        var heights = [CGFloat](repeating: 0, count: items.count)
        var held = [Bool](repeating: false, count: items.count)
        var best: (judged: Judged, rows: [Int], heights: [CGFloat])?
        for rows in compositions(of: items.count) {
            if lastJoinsARow, items.count > 1, rows.last == 1 { continue }
            guard
                let judged = judge(
                    rows, runs: runs, height: room.height, gap: gap, captionBelow: captionBelow, into: &heights,
                    held: &held)
            else { continue }
            if best.map({ judged.isBetter(than: $0.judged) }) ?? true {
                best = (judged, rows, Array(heights.prefix(rows.count)))
            }
        }
        guard let best else { return ([], []) }
        let places = place(
            best.rows, heights: best.heights, runs: runs, room: room, gap: gap, captionBelow: captionBelow)
        return (places, best.rows)
    }

    // MARK: Items and runs

    /// An item as the layout works with it.
    private struct Shape {
        /// Width over height of a picture; nil for an icon.
        var aspect: CGFloat?
        /// An icon's largest side.
        var side: CGFloat

        init(_ item: Item) {
            switch item {
            case .picture(let aspect):
                let valid = aspect.flatMap { $0.isFinite && $0 > 0 ? CGFloat($0) : nil }
                self.aspect = valid ?? 1
                side = 0
            case .icon(let side):
                aspect = nil
                self.side = side.isFinite ? max(0, side) : 0
            }
        }

        /// Its width in a row `height` points tall.
        func width(at height: CGFloat) -> CGFloat {
            if let aspect { return aspect * height }
            return min(height, side)
        }
    }

    /// A run of items laid out as one row, what every way of putting them in rows is judged by, worked out once.
    private struct Run {
        /// The pictures' shapes added up: a row `h` tall is this times `h` wide, its icons and gaps besides.
        var shapes: CGFloat
        /// The narrowest picture's shape, whose picture is the row's smallest; nil for icons alone.
        var narrowest: CGFloat?
        /// The icons' sides.
        var icons: [CGFloat]
        /// The tallest the row can be and be no wider than the room.
        var tallest: CGFloat

        /// The area the row's items cover at `height`.
        func covered(at height: CGFloat) -> CGFloat {
            shapes * height * height + icons.reduce(0) { $0 + min(height, $1) * min(height, $1) }
        }

        /// Its smallest icon's area at `height`.
        func smallestIcon(at height: CGFloat) -> CGFloat {
            let side = min(height, icons.min() ?? 0)
            return side * side
        }
    }

    /// Every run of the items, from each to each, as a row.
    private struct Runs {
        let shapes: [Shape]
        private let table: [Run]

        init(_ shapes: [Shape], width: CGFloat, gap: CGFloat) {
            self.shapes = shapes
            var table: [Run] = []
            table.reserveCapacity(shapes.count * shapes.count)
            for start in shapes.indices {
                for end in shapes.indices {
                    guard end >= start else {
                        table.append(Run(shapes: 0, narrowest: nil, icons: [], tallest: 0))
                        continue
                    }
                    let run = shapes[start...end]
                    let icons = run.filter { $0.aspect == nil }.map(\.side)
                    table.append(
                        Run(
                            shapes: run.reduce(0) { $0 + ($1.aspect ?? 0) }, narrowest: run.compactMap(\.aspect).min(),
                            icons: icons, tallest: SeveralLayout.tallest(run, width: width, gap: gap)))
                }
            }
            self.table = table
        }

        /// The run of `count` items from `start`.
        subscript(start: Int, count: Int) -> Run { table[start * shapes.count + start + count - 1] }
    }

    /// The tallest a row of `row` can be and still be as wide as `width` at most.
    private static func tallest(_ row: ArraySlice<Shape>, width: CGFloat, gap: CGFloat) -> CGFloat {
        let across = width - CGFloat(row.count - 1) * gap
        guard across > 0 else { return 0 }
        let shapes = row.reduce(CGFloat(0)) { $0 + ($1.aspect ?? 0) }
        let sides = row.filter { $0.aspect == nil }.map(\.side).sorted()
        guard shapes > 0 else {
            // Icons alone: at their sides, or as large as the row's width allows them alike.
            guard let largest = sides.last else { return 0 }
            return sides.reduce(0, +) <= across ? largest : across / CGFloat(sides.count)
        }
        // An icon's width is its side once the row is at least that tall, else the row's height: the row's width grows
        // with its height in steps, one at each side, and the tallest height is found between two of them.
        var height = across / (shapes + CGFloat(sides.count))
        var bounded: CGFloat = 0
        for (index, side) in sides.enumerated() {
            guard height > side else { break }
            bounded += side
            height = max(side, (across - bounded) / (shapes + CGFloat(sides.count - index - 1)))
        }
        return max(0, height)
    }

    // MARK: Judging a way

    /// What a way of putting the items in rows is judged by.
    private struct Judged {
        /// The smallest picture's area (the smallest icon's, with no picture).
        var smallest: CGFloat
        /// The area every item covers.
        var covered: CGFloat
        var rowCount: Int
        /// How many more items the fullest row has than the emptiest.
        var spread: Int

        /// Whether this way is to be taken over `other`. Areas within a thousandth of each other are alike, so a way
        /// isn't taken over another for the rounding of a point.
        func isBetter(than other: Judged) -> Bool {
            func alike(_ one: CGFloat, _ two: CGFloat) -> Bool { abs(one - two) <= max(one, two) * 0.001 }
            if !alike(smallest, other.smallest) { return smallest > other.smallest }
            if !alike(covered, other.covered) { return covered > other.covered }
            if rowCount != other.rowCount { return rowCount < other.rowCount }
            return spread < other.spread
        }
    }

    /// Judges `rows` laid out in a room `height` tall, each row's height put in `heights` and whether it is held at
    /// its tallest in `held`; nil where there is no room for them.
    ///
    /// Rows of icons alone are at their tallest, and the rows with pictures share what is left so that the smallest
    /// picture of each row is the same size, as large as can be, no row wider than the room. A row whose share would
    /// make it wider is held at its tallest and gives the rest back to the others. Rows of icons alone that leave the
    /// pictures no room make the way impossible: one row of every item always has some.
    private static func judge(
        _ rows: [Int], runs: Runs, height: CGFloat, gap: CGFloat, captionBelow: CGFloat,
        into heights: inout [CGFloat], held: inout [Bool]
    ) -> Judged? {
        let available = height - CGFloat(rows.count) * captionBelow - CGFloat(rows.count - 1) * gap
        guard available > 0 else { return nil }
        var starts = 0
        var iconHeight: CGFloat = 0
        var weights: CGFloat = 0
        for (row, count) in rows.enumerated() {
            let run = runs[starts, count]
            starts += count
            guard run.tallest > 0 else { return nil }
            heights[row] = run.tallest
            held[row] = false
            if let narrowest = run.narrowest {
                weights += 1 / sqrt(narrowest)
            } else {
                iconHeight += run.tallest
            }
        }
        let hasPictures = weights > 0
        if hasPictures {
            // The smallest picture of a row `h` tall is `narrowest · h²`: the same for every row when `h` goes as
            // 1 / √narrowest. Rows held at their tallest are set aside, and the rest share again, until none is held.
            let left = available - iconHeight
            guard left > 0 else { return nil }
            var heldHeight: CGFloat = 0
            var settled = false
            while !settled {
                let unit = (left - heldHeight) / weights
                settled = true
                starts = 0
                for (row, count) in rows.enumerated() {
                    let run = runs[starts, count]
                    starts += count
                    guard let narrowest = run.narrowest, !held[row] else { continue }
                    let weight = 1 / sqrt(narrowest)
                    if unit * weight > run.tallest {
                        held[row] = true
                        heldHeight += run.tallest
                        weights -= weight
                        settled = false
                    } else {
                        heights[row] = unit * weight
                    }
                }
                // Every row held: each at its tallest, the room's height to spare.
                if weights <= 0 { break }
            }
        } else if iconHeight > available {
            // Icons alone that don't fit in the room's height are made smaller together.
            for row in rows.indices { heights[row] *= available / iconHeight }
        }
        var smallestPicture = CGFloat.infinity
        var smallestIcon = CGFloat.infinity
        var covered: CGFloat = 0
        starts = 0
        for (row, count) in rows.enumerated() {
            let run = runs[starts, count]
            starts += count
            let rowHeight = heights[row]
            guard rowHeight > 0 else { return nil }
            if let narrowest = run.narrowest {
                smallestPicture = min(smallestPicture, narrowest * rowHeight * rowHeight)
            }
            if !run.icons.isEmpty { smallestIcon = min(smallestIcon, run.smallestIcon(at: rowHeight)) }
            covered += run.covered(at: rowHeight)
        }
        return Judged(
            smallest: hasPictures ? smallestPicture : smallestIcon, covered: covered, rowCount: rows.count,
            spread: (rows.max() ?? 0) - (rows.min() ?? 0))
    }

    // MARK: Placing the way taken

    /// The places of the items in `rows`, each row `heights` tall: the whole centered in the room, each row centered
    /// across it.
    private static func place(
        _ rows: [Int], heights: [CGFloat], runs: Runs, room: CGSize, gap: CGFloat, captionBelow: CGFloat
    ) -> [Place] {
        let used = heights.reduce(0, +) + CGFloat(rows.count) * captionBelow + CGFloat(rows.count - 1) * gap
        var top = max(0, (room.height - used) / 2)
        var places: [Place] = []
        places.reserveCapacity(runs.shapes.count)
        var start = 0
        for (count, height) in zip(rows, heights) {
            let row = runs.shapes[start..<(start + count)]
            let rowWidth = row.reduce(0) { $0 + $1.width(at: height) } + CGFloat(count - 1) * gap
            var left = max(0, (room.width - rowWidth) / 2)
            for shape in row {
                let width = shape.width(at: height)
                // An icon on its row's line, so its caption lines up with those beside it.
                let drawn =
                    shape.aspect != nil
                    ? CGRect(x: left, y: top, width: width, height: height)
                    : CGRect(x: left, y: top + height - width, width: width, height: width)
                places.append(
                    Place(cell: CGRect(x: left, y: top, width: width, height: height + captionBelow), picture: drawn))
                left += width + gap
            }
            top += height + captionBelow + gap
            start += count
        }
        return places
    }

    // MARK: The ways

    /// The ways for each count up to the most shown, made once.
    private static let madeCompositions: [[[Int]]] = (0...12).map(makeCompositions)

    /// Every way of writing `count` as a sum of rows in order, the fewest rows first: 3 is [3], [1, 2], [2, 1],
    /// [1, 1, 1].
    static func compositions(of count: Int) -> [[Int]] {
        madeCompositions.indices.contains(count) ? madeCompositions[count] : makeCompositions(of: count)
    }

    private static func makeCompositions(of count: Int) -> [[Int]] {
        guard count > 0 else { return [] }
        var all: [[Int]] = []
        // Each of the count − 1 gaps between items is a row's end or not.
        for mask in 0..<(1 << (count - 1)) {
            var rows: [Int] = []
            var run = 1
            for gap in 0..<(count - 1) {
                if mask & (1 << gap) != 0 {
                    rows.append(run)
                    run = 1
                } else {
                    run += 1
                }
            }
            rows.append(run)
            all.append(rows)
        }
        return all.sorted { $0.count != $1.count ? $0.count < $1.count : $0.lexicographicallyPrecedes($1) }
    }
}
