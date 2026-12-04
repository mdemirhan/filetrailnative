// Survey's pictures: which are shown and which is active, and how the set grows and shrinks as a list's selection does
import Foundation

/// A change of Survey's pictures made in the viewer, as a list's selection is changed: by ⇧→ and ⇧←, a ⇧-click and a
/// ⌘-click.
public enum SurveyChange: Equatable, Sendable {
    /// ⇧→ (`forward`) or ⇧←: the lead moves one picture that way. Away from the anchor the next picture not in Survey
    /// comes in; toward it the lead's picture goes.
    case extend(forward: Bool)
    /// A ⇧-click: Survey is the pictures from the anchor to this one, with those put in apart from that run kept.
    case extendTo(String)
    /// A ⌘-click: this picture comes in, and becomes the anchor, or goes out.
    case toggle(String)
}

/// What Survey shows and which picture is active: the pictures chosen, those taken out, and the place each one stood,
/// so a picture moved to the Trash and brought back by Undo comes back to it.
///
/// Survey grows and shrinks as a list's selection does with ⇧ and the arrows (the owner, 2026-12-04): the `anchor` is
/// where it grew from and the `lead` the end that moves. ⇧→ and ⇧← move the lead among the pictures Survey steps
/// through, adding the next picture away from the anchor and taking the lead's back toward it.
public struct SurveyState: Equatable, Sendable {
    /// The pictures shown, in the list's order.
    public private(set) var paths: [String]
    /// The active picture's place among `paths`.
    public private(set) var active: Int
    /// How many pictures were chosen beyond the six shown ("Showing 6 of 9"); none once a picture is put in by hand,
    /// as the count of those chosen no longer tells of anything.
    public private(set) var leftOut: Int
    /// The order the pictures were chosen in, the list's, which a picture put back takes its place by.
    private var order: [String]
    /// The picture Survey grows from, which ⇧→ and ⇧← never take out; nil with no pictures.
    public private(set) var anchor: String?
    /// The end of Survey that ⇧→ and ⇧← move; the anchor itself until Survey has grown from it.
    public private(set) var lead: String?
    /// Survey grew from a file the viewer showed, rather than from pictures chosen in a list: Esc then shows its active
    /// picture alone, as Esc ends Compare, instead of closing the viewer.
    public let grewInViewer: Bool

    /// Survey of `chosen`, the first six in the list's order, the first active. They stand as if chosen from the first
    /// to the last with ⇧: the first is the anchor and the last the lead.
    public init(chosen: [String]) {
        let shown = Array(chosen.prefix(SurveyLayout.most))
        paths = shown
        order = shown
        active = 0
        leftOut = max(0, chosen.count - SurveyLayout.most)
        anchor = shown.first
        lead = shown.last
        grewInViewer = false
    }

    /// Survey about to grow in the viewer from what it shows: `shown`, the picture shown alone or Compare's select and
    /// candidate, with `anchor` staying and `lead` moving; the lead is active. `pictures` are the pictures Survey steps
    /// through, in their order. Nil where `anchor` and `lead` aren't among `shown`, or any of `shown` isn't among
    /// `pictures`, as there is nothing to grow from.
    public init?(growingFrom shown: [String], anchor: String, lead: String, pictures: [String]) {
        guard !shown.isEmpty, shown.count <= SurveyLayout.most, shown.contains(anchor), shown.contains(lead),
            let place = Self.places(of: shown, in: pictures)
        else { return nil }
        let ordered = Array(Set(shown)).sorted { place[$0, default: 0] < place[$1, default: 0] }
        paths = ordered
        order = ordered
        active = ordered.firstIndex(of: lead) ?? 0
        leftOut = 0
        self.anchor = anchor
        self.lead = lead
        grewInViewer = true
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
        let index = active
        paths.remove(at: index)
        if active >= paths.count { active = max(0, paths.count - 1) }
        endsMoveIn(after: path, leftFrom: index)
        return path
    }

