import Foundation

/// What a tab's folder tree knows of how it was used, for Fold Folders You've Left and Shorten Long Folders: when each
/// open folder was last used, where in it, and which folders a long folder hid were shown. Paths are told
/// apart byte for byte, as the tree tells its folders apart.
///
/// A move is opening a folder in the pane, however it was opened. A folder is used when the folder opened is inside it,
/// or when it is opened while its own row is drawn open, or when it is opened or unfolded by hand. Opening a folder
/// never opens or closes its own row: only a hand does that.
public struct TreeTidy: Equatable, Sendable {
    /// A branch folds once it hasn't been used for this many moves.
    public static let foldAfterMoves = 2
    /// A folder with more subfolders than this is long.
    public static let longFolderLimit = 9
    /// How many folders a long folder shows on each side of the path through it.
    public static let neighbours = 2

    /// How many moves the tab has made.
    public private(set) var moves = 0
    /// The move at which each folder was last used.
    private var lastUsed: [DiskPath: Int] = [:]
    /// The folder last opened inside each folder.
    private var lastInside: [DiskPath: String] = [:]
    /// Folders of long folders shown by hand ("N more"), until their folder is closed.
    private var revealed: Set<DiskPath> = []
    /// Long folders opened while drawn short: opening a folder doesn't change how its subfolders are listed, so they
    /// stay short while on screen, until closed. Otherwise the folder on screen lists everything.
    private var keptShort: Set<DiskPath> = []
    /// Each long folder's run: the stretch of its folders it shows while the way goes through it, by its first and
    /// last folder. Made around the way, two on each side, as the way goes to a folder in it; kept while the keyboard
    /// steps among the folders shown, so the rows don't slide under the selection and "N more" can be reached
    /// (`enterRuns`).
    private var runs: [DiskPath: Run] = [:]

    /// The first and last folder of a long folder's run.
    struct Run: Equatable, Sendable {
        var first: String
        var last: String
    }

    public init() {}

    // MARK: Moves

    /// A folder was opened. `ownRowOpen`: its row was drawn open, so it counts as used; a closed or folded row stays as
    /// it was drawn.
    public mutating func moved(to path: String, ownRowOpen: Bool) {
        moves += 1
        stayed(at: path, ownRowOpen: ownRowOpen)
    }

    /// The way now goes to `path`: each long folder on it (`children` gives a folder's subfolders, nil for one not
    /// listed) has its run made again, two on each side of the folder the way goes through, as a click shows the
    /// folders around it. Reached otherwise (`keepingShown`: a step of the keyboard, a name typed, the pane, Go), the
    /// run is kept while that folder is among those shown, the run taking it in.
    public mutating func enterRuns(
        toward path: String, keepingShown: Bool, children: (String) -> [String]?, otherPane: String?,
        isOpen: (String) -> Bool
    ) {
        for folder in Self.ancestors(of: path) {
            guard let folders = children(folder), folders.count > Self.longFolderLimit,
                let way = folders.firstIndex(where: { TreePaths.isWithinRoot(path, $0) })
            else { continue }
            // The run it has, or, with none kept yet (the folder wasn't listed when the way first went through it), the
            // two on each side of where the way last went through it, which is what it shows.
            let last = lastInside[DiskPath(folder)].flatMap { inside in
                folders.firstIndex { TreePaths.isWithinRoot(inside, $0) }
            }
            let kept = run(of: folder, children: folders) ?? last.map { window(around: $0, count: folders.count) }
            if keepingShown, let kept,
                shownRange(children: folders, base: kept, through: nil, otherPane: otherPane, isOpen: isOpen)
                    .contains(way)
            {
                runs[DiskPath(folder)] = Run(
                    first: folders[min(kept.lowerBound, way)], last: folders[max(kept.upperBound, way)])
            } else {
                let made = window(around: way, count: folders.count)
                runs[DiskPath(folder)] = Run(first: folders[made.lowerBound], last: folders[made.upperBound])
            }
        }
    }

    /// Two on each side of the folder at `index`, of `count`.
    private func window(around index: Int, count: Int) -> ClosedRange<Int> {
        max(0, index - Self.neighbours)...min(count - 1, index + Self.neighbours)
    }

    /// The run of `parent` as indices into `children`; nil for none, or one whose folders are gone.
    private func run(of parent: String, children: [String]) -> ClosedRange<Int>? {
        guard let run = runs[DiskPath(parent)],
            let first = children.firstIndex(where: { TreePaths.same($0, run.first) }),
            let last = children.firstIndex(where: { TreePaths.same($0, run.last) }), first <= last
        else { return nil }
        return first...last
    }

