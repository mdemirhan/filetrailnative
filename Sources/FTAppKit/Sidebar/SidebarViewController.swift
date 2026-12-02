import AppKit
import FTFileSystem
import FTFoundation

/// The context menu of a sidebar row is the item context menus' to fill; it is asked for with
/// the row clicked.
struct SidebarContextMenuRequest {
    var item: TreePresentationItem
    var subview: SidebarSubview
    var kind: SidebarMenuTarget.Kind
}

/// The "Folders" label box in the sidebar's column: the header and the tree both shrink and neither has a minimum, so
/// what doesn't fit comes off each in proportion to its content height. A tree that only just overflows leaves the box
/// nearly whole, and a very long one leaves it almost nothing.
enum FoldersLabelBox {
    /// The height of the box's content: `room` is what that content and the tree share.
    static func contentHeight(line: Double, treeHeight: Double, room: Double) -> Double {
        let wanted = line + treeHeight
        guard wanted > room else { return line }
        return max(0, line * room / wanted)
    }
}

/// The sidebar: Favorites, Locations and the folder tree of one tab.
@MainActor
final class SidebarViewController: NSViewController, SidebarListDelegate {
    let model = SidebarModel()

    // MARK: What the window gives

    /// The window's preferences (favorites, layout, density, single-click expand).
    var preferences: () -> AppPreferences = { AppPreferences.defaults() }
    var updatePreferences: ((inout EditedPreferences) -> Void) -> Void = { _ in }
    var directoryService: () -> DirectoryService = { ExplorerServices.current.directoryService }
    /// The folder is opened in a new tab (⌘-click).
    var openInNewTab: (String) -> Void = { _ in }
    /// ⌥-click or ⌥Return on a row: its folder opens in the tab's other pane.
    var openInOtherPane: ((String) -> Void)?
    /// The keyboard goes to the file list (Tab).
    var focusContent: () -> Void = {}
    /// The sidebar's tree root, selection or sections changed: the tab's state is saved.
    var stateChanged: () -> Void = {}
    /// Told when the selection or the sub-view changed (the menu bar and toolbar follow).
    var selectionChanged: () -> Void = {}
    /// The context menu of a row (nil: none).
    var contextMenuProvider: ((SidebarContextMenuRequest) -> NSMenu?)?
    /// Eject a disk (the Eject button, the row's menu).
    var eject: (String) -> Void = { _ in }
    /// Disks being ejected, whose Eject buttons wait.
    var ejectingPaths: () -> Set<DiskPath> = { [] }
    /// Files dragged over a row.
    var fileDrops: SidebarFileDrops?

    // MARK: Views

    let root = SidebarRootView()
    let sections = SidebarListView(subview: .favorites)
    private let foldersTitle = SidebarLabelField()
    private let foldersHeader = SidebarPlainView()
    /// Whether the "Folders" label is out (the integrated layout has none).
    var foldersHeaderHiddenForTests: Bool { foldersHeader.isHidden }
    var foldersHeaderShown: Bool { !foldersHeader.isHidden }
    var foldersHeaderHeightNow: CGFloat { foldersHeader.frame.height }
    let tree = SidebarListView(subview: .tree)
    /// The strip at the foot of the tree: its top, Fold and Shorten, and its options.
    let optionsBar = SidebarOptionsBar()
    let optionsPanel = FolderTreeOptionsPanel()
    private lazy var optionsPopover = AnchoredPopover(
        content: optionsPanel, size: optionsPanel.fittingSize)
    private var optionsCloser: Any?
    /// What the tree draws over its rows so the folder on screen isn't lost (Show Where You Are).
    private(set) lazy var wayFinder = SidebarWayFinder(list: tree)
    private var volumesToken: SidebarVolumes.Token?
    private var themeObservation: AppearanceModel.Observation?
    private var activity: WindowActivity?
    /// The density of the file views: with Finder's sizes the tree takes the system's sidebar size.
    private var filesDensity = Density.standard
    private var density: SidebarDensity { filesDensity.sidebarDensity(system: SystemSidebarSize.shared.size) }
    var isFocused = false
    private var windowActive: Bool { activity?.isActive ?? true }

