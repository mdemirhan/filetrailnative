import Foundation

/// Typing in the folder tree filters it, as typing in the file list does: the rows whose names match the text, Fuzzy or
/// Contains (`NameMatcher`), each with the rows above it, and the way to the folder on screen. It looks only at the
/// rows the tree has to show: a folded row is matched by its own name, and what it keeps isn't looked in; a closed
/// folder's subfolders, never listed, aren't either. Long folders are shown whole while the tree is filtered
/// (`SidebarModel`), so what their "N more" stood for is looked in.
public enum TreeFilter {
    /// The rows of `shaped` the filter keeps, in their order: the folders, favorites and places in Locations whose
    /// labels match `query` in `mode`, with their marks; the rows above each of them, and the way to `onScreen`, dimmed
    /// (`isFilterContext`), and the ways to `alsoKept` as well. Headings stay over the rows kept under them; a "N more" never does. A row kept is drawn
    /// open while rows are kept under it, closed otherwise. Empty with no text, and when no row matches.
    public static func presentation(
        _ shaped: TreePresentation, query: String, mode: NameMatchMode, onScreen: String, alsoKept: [String] = []
    ) -> TreePresentation {
        guard let matcher = NameMatcher(query, mode: mode) else { return TreePresentation() }
        let ways = ([onScreen] + alsoKept).filter { !$0.isEmpty }
        // By the rows' places in the list, each row's id looked up once: a tree of thousands of folders is filtered
        // at every key.
        let ids = shaped.visibleItemIDs
        let count = ids.count
        var place: [TreeItemID: Int] = [:]
        place.reserveCapacity(count)
        for (index, id) in ids.enumerated() where place[id] == nil { place[id] = index }
        let items = ids.map { shaped.items[$0] }
        let parent = items.map { item in item?.parentID.flatMap { place[$0] } }
        var kept = [Bool](repeating: false, count: count)
        var marks = [[HighlightRange]?](repeating: nil, count: count)
        var matched = false
        func keepWithParents(_ index: Int) {
            var next: Int? = index
            while let current = next, !kept[current] {
                kept[current] = true
                next = parent[current]
            }
        }
        for index in 0..<count {
            guard let item = items[index], isCandidate(item) else { continue }
            if matcher.matches(item.label) {
                marks[index] = matcher.marks(in: item.label)
                matched = true
                keepWithParents(index)
            } else if item.kind == .filesystem, let path = item.path,
                ways.contains(where: { TreePaths.isWithinRoot($0, path) })
            {
                keepWithParents(index)
            }
        }
        // With no row matching, nothing is shown: the bar says so, as the list's does.
        guard matched else { return TreePresentation() }
        var hasKeptChild = [Bool](repeating: false, count: count)
        for index in 0..<count where kept[index] {
            if let up = parent[index] { hasKeptChild[up] = true }
        }
        var result = TreePresentation()
        result.items.reserveCapacity(kept.count { $0 })
        for index in 0..<count where kept[index] {
            guard var item = items[index] else { continue }
            let id = ids[index]
            let isMatch = marks[index] != nil
            item.marks = marks[index] ?? []
            item.isFilterContext = !isMatch && !id.isHeading
            // A row is open while rows are kept under it; a folded one stays folded, as nothing under it is shown, and
            // is drawn without its trail, as a closed row: the filter opens nothing a trail would go to.
            if item.folded {
                item.trail = nil
            } else {
                item.expanded = hasKeptChild[index]
            }
            result.items[id] = item
            result.visibleItemIDs.append(id)
        }
        return result
    }

    /// Whether a row can match: a folder, a favorite or a place in Locations; never a heading or a "N more".
    public static func isCandidate(_ item: TreePresentationItem) -> Bool {
        switch item.kind {
        case .filesystem, .favorite, .location: true
        case .favoritesRoot, .locationsRoot, .more: false
        }
    }

    /// The rows of `filtered` that match.
    public static func matches(in filtered: TreePresentation) -> [TreeItemID] {
        filtered.visibleItemIDs.filter { filtered.items[$0].map { !$0.marks.isEmpty } ?? false }
    }

    /// The rows the keyboard moves among while the tree is filtered: every row shown but the headings.
    public static func steps(in filtered: TreePresentation) -> [TreeItemID] {
        filtered.visibleItemIDs.filter { !$0.isHeading }
    }

    private struct Entry: ListFilterEntry {
        var id: TreeItemID
        var name: String
    }

    /// The row the filter selects, as the list's does (`ListFilter.selection`): the first name that starts with the
    /// text, then the first that contains it, then the best fit, looked through from `from` down and on round from the
    /// top, so a match near where the keyboard is comes before one of the same name elsewhere. `from` is a row of
    /// `order` (the tree's rows before it was filtered, or as filtered), and is looked at first itself: a name typed
    /// further stays on its row while it matches. Nil when nothing matches.
    public static func selection(
        in filtered: TreePresentation, query: String, mode: NameMatchMode, from: TreeItemID?, order: [TreeItemID]
    ) -> TreeItemID? {
        let matched = matches(in: filtered)
        guard !matched.isEmpty else { return nil }
        let position = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        let start = from.flatMap { position[$0] } ?? 0
        // Matches at or after the start first, in order, then those before it.
        let rotated =
            matched.filter { (position[$0] ?? Int.max) >= start } + matched.filter { (position[$0] ?? Int.max) < start }
        let entries = rotated.compactMap { id in filtered.items[id].map { Entry(id: id, name: $0.label) } }
        return ListFilter.selection(in: entries, query: query, mode: mode)?.id
    }
}
