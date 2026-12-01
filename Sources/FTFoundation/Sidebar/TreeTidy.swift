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
    /// The rows a long folder showed, its first and last folder, as drawn when the way through it last went to a
    /// folder among them: they stay as drawn while the way stays among them, by a click or a key, so nothing slides
    /// under the pointer or the selection. The way to a folder they don't show draws them again around it.
    private var spans: [DiskPath: Span] = [:]

    /// The first and last folder of a long folder's rows as drawn.
    public struct Span: Equatable, Sendable {
        public var first: String
        public var last: String

        public init(first: String, last: String) {
            self.first = first
            self.last = last
        }
    }

    public init() {}

    // MARK: Moves

    /// A folder was opened. `ownRowOpen`: its row was drawn open, so it counts as used; a closed or folded row stays as
    /// it was drawn.
    public mutating func moved(to path: String, ownRowOpen: Bool) {
        moves += 1
        stayed(at: path, ownRowOpen: ownRowOpen)
    }

    /// One move with no folder of its own: a walk through the tree with the arrow keys, counted once it ends.
    public mutating func countMove() {
        moves += 1
    }

    /// A long folder keeps its rows as drawn (`span`), or, with none, is drawn again around the way through it.
    public mutating func hold(_ parent: String, _ span: Span?) {
        spans[DiskPath(parent)] = span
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
        spans[DiskPath(path)] = nil
    }

    /// `path` is being opened while its subfolders, `children`, are drawn short (`rows` with `onScreen` the folder on
    /// screen before it): they stay so. One drawn whole stays whole.
    public mutating func opening(
        _ path: String, children: [String], onScreen: String, otherPane: String?, home: String,
        isOpen: (String) -> Bool
    ) {
        guard !TreePaths.same(path, onScreen) else { return }
        let shown = rows(
            of: path, children: children, onScreen: onScreen, otherPane: otherPane, home: home, isOpen: isOpen)
        if shown.contains(where: { if case .more = $0 { true } else { false } }) {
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
        spans = Dictionary(
            spans.map {
                (DiskPath(place($0.key.string)), Span(first: place($0.value.first), last: place($0.value.last)))
            },
            uniquingKeysWith: { _, last in last })
    }

    // MARK: Folding

    /// Whether the open folder at `path` is folded, with `onScreen` the folder the pane shows and `otherPane` the other
    /// pane's, if the tab shows two. Never a folder above the one on screen, nor one above the other pane's folder.
    /// The folder on screen, and the other pane's, fold by the same rule as the others: it is used as it is opened, unless its row was drawn
    /// folded, which then stays. A folder open before the tab's first move (a tab restored, or started from another)
    /// counts as used when the tab began. One with no trail and nothing open inside folds too, into a row drawn as a
    /// closed one: there is nothing in it to lose.
    public func isFolded(_ path: String, onScreen: String, otherPane: String?) -> Bool {
        if TreePaths.isWithinRoot(onScreen, path), !TreePaths.same(path, onScreen) { return false }
        if let otherPane, !otherPane.isEmpty, TreePaths.isWithinRoot(otherPane, path), !TreePaths.same(path, otherPane)
        {
            return false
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
    /// goes through shows one unbroken run of its folders: two on each side of the path, stretched to take in the other
    /// pane's way, the folders open in it (folded ones too: `isOpen`) and those shown by hand. The rest are one
    /// "N more" above the run and one below; a single folder left out is shown rather than counted. A long folder whose
    /// rows were kept as drawn (`hold`) shows those, stretched as above. A long folder the path has left shows the run
    /// around where it was last, until it folds. The folder on screen lists everything,
    /// unless it was drawn short as it was opened (`opening`): it then keeps its run, as opening a folder doesn't change
    /// how its subfolders are listed. The home folder (`home`) and a folder never been in list everything.
    public func rows(
        of parent: String, children: [String], onScreen: String, otherPane: String?, home: String = "",
        isOpen: (String) -> Bool = { _ in false }
    ) -> [Row] {
        let all = children.map { Row.folder($0) }
        let isOnScreen = TreePaths.same(parent, onScreen)
        guard children.count > Self.longFolderLimit, !isOnScreen || keptShort.contains(DiskPath(parent)),
            home.isEmpty || !TreePaths.same(parent, home)
        else { return all }
        let through =
            TreePaths.isWithinRoot(onScreen, parent) && !isOnScreen ? onScreen : lastInside[DiskPath(parent)]
        let center = through.flatMap { through in children.firstIndex(where: { TreePaths.isWithinRoot(through, $0) }) }
        var low: Int
        var high: Int
        if let span = spans[DiskPath(parent)],
            let first = children.firstIndex(where: { TreePaths.same($0, span.first) }),
            let last = children.firstIndex(where: { TreePaths.same($0, span.last) }), first <= last
        {
            // As drawn, taking in the way through it if it has moved past them.
            low = min(first, center ?? first)
            high = max(last, center ?? last)
        } else if let center {
            low = max(0, center - Self.neighbours)
            high = min(children.count - 1, center + Self.neighbours)
        } else {
            return all
        }
        for (index, child) in children.enumerated()
        where isOpen(child) || revealed.contains(DiskPath(child))
            || otherPane.map({ !$0.isEmpty && TreePaths.isWithinRoot($0, child) }) == true
        {
            low = min(low, index)
            high = max(high, index)
        }
        // One folder alone beyond the run is shown: "1 more" would take its row anyway.
        if low == 1 { low = 0 }
        if high == children.count - 2 { high = children.count - 1 }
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
    /// click on its name doesn't lose the way back in.
    public func shape(
        folds: Bool, shortens: Bool, onScreen: String, otherPane: String?, home: String,
        isOpen: @escaping (String) -> Bool
    ) -> TreeShape {
        let tidy = self
        return TreeShape(
            isFolded: { folds && tidy.isFolded($0, onScreen: onScreen, otherPane: otherPane) },
            trail: { tidy.trail(of: $0) },
            rows: { parent, children in
                guard shortens else { return children.map { .folder($0) } }
                return tidy.rows(
                    of: parent, children: children, onScreen: onScreen, otherPane: otherPane, home: home,
                    isOpen: isOpen)
            })
    }
}