    // MARK: Scrolling and timing

    private var lastRevealed: TreeItemID?
    private var handToggleTimer: (() -> Void)?
    private var revealSignature = NameKeys.Exact("")
    /// A tab that has just come back keeps the scroll it left.
    var holdsScrollPosition = false
    private var loadingTimers: [SidebarModel.ExactKeyBox: () -> Void] = [:]
    /// The row of the tree just clicked, and where it was on screen: it stays there while the pointer is over the tree.
    var clickedRow: (id: TreeItemID, offset: Double)?
    /// The "Folders" label's height when the row was clicked (separate layout), with the sidebar's height then: the
    /// label narrows as the tree grows, which would move the tree and the clicked row with it, so it keeps this height
    /// while a row is held or room is left, and while the pointer is on the tree, or until the sidebar's height changes.
    var heldFoldersHeader: (height: Double, sidebarHeight: Double)?
    /// The sidebar's height when its parts were last laid out: a new one (the window resized) lets go of the clicked
    /// row and the room left for it, at once.
    private var laidOutHeight: Double?
    /// The tree is being laid out, and scrolled with it, by the sidebar itself: not a scroll to answer.
    var layingOutTree = false
    /// The pointer is over the tree.
    var pointerOnTree = false

    /// Room added above and below the rows where the tree can't scroll far enough to keep the clicked row in place
    /// (near its top or its foot), as much as that takes, so the row never moves under the pointer; it goes once the
    /// pointer leaves the tree.
    var slack = (top: 0.0, bottom: 0.0)
    var hasSlack: Bool { slack.top > 0 || slack.bottom > 0 }
    /// Room is left above the rows (not only after the last one).
    var hasRoomAbove: Bool { slack.top > 0 }
    /// The space left after the last row, for the tests.
    var roomAfterTheLastRow: Double { slack.bottom }
    func clearSlack(keepingTheEnd: Bool = false) { slack = (0, keepingTheEnd ? slack.bottom : 0) }
    /// Where the tree was scrolled when it was last drawn, or its row clicked: scrolled since by anything else (a wheel,
    /// its scroll bar, a mark, the button back), the clicked row is let go (`sidebarListScrolled`).
    var drawnScrollTop: Double?
    private var loadingShown: Set<SidebarModel.ExactKeyBox> = []

    // MARK: Favorites being put in order

    var draggedFavorite: String?
    var dropTarget: (path: String, position: Favorites.DropPosition)?
    /// The rows a drag of files is over, by their folders' paths.
    var dropStates: [DiskPath: SidebarDropState] = [:] {
        didSet {
            if dropStates != oldValue { refresh() }
        }
    }
    /// The items on the clipboard the rows mark.
    var clipboardMarks: ClipboardMarks?
    /// The folders a tab's two panes show, left first; empty while it shows one. Their rows are marked: the rows whose
    /// paths are theirs byte for byte, so a folder known by another spelling of an accent is another folder here too.
    var paneFolders: [String] = [] {
        didSet { if !paneFolders.elementsEqual(oldValue, by: samePath) { refresh() } }
    }
    /// The folder the tab's other pane shows, while it shows two, as the window knows it: its branch never folds. Not
    /// worked out from `paneFolders` and the folder on screen, as the tree hears of a folder opened a moment after
    /// the panes' folders change.
    var otherPaneFolder: String? {
        didSet { model.otherPanePath = otherPaneFolder }
    }

    // MARK: Loading

