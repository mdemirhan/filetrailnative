// What the Viewer shows of several selected items: a page of them, and how many more
import Foundation

/// The items the Viewer shows together while several are selected (the owner, 2026-12-05,
/// `docs/plans/viewer-shows-the-selection.md`): the selection in the list's order, all of it where twelve places hold
/// it, else a page of eleven with a twelfth place saying how many more. The page is the one the selection's lead is on,
/// so the lead always shows; pages are eleven items each from the first, so they don't shift as the lead moves within
/// one, and the last is filled from the end: thirteen selected show the first eleven, or the last eleven once the lead
/// is past them, never a page of two. Worked out again from the selection at every change: it holds nothing of its
/// own.
///
/// Paths are told apart by their bytes, as two names that differ only in how an accent is spelled are two files
/// (`DiskPath`), never by `String`'s `==`, which takes them for one.
public struct SeveralState: Equatable, Sendable {
    /// The most places shown together, "and N more…" one of them past it.
    public static let places = 12

    /// Every item selected, in the list's order.
    public let selected: [String]
    /// The lead's place among `selected`.
    public let lead: Int

    /// The selection `selected` (in the list's order, two or more), led by `lead`, or by the first where `lead` isn't
    /// one of them. Nil for fewer than two, which show alone or not at all.
    public init?(selected: [String], lead: String?) {
        guard selected.count >= 2 else { return nil }
        self.selected = selected
        self.lead = lead.flatMap { lead in selected.firstIndex { ExactBytes.equal($0, lead) } } ?? 0
    }

    public static func == (left: SeveralState, right: SeveralState) -> Bool {
        left.lead == right.lead && left.selected.count == right.selected.count
            && zip(left.selected, right.selected).allSatisfy { ExactBytes.equal($0, $1) }
    }

    /// How many items a page holds: all of them where the places hold them, else one fewer than the places, the last
    /// place saying how many more.
    public var pageSize: Int { selected.count <= Self.places ? selected.count : Self.places - 1 }

    /// The first item of the lead's page, among `selected`: of the pages of eleven from the first, the last one
    /// ending with the last item, as full as the others (the owner, 2026-12-05: a page of two after a selection of
    /// eleven read as most of it gone).
    public var pageStart: Int { min((lead / pageSize) * pageSize, selected.count - pageSize) }

    /// The items shown, the lead's page, in the list's order.
    public var shown: [String] { Array(selected[pageStart..<min(selected.count, pageStart + pageSize)]) }

    /// How many selected items aren't shown: "and N more…", 0 where all are.
    public var more: Int { selected.count - shown.count }

    /// The lead's place among `shown`.
    public var leadShown: Int { lead - pageStart }

    /// The lead path.
    public var leadPath: String { selected[lead] }

    /// Whether `path` is one of the items shown.
    public func shows(_ path: String) -> Bool { shown.contains { ExactBytes.equal($0, path) } }

    /// The item the lead moves to by `step` in reading order across every page (→ and ←); nil at either end.
    public func lead(by step: Int) -> String? {
        let next = lead + step
        return selected.indices.contains(next) ? selected[next] : nil
    }

    /// The first item of the next page, round from the last to the first: what a click on "and N more…" leads with. The
    /// last page, filled from the end, may begin before it: the lead is then where it shows.
    public var nextPage: String {
        let start = pageStart + pageSize
        return selected[start < selected.count ? start : 0]
    }

    /// The item the lead moves to a row up or down (↑ and ↓), `rows` holding how many places each row has, "and N
    /// more…" the last: the place nearest across, at the same share of its row's width, never "and N more…" itself
    /// (the last item before it in that row instead). Nil with no row that way, or one holding "and N more…" alone.
    public func lead(down: Bool, rows: [Int]) -> String? {
        var starts: [Int] = []
        var start = 0
        for count in rows {
            starts.append(start)
            start += count
        }
        let place = leadShown
        guard let row = starts.lastIndex(where: { $0 <= place }), rows.indices.contains(row) else { return nil }
        let target = down ? row + 1 : row - 1
        guard rows.indices.contains(target), rows[target] > 0, starts[target] < shown.count else { return nil }
        let share = (CGFloat(place - starts[row]) + 0.5) / CGFloat(rows[row])
        let column = min(rows[target] - 1, Int(share * CGFloat(rows[target])))
        let shownIndex = min(starts[target] + column, shown.count - 1)
        return shown[shownIndex]
    }
}

/// The selection in the list's order, worked out once and kept while neither the selection nor the list changes: the
/// Viewer works out the items it shows together at each move of the lead, which leaves both as they were, and with
/// thousands selected the sort is most of a step.
public final class SeveralOrder {
    private var kept: (selection: [String], list: [String], ordered: [String])?

    public init() {}

    /// `selection` in the order of `list`, `place` saying where each is in it; those it doesn't place are left out.
    /// Paths are told apart by their bytes, as the list's are.
    public func ordered(_ selection: [String], in list: [String], place: (String) -> Int?) -> [String] {
        if let kept, Self.same(kept.selection, selection), Self.same(kept.list, list) { return kept.ordered }
        let ordered = selection.compactMap { path in place(path).map { (path: path, place: $0) } }
            .sorted { $0.place < $1.place }.map(\.path)
        kept = (selection, list, ordered)
        return ordered
    }

    /// Lets go of what is kept: the Viewer view that showed them went.
    public func forget() { kept = nil }

    private static func same(_ left: [String], _ right: [String]) -> Bool {
        left.count == right.count && zip(left, right).allSatisfy { ExactBytes.equal($0, $1) }
    }
}
