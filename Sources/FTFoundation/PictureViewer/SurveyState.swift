// Survey's pictures: which are shown and which is active
import Foundation

/// What Survey shows and which picture is active: the pictures selected, the first six in the list's order, and the
/// selection's lead among them. Survey is a way of showing the selection (the owner, 2026-12-04): it grows and shrinks
/// as the selection does, and the window works it out again from the selection at each change.
///
/// Paths are told apart by their bytes, as two names that differ only in how an accent is spelled are two files
/// (`DiskPath`), never by `String`'s `==`, which takes them for one.
public struct SurveyState: Equatable, Sendable {
    /// The pictures shown, in the list's order.
    public private(set) var paths: [String]
    /// The active picture's place among `paths`.
    public private(set) var active: Int
    /// How many pictures were chosen beyond the six shown ("Survey · 6 of 9 pictures").
    public private(set) var leftOut: Int

    /// Survey of `chosen`, the first six in the list's order, the first active.
    public init(chosen: [String]) {
        paths = Array(chosen.prefix(SurveyLayout.most))
        active = 0
        leftOut = max(0, chosen.count - SurveyLayout.most)
    }

    /// The same Survey, its paths compared by their bytes.
    public static func == (left: SurveyState, right: SurveyState) -> Bool {
        left.active == right.active && left.leftOut == right.leftOut && left.paths.count == right.paths.count
            && zip(left.paths, right.paths).allSatisfy { ExactBytes.equal($0, $1) }
    }

    public var activePath: String? { paths.indices.contains(active) ? paths[active] : nil }

    /// The pictures chosen, shown or left out: the bar's "6 of 9".
    public var chosenCount: Int { paths.count + leftOut }

    /// Whether `path` is one of the pictures shown.
    public func shows(_ path: String) -> Bool { place(of: path) != nil }

    /// The place of `path` among the pictures shown.
    public func place(of path: String) -> Int? { paths.firstIndex { ExactBytes.equal($0, path) } }

    /// Each picture renamed or moved as `rename` says (File Trail renamed or moved it, or a folder it is in): Survey
    /// goes on with it where it is now.
    public mutating func follow(_ rename: (String) -> String) {
        paths = paths.map(rename)
    }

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
}