    override func loadView() {
        view = root
        root.controller = self
        root.setAccessibilityIdentifier("sidebar.pane")
        sections.outline.setAccessibilityIdentifier("sidebar.sections.outline")
        sections.setAccessibilityIdentifier("sidebar.sections")
        tree.outline.setAccessibilityIdentifier("sidebar.tree.outline")
        tree.setAccessibilityIdentifier("sidebar.tree")
        sections.outline.setAccessibilityLabel("Favorites and Locations")
        tree.outline.setAccessibilityLabel("Folder Tree")
        foldersHeader.setAccessibilityIdentifier("sidebar.foldersHeader")
        foldersTitle.setAccessibilityIdentifier("sidebar.foldersTitle")
        foldersHeader.addSubview(foldersTitle)
        for subview in [sections, foldersHeader, tree, optionsBar] as [NSView] { root.addSubview(subview) }
        optionsBar.rootButton.onClick = { [weak self] button in self?.showRootMenu(from: button) }
        optionsBar.foldButton.onClick = { [weak self] _ in self?.toggleOption(.foldsLeftFolders) }
        optionsBar.shortenButton.onClick = { [weak self] _ in self?.toggleOption(.shortensLongFolders) }
        optionsBar.optionsButton.onClick = { [weak self] button in self?.toggleOptionsPanel(from: button) }
        optionsPanel.onToggle = { [weak self] option in self?.toggleOption(option) }
        // A row brought into view is brought below the parents that would be pinned over it: one a folder, or a
        // "N more", is in.
        tree.coveredTop = { [weak self] index in
            guard let self, self.model.options.pinsParents, case .item(let state)? = self.tree.row(at: index),
                state.item.kind == .filesystem || state.item.kind == .more
            else { return 0 }
            return self.wayFinder.topInset
                + Double(min(state.item.depth, SidebarWayFinder.maximumParents)) * self.layout.rowHeight
        }
        wayFinder.onOpen = { [weak self] state in
            self?.model.setSubview(state.subview)
            self?.model.selectItem(state.item.id)
        }
        sections.delegate = self
        sections.scroll.gutter = 0
        tree.delegate = self
        tree.fadesTop = true

        model.onChange = { [weak self] in self?.refresh() }
        model.onSectionsChanged = { [weak self] in
            guard let self else { return }
            self.syncKeyboardList()
            self.persistSections()
            self.stateChanged()
        }
        model.onHandToggle = { [weak self] in self?.noteHandToggle() }
        model.onFavoritesChanged = { [weak self] favorites in
            guard let self else { return }
            self.updatePreferences { $0.favorites = favorites }
        }
        model.hasHiddenFlag = { [weak self] path in
            await self?.directoryService().hasHiddenFlag(path: path) ?? false
        }
        model.readChildren = { [weak self] path, includeHidden in
            guard let self else { return [] }
            let read = try await self.directoryService().treeChildren(path: path, includeHidden: includeHidden)
            return read.children.map {
                TreePaths.Child(path: $0.path, name: $0.name, isHidden: $0.isHidden, isSymlink: $0.isSymlink)
            }
        }
        model.listedPath = { [weak self] path in
            try? await self?.directoryService().treeChildren(path: path, includeHidden: false).path
        }
        applyPreferences()
        volumesToken = SidebarVolumes.shared.observe { [weak self] volumes in self?.model.setVolumes(volumes) }
        themeObservation = AppearanceModel.shared.observe { [weak self] _ in self?.reloadAll() }
        NotificationCenter.default.addObserver(
            self, selector: #selector(systemSidebarSizeChanged), name: SystemSidebarSize.didChange, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(accentDrawnIconsDropped(_:)), name: FileIconStore.accentDrawnIconsDropped,
            object: nil)
        refresh()
    }

    @objc private func systemSidebarSizeChanged() {
        if filesDensity.isFinder { refresh() }
    }

    /// The folders' icons were dropped as System Settings' colors changed: the rows ask for them again.
    @objc private func accentDrawnIconsDropped(_ notification: Notification) {
        if SidebarFolderIcons.shared.draws(from: notification.object as AnyObject?) { reloadAll() }
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        installWindow()
    }

    /// A tab put away (another tab, a closed window) lets go of what waited for its pointer, and of its options panel.
    override func viewWillDisappear() {
        super.viewWillDisappear()
        letGoOfClickedRow(animated: false)
        closeOptionsPanel()
    }