    /// The folders a long folder shows, as indices: `base` (its run), taking in `through`, the folders open in it,
    /// those shown by hand, the other pane's way and the ways to `showing`; a single folder left out beyond it is
    /// shown rather than counted.
    private func shownRange(
        children: [String], base: ClosedRange<Int>, through: Int?, otherPane: String?, showing: [String] = [],
        isOpen: (String) -> Bool
    ) -> ClosedRange<Int> {
        var low = min(base.lowerBound, through ?? base.lowerBound)
        var high = max(base.upperBound, through ?? base.upperBound)
        // The folders on the ways, in one set: a child is looked up once, however many folders were opened.
        let ways = TreePaths.foldersHolding(([otherPane].compactMap { $0 } + showing).filter { !$0.isEmpty })
        for (index, child) in children.enumerated() {
            let key = DiskPath(child)
            guard isOpen(child) || revealed.contains(key) || ways.contains(key) else { continue }
            low = min(low, index)
            high = max(high, index)
        }
        // One folder alone beyond the run is shown: "1 more" would take its row anyway.
        if low == 1 { low = 0 }
        if high == children.count - 2 { high = children.count - 1 }
        return low...high
    }

    /// The folder on screen was shown again, or first, without a move (a tab's first folder, a folder read again): its
    /// way counts as used now.
    public mutating func stayed(at path: String, ownRowOpen: Bool) {
        for folder in Self.ancestors(of: path) {
            lastUsed[DiskPath(folder)] = moves
            lastInside[DiskPath(folder)] = path
        }
        if ownRowOpen { lastUsed[DiskPath(path)] = moves }
    }

    /// A folder was opened or unfolded by hand: it counts as used now.
    public mutating func used(_ path: String) {
        lastUsed[DiskPath(path)] = moves
    }

    /// A folded row is opened: the folders it kept open, from `path` down, count as used now and come back with it.
    public mutating func unfold(_ path: String, keptOpen: [String]) {
        used(path)
        for folder in keptOpen where TreePaths.isWithinRoot(folder, path) { lastUsed[DiskPath(folder)] = moves }
    }

    /// A folder was closed by hand: the folders shown in it by "N more" are hidden again.
    public mutating func closed(_ path: String) {
        revealed = revealed.filter { folder in
            TreePaths.parent(of: folder.string).map { !TreePaths.same($0, path) } ?? true
        }
        keptShort.remove(DiskPath(path))
        runs[DiskPath(path)] = nil
    }

    /// `path` is being opened while its subfolders, `children`, are drawn short (`rows` with `onScreen` the folder on
    /// screen before it, and `showing` those drawn as it is): they stay so. One drawn whole stays whole, and so does
    /// one not drawn at all (`drawn` false: its row folded, which shows none of its subfolders), so unfolding it lists
    /// everything.
    public mutating func opening(
        _ path: String, drawn: Bool, children: [String], onScreen: String, otherPane: String?, home: String,
        showing: [String] = [], isOpen: (String) -> Bool
    ) {
        guard !TreePaths.same(path, onScreen) else { return }
        let shown = rows(
            of: path, children: children, onScreen: onScreen, otherPane: otherPane, home: home, showing: showing,
            isOpen: isOpen)
        if drawn, shown.contains(where: { if case .more = $0 { true } else { false } }) {
            keptShort.insert(DiskPath(path))
        } else {
            keptShort.remove(DiskPath(path))
        }
    }

    // MARK: Folders moved

    /// Folders were renamed or moved: what is known of each goes with it to `place(path)`, its new path.
    public mutating func follow(_ place: (String) -> String) {
        func moved<Value>(_ values: [DiskPath: Value]) -> [DiskPath: Value] {
            Dictionary(values.map { (DiskPath(place($0.key.string)), $0.value) }, uniquingKeysWith: { _, last in last })
        }
        lastUsed = moved(lastUsed)
        lastInside = moved(lastInside).mapValues(place)
        revealed = Set(revealed.map { DiskPath(place($0.string)) })
        keptShort = Set(keptShort.map { DiskPath(place($0.string)) })
        runs = Dictionary(
            runs.map {
                (DiskPath(place($0.key.string)), Run(first: place($0.value.first), last: place($0.value.last)))
            },
            uniquingKeysWith: { _, last in last })
    }

    // MARK: Folding

    /// Whether the open folder at `path` is folded, with `onScreen` the folder the pane shows and `otherPane` the other
    /// pane's, if the tab shows two. Never a folder above the one on screen, nor one above the other pane's folder.
    /// The folder on screen, and the other pane's, fold by the same rule as the others: it is used as it is opened, unless its row was drawn
    /// folded, which then stays. A folder open before the tab's first move (a tab restored, or started from another)
    /// counts as used when the tab began. One with no trail and nothing open inside folds too, into a row drawn as a
    /// closed one: there is nothing in it to lose. Nor does a folder above one of `showing`, whose ways are drawn as
    /// the way to the folder on screen is.
    public func isFolded(_ path: String, onScreen: String, otherPane: String?, showing: [String] = []) -> Bool {
        for kept in [onScreen, otherPane] + showing {
            if let kept, !kept.isEmpty, TreePaths.isWithinRoot(kept, path), !TreePaths.same(path, kept) { return false }
        }
        return moves - (lastUsed[DiskPath(path)] ?? 0) >= Self.foldAfterMoves
    }

    /// The folder last opened inside `path`, as the names from `path` down to it: what a folded row's trail shows.
    public func trail(of path: String) -> [String]? {
        guard let inside = lastInside[DiskPath(path)] else { return nil }
        let chain = Self.ancestors(of: inside) + [inside]
        guard let start = chain.firstIndex(where: { TreePaths.same($0, path) }), start + 1 < chain.count else {
            return nil
        }
        return chain[(start + 1)...].map(TreePaths.segmentName)
    }

