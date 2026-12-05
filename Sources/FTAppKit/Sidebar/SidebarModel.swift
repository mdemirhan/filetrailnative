import FTFileSystem
import FTFoundation
import Foundation

/// How a folder is opened from the sidebar, or from anywhere else.
struct SidebarOpen: Equatable {
    enum Origin: Equatable {
        /// The path bar, Go To, a double-click in the list, Back…: the folder's own row is selected.
        case other
        /// A folder row of the tree.
        case folder
        /// A link to a folder: its row stays selected, and the tree stays where it is.
        case alias
        case favorite(TreeItemID)
        case location(TreeItemID)
    }

    var origin: Origin = .other
    /// "Use as Tree Root" and Go ▸ Home: the tree starts again at the folder.
    var rerootTree = false
    /// The folder is a new step of the history.
    var pushesHistory = true
    /// Reads the tree's branch to the folder again.
    var forceTreeReload = false
    /// Reveal in Tree: the folder already on screen overwrites its own step of the history instead of adding one.
    var replacesFolderOnScreen = false
    /// A write ended (its `treeSelectionPath`): this row is selected in place of the folder's own.
    var selectingRow: String?
    /// A step of the arrow keys (or Page Up/Down) through the tree: looking around, not a move, so nothing folds.
    var isArrowStep = false
    /// A click on the folder's row (or Space, which does what a click does): the long folders on the way make their
    /// runs again around it, even when it is among the folders they show. Reached any other way (typed, the pane, Go,
    /// a key), a folder shown keeps the runs as they are. While the tree waits to tidy (`SidebarModel.holdTidy`), the
    /// move waits with it, as a key's does; any other open tidies first.
    var byClick = false
    /// A match of the name being typed in the separate Favorites list: the matches of one name are one move
    /// (`SidebarModel.noteMove`). Any other open ends the name.
    var byTypeahead = false
    /// Opened by a key in the tree that is no step (⌘↓ onto a folded row's trail, Return on a row of the filtered
    /// tree): a move, which waits with the tree as a click's does.
    var byKey = false
    /// Opened from the filtered tree (Space, a click) without ending the filter: any other folder opened ends it.
    var fromFilter = false

    static let other = SidebarOpen()
}

/// The row a context menu is open for: it gets a ring, and the selection stays on the folder being shown.
struct SidebarMenuTarget: Equatable {
    enum Kind { case favorite, treeFolder }
    var path: String
    var subview: SidebarSubview
    var kind: Kind

    /// By the path's bytes: a menu opened for a folder whose path differs only in how an accent is stored is open
    /// for another row.
    static func == (left: SidebarMenuTarget, right: SidebarMenuTarget) -> Bool {
        TreePaths.same(left.path, right.path) && left.subview == right.subview && left.kind == right.kind
    }
}

/// The state of one tab's sidebar: its tree, selection, open sections and typed prefix, and what to do when a row is
/// opened. It has no views; `SidebarViewController` draws it.
@MainActor
final class SidebarModel {
    // MARK: What the window tells