    /// Hooks onto the window: its activity (selections turn gray in the background) and its focus.
    func installWindow() {
        guard let window = view.window, activity == nil else { return }
        // An automation run is driven without the app in front: its windows count as active.
        var capture = false
        #if DEBUG
            capture = CommandLine.arguments.contains("--automation")
        #endif
        let alwaysActive = capture
        let activity = WindowActivity(
            hasFocus: { [weak window] in alwaysActive || window?.isKeyWindow == true }, window: window)
        // Whether a selection is in the accent is in the row's state, so the rows are worked out again, not just redrawn.
        // The disks are read again when the window comes to the front, not when it goes to the back.
        activity.onChange = { [weak self] active in
            // Another tab, window or app in front: the clicked row and the room left for it go at once, as for a tab
            // put away.
            if !active { self?.letGoOfClickedRow(animated: false) }
            self?.refresh()
            if active { SidebarVolumes.shared.refresh() }
        }
        self.activity = activity
        // On a window the view has its real appearance: the rows and the "Folders" heading are drawn with it.
        reloadAll()
        refresh()
    }

    // MARK: Preferences

    /// How many times the preferences were read and the rows worked out again from them, for the tests of what a
    /// preference change does again.
    private(set) var preferencesAppliedCount = 0

    /// Reads the window's preferences: the favorites and layout are the app's, and so is the density.
    func applyPreferences() {
        preferencesAppliedCount += 1
        let prefs = preferences()
        model.homePath = DiskPath.home.string
        if !prefs.favoritesInitialized {
            // First launch: the favorites become the defaults, and the section opens.
            let defaults = Favorites.defaults(homePath: model.homePath)
            model.favorites = defaults
            updatePreferences {
                $0.favorites = defaults
                $0.favoritesInitialized = true
                $0.favoritesExpanded = true
            }
            model.setSections(favorites: true, locations: model.locationsExpanded)
        } else {
            model.favorites = prefs.favorites
        }
        model.placement = prefs.favoritesPlacement
        model.singleClickExpand = prefs.singleClickExpandTreeItems
        model.options = prefs.folderTree
        filesDensity = prefs.density
        refresh()
    }

    private func persistSections() {
        let (favorites, locations) = (model.favoritesExpanded, model.locationsExpanded)
        updatePreferences {
            $0.favoritesExpanded = favorites
            $0.locationsExpanded = locations
        }
    }

    // MARK: Drawing the lists

    var layout: SidebarLayout { SidebarLayout(density: density) }

    private var separate: Bool { model.placement == .separate }

    private func state(
        _ item: TreePresentationItem, subview: SidebarSubview, hasDisclosure: Bool
    ) -> SidebarRowState {
        let current = model.currentItemID == item.id
        let selection: SidebarRowState.Selection =
            !current ? .none : (isFocused && windowActive ? .focused : .inactive)
        let key = item.path.map(SidebarModel.ExactKeyBox.init)
        var menuTarget = false
        if let target = model.menuTarget, let path = item.path {
            menuTarget =
                target.path.utf8.elementsEqual(path.utf8) && target.subview == subview
                && target.kind == (item.kind == .favorite || item.kind == .location ? .favorite : .treeFolder)
        }
        return SidebarRowState(
            item: item, subview: subview, selection: selection, menuTarget: menuTarget,
            drop: key.flatMap { dropStates[$0] },
            ejecting: key.map { ejectingPaths().contains($0) } ?? false,
            dragging: item.kind == .favorite && key != nil && key == draggedFavorite.map(DiskPath.init),
            dropLine: dropTarget.flatMap { target in
                item.kind == .favorite && key == DiskPath(target.path) ? target.position : nil
            },
            showsLoading: key.map { loadingShown.contains($0) } ?? false, density: density,
            hasDisclosure: hasDisclosure,
            // A favorite or location only points at a folder: only the folder's own row is marked.
            clipboardMark: item.kind == .filesystem ? clipboardMarks?.mark(for: item.path) : nil,
            paneMark: paneMark(for: item))
    }

    private func paneMark(for item: TreePresentationItem) -> SidebarPaneMark? {
        guard paneFolders.count == 2, let path = item.path, !item.id.isHeading else { return nil }
        let mark = SidebarPaneMark(left: samePath(paneFolders[0], path), right: samePath(paneFolders[1], path))
        return mark.left || mark.right ? mark : nil
    }