    /// Takes `path` out, where it is shown (a file that went away, a ⌘-click): the active picture stays active, or
    /// when it was this one the next becomes active, or the one before at the end.
    public mutating func takeOut(_ path: String) {
        guard let index = paths.firstIndex(of: path) else { return }
        paths.remove(at: index)
        if index < active || active >= paths.count { active = max(0, active - 1) }
        endsMoveIn(after: path, leftFrom: index)
    }

    /// Puts `path` back where it stood among those chosen (Undo of a Move to Trash), and makes it active. A Survey
    /// grown back to six since keeps it out, as it keeps out a seventh. Put back past an end, it is that end again,
    /// as before it went: past the lead, away from the anchor, the lead; past the anchor, away from the lead, the
    /// anchor.
    public mutating func putBack(_ path: String) {
        guard !paths.contains(path), paths.count < SurveyLayout.most, let rank = order.firstIndex(of: path) else {
            return
        }
        let index = paths.firstIndex { (order.firstIndex(of: $0) ?? 0) > rank } ?? paths.count
        paths.insert(path, at: index)
        active = index
        guard let anchor, let lead, let from = paths.firstIndex(of: anchor), let to = paths.firstIndex(of: lead)
        else {
            // A Survey left with none takes its ends again from what comes back.
            self.anchor = self.anchor ?? path
            self.lead = self.lead ?? path
            return
        }
        // Which way the lead lies from the anchor; with the two one picture, the side the picture came back on.
        let forward = to > from || (to == from && index > to)
        if forward ? index > to : index < to {
            self.lead = path
        } else if forward ? index < from : index > from {
            self.anchor = path
        }
    }

    // MARK: Growing and shrinking

    /// Applies `change` among `pictures`, the pictures Survey steps through in their order (the folder's after the
    /// filter bar, or those of a selection stepped through). The picture the lead comes to is active, or the one put
    /// in by a ⌘-click. False where it can't, nothing changed: at an end, six shown already, a picture not among
    /// `pictures`, the last picture taken out, or one of Survey's own gone from `pictures`, which leaves nothing sure
    /// to step from. Down to one picture, Survey ends on it: the caller's to show alone.
    public mutating func apply(_ change: SurveyChange, pictures: [String]) -> Bool {
        var wanted = paths + order
        if case .extendTo(let path) = change { wanted.append(path) }
        if case .toggle(let path) = change { wanted.append(path) }
        guard let anchor, let lead, let place = Self.places(of: wanted, in: pictures, needing: paths + [anchor, lead])
        else { return false }
        switch change {
        case .extend(let forward):
            return extend(forward: forward, anchor: anchor, lead: lead, place: place, pictures: pictures)
        case .extendTo(let path):
            return extend(to: path, anchor: anchor, lead: lead, place: place, pictures: pictures)
        case .toggle(let path):
            return toggle(path, place: place, pictures: pictures)
        }
    }

    /// ⇧→ or ⇧←.
    private mutating func extend(
        forward: Bool, anchor: String, lead: String, place: [String: Int], pictures: [String]
    ) -> Bool {
        guard let from = place[anchor], let at = place[lead] else { return false }
        let way = forward ? 1 : -1
        let members = Set(paths.compactMap { place[$0] })
        if (at - from) * way < 0 {
            // Toward the anchor: the lead's picture goes, and the lead comes to the next picture of Survey on the way
            // there (the anchor at the latest), past one taken out between them.
            var next = at + way
            while next != from, !members.contains(next) { next += way }
            guard let index = paths.firstIndex(of: lead) else { return false }
            paths.remove(at: index)
            self.lead = pictures[next]
        } else {
            // Away from the anchor, or from the anchor itself: the next picture not in Survey yet comes in, those of
            // Survey's on the way passed over.
            guard paths.count < SurveyLayout.most else { return false }
            var next = at + way
            while pictures.indices.contains(next), members.contains(next) { next += way }
            guard pictures.indices.contains(next) else { return false }
            putIn(pictures[next], at: next, place: place)
            self.lead = pictures[next]
        }
        activateLead()
        return true
    }