    var homePath = "" { didSet { dropPresentations() } }
    var favorites: [FavoritePreference] = [] { didSet { dropPresentations() } }
    var placement: FavoritesPlacement = .integrated { didSet { dropPresentations() } }
    var singleClickExpand = false
    var includeHidden = false
    /// The folder on screen.
    var currentPath = "" { didSet { dropPresentations() } }
    private(set) var volumes: [SidebarVolume] = [] { didSet { dropPresentations() } }
    /// What the startup disk is called.
    var startupDiskName: () -> String = { VolumePaths.defaultStartupDiskName }
    /// Whether a folder has the flag that hides it, which its path doesn't tell.
    var hasHiddenFlag: (_ path: String) async -> Bool = { _ in false }
    /// How the tree behaves (View ▸ Folder Tree): the app's.
    var options = FolderTreeOptions.defaults { didSet { dropPresentations() } }
    /// The folder the tab's other pane shows, while it shows two: its branch never folds.
    var otherPanePath: String? { didSet { dropPresentations() } }
    /// Reads a folder's subfolders, the hidden ones too when asked.
    var readChildren: (_ path: String, _ includeHidden: Bool) async throws -> [TreePaths.Child] = { _, _ in
        []
    }
    /// The folder at a path as its listing spells it, which is how the tree's rows spell theirs; nil when it can't be
    /// listed.
    var listedPath: (_ path: String) async -> String? = { _ in nil }
    /// Opens the folder at a row's path in the window.
    var openFolder: (_ path: String, _ open: SidebarOpen) -> Void = { _, _ in }
    /// The state changed: the views draw it again.
    var onChange: () -> Void = {}
    /// Saves a change of the favorites (reorder).
    var onFavoritesChanged: ([FavoritePreference]) -> Void = { _ in }
    /// A section was opened or closed by hand, or the sub-view used last changed.
    var onSectionsChanged: () -> Void = {}
    /// Schedules `fire` after `milliseconds`; the returned function cancels it.
    var schedule: (_ milliseconds: Int, _ fire: @escaping @MainActor () -> Void) -> (() -> Void) = {
        milliseconds, fire in
        let item = DispatchWorkItem { MainActor.assumeIsolated { fire() } }
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(milliseconds), execute: item)
        return { item.cancel() }
    }

    // MARK: The tab's sidebar

    private(set) var rootPath = "" { didSet { dropPresentations() } }
    /// The top is as a tab kept it, and nothing has been opened in it since: an earlier launch may have spelled an
    /// accent in it otherwise than its listing does (`takeListedSpellingOfKeptRoot`).
    private var rootIsAsKept = false
    private(set) var nodes = TreeNodes() { didSet { dropPresentations() } }
    private(set) var selected: TreeItemID?
    /// The row just pressed, shown selected before its folder has opened.
    private(set) var optimistic: TreeItemID?
    /// The row the folder on screen selected as it arrived, and the part of the sidebar it is in: selected again when
    /// the pane stays where it is after a row was chosen (`openDeclined`).
    private var rowOnScreen: (id: TreeItemID?, subview: SidebarSubview) = (nil, .tree)
    private(set) var subview: SidebarSubview = .tree
    private(set) var favoritesExpanded = true { didSet { dropPresentations() } }
    private(set) var locationsExpanded = true { didSet { dropPresentations() } }
    var menuTarget: SidebarMenuTarget? {
        didSet { if menuTarget != oldValue { onChange() } }
    }
    /// The name typed in the separate Favorites list, which selects the first favorite or place it starts.
    private(set) var typeaheadQuery = ""
    /// How the tree was used, for folding and long folders, the moves a hold keeps waiting aside.
    private(set) var tidy = TreeTidy() { didSet { dropPresentations() } }

    // MARK: The filter

    /// The text typed in the tree, which filters it (`TreeFilter`); empty while it isn't filtered.
    private(set) var filter = ListFilterTyping() { didSet { dropPresentations() } }
    /// How the text matches, Fuzzy or Contains: the tab's, saved with it.
    private(set) var filterMode = NameMatchMode.fuzzy { didSet { dropPresentations() } }
    /// The row the keyboard is on while the tree is filtered: the arrows and the text move it, and nothing opens until
    /// Space, Return, → or a click.
    private(set) var filterSelection: TreeItemID?
    /// A click opened a row of the filtered tree: the filter ends as the tree tidies, when the pointer or the keyboard
    /// leaves it, so no row goes from under the pointer.
    private(set) var filterEndsOnTidy = false
    /// The long folders are listed whole, from the first letter typed in the tree until it next tidies with no filter:
    /// what their "N more" stood for is looked in, and stays shown when the filter is cleared.
    private(set) var longFoldersWhole = false { didSet { dropPresentations() } }
    /// The folder the tree asked the window to open just before the first letter, which the window may show only
    /// after it: its arriving doesn't end the filter, as another folder opened elsewhere does.
    private var openedBeforeFilter: String?
    /// The folders on screen before each click on a row of the filtered tree: their ways stay shown while the filter
    /// waits for the pointer to leave, so the rows are only added to, as a click's rows are, and none goes from under
    /// the pointer. A text typed takes them away.
    private var filterKeptWays: [String] = [] { didSet { dropPresentations() } }
    /// The mode was chosen in the filter's bar: the tab saves it, and new tabs start with it.
    var onFilterModeChanged: (NameMatchMode) -> Void = { _ in }

    /// The tree is filtered by a text typed in it.
    var isFiltering: Bool { filter.isActive }

    /// A click or a key in the tree waits to tidy it until the pointer or the keyboard leaves the tree (`holdTidy`): the
    /// tree is shaped for the folders on screen when the first click or key came, its rows only added to, by the
    /// branches opened and the "N more" shown, and the moves made meanwhile are counted once it lets go (`releaseTidy`).
    private struct TidyHold {
        var onScreen: String
        var otherPane: String?
        /// The folders opened meanwhile, drawn as the folder on screen is, so the rows are only added to.
        var opened: [String] = []
        /// The moves made meanwhile and what a hand did among them, in the order they came: a folder opened by hand
        /// after two moves counts as used after them, not before.
        var steps: [Step] = []
    }

    /// What a hold keeps to count once it lets go.
    private enum Step {
        case move(Move)
        /// `afterNextMove`: done as the keyboard went to a folder the window had yet to show (→ in the filtered tree
        /// opens the row's branch as it goes), it counts after the move that comes next, as Return then → count; with
        /// no move after it, at the end.
        case byHand(HandUse, afterNextMove: Bool)
    }

    /// What a hand did to a folder of the tree, as tidying counts it: done at once, and done again in its place among
    /// the moves a hold lets go of, so it counts at the move it came after.
    private enum HandUse {
        case used(String)
        case unfolded(String, keptOpen: [String])
        case closed(String)

        func apply(to tidy: inout TreeTidy) {
            switch self {
            case .used(let path): tidy.used(path)
            case .unfolded(let path, let keptOpen): tidy.unfold(path, keptOpen: keptOpen)
            case .closed(let path): tidy.closed(path)
            }
        }

        func moved(_ place: (String) -> String) -> HandUse {
            switch self {
            case .used(let path): .used(place(path))
            case .unfolded(let path, let keptOpen): .unfolded(place(path), keptOpen: keptOpen.map(place))
            case .closed(let path): .closed(place(path))
            }
        }
    }

    /// A move as tidying counts it, worked out as the folder was opened.
    private struct Move {
        var path: String
        /// A move to another folder, not a step of the arrow keys: the tree's moves go up by one.
        var counts: Bool
        /// A click: the long folders on the way make their runs again around it.
        var byClick: Bool
        /// The folder's own row was drawn open, so it counts as used.
        var ownRowOpen: Bool
    }

    private var hold: TidyHold? { didSet { dropPresentations() } }

    /// The tree waits to tidy, as a click or a key in it left it.
    var holdsTidy: Bool { hold != nil }

    /// Something waits for the tree's next tidy: what a click or a key held, or the long folders a filter listed whole,
    /// once no filter is typed.
    var waitsToTidy: Bool { hold != nil || filterEndsOnTidy || (longFoldersWhole && !isFiltering) }

    /// A click or a key in the tree: from now until `releaseTidy`, the tree keeps the shape it has, and the moves made
    /// wait.
    func holdTidy() {
        guard hold == nil else { return }
        hold = TidyHold(onScreen: shapedOnScreen, otherPane: otherPanePath)
    }

    /// The pointer or the keyboard left the tree, or something else opened a folder: the moves made while the tree
    /// waited are counted, in order, and it is shaped for the folder on screen. True when it was waiting. The views are
    /// told by whoever let go.
    @discardableResult
    func releaseTidy() -> Bool {
        // A filter a click opened a row of ends as the tree tidies; the long folders listed whole for a filter are
        // shortened again once no filter is typed.
        // While a text is typed the tree keeps waiting, so nothing folds under the filter: it tidies once the filter
        // ends.
        if isFiltering, !filterEndsOnTidy { return false }
        var changed = false
        if filterEndsOnTidy {
            endFilter()
            changed = true
        }
        if !isFiltering, longFoldersWhole {
            longFoldersWhole = false
            changed = true
        }
        guard let held = hold else { return changed }
        hold = nil
        replay(held.steps, in: &tidy)
        dropKeptWaysOffTheWay()
        return true
    }

    /// The moves a hold kept, counted in order, with what a hand did among them done again in its place.
    private func replay(_ steps: [Step], in tidy: inout TreeTidy) {
        var afterNextMove: [HandUse] = []
        for step in steps {
            switch step {
            case .move(let move):
                count(move, in: &tidy)
                for use in afterNextMove { use.apply(to: &tidy) }
                afterNextMove = []
            case .byHand(let use, afterNextMove: false):
                use.apply(to: &tidy)
            case .byHand(let use, afterNextMove: true):
                afterNextMove.append(use)
            }
        }
        for use in afterNextMove { use.apply(to: &tidy) }
    }

    /// A folder opened while the tree waits, drawn as the folder on screen is: listed once.
    private func keepOpened(_ path: String) {
        guard let held = hold, !held.opened.contains(where: { TreePaths.same($0, path) }) else { return }
        hold?.opened.append(path)
    }

    /// A hand used a folder: counted now, and while the tree waits to tidy, again in its place among the moves.
    private func byHand(_ use: HandUse) {
        use.apply(to: &tidy)
        hold?.steps.append(.byHand(use, afterNextMove: handUsesAfterNextMove))
    }

    /// While set, what a hand does to the tree counts after the move that comes next (`Step.byHand`).
    private var handUsesAfterNextMove = false

    /// A hidden folder or a package listed only for the way to the folder the tree waited with, and no longer on the
    /// way to the folder on screen, goes from its folder's list, as reading it again would take it out.
    private func dropKeptWaysOffTheWay() {
        for node in nodes.all {
            for kept in [node.forcedVisibleHiddenChildPath, node.forcedVisiblePackageChildPath].compactMap({ $0 })
            where !TreePaths.isWithinRoot(currentPath, kept) {
                update(node.path) { node in
                    node.childPaths.removeAll { TreePaths.same($0, kept) }
                    if node.forcedVisibleHiddenChildPath.map({ TreePaths.same($0, kept) }) == true {
                        node.forcedVisibleHiddenChildPath = nil
                    }
                    if node.forcedVisiblePackageChildPath.map({ TreePaths.same($0, kept) }) == true {
                        node.forcedVisiblePackageChildPath = nil
                    }
                }
            }
        }
    }

    /// How the tree was used, the moves a hold keeps waiting counted: what a tab keeps, or starts another from.
    var keptTidy: TreeTidy {
        var kept = tidy
        replay(hold?.steps ?? [], in: &kept)
        return kept
    }

    /// The row shown as selected: the one just pressed, or the tree's selection.
    var currentItemID: TreeItemID? { optimistic ?? selected }

    /// The tree is drawing folders read again: nothing was asked to come into view, so the rows on screen stay put.
    private(set) var isApplyingBranches = false
    private var treeRequests: [ExactKeyBox: Int] = [:]
    private var nextRequestID = 0
    /// Counts the tab's navigations: an answer for an older one is dropped.
    private var viewVersion = 0
    private var cancelTypeaheadTimer: (() -> Void)?

    /// A path as a key, spelled exactly.
    typealias ExactKeyBox = DiskPath

    // MARK: Setting up

    /// A tab opened with its sidebar as it was saved: its top, the row selected, the sections open.
    func restore(
        rootPath: String, selected: TreeItemID?, subview: SidebarSubview, favoritesExpanded: Bool,
        locationsExpanded: Bool
    ) {
        self.rootPath = rootPath
        rootIsAsKept = !rootPath.isEmpty
        self.selected = selected
        self.subview = subview
        self.favoritesExpanded = favoritesExpanded
        self.locationsExpanded = locationsExpanded
        if !rootPath.isEmpty { nodes = TreeNodes([TreeNodeState(path: rootPath, expanded: true)]) }
        onChange()
    }

    /// A tab started as another was: its tree's folders and the row selected.
    func restoreView(nodes: TreeNodes, selected: TreeItemID?, subview: SidebarSubview) {
        treeRequests = [:]
        if !nodes.isEmpty { self.nodes = nodes }
        self.selected = selected
        self.subview = subview
        onChange()
    }

    func setVolumes(_ volumes: [Volume]) {
        let next = volumes.map {
            SidebarVolume(path: $0.path, name: $0.name, isLocal: $0.isLocal, canEject: $0.canEject)
        }
        guard next != self.volumes else { return }
        self.volumes = next
        onChange()
    }

    // MARK: What is drawn

    var locations: [SidebarLocation] {
        Favorites.locations(volumes: volumes, homePath: homePath, startupDiskName: startupDiskName())
    }

    /// The startup disk was renamed: its rows are drawn again with the new name.
    func namesChanged() {
        dropPresentations()
        onChange()
    }

    private var separate: Bool { placement == .separate }

    /// The rows as last worked out, kept until something they are made from changes (`dropPresentations`): the views,
    /// the keys and the window's commands ask for them many times for one change, and a tree of thousands of folders
    /// takes a moment to walk and filter.
    private var keptTreePresentation: TreePresentation?
    private var keptFilteredPresentation: TreePresentation?

    /// Something the rows are made from changed: they are worked out again when next asked for.
    private func dropPresentations() {
        keptTreePresentation = nil
        keptFilteredPresentation = nil
    }

    /// The rows of the folder tree: with Favorites and Locations ahead of it when they are integrated. While the tree is
    /// filtered, the rows the filter looks through.
    var treePresentation: TreePresentation {
        if let kept = keptTreePresentation { return kept }
        let made = makeTreePresentation()
        keptTreePresentation = made
        return made
    }

    private func makeTreePresentation() -> TreePresentation {
        var input = Favorites.PresentationInput(
            favorites: favorites, favoritesExpanded: favoritesExpanded, homePath: homePath, rootPath: rootPath,
            nodes: nodes, includeFavorites: !separate, locations: locations,
            locationsExpanded: locationsExpanded, startupDiskName: startupDiskName())
        // Long folders are listed whole while the tree is filtered, and until it next tidies.
        let shortens = options.shortensLongFolders && !longFoldersWhole && !isFiltering
        if options.foldsLeftFolders || shortens {
            let nodes = nodes
            let held = shapedFor
            input.shape = tidy.shape(
                folds: options.foldsLeftFolders, shortens: shortens, onScreen: held.onScreen,
                otherPane: held.otherPane, home: homePath, showing: held.showing,
                isOpen: { nodes[$0]?.expanded == true })
        }
        return Favorites.presentation(input)
    }

    /// The rows the filter keeps of `treePresentation`, the text typed matched in the tab's mode.
    var filteredPresentation: TreePresentation {
        if let kept = keptFilteredPresentation { return kept }
        let made = TreeFilter.presentation(
            treePresentation, query: filter.query, mode: filterMode, onScreen: shapedOnScreen, alsoKept: filterKeptWays)
        keptFilteredPresentation = made
        return made
    }

    /// The rows drawn: the tree's, or while it is filtered, the rows the filter keeps.
    var shownPresentation: TreePresentation { isFiltering ? filteredPresentation : treePresentation }

    /// Whether the open folder at `path` is drawn folded.
    func isFolded(_ path: String) -> Bool { isFolded(path, onScreen: shapedFor.onScreen) }

    /// The folder the sidebar asked the window to open, until the window shows it (or a folder it can't read, or
    /// another pane's): the tree is shaped for it at once, so a long folder clicked doesn't show "N more" until the
    /// pane has read it.
    private var opening: String? { didSet { dropPresentations() } }

    /// The folder the tree is folded and shortened for: the one being opened from the sidebar, or the one on screen.
    private var shapedOnScreen: String { opening ?? currentPath }

    /// What the tree is shaped for: the folder on screen and the other pane's, or while it waits to tidy, those it had
    /// when the first click came, with the folders opened since drawn as the folder on screen is (`showing`).
    private var shapedFor: (onScreen: String, otherPane: String?, showing: [String]) {
        guard let hold else { return (shapedOnScreen, otherPanePath, []) }
        return (hold.onScreen, hold.otherPane, hold.opened)
    }

    /// Whether the open folder at `path` is drawn folded with `onScreen` the folder on screen.
    private func isFolded(_ path: String, onScreen: String) -> Bool {
        let held = shapedFor
        return options.foldsLeftFolders && nodes[path]?.expanded == true && !TreePaths.same(path, rootPath)
            && tidy.isFolded(path, onScreen: onScreen, otherPane: held.otherPane, showing: held.showing)
    }

    /// The separate layout's Favorites and Locations: the integrated layout's rows of them, in a list of their own.
    var sectionsPresentation: TreePresentation {
        Favorites.presentation(
            .init(
                favorites: favorites, favoritesExpanded: favoritesExpanded, homePath: homePath, rootPath: "",
                nodes: TreeNodes(), includeFavorites: true, locations: locations,
                locationsExpanded: locationsExpanded, startupDiskName: startupDiskName()))
    }

    /// The separate Favorites list.
    var favoriteRows: [TreePresentationItem] {
        favorites.map {
            TreePresentationItem(
                id: .favorite($0.path), kind: .favorite,
                label: FavoriteLabel.label(for: $0.path, homePath: homePath, startupDiskName: startupDiskName()),
                depth: 0, path: $0.path, parentID: nil,
                expanded: false, canExpand: false, icon: $0.icon)
        }
    }

    /// The separate Locations list.
    var locationRows: [TreePresentationItem] {
        Favorites.locationItems(locations, parent: nil, depth: 0)
    }

    var keyContext: SidebarKeyContext {
        SidebarKeyContext(
            separate: separate, subview: subview, selected: selected,
            favoriteList: favoriteList, presentation: treePresentation, nodes: nodes, rootPath: rootPath)
    }

    /// The favorites, then the Locations when open.
    private var favoriteList: [(id: TreeItemID, label: String)] {
        favoriteRows.map { ($0.id, $0.label) }
            + (locationsExpanded ? locationRows.map { ($0.id, $0.label) } : [])
    }

    /// The folder the selected row stands for, for the commands that act on the tree (`selectedTreeTargetPath`): a
    /// folder row of the tree or a favorite; none for a location.
    var selectedTreeTargetPath: String? {
        guard let selected = commandRow else { return nil }
        if selected.locationPath != nil { return nil }
        return selected.favoritePath ?? selected.filesystemPath
    }

    /// The row the window's commands act on (Copy, Copy Path, Open in Terminal, Use as Tree Root…): the row drawn
    /// selected, which while the tree is filtered is the filter's, as long as it is shown; otherwise the selection.
    var commandRow: TreeItemID? { isFiltering ? shownFilterSelection : selected }

    // MARK: Tree nodes

    private func update(_ path: String, _ change: (inout TreeNodeState) -> Void) {
        guard var node = nodes[path] else { return }
        change(&node)
        nodes[path] = node
    }

    /// The tree starts at `path`. The folders it knows are kept as they are, open or closed, inside the new top or not:
    /// a top it comes back to shows its branches as they were left, and they are read again
    /// (`branchesToReadAgain`). A read under way still lands on its folder.
    func initializeTree(_ path: String) {
        if !TreePaths.same(path, rootPath), nodes[path]?.loaded == true { branchesToReadAgain = path }
        rootPath = path
        rootIsAsKept = false
        ensureNode(path, expanded: true)
        onChange()
    }

    /// A top the tree came back to, whose kept branches are read again once the tree has followed the folder there.
    private var branchesToReadAgain: String?

    /// A folder listed for the first time since the tree came back to it, or since hidden files were turned on or off:
    /// its subfolders kept open from before were listed while the tree was elsewhere, and are read again.
    private func readKeptBranchesAgain(inside path: String) {
        let kept = (nodes[path]?.childPaths ?? []).filter { nodes[$0]?.expanded == true && nodes[$0]?.loaded == true }
        guard !kept.isEmpty else { return }
        Task { for folder in kept { await refreshBranches(from: folder) } }
    }

    /// Reads the kept branches of a top the tree came back to, as a tab shown again does.
    private func readKeptBranchesAgain() async {
        guard let top = branchesToReadAgain else { return }
        branchesToReadAgain = nil
        guard TreePaths.same(top, rootPath) else { return }
        await refreshBranches(from: top)
    }

    /// `reinitializeTree`: the root stays, only the path to `focusPath` stays open.
    func reinitializeTree(root: String, focus: String) {
        treeRequests = [:]
        rootPath = root
        rootIsAsKept = false
        var seeded = TreeNodes()
        for (path, child) in TreePaths.seedChain(from: root, to: focus) {
            var node = TreeNodeState(path: path, expanded: child != nil)
            node.childPaths = child.map { [$0] } ?? []
            seeded[path] = node
        }
        nodes = seeded
        onChange()
    }

    private func ensureNode(_ path: String, expanded: Bool = false) {
        if var existing = nodes[path] {
            if expanded, !existing.expanded {
                existing.expanded = true
                nodes[path] = existing
            }
        } else {
            nodes[path] = TreeNodeState(path: path, expanded: expanded)
        }
    }

    /// The one hidden child of `path` that stays listed, as the folder on screen is in it.
    private func forcedHiddenChild(of path: String, activePath: String) async -> String? {
        if let child = await hiddenChild(of: path, towards: activePath) { return child }
        // While the tree waits to tidy, the way to the folder it is shaped for keeps the hidden folder it lists.
        guard let held = hold?.onScreen, !TreePaths.same(held, activePath),
            let child = await hiddenChild(of: path, towards: held), isListed(child, in: path)
        else { return nil }
        return child
    }

    /// Whether `child` is among the subfolders `path` lists now.
    private func isListed(_ child: String, in path: String) -> Bool {
        nodes[path]?.childPaths.contains { TreePaths.same($0, child) } == true
    }

    /// The hidden subfolder of `path` the way to `activePath` goes through, which is listed though hidden.
    private func hiddenChild(of path: String, towards activePath: String) async -> String? {
        if let named = TreePaths.forcedVisibleHiddenChild(of: path, activePath: activePath) { return named }
        guard let child = TreePaths.childPath(of: path, towards: activePath), await hasHiddenFlag(child) else {
            return nil
        }
        return child
    }

    /// The package inside `path` the way to `activePath` goes through, which is listed as a folder; while the tree waits
    /// to tidy, the way to the folder it is shaped for keeps the package it lists.
    private func forcedPackageChild(of path: String, activePath: String) -> String? {
        if let package = TreePaths.forcedVisiblePackageChild(of: path, activePath: activePath) { return package }
        guard let held = hold?.onScreen, !TreePaths.same(held, activePath),
            let package = TreePaths.forcedVisiblePackageChild(of: path, activePath: held), isListed(package, in: path)
        else { return nil }
        return package
    }

    /// Reads the folder's subfolders, and expands it when asked to.
    func loadChildren(
        _ path: String, includeHiddenOverride: Bool? = nil, expandOnSuccess: Bool = false, activePath: String? = nil,
        forceReload: Bool = false
    ) async {
        let includeHidden = includeHiddenOverride ?? self.includeHidden
        let activePath = activePath ?? currentPath
        let forcedHidden =
            includeHidden || rootPath.isEmpty ? nil : await forcedHiddenChild(of: path, activePath: activePath)
        let current = nodes[path]
        let forcedPackage =
            rootPath.isEmpty ? nil : forcedPackageChild(of: path, activePath: activePath)
        if current?.loading == true, !forceReload { return }
        let listedAsNow = current?.loaded == true && current?.loadedIncludeHidden == includeHidden
        if !forceReload, let current, current.loaded, current.loadedIncludeHidden == includeHidden,
            current.forcedVisibleHiddenChildPath.map(DiskPath.init) == forcedHidden.map(DiskPath.init),
            current.forcedVisiblePackageChildPath.map(DiskPath.init) == forcedPackage.map(DiskPath.init)
        {
            if expandOnSuccess, !current.expanded {
                update(path) { $0.expanded = true }
                onChange()
            }
            return
        }

        // Numbered across the whole tree, not per folder: forgetting the requests under way (a new root, another
        // tab) can then never make an old answer look like a new one.
        nextRequestID += 1
        let requestID = nextRequestID
        treeRequests[ExactKeyBox(path)] = requestID
        if nodes[path] == nil { nodes[path] = TreeNodeState(path: path, expanded: true) }
        update(path) {
            $0.loading = true
            $0.error = nil
        }
        onChange()
        do {
            let response = try await read(path, includeHidden: includeHidden, forcedHidden: forcedHidden)
            guard treeRequests[ExactKeyBox(path)] == requestID else { return }
            apply(
                response, to: path, includeHidden: includeHidden, forcedHidden: forcedHidden,
                forcedPackage: forcedPackage, expandOnSuccess: expandOnSuccess)
            if !listedAsNow { readKeptBranchesAgain(inside: path) }
        } catch {
            guard treeRequests[ExactKeyBox(path)] == requestID else { return }
            update(path) {
                $0.loading = false
                $0.error = Self.message(of: error)
            }
        }
        onChange()
    }

    private func read(_ path: String, includeHidden: Bool, forcedHidden: String?) async throws -> [TreePaths.Child] {
        let effective =
            includeHidden || forcedHidden != nil
            || (rootPath.isEmpty && TreePaths.hasHiddenSegment(path, withinRoot: path))
        return try await readChildren(path, effective)
    }

    private func listed(
        _ response: [TreePaths.Child], includeHidden: Bool, forcedHidden: String?, forcedPackage: String?
    ) -> [TreePaths.Child] {
        // The startup disk's Volumes folder, where the other disks are mounted, is left out as Finder leaves it out:
        // those disks are under Locations.
        let children = response.filter { includeHidden || !TreePaths.same($0.path, "/Volumes") }
        let visible =
            forcedHidden == nil
            ? children.filter { includeHidden || !$0.isHidden }
            : children.filter { !$0.isHidden || TreePaths.same($0.path, forcedHidden ?? "") }
        guard let forcedPackage else { return visible }
        return TreePaths.withPackageChild(visible, packagePath: forcedPackage)
    }

    /// Whether a folder listed again stays open: one marked open with nothing read or being read closes.
    private func staysExpanded(_ known: TreeNodeState?) -> Bool {
        known?.expanded == true
            && (known?.loaded == true || known?.loading == true || !(known?.childPaths.isEmpty ?? true))
    }

    private func apply(
        _ response: [TreePaths.Child], to path: String, includeHidden: Bool, forcedHidden: String?,
        forcedPackage: String?, expandOnSuccess: Bool
    ) {
        let visible = listed(
            response, includeHidden: includeHidden, forcedHidden: forcedHidden, forcedPackage: forcedPackage)
        var existing = nodes[path] ?? TreeNodeState(path: path, expanded: true)
        existing.expanded = existing.expanded || expandOnSuccess
        existing.loading = false
        existing.loaded = true
        existing.loadedIncludeHidden = includeHidden
        existing.forcedVisibleHiddenChildPath = forcedHidden
        existing.forcedVisiblePackageChildPath = forcedPackage
        existing.error = nil
        existing.childPaths = visible.map(\.path)
        nodes[path] = existing
        for child in visible {
            let known = nodes[child.path]
            nodes[child.path] = TreeNodeState(
                path: child.path, name: child.name, isHidden: child.isHidden, isSymlink: child.isSymlink,
                expanded: staysExpanded(known),
                loading: known?.loading ?? false, loaded: known?.loaded ?? false,
                loadedIncludeHidden: known?.loadedIncludeHidden ?? false,
                forcedVisibleHiddenChildPath: known?.forcedVisibleHiddenChildPath,
                forcedVisiblePackageChildPath: known?.forcedVisiblePackageChildPath, error: nil,
                childPaths: known?.childPaths ?? [])
        }
    }

    /// The text of an error, such as "EACCES: permission denied, scandir '…'".
    static func message(of error: Error) -> String {
        (error as? ExplorerError)?.description ?? (error as NSError).localizedDescription
    }

    /// A top a tab kept from an earlier launch may spell an accent otherwise than the folder's listing does, and
    /// `path`, spelled as listings spell it, is then outside it byte for byte. The top is listed, and when its listing
    /// gives the same path spelled otherwise, the tree starts again from that spelling: it stays rooted where it was,
    /// and its rows are the ones the folder on screen is found among. A top the listing names as another folder (it
    /// is a link) is left as it is, and the tree moves as it does for any folder outside it. A top of ASCII alone has
    /// one spelling, and nothing is asked: the tree doesn't wait on a disk for it.
    private func takeListedSpellingOfKeptRoot(holding path: String) async {
        guard rootIsAsKept else { return }
        let kept = rootPath
        guard kept.utf8.contains(where: { $0 > 0x7F }), !TreePaths.isWithinTreeRoot(path, kept) else {
            rootIsAsKept = false
            return
        }
        let listed = await listedPath(kept)
        // The tree was started somewhere else meanwhile.
        guard rootIsAsKept, TreePaths.same(rootPath, kept) else { return }
        rootIsAsKept = false
        guard let listed, !TreePaths.same(listed, kept), NameKeys.pathsMatchIgnoringEncoding(listed, kept) else {
            return
        }
        initializeTree(listed)
    }

    /// Opens the tree down to `path` (each ancestor read in turn), moving the root when `path` is
    /// outside it. The folder itself is read only if it is already open.
    func syncTree(to path: String, includeHidden: Bool? = nil, forceReload: Bool = false, version: Int? = nil) async {
        let includeHidden = includeHidden ?? self.includeHidden
        let version = version ?? viewVersion
        let isCurrent = { [weak self] in self?.viewVersion == version }
        await takeListedSpellingOfKeptRoot(holding: path)
        if !isCurrent() { return }
        let nextRoot =
            rootPath.isEmpty || !TreePaths.isWithinTreeRoot(path, rootPath)
            ? TreePaths.resolveRootPath(for: path, homePath: homePath) : rootPath
        // Byte for byte, as the tree tells its folders apart: a top kept from an earlier launch may spell an accent
        // otherwise than the folder's listing does, and the tree then starts again from the listing's spelling.
        if !TreePaths.same(nextRoot, rootPath) {
            initializeTree(nextRoot)
        } else {
            ensureNode(nextRoot, expanded: true)
        }
        await loadChildren(
            nextRoot, includeHiddenOverride: includeHidden, expandOnSuccess: false, activePath: path,
            forceReload: forceReload)
        if TreePaths.same(path, nextRoot) || !isCurrent() {
            if isCurrent() { await readKeptBranchesAgain() }
            return
        }
        for ancestor in TreePaths.ancestorChain(from: nextRoot, to: path).dropFirst().dropLast() {
            ensureNode(ancestor, expanded: true)
            await loadChildren(
                ancestor, includeHiddenOverride: includeHidden, expandOnSuccess: true, activePath: path,
                forceReload: forceReload)
            if !isCurrent() { return }
        }
        let focused = nodes[path]
        if !TreePaths.same(path, nextRoot), focused?.expanded == true || forceReload {
            ensureNode(path, expanded: focused?.expanded ?? false)
            await loadChildren(
                path, includeHiddenOverride: includeHidden, expandOnSuccess: false, activePath: path,
                forceReload: forceReload)
        }
        onChange()
        if isCurrent() { await readKeptBranchesAgain() }
    }

    /// Opens or closes a folder's branch. A folded row opens with the folders it kept open; a folder opened by hand
    /// counts as used.
    func toggle(_ path: String) {
        guard let node = nodes[path], !node.isSymlink else { return }
        clearTypeahead()
        if isFolded(path) {
            unfold(path)
            onChange()
            return
        }
        if !node.expanded { byHand(.used(path)) }
        if !node.loaded {
            if !node.loading { Task { await loadChildren(path, expandOnSuccess: true) } }
            return
        }
        if node.expanded { byHand(.closed(path)) }
        update(path) { $0.expanded.toggle() }
        onChange()
    }

    /// A folder opened or closed by a hand (chevron, heading, key, double-click): the sidebar will not scroll to the
    /// selection for a moment.
    var onHandToggle: () -> Void = {}

    func toggleByHand(_ path: String) {
        onHandToggle()
        toggle(path)
    }

    func toggleFavorites() {
        onHandToggle()
        // The keyboard cannot stay in a hidden list.
        if separate, favoritesExpanded, subview == .favorites { setSubview(.tree) }
        favoritesExpanded.toggle()
        onSectionsChanged()
        onChange()
    }

    func toggleLocations() {
        onHandToggle()
        locationsExpanded.toggle()
        onSectionsChanged()
        onChange()
    }

    func setSections(favorites: Bool, locations: Bool) {
        guard favoritesExpanded != favorites || locationsExpanded != locations else { return }
        favoritesExpanded = favorites
        locationsExpanded = locations
        onChange()
    }

    func setSubview(_ value: SidebarSubview) {
        guard subview != value else { return }
        subview = value
        onSectionsChanged()
        onChange()
    }

    // MARK: Opening

    /// The folder the window just showed. `request` says how it was reached, which decides how the tree follows and
    /// which row is selected.
    func folderOpened(_ path: String, _ request: SidebarOpen) async {
        // Another folder opened any other way than from the filtered tree (the list, the path bar, Go, Back) ends the
        // filter; the folder on screen read again doesn't.
        if isFiltering, !request.fromFilter, !TreePaths.same(path, currentPath) {
            if let before = openedBeforeFilter, TreePaths.same(before, path) {
                openedBeforeFilter = nil
            } else {
                endFilter()
            }
        }
        if !request.waitsToTidy { releaseTidy() }
        let previous = currentPath
        opening = nil
        currentPath = path
        viewVersion += 1
        let version = viewVersion
        // A place in Locations roots the tree at its top; so does the home folder kept as a favorite, as Home in
        // Locations does.
        let isLocation =
            request.origin.isLocation
            || (request.origin.isFavorite && !homePath.isEmpty && TreePaths.same(path, homePath))
        // The Trash, and any folder in it, leaves the tree as it is, however it was gone to: it is not a folder the tree
        // shows. It is the Trash's row that is selected there.
        let inTrash = Paths.isInsideTrash(path, homePath: homePath)
        // A favorite or a place in Locations reached by a step of the keyboard opens and leaves the tree where it is:
        // walking past Macintosh HD doesn't root the tree at the disk. A click roots it as before.
        // So does one opened from the filtered tree (Space, a click): the rows under the filter stay where they are.
        let stepToShortcut =
            (request.isArrowStep || request.fromFilter) && (request.origin.isFavorite || request.origin.isLocation)
        let syncsTree = request.origin != .alias && (!inTrash || request.rerootTree) && !stepToShortcut
        noteMove(
            to: path, from: previous, isArrowStep: request.isArrowStep, byClick: request.byClick,
            byTypeahead: request.byTypeahead)
        if request.rerootTree { initializeTree(path) }
        var reveal = path
        if isLocation, !inTrash, !stepToShortcut {
            let top = TreePaths.resolveRootPath(for: path, homePath: homePath)
            if !TreePaths.same(top, rootPath) { initializeTree(top) }
            if !includeHidden, TreePaths.hasHiddenSegment(path, withinRoot: top) { reveal = top }
        }
        if syncsTree {
            await syncTree(to: reveal, forceReload: request.forceTreeReload, version: version)
            if viewVersion != version { return }
        } else if inTrash, rootPath.isEmpty, !homePath.isEmpty {
            // A window that starts out in the Trash still has a tree.
            await syncTree(to: homePath, version: version)
            if viewVersion != version { return }
        }
        if let row = request.selectingRow {
            await syncTree(to: row, forceReload: true, version: version)
            if viewVersion != version { return }
        }
        switch (request.origin, request.selectingRow) {
        case (_, let row?):
            select(.filesystem(row), subview: .tree)
        case (.favorite(let id), nil), (.location(let id), nil):
            select(id, subview: separate ? .favorites : nil)
        case (.alias, nil):
            break
        case (.other, nil), (.folder, nil):
            if inTrash {
                select(.location(FavoriteLabel.trashPath(homePath: homePath)), subview: separate ? .favorites : nil)
            } else {
                select(.filesystem(path), subview: .tree)
            }
        }
        optimistic = nil
        rowOnScreen = (selected, subview)
        onChange()
    }

    /// Another pane of the tab became the active one: the tree follows it, as the bar under it does. It starts again
    /// where it started while the pane was last active (`root`), when the pane's folder is still inside it; otherwise
    /// it starts where opening the folder would start it, when the folder is outside the tree. Then it selects the
    /// folder, opening the branch to it.
    func activePaneChanged(to path: String, root: String? = nil) async {
        endFilter()
        releaseTidy()
        // The pane's folder is on screen again: its way counts as used now, with no move.
        if !path.isEmpty { noteMove(to: path, from: path) }
        opening = nil
        currentPath = path
        viewVersion += 1
        let version = viewVersion
        let inTrash = !path.isEmpty && Paths.isInsideTrash(path, homePath: homePath)
        if !inTrash, !path.isEmpty {
            // A top kept from before spelled otherwise than its listing is taken as listed first, so the pane's
            // folder is found inside it.
            await takeListedSpellingOfKeptRoot(holding: path)
            if viewVersion != version { return }
            if !rootPath.isEmpty {
                if let root, !root.isEmpty, !TreePaths.same(root, rootPath), TreePaths.isWithinTreeRoot(path, root) {
                    initializeTree(root)
                } else if !TreePaths.isWithinTreeRoot(path, rootPath) {
                    initializeTree(TreePaths.resolveRootPath(for: path, homePath: homePath))
                }
            }
        }
        if inTrash {
            select(.location(FavoriteLabel.trashPath(homePath: homePath)), subview: separate ? .favorites : nil)
        } else if !path.isEmpty, !rootPath.isEmpty, TreePaths.isWithinTreeRoot(path, rootPath) {
            await syncTree(to: path, version: version)
            if viewVersion != version { return }
            select(.filesystem(path), subview: .tree)
        } else {
            select(nil, subview: nil)
        }
        optimistic = nil
        rowOnScreen = (selected, subview)
        onChange()
    }

    /// How the folder on screen is read again. The row of a favorite or location that is the
    /// folder, or of a link in the tree, stays; otherwise the tree follows, its branch read again.
    func openReadingAgain(_ path: String) -> SidebarOpen {
        openKeepingRow(path) ?? SidebarOpen(forceTreeReload: true)
    }

    /// How a folder read again keeps the row of a favorite or location that is the folder, or of a link in the tree.
    /// Nil with no such row: the tree follows the folder.
    func openKeepingRow(_ path: String) -> SidebarOpen? {
        guard let selected else { return nil }
        // By `==`, which takes an accent encoded either way for the same: a favorite kept from an earlier launch may
        // spell the folder on screen the other way.
        if selected.shortcutPath == path { return SidebarOpen(origin: .alias) }
        if let row = selected.filesystemPath, nodes[row]?.isSymlink == true { return SidebarOpen(origin: .alias) }
        return nil
    }

    /// The window opened a folder it can't read, showing why: the tree isn't followed down to it. A
    /// favorite's or location's row is selected, and a location still takes the tree back to its top.
    func folderOpenedWithError(_ path: String, _ request: SidebarOpen) async {
        opening = nil
        currentPath = path
        viewVersion += 1
        let version = viewVersion
        switch request.origin {
        case .favorite(let id):
            select(id, subview: separate ? .favorites : nil)
        case .location(let id):
            select(id, subview: separate ? .favorites : nil)
            if !Paths.isInsideTrash(path, homePath: homePath) {
                let top = TreePaths.resolveRootPath(for: path, homePath: homePath)
                if !TreePaths.same(top, rootPath) { initializeTree(top) }
                await syncTree(to: top, version: version)
                if viewVersion != version { return }
            }
        case .alias, .other, .folder:
            break
        }
        optimistic = nil
        rowOnScreen = (selected, subview)
        onChange()
    }

    /// The pane stayed where it was after a row was chosen (Cancel kept a file's edits): the tree is shaped for the
    /// folder on screen again and its row is selected as it was.
    func openDeclined() {
        openFailed()
        select(rowOnScreen.id, subview: rowOnScreen.subview)
        onChange()
    }

    /// The window could not open the folder asked for: the pressed row is no longer shown selected.
    func openFailed() {
        // The folder asked for didn't open: the tree is shaped for the one on screen again, and while it waits, no longer
        // drawn for that folder, unless a move went to it before.
        let wasOpening = opening != nil
        if let failed = opening, let held = hold,
            !held.steps.contains(where: {
                if case .move(let move) = $0 { TreePaths.same(move.path, failed) } else { false }
            })
        {
            hold?.opened.removeAll { TreePaths.same($0, failed) }
        }
        opening = nil
        guard optimistic != nil || wasOpening else { return }
        optimistic = nil
        onChange()
    }

    private func select(_ id: TreeItemID?, subview: SidebarSubview?) {
        selected = id
        if let subview, self.subview != subview {
            self.subview = subview
            onSectionsChanged()
        }
    }

    /// Selects a row and opens its folder: headings are never selected.
    /// `isArrowStep`: an arrow key's step, which folds nothing (`SidebarOpen.isArrowStep`). `byClick`: a click on the
    /// row, which makes the long folders' runs again around it (`SidebarOpen.byClick`). `byKey`: another key in the
    /// tree (`SidebarOpen.byKey`).
    func selectItem(
        _ id: TreeItemID, subview newSubview: SidebarSubview? = nil, replacingFolderOnScreen: Bool = false,
        isArrowStep: Bool = false, byClick: Bool = false, byTypeahead: Bool = false, byKey: Bool = false,
        fromFilter: Bool = false
    ) {
        if id.isHeading { return }
        if let newSubview { setSubview(newSubview) }
        if let path = id.locationPath {
            select(id, subview: separate ? .favorites : nil)
            open(
                path,
                SidebarOpen(
                    origin: .location(id), isArrowStep: isArrowStep, byTypeahead: byTypeahead, fromFilter: fromFilter))
        } else if let path = id.favoritePath {
            select(id, subview: separate ? .favorites : nil)
            open(
                path,
                SidebarOpen(
                    origin: .favorite(id), isArrowStep: isArrowStep, byTypeahead: byTypeahead, fromFilter: fromFilter))
        } else if let path = id.filesystemPath {
            select(id, subview: .tree)
            let alias = nodes[path]?.isSymlink == true
            open(
                path,
                SidebarOpen(
                    origin: alias ? .alias : .folder, replacesFolderOnScreen: replacingFolderOnScreen,
                    isArrowStep: isArrowStep, byClick: byClick, byTypeahead: byTypeahead, byKey: byKey,
                    fromFilter: fromFilter))
        } else if id.isMore {
            // "N more" is a row the keyboard stops on: it opens nothing.
            select(id, subview: .tree)
        }
        onChange()
    }

    /// A row noted earlier is selected again, without opening anything; a read still under way doesn't take it away.
    func restoreSelected(_ id: TreeItemID?) {
        viewVersion += 1
        opening = nil
        selected = id
        optimistic = nil
        rowOnScreen = (selected, subview)
        onChange()
    }

    private func open(_ path: String, _ request: SidebarOpen) {
        if !request.waitsToTidy { releaseTidy() }
        // The tree is shaped for the folder at once, so a long folder clicked doesn't show "N more" until the pane has
        // read it; not while it waits to tidy, when the move waits too.
        if hold == nil { enterRuns(toward: path, keepingShown: !request.byClick, in: &tidy) }
        keepsItsListing(path, onScreen: shapedFor.onScreen)
        keepOpened(path)
        // The folder on screen opened again (read again, or its row clicked) is no folder to wait for.
        opening = TreePaths.same(path, currentPath) ? nil : path
        openFolder(path, request)
    }

    /// A row pressed with the primary button: shown selected at once.
    func markPressed(_ id: TreeItemID?) {
        // A press ends a typed name: the move it makes is its own.
        clearTypeahead()
        guard optimistic != id else { return }
        optimistic = id
        onChange()
    }

    /// Empties the selection, as a press on empty space or a ⌘-click on the selected row does.
    var releaseFolder: () -> Void = {}

    func clearSelection() {
        optimistic = nil
        beforeRelease = (selected, currentPath)
        selected = nil
        currentPath = ""
        onChange()
        releaseFolder()
    }

    /// The row selected and the folder on screen before the selection was emptied, for `releaseDeclined`.
    private var beforeRelease: (row: TreeItemID?, path: String) = (nil, "")

    /// The window kept its folder after the selection was emptied (Cancel kept a file's edits): its row, a favorite,
    /// a location or a folder of the tree, is selected again as it was, the tree as it is.
    func releaseDeclined() {
        currentPath = beforeRelease.path
        selected = beforeRelease.row
        onChange()
    }

    // MARK: The window's commands

    /// "Use as Tree Root" and Go ▸ Home: opens the folder with the tree starting at it.
    func rootTree(at path: String) {
        guard !path.isEmpty else { return }
        open(path, SidebarOpen(origin: .other, rerootTree: true, pushesHistory: !TreePaths.same(path, currentPath)))
    }

    /// Hidden files were turned on or off: the tree is read again with its open folders as they are, whichever row is
    /// selected, or with none. Only a tree that has no root yet is seeded, from the folder on screen.
    func hiddenFilesChanged() {
        guard rootPath.isEmpty else {
            Task { await refreshBranches() }
            return
        }
        guard !currentPath.isEmpty else { return }
        reinitializeTree(root: currentPath, focus: currentPath)
        let path = currentPath
        viewVersion += 1
        let version = viewVersion
        Task { await syncTree(to: path, version: version) }
    }

    /// The tree's open branches read again, from `path` down. All of them are read before
    /// any is applied, parents first, so the tree changes in one step and draws once.
    func refreshBranches(from path: String? = nil, recursive: Bool = true) async {
        struct BranchRead {
            let path: String
            let requestID: Int
            let forcedHidden: String?
            let forcedPackage: String?
            let answer: Result<[TreePaths.Child], Error>
        }
        let includeHidden = self.includeHidden
        let activePath = currentPath
        var reads: [BranchRead] = []
        var seen = Set<ExactKeyBox>()
        func refresh(_ path: String) async {
            guard seen.insert(ExactKeyBox(path)).inserted, let node = nodes[path], node.loaded || node.expanded else {
                return
            }
            let forcedHidden =
                includeHidden || rootPath.isEmpty ? nil : await forcedHiddenChild(of: path, activePath: activePath)
            let forcedPackage =
                rootPath.isEmpty ? nil : forcedPackageChild(of: path, activePath: activePath)
            nextRequestID += 1
            let requestID = nextRequestID
            treeRequests[ExactKeyBox(path)] = requestID
            let answer: Result<[TreePaths.Child], Error>
            do {
                answer = .success(try await read(path, includeHidden: includeHidden, forcedHidden: forcedHidden))
            } catch {
                answer = .failure(error)
            }
            reads.append(
                BranchRead(
                    path: path, requestID: requestID, forcedHidden: forcedHidden, forcedPackage: forcedPackage,
                    answer: answer))
            guard recursive else { return }
            // What the folder will list once applied, or what it lists now if it couldn't be read.
            let children =
                (try? answer.get()).map {
                    listed($0, includeHidden: includeHidden, forcedHidden: forcedHidden, forcedPackage: forcedPackage)
                        .map(\.path)
                } ?? nodes[path]?.childPaths ?? []
            for child in children where staysExpanded(nodes[child]) { await refresh(child) }
        }
        await refresh(path ?? rootPath)
        guard !reads.isEmpty else { return }
        isApplyingBranches = true
        defer { isApplyingBranches = false }
        for read in reads where treeRequests[ExactKeyBox(read.path)] == read.requestID {
            switch read.answer {
            case .success(let response):
                apply(
                    response, to: read.path, includeHidden: includeHidden, forcedHidden: read.forcedHidden,
                    forcedPackage: read.forcedPackage, expandOnSuccess: false)
            case .failure(let error):
                update(read.path) {
                    $0.loading = false
                    $0.error = Self.message(of: error)
                }
            }
        }
        onChange()
    }

    // MARK: Moves and folding

    /// A folder was opened in the pane: a move, unless it is the folder already on screen. The folder's own row stays
    /// as it was drawn: one drawn open counts as used, one closed or folded stays so.
    private func noteMove(
        to path: String, from previous: String, isArrowStep: Bool = false, byClick: Bool = false,
        byTypeahead: Bool = false
    ) {
        guard !path.isEmpty else { return }
        let moves = !TreePaths.same(path, previous)
        // The matches of one typed name are one move: each starts again from the tree as it was before the first, so
        // what an earlier letter's match opened is taken back. A folder opened any other way (⌘↑, Back, Go) ends the
        // name, and its move is its own.
        if byTypeahead {
            if moves, let typeaheadStart {
                tidy = typeaheadStart
                // While the tree waits, the earlier letters' moves wait in it: they are taken back too.
                if let mark = typeaheadHoldMark, var held = hold {
                    held.steps.removeSubrange(min(mark.steps, held.steps.count)...)
                    held.opened.removeSubrange(min(mark.opened, held.opened.count)...)
                    hold = held
                }
            }
        } else if moves, typeaheadStart != nil {
            clearTypeahead()
        }
        // However it was opened, the folder's subfolders stay listed as they were drawn: for the folder before it, or
        // the one the tree keeps its shape for while it waits to tidy.
        let drawnFor = hold?.onScreen ?? previous
        if moves { keepsItsListing(path, onScreen: drawnFor) }
        let move = Move(
            path: path, counts: moves && !isArrowStep, byClick: byClick,
            ownRowOpen: nodes[path]?.expanded == true && !isFolded(path, onScreen: drawnFor))
        if hold != nil {
            hold?.steps.append(.move(move))
            keepOpened(path)
        } else {
            count(move, in: &tidy)
        }
    }

    /// Counts a move: the long folders on the way show the folders around it for a click, or reached otherwise keep
    /// their runs while they show it. The folder on screen shown again, or a tab's first, or reached by an arrow key's
    /// step, has its way count as used, with no move, so nothing folds.
    private func count(_ move: Move, in tidy: inout TreeTidy) {
        enterRuns(toward: move.path, keepingShown: !move.byClick, in: &tidy)
        if move.counts {
            tidy.moved(to: move.path, ownRowOpen: move.ownRowOpen)
        } else {
            tidy.stayed(at: move.path, ownRowOpen: move.ownRowOpen)
        }
    }

    /// The way goes to `path`: the long folders on it have their runs made again around it, or, reached other than by
    /// a click (`keepingShown`), keep them while they show it (`TreeTidy.enterRuns`).
    private func enterRuns(toward path: String, keepingShown: Bool, in tidy: inout TreeTidy) {
        guard !path.isEmpty else { return }
        let nodes = nodes
        tidy.enterRuns(
            toward: path, keepingShown: keepingShown,
            children: { nodes[$0].flatMap { $0.loaded ? $0.childPaths : nil } },
            otherPane: otherPanePath, isOpen: { nodes[$0]?.expanded == true })
    }

    /// A folder about to be the one on screen keeps its subfolders listed as they are drawn now, short or whole:
    /// opening a folder never changes its own row.
    private func keepsItsListing(_ path: String, onScreen: String) {
        guard options.shortensLongFolders, let node = nodes[path], node.expanded, node.loaded else { return }
        let nodes = nodes
        // A folded row draws none of its subfolders: it isn't drawn short, so unfolded it lists everything. A long
        // folder opened while long folders are listed whole for a filter is taken as the tree would draw it without
        // the filter, so it is short again once the tree tidies.
        let held = shapedFor
        tidy.opening(
            path, drawn: !isFolded(path, onScreen: onScreen), children: node.childPaths, onScreen: onScreen,
            otherPane: held.otherPane, home: homePath, showing: held.showing, isOpen: { nodes[$0]?.expanded == true })
    }

    /// The open folders inside `path`, which a folded row keeps.
    private func openFolders(inside path: String) -> [String] {
        nodes.all.filter { $0.expanded && TreePaths.isWithinRoot($0.path, path) }.map(\.path)
    }

    /// A folded row is opened (its chevron, a double-click, →): the folders it kept open come back with it.
    private func unfold(_ path: String) {
        byHand(.unfolded(path, keptOpen: openFolders(inside: path)))
    }

    /// ← on a folded row: it closes, and the folders it kept open close with it.
    func close(_ path: String) {
        guard nodes[path]?.expanded == true else { return }
        clearTypeahead()
        for folder in openFolders(inside: path) {
            byHand(.closed(folder))
            update(folder) { $0.expanded = false }
        }
        onChange()
    }

    /// A "N more" was clicked: the folders it stands for show, until their folder is closed.
    func showMore(_ id: TreeItemID) {
        guard case .more(let parent, let first) = id, let count = treePresentation.items[id]?.moreCount,
            let children = nodes[parent]?.childPaths, first >= 0, first + count <= children.count
        else { return }
        clearTypeahead()
        tidy.reveal(Array(children[first..<(first + count)]))
        onChange()
    }

    /// The trail of a folded row was clicked (`byClick`), or ⌘↓ pressed on it: the folder last opened inside it opens.
    func openTrail(of path: String, byClick: Bool = false) {
        guard let target = tidy.lastInside(path) else { return }
        // Folders gone since (deleted outside the app): the deepest one left on the way opens, and the folded row is
        // read again.
        var open = target
        while !TreePaths.same(open, path), !folderExists(open), let parent = TreePaths.parent(of: open) {
            open = parent
        }
        if !TreePaths.same(open, target) { Task { await refreshBranches(from: path) } }
        selectItem(.filesystem(open), byClick: byClick, byKey: !byClick)
    }

    /// Whether a folder is still on the disk: asked of a folded row's trail as it is clicked.
    var folderExists: (String) -> Bool = { path in
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && isFolder.boolValue
    }

    /// Folders were renamed or moved: what the tree knows of how each was used goes with them.
    func followMoves(_ place: (String) -> String) {
        let before = tidy
        tidy.follow(place)
        // The filter's row goes with its folder, so it stays drawn selected and the commands act on it.
        if let row = filterSelection?.filesystemPath {
            let moved = place(row)
            if !TreePaths.same(moved, row) {
                filterSelection = .filesystem(moved)
                onChange()
            }
        }
        if var held = hold {
            held.onScreen = place(held.onScreen)
            held.otherPane = held.otherPane.map(place)
            held.opened = held.opened.map(place)
            held.steps = held.steps.map { step in
                switch step {
                case .move(var move):
                    move.path = place(move.path)
                    return .move(move)
                case .byHand(let use, let afterNextMove):
                    return .byHand(use.moved(place), afterNextMove: afterNextMove)
                }
            }
            hold = held
        }
        guard tidy != before else { return }
        onChange()
    }

    /// A tab started from another in this run, or shown again: how its tree was used, so it folds as that one did.
    func restoreTreeState(tidy: TreeTidy) {
        hold = nil
        filter.clear()
        filterSelection = nil
        filterEndsOnTidy = false
        longFoldersWhole = false
        self.tidy = tidy
        onChange()
    }

    // MARK: Keyboard

    /// Carries out what a key decides. True when the key was taken.
    /// `isArrowStep`: the action is an arrow key's, whose steps through the tree fold nothing.
    @discardableResult
    func perform(_ action: SidebarKeyAction, isArrowStep: Bool = false) -> Bool {
        switch action {
        case .none:
            return false
        case .select(let id, let newSubview):
            selectItem(id, subview: newSubview, isArrowStep: isArrowStep)
        case .load(let path):
            // A folder never read opened by a key counts as used, as by its chevron.
            clearTypeahead()
            byHand(.used(path))
            Task { await loadChildren(path, expandOnSuccess: true) }
        case .toggle(let path):
            toggle(path)
        case .close(let path):
            close(path)
        case .closeAndSelectParent(let path, let parent):
            close(path)
            selectItem(parent, isArrowStep: isArrowStep)
        case .showMore(let id):
            // The folders it stands for show, and the keyboard goes on to the first of them.
            guard case .more(let parent, let first) = id, let children = nodes[parent]?.childPaths,
                children.indices.contains(first)
            else { return false }
            showMore(id)
            selectItem(.filesystem(children[first]), isArrowStep: isArrowStep)
        }
        return true
    }

    func handle(_ key: SidebarKeyboard.Key) -> Bool {
        perform(SidebarKeyboard.decide(key, keyContext), isArrowStep: true)
    }

    func openSelected() -> Bool {
        let action = SidebarKeyboard.decideOpen(keyContext)
        // Return on "N more" goes on to the first folder it showed, as → does: a step of the walk.
        if case .showMore = action { return perform(action, isArrowStep: true) }
        return perform(action)
    }

    /// ⌘↓ with the tree focused: a folded row with a trail goes where the trail goes, as a click on the trail does;
    /// any other row as Return.
    func openSelectedItem() -> Bool {
        if let selected, let path = selected.filesystemPath, let item = treePresentation.items[selected], item.folded,
            item.trail != nil
        {
            clearTypeahead()
            openTrail(of: path)
            return true
        }
        return openSelected()
    }

    /// The Open command with the tree focused: a folder's row opens the folder and
    /// leaves its branch as it is, where Return and ⌘↓ fold it.
    func openSelectedFolder() -> Bool {
        guard let current = selected, current.filesystemPath != nil else { return openSelected() }
        selectItem(current)
        return true
    }

    /// ⌘↑: the parent folder's row, a step of the keyboard as ← to it is, which folds nothing.
    func selectParent() -> Bool {
        clearTypeahead()
        return perform(SidebarKeyboard.decideParent(keyContext), isArrowStep: true)
    }

    /// A printable key typed in the sidebar: in the tree it filters the tree; in the separate Favorites list, which
    /// hides nothing, it selects the first favorite or place whose name starts with what was typed.
    func type(_ character: String) {
        if keyContext.favoritesListActive {
            typeInFavorites(character)
        } else {
            typeInFilter(character)
        }
    }

    private func typeInFavorites(_ character: String) {
        typeaheadQuery += character
        cancelTypeaheadTimer?()
        cancelTypeaheadTimer = schedule(SidebarLayout.typeaheadResetMilliseconds) { [weak self] in
            self?.clearTypeahead()
        }
        // The tree as it was before the name was typed: a later letter's match that moves takes back what an earlier
        // one's move did (`noteMove`).
        if typeaheadStart == nil {
            typeaheadStart = tidy
            typeaheadHoldMark = hold.map { ($0.steps.count, $0.opened.count) }
        }
        if let match = SidebarKeyboard.typeaheadMatch(typeaheadQuery, keyContext) {
            selectItem(match, byTypeahead: true)
        } else {
            onChange()
        }
    }

    /// The tree as it was before the name being typed, while it is typed.
    private var typeaheadStart: TreeTidy?
    /// While the tree waits to tidy, how many moves and folders opened it held before the name being typed: a later
    /// letter's match takes back what the earlier ones' added.
    private var typeaheadHoldMark: (steps: Int, opened: Int)?

    // MARK: Filtering

    /// Text typed in the tree (⇧Space a space): the tree shows the rows that match, and the keyboard goes to the best
    /// one, as the list's filter selects. Nothing opens. The first letter lists the long folders whole.
    func typeInFilter(_ text: String) {
        clearTypeahead()
        if !isFiltering {
            filterSelection = currentItemID
            openedBeforeFilter = opening
            if options.shortensLongFolders { longFoldersWhole = true }
        }
        // The keyboard takes the filter back from a click: it no longer ends as the pointer leaves.
        filterEndsOnTidy = false
        filterKeptWays = []
        filter.type(text)
        reselectFilter()
        onChange()
    }

    /// ⌫ takes a letter back, ⌥⌫ a word; the text gone, the filter ends.
    func eraseInFilter(word: Bool) {
        guard isFiltering else { return }
        filterEndsOnTidy = false
        filterKeptWays = []
        if word { filter.eraseWord() } else { filter.eraseCharacter() }
        guard isFiltering else {
            endFilter()
            return
        }
        reselectFilter()
        onChange()
    }

    /// The keyboard goes to the row the filter picks for the text now: looked for from the row it is on.
    private func reselectFilter() {
        if let picked = TreeFilter.selection(
            in: filteredPresentation, query: filter.query, mode: filterMode, from: filterSelection ?? currentItemID,
            order: treePresentation.visibleItemIDs)
        {
            filterSelection = picked
        }
        // The keyboard's row is the one drawn selected now, not a row pressed whose folder has yet to open.
        optimistic = nil
    }

    /// Fuzzy or Contains, from the filter's bar: the tab's mode, and the one new tabs start with. A text typed is
    /// matched again, the keyboard on the row the filter picks.
    func setFilterMode(_ mode: NameMatchMode) {
        guard mode != filterMode else { return }
        filterMode = mode
        if isFiltering { reselectFilter() }
        onFilterModeChanged(mode)
        onChange()
    }

    /// A tab starts with the mode it was saved with, or the one chosen last in any tree.
    func restoreFilterMode(_ mode: NameMatchMode) {
        filterMode = mode
    }

    /// The row of the filtered tree the keyboard is on, while it is one of the rows shown.
    var shownFilterSelection: TreeItemID? {
        guard isFiltering, let id = filterSelection, shownPresentation.items[id] != nil else { return nil }
        return id
    }

    /// An arrow key while the tree is filtered: ↑ ↓ Home End move among the rows shown, headings aside, opening
    /// nothing; → goes to the row, as Return does, and opens its branch; ← does nothing. True: the key is taken.
    @discardableResult
    func moveInFilter(_ key: SidebarKeyboard.Key) -> Bool {
        let steps = TreeFilter.steps(in: shownPresentation)
        guard !steps.isEmpty else { return true }
        let index = filterSelection.flatMap { steps.firstIndex(of: $0) }
        switch key {
        case .up: filterSelection = steps[max(0, (index ?? 0) - 1)]
        case .down: filterSelection = steps[index.map { min(steps.count - 1, $0 + 1) } ?? 0]
        case .home: filterSelection = steps[0]
        case .end: filterSelection = steps[steps.count - 1]
        case .left: return true
        case .right: return goToFilterSelection(openingBranch: true)
        }
        // The keyboard's row is the one drawn selected now, not a row pressed whose folder has yet to open.
        optimistic = nil
        onChange()
        return true
    }

    /// Page Up/Down while the tree is filtered: `lines` rows among those shown.
    func pageInFilter(forward: Bool, lines: Int) {
        let steps = TreeFilter.steps(in: shownPresentation)
        guard !steps.isEmpty else { return }
        let from = filterSelection.flatMap { steps.firstIndex(of: $0) } ?? 0
        let step = max(1, lines)
        filterSelection = steps[min(max(0, forward ? from + step : from - step), steps.count - 1)]
        optimistic = nil
        onChange()
    }

    /// Return, → or ⌘↓ on a row of the filtered tree: the filter ends and the row's folder opens, a move that waits
    /// with the tree as a key's does. A favorite or a place in Locations opens as Return opens it. `openingBranch` (→):
    /// the row's branch opens too, as → opens a row drawn closed, so the folder's subfolders are there to go on into.
    @discardableResult
    func goToFilterSelection(openingBranch: Bool = false) -> Bool {
        guard let id = shownFilterSelection else { return isFiltering }
        // → is a key in the tree, which waits to tidy (the window's key handler holds it already): the hold keeps the
        // order of the move and the branch opened, below.
        if openingBranch { holdTidy() }
        endFilter()
        guard id.filesystemPath != nil else {
            selectItem(id)
            return true
        }
        selectItem(id, byKey: true)
        if openingBranch, let open = SidebarKeyboard.openBranch(of: id, keyContext) {
            // The branch opens and is drawn now; that a hand opened it counts after the move to its folder, which the
            // window has yet to show.
            handUsesAfterNextMove = true
            perform(open, isArrowStep: true)
            handUsesAfterNextMove = false
        }
        return true
    }

    /// Space on a row of the filtered tree: its folder opens in the pane and the filter stays. It is looking around, as
    /// a step of the arrows is: no move, so nothing folds for it, and a favorite or a place leaves the tree's top.
    @discardableResult
    func openFilterSelection() -> Bool {
        guard let id = shownFilterSelection else { return isFiltering }
        selectItem(id, isArrowStep: true, fromFilter: true)
        return true
    }

    /// A click on a row of the filtered tree: its folder opens, and the filter stays until the tree tidies.
    func clickInFilter(_ id: TreeItemID) {
        guard isFiltering, !id.isHeading else { return }
        filterSelection = id
        filterEndsOnTidy = true
        let onScreen = shapedOnScreen
        if !onScreen.isEmpty, !filterKeptWays.contains(where: { TreePaths.same($0, onScreen) }) {
            filterKeptWays.append(onScreen)
        }
        selectItem(id, byClick: true, fromFilter: true)
    }

    /// Esc, the bar's ✕, the text erased or the keyboard gone: the tree is drawn as it was, the folder on screen
    /// selected. Nothing tidies: long folders shown whole for the filter stay whole until the tree next does.
    func endFilter() {
        guard isFiltering || filterSelection != nil || filterEndsOnTidy else { return }
        filter.clear()
        filterSelection = nil
        filterEndsOnTidy = false
        openedBeforeFilter = nil
        filterKeptWays = []
        onChange()
    }

    func clearTypeahead() {
        cancelTypeaheadTimer?()
        cancelTypeaheadTimer = nil
        typeaheadStart = nil
        typeaheadHoldMark = nil
        guard !typeaheadQuery.isEmpty else { return }
        typeaheadQuery = ""
        onChange()
    }

    // MARK: Favorites

    func reorder(moved: String, target: String, position: Favorites.DropPosition) {
        let next = Favorites.reorder(favorites, moved: moved, target: target, position: position)
        // The same favorites in another order: told by their paths' bytes, as two of them may differ only in how an
        // accent is stored.
        guard !next.elementsEqual(favorites, by: { TreePaths.same($0.path, $1.path) }) else { return }
        favorites = next
        onFavoritesChanged(next)
        onChange()
    }
}

extension SidebarOpen {
    /// A move that waits with the tree, while a click or a key keeps it from tidying: a click, or a key in the tree (a
    /// step, a name typed, ⌘↓ onto a trail), or a row of the filtered tree opened.
    var waitsToTidy: Bool { byClick || isArrowStep || byTypeahead || byKey || fromFilter }
}

extension SidebarOpen.Origin {
    var isLocation: Bool {
        if case .location = self { return true }
        return false
    }

    var isFavorite: Bool {
        if case .favorite = self { return true }
        return false
    }

    /// What the sidebar opens by a favorite, a location or a link opens even if it can't be read, showing why.
    /// Everything else leaves the folder on screen where it is.
    var opensWhenUnreadable: Bool {
        switch self {
        case .favorite, .location, .alias: true
        case .other, .folder: false
        }
    }
}