    /// The rows of the folder tree (with Favorites and Locations ahead of it when integrated).
    func treeRows(_ presentation: TreePresentation) -> [SidebarListRow] {
        let layout = self.layout
        var rows: [SidebarListRow] = [
            .spacer(
                id: "top", height: (separate ? layout.foldersTreePaddingTop : layout.treeListPaddingTop) + slack.top)
        ]
        for item in presentation.visibleItems {
            rows.append(.item(state(item, subview: .tree, hasDisclosure: true)))
        }
        rows.append(.spacer(id: "bottom", height: layout.treeListPaddingBottom + slack.bottom))
        return rows
    }

    /// The separate layout's Favorites and Locations sections.
    /// Drawn as the integrated layout draws them, headings and all: only the list they are in is their own.
    private func sectionRows() -> [SidebarListRow] {
        [.spacer(id: "top", height: layout.treeListPaddingTop)]
            + model.sectionsPresentation.visibleItems.map {
                .item(state($0, subview: .favorites, hasDisclosure: true))
            }
    }

    func refresh() {
        guard isViewLoaded else { return }
        let wasLayingOut = layingOutTree
        layingOutTree = true
        defer { layingOutTree = wasLayingOut }
        trackLoading()
        let showsSections = separate
        // The selected row isn't brought back from where it was scrolled to, and doesn't get pushed out of view either.
        let leavesSelection = model.isApplyingBranches && !selectionIsInView
        // Made once: it walks every open folder of the tree.
        let presentation = model.treePresentation
        let fit = tree.apply(treeRows(presentation), keepingRowsInPlace: model.isApplyingBranches, pinned: clickedRow)
        // A click tidies in full and never moves the clicked row: where the tree can't scroll far enough to keep it in
        // place, room is left above the rows (until the pointer leaves the tree or it scrolls) or after the last one
        // (until the next click or scroll), as much as that takes.
        if case .short(let top, let bottom) = fit {
            slack.top += top
            slack.bottom += bottom
            tree.apply(treeRows(presentation), pinned: clickedRow)
        }
        // Nothing held and no room left: the label over the tree follows the tree's height again.
        // Nothing held, no room left and the pointer off the tree: the label over the tree follows the tree's height
        // again. Not with the pointer on it, where it would move the rows under it.
        if clickedRow == nil, !hasSlack, !pointerOnTree, heldFoldersHeader != nil { heldFoldersHeader = nil }
        sections.apply(showsSections ? sectionRows() : [])
        let hadSections = !sections.isHidden
        sections.isHidden = !showsSections || sections.rowCount == 0
        foldersHeader.isHidden = !showsSections
        tree.fadesTop = showsSections
        optionsBar.apply(optionsBarState, theme: SidebarColors.theme(for: view))
        wayFinder.options = model.options
        wayFinder.currentRow = currentFolderRow
        wayFinder.otherRow = model.otherPanePath.map { .filesystem($0) }
        optionsPanel.update(model.options, singleClick: model.singleClickExpand)
        if hadSections != sections.isHidden { root.needsLayout = true }
        root.needsLayout = true
        layoutIfNeeded()
        revealSelectionIfNeeded(presentation, leavingSelection: leavesSelection)
        drawnScrollTop = tree.scrollTop
        wayFinder.update()
        selectionChanged()
    }

    /// The row of the folder on screen: the selected one, or with Favorites or Locations selected, the folder's own row.
    private var currentFolderRow: TreeItemID? {
        if let path = model.currentItemID?.filesystemPath { return .filesystem(path) }
        let current = model.currentPath
        guard !current.isEmpty, TreePaths.isWithinTreeRoot(current, model.rootPath) else { return nil }
        return .filesystem(current)
    }

    private var selectionIsInView: Bool {
        guard let selected = model.selected else { return false }
        return [tree, sections].contains { list in
            !list.isHidden && list.index(ofItem: selected).map(list.isFullyVisible) == true
        }
    }