    /// The folder a folded row's trail opens.
    public func lastInside(_ path: String) -> String? { lastInside[DiskPath(path)] }

    // MARK: Long folders

    /// A row of a folder's subfolders as the tree lists them.
    public enum Row: Equatable, Sendable {
        case folder(String)
        /// Folders left out, `count` of them, the first of them the folder's subfolder at `first`.
        case more(count: Int, first: Int)
    }

    /// The subfolders `children` of `parent` as the tree lists them. A long folder the path to the folder on screen
    /// goes through shows one unbroken run of its folders: its run (`enterRuns`; with none, two on each side of the
    /// path), stretched to take in the path, the other pane's way, the folders open in it (folded ones too: `isOpen`)
    /// and those shown by hand. The rest are one "N more" above the run and one below; a single folder left out is
    /// shown rather than counted. A long folder the path has left shows its run, until it folds. The folder on screen
    /// lists everything, unless it was drawn short as it was opened (`opening`): it then keeps its run, as opening a
    /// folder doesn't change how its subfolders are listed. The home folder (`home`) and a folder never been in list
    /// everything. The folders of `showing` are listed as the folder on screen is, and the ways to them taken in.
    public func rows(
        of parent: String, children: [String], onScreen: String, otherPane: String?, home: String = "",
        showing: [String] = [], isOpen: (String) -> Bool = { _ in false }
    ) -> [Row] {
        let all = children.map { Row.folder($0) }
        let isOnScreen = ([onScreen] + showing).contains { TreePaths.same(parent, $0) }
        guard children.count > Self.longFolderLimit, !isOnScreen || keptShort.contains(DiskPath(parent)),
            home.isEmpty || !TreePaths.same(parent, home)
        else { return all }
        let through =
            TreePaths.isWithinRoot(onScreen, parent) && !isOnScreen ? onScreen : lastInside[DiskPath(parent)]
        let center = through.flatMap { through in children.firstIndex(where: { TreePaths.isWithinRoot(through, $0) }) }
        // Its run, or, with none kept, two on each side of the way through it.
        guard
            let base = run(of: parent, children: children) ?? center.map({ window(around: $0, count: children.count) })
        else { return all }
        let shown = shownRange(
            children: children, base: base, through: center, otherPane: otherPane, showing: showing, isOpen: isOpen)
        let low = shown.lowerBound
        let high = shown.upperBound
        var rows: [Row] = []
        if low > 0 { rows.append(.more(count: low, first: 0)) }
        rows += children[low...high].map { .folder($0) }
        if high < children.count - 1 { rows.append(.more(count: children.count - 1 - high, first: high + 1)) }
        return rows
    }

    /// "N more" was clicked: the folders it stood for show, until their folder is closed.
    public mutating func reveal(_ folders: [String]) {
        for folder in folders { revealed.insert(DiskPath(folder)) }
    }

    // MARK: Paths

    /// The folders `path` is inside, from the top of its disk down; none for `/`.
    static func ancestors(of path: String) -> [String] {
        var chain: [String] = []
        var current = TreePaths.parent(of: path)
        while let folder = current {
            chain.append(folder)
            current = TreePaths.parent(of: folder)
        }
        return chain.reversed()
    }
}

/// How tidying shapes the tree as it is drawn: which open folders are folded and what their trails say, and how each
/// open folder lists its subfolders.
public struct TreeShape {
    public var isFolded: (String) -> Bool
    public var trail: (String) -> [String]?
    public var rows: (_ parent: String, _ children: [String]) -> [TreeTidy.Row]

    public init(
        isFolded: @escaping (String) -> Bool, trail: @escaping (String) -> [String]?,
        rows: @escaping (String, [String]) -> [TreeTidy.Row]
    ) {
        self.isFolded = isFolded
        self.trail = trail
        self.rows = rows
    }
}

extension TreeTidy {
    /// The shape the options give the tree: folding and shortening each only while turned on. `isOpen` says which
    /// folders are open (folded ones too). A folded row keeps its trail while it is the folder on screen too, so a
    /// click on its name doesn't lose the way back in. `showing`: folders drawn as the folder on screen is, their ways
    /// and their own subfolders, as those opened are while the tree keeps its shape for the folder before them.
    public func shape(
        folds: Bool, shortens: Bool, onScreen: String, otherPane: String?, home: String, showing: [String] = [],
        isOpen: @escaping (String) -> Bool
    ) -> TreeShape {
        let tidy = self
        return TreeShape(
            isFolded: { folds && tidy.isFolded($0, onScreen: onScreen, otherPane: otherPane, showing: showing) },
            trail: { tidy.trail(of: $0) },
            rows: { parent, children in
                guard shortens else { return children.map { .folder($0) } }
                return tidy.rows(
                    of: parent, children: children, onScreen: onScreen, otherPane: otherPane, home: home,
                    showing: showing, isOpen: isOpen)
            })
    }
}
