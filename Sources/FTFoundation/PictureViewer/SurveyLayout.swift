// Survey's layout: two to six pictures in rows, the way whose smallest picture is largest
import Foundation

/// Where Survey puts its pictures in a room: every way of putting them in rows, in their order, is tried, each row as
/// tall as the others and each place in a row as wide as the others in it, each picture fitted whole in its place,
/// and the way whose smallest picture is largest is taken (the owner, 2026-12-03, look A of the Survey mock). A burst
/// of wide pictures is 3 × 2 in a wide pane and 2 × 3 in one of two panes.
public enum SurveyLayout {
    /// The most pictures Survey shows.
    public static let most = 6

    /// A picture's place, and the picture fitted in it, from the room's top left.
    public struct Place: Equatable, Sendable {
        /// The room the picture has, its caption below included.
        public var cell: CGRect
        /// The picture itself, fitted whole in the cell above a caption below, centered.
        public var picture: CGRect
    }

    /// The places of pictures of `aspects` (width over height, each above 0; nil taken as square) in `room`, `gap`
    /// points apart, each with `captionBelow` points under its picture for a caption; how many pictures in each row is
    /// in `rows`, top to bottom.
    public static func places(
        aspects: [Double?], in room: CGSize, gap: CGFloat = 8, captionBelow: CGFloat = 0
    ) -> (places: [Place], rows: [Int]) {
        let count = aspects.count
        guard count > 0, room.width > 0, room.height > 0 else { return ([], []) }
        let shapes = aspects.map { aspect -> CGFloat in
            guard let aspect, aspect.isFinite, aspect > 0 else { return 1 }
            return CGFloat(aspect)
        }
        var best: (smallest: CGFloat, rows: [Int], places: [Place])?
        for rows in compositions(of: count) {
            let made = lay(rows, shapes: shapes, room: room, gap: gap, captionBelow: captionBelow)
            let smallest = made.map { $0.picture.width * $0.picture.height }.min() ?? 0
            // The smallest picture largest; of two alike, the fewer rows, which reads as a line first.
            if let current = best, smallest < current.smallest * 1.0001 { continue }
            best = (smallest, rows, made)
        }
        guard let best else { return ([], []) }
        return (best.places, best.rows)
    }

    /// The pictures in `rows` laid out in `room`.
    private static func lay(
        _ rows: [Int], shapes: [CGFloat], room: CGSize, gap: CGFloat, captionBelow: CGFloat
    ) -> [Place] {
        let rowHeight = max(0, (room.height - gap * CGFloat(rows.count - 1)) / CGFloat(rows.count))
        var places: [Place] = []
        var index = 0
        for (row, inRow) in rows.enumerated() {
            let width = max(0, (room.width - gap * CGFloat(inRow - 1)) / CGFloat(inRow))
            let top = CGFloat(row) * (rowHeight + gap)
            for column in 0..<inRow {
                let cell = CGRect(x: CGFloat(column) * (width + gap), y: top, width: width, height: rowHeight)
                let pictureRoom = CGSize(width: cell.width, height: max(0, cell.height - captionBelow))
                let shape = shapes[index]
                var size = CGSize(width: pictureRoom.width, height: pictureRoom.width / shape)
                if size.height > pictureRoom.height {
                    size = CGSize(width: pictureRoom.height * shape, height: pictureRoom.height)
                }
                let picture = CGRect(
                    x: cell.minX + (pictureRoom.width - size.width) / 2,
                    y: cell.minY + (pictureRoom.height - size.height) / 2, width: size.width, height: size.height)
                places.append(Place(cell: cell, picture: picture))
                index += 1
            }
        }
        return places
    }

    /// Every way of writing `count` as a sum of rows in order, the fewest rows first: 3 is [3], [1, 2], [2, 1],
    /// [1, 1, 1].
    static func compositions(of count: Int) -> [[Int]] {
        guard count > 0 else { return [] }
        var all: [[Int]] = []
        // Each of the count − 1 gaps between pictures is a row's end or not.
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

/// What Survey shows and which picture is active: the pictures chosen, those taken out, and the place each one stood,
/// so a picture moved to the Trash and brought back by Undo comes back to it.
public struct SurveyState: Equatable, Sendable {
    /// The pictures shown, in the list's order.
    public private(set) var paths: [String]
    /// The active picture's place among `paths`.
    public private(set) var active: Int
    /// How many pictures were chosen beyond the six shown ("Showing 6 of 9").
    public let leftOut: Int
    /// The order the pictures were chosen in, which a picture put back takes its place by.
    private let order: [String]

    /// Survey of `chosen`, the first six in the list's order, the first active.
    public init(chosen: [String]) {
        let shown = Array(chosen.prefix(SurveyLayout.most))
        paths = shown
        order = shown
        active = 0
        leftOut = max(0, chosen.count - SurveyLayout.most)
    }

    public var activePath: String? { paths.indices.contains(active) ? paths[active] : nil }

    /// The pictures chosen, shown or left out: the bar's "Showing 6 of 9".
    public var chosenCount: Int { order.count + leftOut }

    /// Chooses the picture at `index`.
    public mutating func activate(_ index: Int) {
        guard paths.indices.contains(index) else { return }
        active = index
    }

    /// Moves the active picture by `step` in reading order; at either end it stays.
    public mutating func step(_ step: Int) {
        activate(min(max(active + step, 0), paths.count - 1))
    }

    /// Moves the active picture up or down a row of `rows` (how many pictures in each row), to the picture nearest
    /// across: the place in the other row at the same share of its width.
    public mutating func stepRow(_ down: Bool, rows: [Int]) {
        var starts: [Int] = []
        var start = 0
        for count in rows {
            starts.append(start)
            start += count
        }
        guard let row = starts.lastIndex(where: { $0 <= active }), rows.indices.contains(row) else { return }
        let target = down ? row + 1 : row - 1
        guard rows.indices.contains(target) else { return }
        let share = (CGFloat(active - starts[row]) + 0.5) / CGFloat(rows[row])
        let column = min(rows[target] - 1, Int(share * CGFloat(rows[target])))
        activate(starts[target] + column)
    }

    /// Takes the active picture out: the next one becomes active, or the one before at the end. Nil when it was the
    /// last; otherwise the picture taken out.
    @discardableResult
    public mutating func takeOutActive() -> String? {
        guard let path = activePath else { return nil }
        paths.remove(at: active)
        if active >= paths.count { active = max(0, paths.count - 1) }
        return path
    }

    /// Takes `path` out, where it is shown (a file that went away).
    public mutating func takeOut(_ path: String) {
        guard let index = paths.firstIndex(of: path) else { return }
        paths.remove(at: index)
        if index < active || active >= paths.count { active = max(0, active - 1) }
    }

    /// Puts `path` back where it stood among those chosen (Undo of a Move to Trash), and makes it active.
    public mutating func putBack(_ path: String) {
        guard !paths.contains(path), let rank = order.firstIndex(of: path) else { return }
        let index = paths.firstIndex { (order.firstIndex(of: $0) ?? 0) > rank } ?? paths.count
        paths.insert(path, at: index)
        active = index
    }
}