    /// Draws every row again from its state (a new theme), the options bar and the pinned parents too.
    func reloadAll() {
        guard isViewLoaded else { return }
        tree.reloadAll()
        sections.reloadAll()
        optionsBar.apply(optionsBarState, theme: SidebarColors.theme(for: view))
        wayFinder.parents.reloadAll()
        applyChrome()
    }

    private func layoutIfNeeded() {
        root.layoutSubtreeIfNeeded()
    }

    /// The colors of the parts that are not rows.
    func applyChrome() {
        let theme = SidebarColors.theme(for: view)
        foldersTitle.font = ChromeColors.font(size: layout.headingFontSize, weight: 600)
        foldersTitle.textColor = ChromeColors.color(theme.palette.textSecondary)
        foldersTitle.stringValue = "Folders"
        root.needsLayout = true
    }

    // MARK: Loading lines

    /// "Loading folder…" shows when a read has lasted 400 ms.
    private func trackLoading() {
        var loadingNow = Set<SidebarModel.ExactKeyBox>()
        for node in model.nodes.all where node.loading {
            let key = SidebarModel.ExactKeyBox(node.path)
            loadingNow.insert(key)
            if loadingTimers[key] == nil, !loadingShown.contains(key) {
                let delay = Int(ContentStateText.loadingDelayMilliseconds)
                loadingTimers[key] = model.schedule(delay) { [weak self] in
                    guard let self else { return }
                    self.loadingTimers[key] = nil
                    self.loadingShown.insert(key)
                    self.refresh()
                }
            }
        }
        for key in loadingTimers.keys where !loadingNow.contains(key) {
            loadingTimers[key]?()
            loadingTimers[key] = nil
        }
        loadingShown = loadingShown.intersection(loadingNow)
    }

    // MARK: Scrolling to the selection

    /// A folder or section opened by hand: for a moment the sidebar does not scroll to the selection.
    private func noteHandToggle() {
        handToggleTimer?()
        handToggleTimer = model.schedule(SidebarLayout.handToggleSettleMilliseconds) { [weak self] in
            self?.handToggleTimer = nil
        }
    }

    /// Scrolls the selected row into view, as little as it takes, when the selection changes or the rows do.
    private func revealSelectionIfNeeded(_ presentation: TreePresentation, leavingSelection: Bool) {
        // Compared byte for byte: a selection gone from a folder to one whose path differs only in how an accent is
        // stored is another selection.
        let signature = NameKeys.Exact(
            [
                model.placement.rawValue, model.favoritesExpanded ? "f" : "-", model.locationsExpanded ? "l" : "-",
                model.favoriteRows.map(\.id.rawValue).joined(separator: "\0"),
                presentation.visibleItemIDs.map(\.rawValue).joined(separator: "\0"),
                model.selected?.rawValue ?? "",
            ].joined(separator: "|"))
        guard signature != revealSignature else { return }
        revealSignature = signature
        guard let selected = model.selected else { return }
        // A row held under the pointer by a click stays there: the tree isn't scrolled to the selection, which is
        // either that row, in view, or one the click left where it is ("N more" shown above it).
        if holdsScrollPosition || leavingSelection || clickedRow != nil {
            lastRevealed = selected
            return
        }
        if handToggleTimer != nil, lastRevealed == selected { return }
        lastRevealed = selected
        for list in [tree, sections] where !list.isHidden {
            if let index = list.index(ofItem: selected) {
                list.reveal(index)
                return
            }
        }
    }

    // MARK: Which list has the keyboard

    func outline(for subview: SidebarSubview) -> SidebarOutlineView {
        if separate, subview == .favorites, !sections.isHidden { return sections.outline }
        return tree.outline
    }

    /// The keyboard follows the sub-view the keys move in.
    private func syncKeyboardList() {
        guard isFocused, let window = view.window else { return }
        let target = outline(for: model.subview)
        if window.firstResponder !== target { window.makeFirstResponder(target) }
    }

    // MARK: Layout