    /// A ⇧-click on `path`: the run from the anchor to the lead gives way to the run from the anchor to `path`, as a
    /// list's ⇧-click does; pictures put in apart from that run stay. More than six is refused.
    private mutating func extend(
        to path: String, anchor: String, lead: String, place: [String: Int], pictures: [String]
    ) -> Bool {
        guard let from = place[anchor], let at = place[lead], let to = place[path] else { return false }
        let old = min(from, at)...max(from, at)
        let new = min(from, to)...max(from, to)
        let kept = paths.filter { place[$0].map { !old.contains($0) } ?? false }
        let indices = Set(kept.compactMap { place[$0] }).union(new)
        guard indices.count <= SurveyLayout.most else { return false }
        let added = indices.subtracting(Set(paths.compactMap { place[$0] }))
        paths = indices.sorted().map { pictures[$0] }
        for index in added.sorted() { putInOrder(pictures[index], at: index, place: place) }
        if !added.isEmpty { leftOut = 0 }
        self.lead = path
        activateLead()
        return true
    }

    /// A ⌘-click on `path`: one of Survey's goes, as ⌫ takes it out, and the last one can't; another comes in, up to
    /// six, active and the anchor from then on, as a list's ⌘-click is where its next ⇧ and arrow go from.
    private mutating func toggle(_ path: String, place: [String: Int], pictures: [String]) -> Bool {
        if paths.contains(path) {
            guard paths.count > 1 else { return false }
            takeOut(path)
            return true
        }
        guard paths.count < SurveyLayout.most, let index = place[path] else { return false }
        putIn(path, at: index, place: place)
        anchor = path
        lead = path
        activateLead()
        return true
    }

    /// `path`, at `index` among the pictures, comes in at its place in the list's order.
    private mutating func putIn(_ path: String, at index: Int, place: [String: Int]) {
        let at = paths.firstIndex { (place[$0] ?? .max) > index } ?? paths.count
        paths.insert(path, at: at)
        putInOrder(path, at: index, place: place)
        leftOut = 0
    }

    /// `path`, at `index` among the pictures, takes its place among those chosen, so a picture put back finds its
    /// place beside it: before the first chosen after it in the list. Those chosen that went from the list keep their
    /// places beside the others.
    private mutating func putInOrder(_ path: String, at index: Int, place: [String: Int]) {
        guard !order.contains(path) else { return }
        let at = order.firstIndex { place[$0].map { $0 > index } ?? false } ?? order.count
        order.insert(path, at: at)
    }

    private mutating func activateLead() {
        if let lead, let index = paths.firstIndex(of: lead) { active = index }
    }

    /// `path` left from `index` of `paths`: an end of Survey that went moves in toward the other, so ⇧→ and ⇧← go on
    /// from what is left as if it had never been put in. The lead comes to the picture beside it toward the anchor;
    /// the anchor to the one beside it toward the lead; both, when both went, to the active picture.
    private mutating func endsMoveIn(after path: String, leftFrom index: Int) {
        guard !paths.isEmpty else {
            anchor = nil
            lead = nil
            return
        }
        let wasAnchor = path == anchor
        let wasLead = path == lead
        if wasAnchor && wasLead {
            anchor = activePath
            lead = activePath
        } else if wasLead, let anchor, let from = paths.firstIndex(of: anchor) {
            lead = paths[from < index ? index - 1 : index]
        } else if wasAnchor, let lead, let to = paths.firstIndex(of: lead) {
            anchor = paths[to < index ? index - 1 : index]
        }
    }

    /// The place among `pictures` of each of `paths` found there; nil when one of `needing` isn't. One pass over
    /// `pictures`, which costs a key press less than a millisecond in a folder of thousands, and stops once all are
    /// found.
    private static func places(
        of paths: [String], in pictures: [String], needing: [String]? = nil
    ) -> [String: Int]? {
        let wanted = Set(paths)
        var place: [String: Int] = [:]
        for (index, picture) in pictures.enumerated() where wanted.contains(picture) {
            place[picture] = index
            if place.count == wanted.count { break }
        }
        guard (needing ?? paths).allSatisfy({ place[$0] != nil }) else { return nil }
        return place
    }
}