    /// Lays the parts out under the toolbar band (the title bar's, with the traffic lights): the sections (at most 60%
    /// of the rest), the "Folders" label and the tree.
    fileprivate func layoutParts() {
        let layout = self.layout
        let width = root.bounds.width
        let height = root.bounds.height
        if let last = laidOutHeight, last != height, clickedRow != nil || hasSlack {
            // Not while laying out: the rows are drawn again just after.
            DispatchQueue.main.async { [weak self] in self?.letGoOfClickedRow(animated: false) }
        }
        laidOutHeight = height
        var y = layout.titlebarHeight
        let available = height - y
        if !sections.isHidden {
            let maximum = (available * layout.sectionsMaxHeightShare).rounded(.down)
            let sectionHeight = min(sections.contentHeight, maximum)
            sections.frame = NSRect(x: 0, y: y, width: width, height: sectionHeight)
            y += sectionHeight
        }
        if !foldersHeader.isHidden {
            let font = foldersTitle.font ?? ChromeColors.font(size: layout.headingFontSize, weight: 600)
            let line = SidebarText.lineHeight(font)
            let padding = layout.foldersTitlePadding
            // With a tree that overflows, the label box shrinks with it; the text, centered in it, spills over the first
            // rows of the tree.
            var content = FoldersLabelBox.contentHeight(
                line: line, treeHeight: tree.contentHeight, room: height - y - padding.top - padding.bottom)
            if let held = heldFoldersHeader, held.sidebarHeight == height {
                content = max(0, held.height - padding.top - padding.bottom)
            }
            let headerHeight = padding.top + content + padding.bottom
            foldersHeader.frame = NSRect(x: 0, y: y, width: width, height: headerHeight)
            foldersTitle.frame = NSRect(
                x: padding.left, y: padding.top + (content - line) / 2,
                width: min(
                    SidebarText.width(foldersTitle.stringValue, font: font),
                    max(0, width - padding.left - padding.right)),
                height: line)
            y += headerHeight
        }
        let barHeight = SidebarOptionsBar.height
        wayFinder.topInset =
            foldersHeader.isHidden ? 0 : max(0, foldersHeader.frame.minY + foldersTitle.frame.maxY - y)
        tree.frame = NSRect(x: 0, y: y, width: width, height: max(0, height - y - barHeight))
        tree.updateFade(height: layout.treeFadeHeight)
        optionsBar.frame = NSRect(x: 0, y: max(y, height - barHeight), width: width, height: barHeight)
        wayFinder.update()
    }

    // MARK: The options bar

    /// What the options bar shows: the tree's top, named and drawn as in Locations when it is one of them, and the two
    /// options it turns on and off.
    private var optionsBarState: SidebarOptionsBar.State {
        let root = shownPlace
        let place = model.locations.first { TreePaths.same($0.path, root) }
        return SidebarOptionsBar.State(
            rootTitle: place?.label ?? (root.isEmpty ? "" : rootName(root)),
            rootSymbol: place.map { SidebarIcons.locationSymbolName(for: $0.icon, path: $0.path) } ?? "folder",
            folds: model.options.foldsLeftFolders, shortens: model.options.shortensLongFolders)
    }

    /// What the bar names: the tree's top, or the Trash while the folder on screen is in it, as the tree, which
    /// doesn't show the Trash, stays where it was.
    private var shownPlace: String {
        let home = model.homePath
        if !home.isEmpty, Paths.isInsideTrash(model.currentPath, homePath: home) {
            return FavoriteLabel.trashPath(homePath: home)
        }
        return model.rootPath
    }

    private func rootName(_ path: String) -> String {
        let name = model.nodes[path]?.name ?? ""
        return name.isEmpty ? (path as NSString).lastPathComponent : name
    }

    /// The root pop-up: the places in Locations, each opened as a click on its row opens it, the tree's top checked; a
    /// top that is none of them (Use as Tree Root) is first. Then the folder on screen as the tree's top.
    private func showRootMenu(from button: SidebarBarButton) {
        let menu = rootMenu()
        button.isOpen = true
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.isFlipped ? -4 : button.bounds.height + 4), in: button)
        button.isOpen = false
    }

    /// The root pop-up's menu, as it opens now.
    func rootMenu() -> NSMenu {
        let menu = NSMenu(title: "Tree Root")
        menu.autoenablesItems = false
        let root = model.rootPath
        func item(_ title: String, symbol: String?, on: Bool, action: @escaping () -> Void) -> NSMenuItem {
            let item = ClosureMenuItem(title: title, run: action)
            item.state = on ? .on : .off
            if let symbol { item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
            return item
        }
        let places = model.locations
        if !root.isEmpty, !places.contains(where: { TreePaths.same($0.path, root) }) {
            menu.addItem(item(rootName(root), symbol: "folder", on: TreePaths.same(root, shownPlace)) {})
            menu.addItem(.separator())
        }
        for place in places {
            menu.addItem(
                item(
                    place.label, symbol: SidebarIcons.locationSymbolName(for: place.icon, path: place.path),
                    on: TreePaths.same(place.path, shownPlace)
                ) { [weak self] in self?.model.selectItem(.location(place.path)) })
        }
        // The folder on screen as the top, dimmed where it would change nothing: the folder that is the top already,
        // and the Trash, which the tree doesn't show. None with no folder on screen.
        let current = model.currentPath
        if !current.isEmpty {
            let inTrash = Paths.isInsideTrash(current, homePath: model.homePath)
            let name =
                inTrash && TreePaths.same(current, FavoriteLabel.trashPath(homePath: model.homePath))
                ? (places.first { TreePaths.same($0.path, current) }?.label ?? "Trash") : rootName(current)
            menu.addItem(.separator())
            let useHere = item("Use \u{201C}\(name)\u{201D} as Tree Root", symbol: nil, on: false) {
                [weak self] in self?.rootTree(at: current)
            }
            useHere.isEnabled = !inTrash && !TreePaths.same(current, root)
            menu.addItem(useHere)
        }
        return menu
    }

    /// The options button opens the panel of the tree's options over the bar, and closes it.
    private func toggleOptionsPanel(from button: SidebarBarButton) {
        if optionsPopover.window != nil {
            closeOptionsPanel()
            return
        }
        guard let window = view.window else { return }
        optionsPanel.update(model.options, singleClick: model.singleClickExpand)
        optionsPopover.setSize(optionsPanel.fittingSize)
        optionsPopover.show(from: button, in: window, above: true)
        button.isOpen = true
        // A press anywhere else closes it, as the app's other panels do.
        optionsCloser = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) {
            [weak self] event in
            guard let self else { return event }
            // Escape in the panel, or in this window, closes it and gives the keyboard back to the window.
            if event.type == .keyDown, event.keyCode == 53,
                event.window === self.optionsPopover.window || event.window === self.view.window
            {
                self.closeOptionsPanel()
                if NSApp.isActive, let window = self.view.window, window.isVisible { window.makeKey() }
                return nil
            }
            let button = self.optionsBar.optionsButton
            let onButton =
                event.window === button.window
                && button.bounds.contains(button.convert(event.locationInWindow, from: nil))
            if event.type != .keyDown, event.window !== self.optionsPopover.window, !onButton {
                self.closeOptionsPanel()
            }
            return event
        }
    }

    func closeOptionsPanel() {
        optionsPopover.close()
        optionsBar.optionsButton.isOpen = false
        if let optionsCloser { NSEvent.removeMonitor(optionsCloser) }
        optionsCloser = nil
    }

    /// The options panel is shown, for the tests.
    var optionsPanelShown: Bool { optionsPopover.window != nil }
}

/// The sidebar's top view: it lays its parts out by hand.
final class SidebarRootView: NSView {
    weak var controller: SidebarViewController?

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        MainActor.assumeIsolated { controller?.layoutPartsForRoot() }
    }
}

extension SidebarViewController {
    func layoutPartsForRoot() { layoutParts() }
}

/// What takes files dragged onto the sidebar's rows: the one small seam.
struct SidebarFileDrops {
    /// A row (nil: the background) is offered a drag. The answer is what the drop would do.
    var over: (_ row: SidebarRowState?, _ info: any NSDraggingInfo) -> NSDragOperation
    /// Files dropped on a row.
    var drop: (_ row: SidebarRowState, _ info: any NSDraggingInfo) -> Bool
}
