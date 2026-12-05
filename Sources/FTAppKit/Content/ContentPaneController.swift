// The entries and their details, the order, the folder sizes and size bars, and the selection
import AppKit
import FTFileSystem
import FTFoundation

/// The part of the window's services the pane reads from.
struct ContentLoaders {
    /// Until the window wires its own.
    static let placeholder = ContentLoaders(
        metadata: { _, _, _, _ in [] }, hiddenCount: { _ in 0 }, iconStore: { nil },
        homePath: DiskPath.home.string, openPrivacySettings: {})

    /// The details of items in the folder. `listedAdded` has the Date Added the folder read gave each of them that came
    /// from a listing; the others are asked for theirs. `listedKinds` has what the folder read made of each.
    var metadata:
        @MainActor (
            _ folder: String, _ paths: [String], _ listedAdded: [DiskPath: Int64?],
            _ listedKinds: [DiskPath: FTFileSystem.EntryKind]
        ) async -> [EntryMetadata]
    /// How many items a folder has with hidden files shown.
    var hiddenCount: @MainActor (_ folder: String) async -> Int
    var iconStore: @MainActor () -> FileIconStore?
    var homePath: String
    var openPrivacySettings: @MainActor () -> Void
    /// The value of a field for each of the paths, in their order: what search results ordered or grouped by a date,
    /// the size or the tags read for every result.
    var values: @MainActor (_ paths: [String], _ field: ItemValueField) async -> [ItemValue] = { paths, _ in
        paths.map { _ in .number(nil) }
    }
    /// Items' Finder tags, names and colors.
    var tags: @MainActor (_ paths: [String]) async -> [DiskPath: [FinderTag]] = { paths in
        await BlockingWork.run(qos: .utility) {
            Dictionary(paths.map { (DiskPath($0), FinderTags.shown($0)) }, uniquingKeysWith: { first, _ in first })
        }
    }
}

/// Holds the view of the folder, the states over it, and the background's menu and drops.
final class ContentContainerView: NSView {
    var paneView: NSView? {
        didSet {
            oldValue?.removeFromSuperview()
            if let paneView { addSubview(paneView, positioned: .below, relativeTo: stateView) }
            needsLayout = true
        }
    }
    let stateView = ContentStateView()
    /// The ring of a pane that takes a drop into the folder on screen.
    let dropRing = PaneDropRingView()
    /// The pane's filter bar, across the top of the list.
    let filterBar = ListFilterBarView()
    var topInset = 0.0 {
        didSet { needsLayout = true }
    }
    var backgroundMenu: () -> NSMenu? = { nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        addSubview(stateView)
        addSubview(filterBar)
        addSubview(dropRing)
        setAccessibilityIdentifier("content")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        layoutFilterBar()
        (paneView as? RowsBelowCard)?.roomAboveRows = stateView.roomAboveRows(width: bounds.width)
        dropRing.frame = bounds
    }

    /// The view and the states start under the filter bar while it shows, so nothing in the list is under it. Done at
    /// once when the bar comes or goes, so the selection is brought into view in the list's new height.
    func layoutFilterBar() {
        let bar = filterBar.isShowingFilter ? min(bounds.height, CGFloat(ListFilterBarView.height)) : 0
        filterBar.frame = NSRect(x: 0, y: 0, width: bounds.width, height: bar)
        paneView?.frame = NSRect(x: 0, y: bar, width: bounds.width, height: max(0, bounds.height - bar))
        stateView.frame = NSRect(
            x: 0, y: bar + topInset, width: bounds.width, height: max(0, bounds.height - bar - topInset))
    }

    override func menu(for event: NSEvent) -> NSMenu? { backgroundMenu() }
}

/// The content side of the window: the current view of the folder, the states, and the status line.
final class ContentPaneController: NSViewController, ContentPaneHost {
    // MARK: What the window wires

    var loaders: ContentLoaders
    /// Open the entries; `true` for a folder to open in a new tab.
    var onActivate: (([DirectoryEntry], Bool) -> Void)?
    /// A double-click: the items it acts on (the selection it was made in), the one double-clicked, and whether ⌘
    /// (a new tab) and ⌥ (the other choice of Settings) were held.
    var onDoubleClick:
        ((_ entries: [DirectoryEntry], _ clicked: DirectoryEntry, _ newTab: Bool, _ option: Bool) -> Void)?
    /// The selection a click narrowed to one item, kept until the next click begins: a double-click on that item acts
    /// on them all.
    private var narrowedFrom: (path: DiskPath, selection: ContentSelection)?
    var onSortRequested: ((SortByPreference) -> Void)?
    var onSortSetFromOutside: ((SortByPreference, Bool) -> Void)?
    var onSelectionChanged: ((ContentSelection) -> Void)?
    var onColumnWidthsChanged: (([DetailColumn: Double]) -> Void)?
    /// The List header's right-click menu, for the column clicked (nil: between columns).
    var onHeaderMenu: ((DetailColumn?) -> NSMenu?)?
    var onColumnMoved: ((DetailColumn, DetailColumn?) -> Void)?
    var onCompactListWidthChanged: ((Int) -> Void)?
    var onIconSizeChanged: ((Int) -> Void)?
    /// The Previews view's size was set, for the layout it shows.
    var onPreviewSizeChanged: ((PreviewsLayout, Int) -> Void)?
    var onPreviewLookChanged: ((PreviewsLayout, PreviewLook) -> Void)?
    /// How sidecars show was chosen in the pane (View ▸ Sidecar Files, the status bar): the pane keeps it.
    var onSidecarModeChanged: ((PreviewsLayout, SidecarMode) -> Void)?
    /// The Viewer view's sidecars were chosen: the pane keeps the choice, and the app's from then on.
    var onViewerSidecarsChanged: ((SidecarMode) -> Void)?
    /// The keys the size slider's tooltip names, as chosen in Settings.
    var sizeShortcuts = ShortcutDisplay.defaults {
        didSet { if sizeShortcuts != oldValue { syncSizeSlider() } }
    }
    /// The menu for a right-click on items or on the background.
    var contextMenuProvider: (([DirectoryEntry]?) -> NSMenu?)?
    var dragHooks = ContentDragHooks()
    /// The items on the clipboard the rows mark, and the drop target a drag is over.
    var clipboardMarks: ClipboardMarks?
    var dropTarget: (path: String, state: DropTargetState)?
    var onSearchSubfolders: (() -> Void)?
    /// The filter bar's other mode was chosen: that way of matching is wanted in this view.
    var onToggleFilterMode: (() -> Void)?
    /// The keys of the commands, as Settings has them (the window wires its own).
    var shortcutsProvider: () -> ResolvedShortcuts = { ShortcutCommands.defaultResolved }
    /// The tag keys' keys by tag, for the filter bar's Tags (the window wires its own).
    var tagKeyLabels: () -> [String: String] = { [:] }
    /// Return with an item selected (Open or Rename, as the Return key setting says), Tab, and a command the window runs
    /// for a key the menu does not listen for.
    var onReturn: (() -> Void)?
    var onSwitchPane: (() -> Void)?
    var onCommand: ((ShortcutCommandID) -> Bool)?
    /// A name was typed into the rename field: the window carries the rename out (and answers with `endRename` or
    /// `refuseRename`).
    var onRenameSubmit: ((_ path: String, _ name: String) -> Void)?
    /// A rename began or ended (the folder watch holds outside changes while one is under way).
    var onRenameStateChanged: (() -> Void)?
    /// The rename's item left the list while a refusal was showing: the refusal is said some other way.
    var onRenameLost: ((_ path: String, _ refusal: String?) -> Void)?
    /// The selection, its details or a folder size changed: the Info views describe it again.
    var onDetailsChanged: (() -> Void)?
    /// This window changed the tags of some items (`tagsChanged`).
    var onTagsChanged: (() -> Void)?
    /// Tags were read for some items: what `tagsNow` says may have changed.
    var onTagsRead: (() -> Void)?
    /// A List header asked for the search results to be ordered by a column.
    var onSearchSort: ((SearchResultsSortByPreference) -> Void)?
    var onSearchSortSet: ((SearchResultsSortByPreference, SortDirectionPreference) -> Void)?
    /// The text narrowing the list changed (typed into the results, or cleared): the results bar's field mirrors it.
    var onFilterChanged: ((String) -> Void)?
    /// The typed name or the bar's filters changed: the View menu's filter items follow.
    var onFilterStateChanged: (() -> Void)?

    // MARK: State

    let folderSizes: WindowFolderSizes
    private(set) var mode: ExplorerViewMode
    private(set) var folderPath = ""
    private(set) var listed: [DirectoryEntry] = [] {
        didSet {
            sourceVersion &+= 1
            listedHasPictures = nil
            // Names and, over search results, the folders they are in: no more than the list holds.
            foldedNames.limit = max(Self.foldedNamesFloor, listed.count * 2)
        }
    }
    private(set) var entries: [DirectoryEntry] = []
    /// Whether the listing holds a picture, which offers the bar's Rating menu: worked out once a listing, when the bar
    /// asks.
    private var listedHasPictures: Bool?
    private var offersRating: Bool {
        if let known = listedHasPictures { return known }
        let found = listed.contains {
            !$0.isDirectoryLike && PreviewFacts.kind(ofExtension: $0.fileExtension) == .picture
        }
        listedHasPictures = found
        return found
    }
    /// The folder's listing whole, its sidecars among it, and which of its items are sidecars of which pictures: what
    /// `listed` is made of, the sidecars left out while the pane folds them (View ▸ Sidecar Files). Kept while search
    /// results show, which have no sidecars folded.
    private(set) var listedWhole: [DirectoryEntry] = []
    private(set) var sidecars = ListingSidecars.none
    /// The pictures of a folder read again whose sidecars changed: those of each sidecar among `changedPaths` (nil:
    /// every sidecar's) before and now, and those whose sidecars came or went, of `among` alone where it is given (the
    /// only pictures whose pairing may have changed).
    ///
    /// With `stayed`, the items listed both before and now, a folder's listing read again: only pictures among them
    /// count, as one that left or came (moved to the Trash with its sidecars, brought back by Undo) has nothing on
    /// screen to draw again, and what was made of it is of the same sidecars; and a sidecar named counts only where
    /// its date or size changed, or where it has neither (a link), as a change on disk may merely name it (another
    /// app's tags, a write of File Trail's own heard again).
    static func picturesTouched(
        by changedPaths: [String]?, before: ListingSidecars, now: ListingSidecars, among: Set<DiskPath>? = nil,
        stayed: Set<DiskPath>? = nil
    ) -> Set<DiskPath> {
        var touched = Set<DiskPath>()
        let changed = changedPaths.map { Set($0.lazy.map(DiskPath.init)) }
        if let stayed {
            struct Stamp: Equatable {
                let modifiedMs: Int64?
                let sizeBytes: Int64?
            }
            func stamps(_ sidecars: ListingSidecars) -> [DiskPath: Stamp] {
                var stamps: [DiskPath: Stamp] = [:]
                for entries in sidecars.byPicture.values {
                    for entry in entries {
                        stamps[DiskPath(entry.path)] = Stamp(modifiedMs: entry.modifiedMs, sizeBytes: entry.sizeBytes)
                    }
                }
                return stamps
            }
            if changed?.isEmpty != true {
                let (was, isNow) = (stamps(before), stamps(now))
                for (sidecar, pictures) in now.picturesOf where changed?.contains(sidecar) != false {
                    // One that came or went is a pairing that changed, below.
                    guard let stampBefore = was[sidecar], let stamp = isNow[sidecar] else { continue }
                    guard stamp != stampBefore || (stamp.modifiedMs == nil && stamp.sizeBytes == nil) else { continue }
                    touched.formUnion(pictures.lazy.filter { stayed.contains($0) })
                }
            }
        } else {
            for sidecars in [before, now] where changed?.isEmpty != true {
                for (sidecar, pictures) in sidecars.picturesOf where changed?.contains(sidecar) != false {
                    touched.formUnion(pictures)
                }
            }
        }
        for picture in among ?? Set(before.byPicture.keys).union(now.byPicture.keys)
        where stayed?.contains(picture) != false {
            let was = Set((before.byPicture[picture] ?? []).map(\.path))
            let isNow = Set((now.byPicture[picture] ?? []).map(\.path))
            if was != isNow { touched.insert(picture) }
        }
        return touched
    }

    /// The pictures whose sidecars changed on disk (`picturesTouched`): a viewer showing one reads it again.
    var onSidecarsChanged: (([String]) -> Void)?
    /// The results' pairing by folder, kept from one poll to the next of the same results (`ListingSidecars.ofResults`).
    private var resultsPairing = ResultsPairing()
    /// The shared sidecars being read now (`narrowSharedSidecars`), not asked for again until they are read.
    private var sidecarsReading = Set<DiskPath>()
    /// Awaited before the shared sidecars are read: lets a test hold a read while the folder is read again.
    var sidecarsReadWaits: (@MainActor () async -> Void)?
    /// What each shared sidecar read said it is for (`photoshop:SidecarForExtension`, nil for none), by its path, with
    /// the time and size its entry had then: the pairings, made again by a folder read, a search's results or their
    /// end, are narrowed by it at once, and only a sidecar not read yet, or changed since, is read again.
    private var sidecarsNamed: [DiskPath: (modified: Int64?, size: Int64?, ext: String?)] = [:]
    private(set) var selection = ContentSelection.empty
    /// What the pane shows in place of items: `loading` while a read is under way, otherwise what the last one
    /// settled on.
    var loadState: ContentLoadState { loading == nil ? settled : .loading }
    /// What the last read settled on, kept while the next one is under way: a read that opens nothing goes back to it.
    private var settled = ContentLoadState.idle
    /// A read under way that isn't quiet. With nothing on screen the loading card shows after a moment.
    private var loading: Loading?
    /// A folder is being read for the pane, its items not all on screen yet.
    var isReadingFolder: Bool { loading != nil }

    private struct Loading {
        var cardShown = false
        var timer: TimerToken?
    }
    /// What waits out the Loading… delay; tests move it by hand.
    var timers: any TimerScheduling = TaskTimerScheduler()
    /// A Go To that couldn't read its folder (`directoryError` over the folder still shown): the error card shows over
    /// the items until the next folder is read.
    private(set) var readError: FolderReadError?
    private(set) var hiddenItemCount = 0
    private(set) var sortBy = SortByPreference.name
    private(set) var sortDirection = SortDirectionPreference.asc
    private(set) var foldersFirst = true
    /// What the folder's items are grouped by, and search results by (View ▸ Group By).
    private(set) var groupBy = GroupByPreference.none
    private(set) var searchGroupBy = GroupByPreference.none
    /// The groups in the reverse of their order (View ▸ Group By ▸ Reverse Group Order), the folder's and the results'.
    private(set) var groupReversed = false
    private(set) var searchGroupReversed = false
    /// Whether the groups on screen are reversed: search results' own while they show.
    var activeGroupReversed: Bool { searchDisplay != nil ? searchGroupReversed : groupReversed }
    /// What the list on screen is grouped by: search results' own while they show.
    var activeGroupBy: GroupByPreference { searchDisplay != nil ? searchGroupBy : groupBy }
    /// The groups shown, in order, each with where its items are in `entries`; none while nothing is grouped.
    private(set) var groups: [ShownGroup] = []
    private var dayObserver: (any NSObjectProtocol)?
    /// The day the date groups count from; tests move it.
    var now: () -> Date = { AppClock.now }
    /// What search results are ordered or grouped by and don't carry, read for every result while it is needed.
    private(set) var searchValues = SearchValues(read: { paths, _ in paths.map { _ in .number(nil) } })
    private(set) var includeHidden = false
    private(set) var columnState = ListColumnState.standard
    private(set) var listFilter = ListFilterTyping()
    /// The view's own mode, which its next filter starts in, and the mode of the filter typed now. A view takes the
    /// mode new views start with when it opens (a pane, a tab, a window, the results of a new search); after that only
    /// its own Fuzzy and Contains change it, never the setting or another view.
    private(set) var viewFilterMode = NameMatchMode.fuzzy
    private var typedFilterMode = NameMatchMode.fuzzy
    /// The typed filter's mode, or with none typed the view's.
    var filterMode: NameMatchMode { filter.isEmpty ? viewFilterMode : typedFilterMode }
    /// The filter as it finds names, and the marks it gave names, kept until the text or the mode changes.
    private var filterMatcher: NameMatcher?
    private var filterMarks: [StoredName: [HighlightRange]] = [:]
    /// The filter typed matches nothing: the state says so in place of the view.
    private var nothingMatches = false
    /// Whether the pane says something in place of the items (`refreshState`).
    private var stateShown = false
    var filter: String { listFilter.query }
    private(set) var inlineRename: InlineRenameState?
    /// Counted for the whole app, not per tab: the drafts of renames are kept by this number, and a rename left open in
    /// one tab must not lend what was typed to another tab's.
    private static var renameSessions = 0
    private(set) var entryPaths: [String] = []
    /// Each shown entry's path as the disk spells it, in order: what a row and the selection are found by, byte for
    /// byte. Made once with the order, so no row is given one again as it is drawn.
    private(set) var entryKeys: [DiskPath] = []
    private var positionsCache: [DiskPath: Int]?
    /// The details of the rows asked for. They start over with another folder or other search results.
    private var details = PathReadCache<EntryMetadata>()
    /// Items that changed on disk: they keep what is shown until their details are read again.
    var staleMetadata: Set<String> { Set(details.stale.map(\.string)) }
    /// Details asked for and not sent yet: they go together, a batch per folder, once the rows have all asked.
    private var metadataQueue: [String] = []
    /// The Date Added and the kind of the folder's rows asked for by their entries, as their listing gave them, until
    /// they are read: so the rows on screen are not looked up among all of the folder's.
    private var queuedAdded: [DiskPath: (addedMs: Int64?, kind: FTFileSystem.EntryKind)] = [:]
    private var metadataFlushQueued = false
    /// The Finder tags of the rows on screen. They start over with another folder.
    private var tags = PathReadCache<[FinderTag]>()
    private var windowActive = true
    /// The listed entries by path, each path byte for byte: two names that differ only in how an accent is encoded
    /// are two rows. Made when a selection or a lookup needs it (not for every folder opened).
    private var rowsCache: [DiskPath: DirectoryEntry]?
    private var rowsByPath: [DiskPath: DirectoryEntry] {
        if let rowsCache { return rowsCache }
        let made = Dictionary(listed.map { (DiskPath($0.path), $0) }, uniquingKeysWith: { first, _ in first })
        rowsCache = made
        return made
    }
    private var barScaleCache: (listedCount: Int, version: Int, scale: Int64?)?
    /// The order on screen just before a write or a drag took items away. Their sizes are forgotten first, and a size
    /// order puts a folder without one at the end, so where a selected one stood is counted in this order instead.
    /// Used once, by the selection letting go of what left, and dropped when the selection changes.
    private var orderBeforeRemoval: [String]?
    /// While search results show: what is shown in place of the folder, and the folder as it was, which comes
    /// back when the results are put away.
    private(set) var searchDisplay: ContentSearchDisplay? {
        didSet { sourceVersion &+= 1 }
    }
    /// Counts the changes to what the filter looks through (the folder's items, the search's results), so a narrowing
    /// filter knows whether what it kept still stands.
    private var sourceVersion = 0
    /// What the filter kept last: for the text, mode and source it was made from. Text that only grows narrows these.
    private var lastFiltered: (text: String, mode: NameMatchMode, version: Int, results: [SearchResultItem]?)?
    /// The names beyond ASCII the filter folded, for the folder or search results on screen: let go of with them.
    let foldedNames = FoldedNameCache(limit: ContentPaneController.foldedNamesFloor)
    private static let foldedNamesFloor = 1_000
    private(set) var search: ContentSearchContext?
    private var keptFolder: KeptFolder?

    private struct KeptFolder {
        var filterMode: NameMatchMode
        /// The folder's listing whole and its sidecars, while the results have their own.
        var listedWhole: [DirectoryEntry]
        var sidecars: ListingSidecars
        var loadState: ContentLoadState
        var hiddenItemCount: Int
        var details: PathReadCache<EntryMetadata>
        var scroll: (top: Double, left: Double)
    }
    private var observation: AppearanceModel.Observation?
    private var windowObservers: [any NSObjectProtocol] = []

    private(set) var pane: (any FolderPane)?
    let container = ContentContainerView()
    private let shell = ContentPaneView()

    var theme: Theme { AppearanceModel.shared.theme }
    var iconStore: FileIconStore? { loaders.iconStore() }

    init(mode: ExplorerViewMode = .details, folderSizes: WindowFolderSizes, loaders: ContentLoaders) {
        self.mode = mode
        self.folderSizes = folderSizes
        self.loaders = loaders
        super.init(nibName: nil, bundle: nil)
        folderSizes.observe(self) { [weak self] in self?.folderSizesChanged() }
        searchValues = SearchValues(read: { [weak self] paths, field in
            await self?.loaders.values(paths, field) ?? []
        })
        searchValues.changed = { [weak self] in self?.searchValuesArrived() }
        // The date groups change at midnight; the system says so after a sleep or a clock change too.
        dayObserver = NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main)
        {
            [weak self] _ in
            MainActor.assumeIsolated { self?.dayChanged() }
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    isolated deinit {
        for observer in windowObservers { NotificationCenter.default.removeObserver(observer) }
        if let dayObserver { NotificationCenter.default.removeObserver(dayObserver) }
        loading?.timer?.cancel()
        availableSpace.unwatch(self)
        ListedXMPSidecars.left(by: ObjectIdentifier(self))
    }

    // MARK: View

    /// The rows of the content pane: the search header, the list and the path bar row.
    var contentShell: ContentPaneView { shell }

    override func loadView() {
        shell.list = container
        container.backgroundMenu = { [weak self] in self?.contextMenu(for: nil) }
        container.stateView.onOpenPrivacySettings = { [weak self] in self?.loaders.openPrivacySettings() }
        // The bar's controls leave the keyboard with the list.
        let bar = container.filterBar
        bar.onFocusList = { [weak self] in self?.focusList() }
        bar.onClear = { [weak self] in self?.clearFilters() }
        bar.onAddName = { [weak self] in self?.togglePin() }
        bar.onClearName = { [weak self] in self?.clearFilter() }
        // Of two ways of matching, choosing the other is switching.
        bar.onChooseMode = { [weak self] _ in self?.onToggleFilterMode?() }
        bar.onToggleValue = { [weak self] group, id in self?.toggleFilterValue(id, in: group) }
        bar.onClearGroup = { [weak self] group in self?.clearFilterGroup(group) }
        bar.onHide = { [weak self] in self?.setFilterBarShown(false) }
        bar.onSetName = { [weak self] index, name in self?.setNameFilter(at: index, to: name) }
        bar.onRemoveAllNames = { [weak self] in self?.removeAllNameFilters() }
        bar.menuRows = { [weak self] group in self?.filterMenuRows(group) ?? [] }
        bar.onOpenGroup = { [weak self] group in if group == .tags { self?.tagsMenuOpening() } }
        bar.tagKeyLabels = { [weak self] in self?.tagKeyLabels() ?? [:] }
        container.stateView.onSearchSubfolders = onSearchSubfolders
        shell.onMovedToWindow = { [weak self] window in self?.observeWindow(window) }
        shell.pathBarRow.onSizeSlide = { [weak self] value, done in self?.sizeSlid(to: value, save: done) }
        // In the Viewer view the options' look is its background alone.
        shell.pathBarRow.onPreviewLook = { [weak self] look in
            guard let self else { return }
            if mode == .viewer { viewerBackgroundChanged(look.background) } else { previewLookChanged(look) }
        }
        shell.pathBarRow.onSidecarMode = { [weak self] mode in self?.sidecarModeChanged(mode) }
        shell.pathBarRow.onCalculateSize = { [weak self] in self?.askStatusSize(.calculate) }
        shell.pathBarRow.onRecalculateSize = { [weak self] in self?.askStatusSize(.recalculate) }
        shell.pathBarRow.onStopSize = { [weak self] in self?.askStatusSize(.stop) }
        // The date formatters take a few milliseconds to make: they are made off the main thread, before a row needs them.
        Task.detached(priority: .utility) {
            _ = DateText.shared
        }
        view = shell
        installPane()
        observation = AppearanceModel.shared.observe { [weak self] _ in self?.lookChanged() }
        NotificationCenter.default.addObserver(
            self, selector: #selector(accentDrawnIconsDropped(_:)), name: FileIconStore.accentDrawnIconsDropped,
            object: nil)
    }

    /// The folders' icons were dropped as System Settings' colors changed: the rows ask for them again.
    @objc private func accentDrawnIconsDropped(_ notification: Notification) {
        guard let store = iconStore, notification.object as AnyObject? === store else { return }
        reloadPane(scrollToTop: false)
    }

    private func observeWindow(_ window: NSWindow?) {
        for observer in windowObservers { NotificationCenter.default.removeObserver(observer) }
        windowObservers = []
        guard let window else { return }
        windowActive = window.isKeyWindow
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            windowObservers.append(
                // The window weakly: the center holds this block until the pane goes, and the pane may outlive it.
                NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) {
                    [weak self, weak window] _ in
                    MainActor.assumeIsolated {
                        guard let self, let window else { return }
                        self.windowActive = window.isKeyWindow
                        self.pane?.refreshLook()
                        // Only coming back: the dates of a window just left are as current as they were.
                        if window.isKeyWindow { RelativeClock.shared.windowStateDidChange() }
                    }
                })
        }
    }

    private func lookChanged() {
        pane?.refreshLook()
        updateFilterBar()
        refreshState()
    }

    // MARK: Views by mode

    func setMode(_ newMode: ExplorerViewMode) {
        guard newMode != mode || pane == nil else { return }
        let foldedBefore = foldsSidecars
        let lookBefore = previewLook
        let backgroundBefore = pictureBackground
        // The other view may have another background and captions (the Viewer its own background, several shown Preview
        // Grid's captions): they are drawn again whichever way the pane goes. The bar shows a name typed as the view
        // has it (read only in the Viewer view).
        defer {
            lookMayHaveChanged(from: lookBefore, background: backgroundBefore)
            updateFilterBar()
        }
        // Preview Grid and Preview Rows are one pane laid out two ways: the other lays it out again with its own size
        // and captions, keeping its place and its selection, as a size changed does.
        let staysPreviews = mode.isPreviews && newMode.isPreviews && pane is PreviewsViewController
        mode = newMode
        // Only the Previews view folds sidecars: the folder's items are taken again from the listing as it was read,
        // with or without them, before the new view draws them.
        let refolds = foldsSidecars != foldedBefore && canRefold
        let previousPaths = entryPaths
        if refolds {
            listed = foldedListing
            rowsCache = nil
            reorder()
        }
        // Into a preview view or the Viewer view: the shared sidecars not read yet are read now, which the stars, the
        // marks and the writes that carry them need.
        if newMode.isPreviews || newMode == .viewer, !staysPreviews { narrowSharedSidecars() }
        if staysPreviews {
            if refolds {
                // Other items now: as in a view of another kind, the view starts at the top and then brings the
                // selection's lead into view, rather than keeping an offset that no longer shows the same items.
                reloadPane(scrollToTop: true)
                resanitizeSelection(previousPaths: previousPaths)
                closeRenameIfItemLeft()
                refreshState()
                updateStatus()
            } else {
                pane?.columnsChanged()
            }
            syncSizeSlider()
            pane?.syncSelection()
            return
        }
        installPane()
        // The new view starts at the top and then brings the selection's lead into view.
        reloadPane(scrollToTop: true)
        if refolds {
            // A sidecar selected in another view leaves the selection as Previews folds it away.
            resanitizeSelection(previousPaths: previousPaths)
            closeRenameIfItemLeft()
            refreshState()
            updateStatus()
        }
        // The Viewer view shows the selection as it reloads: told of it again, it would make its strip and the files
        // around the one shown ready a second time. Told again where the selection changed as sidecars folded.
        if !(pane is ViewerFolderPane) || refolds { pane?.syncSelection() }
        // Nothing had the keyboard, or the window itself, which takes it when the view holding it goes: the new view
        // takes it, so it isn't left with no view.
        if let focus = pane?.focusView,
            hadKeyboard || view.window?.firstResponder == nil || view.window?.firstResponder === view.window
        {
            view.window?.makeFirstResponder(focus)
        }
    }

    private var hadKeyboard = false

    /// Makes the Viewer view's pane, its viewer wired by the window; nil where no window shows the pane (a test's
    /// content alone), which shows the List in its place, as a view with none registered does. Given once the pane is
    /// in the Viewer view already (a pane brought back in it, its view made before the window wired it), the Viewer
    /// takes the List's place.
    var makeViewerPane: (() -> ViewerFolderPane?)? {
        didSet {
            guard makeViewerPane != nil, mode == .viewer, pane != nil, !(pane is ViewerFolderPane) else { return }
            installPane()
            reloadPane(scrollToTop: true)
            pane?.syncSelection()
        }
    }
    /// The Viewer view's pane went, with its viewer: another view took its place.
    var onViewerPaneGone: ((ViewerFolderPane) -> Void)?

    /// The Viewer view's pane while it shows.
    var viewerPane: ViewerFolderPane? { pane as? ViewerFolderPane }

    private func installPane() {
        hadKeyboard = pane?.hasKeyboard ?? false
        if let old = pane {
            old.host = nil
            old.removeFromParent()
            if let viewer = old as? ViewerFolderPane { onViewerPaneGone?(viewer) }
        }
        let next: any FolderPane = (mode == .viewer ? makeViewerPane?() ?? nil : nil) ?? ContentViewRegistry.make(mode)
        next.host = self
        addChild(next)
        pane = next
        container.paneView = next.view
        next.showNothingMatches(nothingMatches)
        next.showPaneState(stateShown)
        container.topInset = nothingMatches ? 0 : next.contentTopInset
        next.view.frame = container.bounds
        // The Viewer view has its size, under the filter bar, and is laid out before it shows the selection, so its
        // picture fits the room it has from the first frame rather than none.
        if next is ViewerFolderPane {
            container.layoutFilterBar()
            next.view.layoutSubtreeIfNeeded()
        }
        syncSizeSlider()
    }

    // MARK: A folder

    /// A folder is being read. Its predecessor stays on screen until it arrives; with nothing on screen the loading
    /// card shows after 400 ms.
    func beginLoading(quiet: Bool) {
        // The message goes as the read starts, not when it ends.
        let messageWent = !quiet && readError != nil
        defer { if messageWent { refreshState() } }
        if !quiet { readError = nil }
        guard !quiet, searchDisplay == nil else { return }
        loading?.timer?.cancel()
        loading = Loading()
        guard listed.isEmpty else { return }
        loading?.timer = timers.schedule(after: ContentStateText.loadingDelayMilliseconds / 1000) { [weak self] in
            guard let self, self.loading != nil else { return }
            self.loading?.cardShown = true
            self.refreshState()
        }
    }

    /// A navigation that opens nothing (the folder is gone): the listing in front stays as it was.
    func cancelLoading() {
        endLoading()
        refreshState()
    }

    private func endLoading() {
        loading?.timer?.cancel()
        loading = nil
    }

    /// The read ended with `state`.
    private func settle(_ state: ContentLoadState) {
        endLoading()
        settled = state
    }

    /// A Go To that couldn't be read: the folder on screen stays, with "Couldn’t open this folder" and the error's
    /// message over it, whether or not a read was begun for it.
    func showReadError(_ error: FolderReadError) {
        endLoading()
        readError = error
        refreshState()
    }

    /// The folder on screen as it looks now: what is selected and where the list is scrolled, for Back and Forward to
    /// show it that way again (`captureFolderView`).
    func captureFolderView() -> FolderViewMemory? {
        guard !folderPath.isEmpty, loadState != .idle else { return nil }
        let position = pane?.scrollPosition ?? (top: 0.0, left: 0.0)
        return FolderViewMemory(selection: selection, scrollTop: position.top, scrollLeft: position.left)
    }

    /// Shows a folder that was read. `selecting` is what to select (those that exist); `keepingScroll` for the same
    /// folder read again; `restoring` is how the folder looked when it was left (Back, Forward): its selection, trimmed
    /// to what is still there, and its scroll position.
    func show(
        folder path: String, entries whole: [DirectoryEntry], sidecars found: ListingSidecars = .none,
        selecting paths: [String]?, keepingScroll: Bool, changedPaths: [String]? = nil,
        restoring memory: FolderViewMemory? = nil
    ) {
        // A list left undrawn for a filter's keys is drawn whole, whatever changed.
        let redrawWaited = pendingFilterRedraw != nil
        readError = nil
        let sameFolder = DiskPath(path) == DiskPath(folderPath)
        // Which of the folder's pictures have an XMP sidecar, which the Icons view's pictures of RAWs then look for on
        // disk only for those (`XMPLookup.turn`).
        if let withXMP = found.withXMP {
            ListedXMPSidecars.listed(path, pictures: withXMP, by: ObjectIdentifier(self))
        } else {
            ListedXMPSidecars.left(by: ObjectIdentifier(self))
        }
        // The listing has the items' tags as they are now.
        tagNamesChangedHere = [:]
        if !sameFolder {
            tagNamesAwaited = []
            tags.startOver()
        } else {
            tags.markChanged(changedPaths)
            // What the folder holds changed, and with it maybe the room on its disk.
            availableSpace.folderReadAgain(path)
        }
        // The folder read again under search results (hidden files, a change on disk) waits for them to close; the
        // results keep their own listing and sidecars meanwhile.
        if searchDisplay != nil, var kept = keptFolder, sameFolder {
            kept.listedWhole = whole
            kept.sidecars = found
            kept.loadState = .loaded
            // What changed meanwhile is read again once the results close (nil: everything).
            kept.details.markChanged(changedPaths)
            keptFolder = kept
            return
        }
        let sidecarsBefore = sidecars
        let wholeBefore = listedWhole
        listedWhole = whole
        sidecars = found
        // A listing is read again as it is now: what was read of a sidecar with no time and size (a link) holds no
        // longer.
        forgetUnstampedNames()
        narrowSharedSidecars()
        // The pictures whose sidecars changed on disk, came or went: their stars, turn and mark are of their sidecars,
        // so they are drawn again too, though the pictures themselves didn't change. Of pictures listed before and now
        // only: one moved to the Trash with its sidecars, or brought back with them by Undo, keeps what was made of it.
        let picturesTouched: Set<DiskPath>
        if sameFolder, !sidecarsBefore.isEmpty || !sidecars.isEmpty {
            let listedNow = Set(whole.lazy.map { DiskPath($0.path) })
            let stayed = Set(wholeBefore.lazy.map { DiskPath($0.path) }.filter { listedNow.contains($0) })
            picturesTouched = Self.picturesTouched(
                by: changedPaths, before: sidecarsBefore, now: sidecars, stayed: stayed)
        } else {
            picturesTouched = []
        }
        // The items shown: without the sidecars while the pane folds them into their pictures.
        let newEntries = foldedListing
        endLoading()
        if !sameFolder {
            listFilter.clear()
            typedNameEnded()
            startDetailsOver()
            forgetDatesTakenWanted()
            if !ratingsWaiting.isEmpty || !ratingsKept.isEmpty { forgetRatingsWaiting() }
            hiddenItemCount = 0
        } else {
            // The items that changed have their details read again, and those being read are read once more after.
            details.markChanged(changedPaths)
            // A picture or a sidecar in iCloud only may have come down since: its date taken and its rating are asked
            // for again, once.
            datesTakenAskedThisListing.removeAll()
            ratingsAskedThisListing.removeAll()
        }
        folderPath = path
        settle(.loaded)
        // The same listing read again as it was keeps what is on screen as it is.
        let kept =
            sameFolder
            ? DirectoryListingDiff.keepUnchanged(shown: listed, next: newEntries, path: \.path) : nil
        let unchanged = kept?.isUnchanged == true
        let touched = kept.map { Self.filesTouched($0.changedPaths, before: listed, now: newEntries) } ?? []
        // A folder's own icon can change with nothing else about it: it is drawn again, as the others' can't.
        let changedSet = changedPaths.map { Set($0.lazy.map(DiskPath.init)) }
        let customIconsChanged =
            sameFolder
            ? newEntries.filter { $0.hasCustomIcon == true && changedSet?.contains(DiskPath($0.path)) != false } : []
        for entry in customIconsChanged { iconStore?.forget(IconRequest(entry: entry.iconEntry)) }
        let customIconPaths = Set(customIconsChanged.lazy.map { DiskPath($0.path) })
        let previousPaths = entryPaths
        let previousKeys = entryKeys
        let groupsBefore = groups
        let orderBefore = takeOrderBeforeRemoval()
        listed = newEntries
        tagNamesAsked = false
        rowsCache = nil
        queuedAdded = [:]
        reorder()
        askForTagNames()
        // Nil keeps the selection that still exists (a quiet read); a list of paths is the new selection.
        if let memory {
            // Back and Forward restore the exact selection, checked against the listing read now: what is gone drops,
            // and no gap is kept.
            var restored = memory.selection.sanitized(entryPaths: entryPaths)
            restored.gapIndex = nil
            setSelection(restored, notify: true)
        } else if let paths {
            let lookup = paths.isEmpty ? [:] : rowsByPath
            setSelection(ContentSelection.of(paths.filter { lookup[DiskPath($0)] != nil }), notify: true)
        } else {
            // A selected item that changed on disk (another app's tags) and that the bar's filters now hide leaves the
            // selection, as one the filters come to hide does; one selected outside the filter on purpose (renamed,
            // pasted) and unchanged stays.
            let changedOutOfSight =
                sameFolder && paneFilters.isFiltering
                && selectedHidden(among: changedPaths.map { Set($0.map(DiskPath.init)) })
            resanitizeSelection(
                previousPaths: sameFolder ? orderBefore ?? previousPaths : previousPaths,
                keepingHidden: !changedOutOfSight)
        }
        closeRenameIfItemLeft()
        // Other groups are another order, whose rows are all drawn again.
        let regrouped = groups != groupsBefore
        if let kept, !unchanged, keepingScroll, inlineRename == nil, previousKeys == entryKeys, !regrouped,
            !redrawWaited
        {
            // The same rows in the same order: only the rows of the items that changed are drawn again.
            let reloaded = Set(kept.changedPaths.lazy.map(DiskPath.init)).union(customIconPaths)
            pane?.reloadRows(paths: reloaded)
            filesChanged(changedPaths, besides: reloaded)
        } else if let kept, !unchanged, keepingScroll, inlineRename == nil, !regrouped, groups.isEmpty, !redrawWaited,
            let change = ListChange.between(previousKeys, entryKeys), pane?.apply(change) == true
        {
            // Items came or went, the others in the order they were: only they are put in and taken out, and the rows
            // of the items that changed besides are drawn again.
            let inserted = Set(change.inserted.map { entryKeys[$0] })
            let reloaded = Set(kept.changedPaths.lazy.map(DiskPath.init)).union(customIconPaths).subtracting(inserted)
            if !reloaded.isEmpty { pane?.reloadRows(paths: reloaded) }
            filesChanged(changedPaths, besides: reloaded.union(inserted))
        } else if !unchanged || !keepingScroll || regrouped || redrawWaited {
            // Every row drawn again, as a new listing: each preview is checked against its file again.
            // The same folder in another order (a sort, Folders First, hidden files) starts at its top, and the List
            // stays where it was scrolled sideways: the column whose header was clicked stays in view.
            let keptLeft = sameFolder && !keepingScroll && pane is ListViewController ? pane?.scrollPosition.left : nil
            reloadPane(scrollToTop: !keepingScroll)
            // The Viewer's strip keeps the previews of the same folder's items as it is drawn again (a list drawn whole
            // asks for each anew): with nothing said of what changed, they are checked against their files.
            if sameFolder, changedPaths == nil { viewerPane?.filesChanged(paths: nil) }
            if let keptLeft, let top = pane?.scrollPosition.top { pane?.scrollPosition = (top, keptLeft) }
        } else {
            pane?.refresh(paths: changedSet)
            if !customIconPaths.isEmpty { pane?.reloadRows(paths: customIconPaths) }
            filesChanged(changedPaths, besides: customIconPaths)
        }
        if !picturesTouched.isEmpty {
            pane?.reloadRows(paths: picturesTouched)
            onSidecarsChanged?(picturesTouched.map(\.string))
        }
        // The Viewer view draws again the pictures whose files another app changed (saved, turned), not those whose
        // tags or details alone did, nor those a change on disk merely named (`filesChanged` above), which a re-read of
        // a picture would cost for nothing.
        if let viewerPane, !touched.subtracting(picturesTouched).isEmpty {
            viewerPane.picturesChanged(paths: touched.subtracting(picturesTouched))
        }
        pane?.syncSelection()
        if let memory { pane?.scrollPosition = (memory.scrollTop, memory.scrollLeft) }
        refreshState()
        updateStatus()
        if listed.isEmpty, !includeHidden, !folderPath.isEmpty { loadHiddenCount() }
    }

    /// The items a change on disk named (nil: any) may have new content though their entries are as they were: their
    /// previews are checked again, but for the rows of `reloaded`, drawn again already.
    /// Of `changed`, the items whose files changed, by their date or size: not those whose tags alone did.
    static func filesTouched(
        _ changed: [String], before: [DirectoryEntry], now: [DirectoryEntry]
    ) -> Set<DiskPath> {
        guard !changed.isEmpty else { return [] }
        let asked = Set(changed.lazy.map(DiskPath.init))
        var stamps: [DiskPath: (Int64?, Int64?)] = [:]
        for entry in before where asked.contains(DiskPath(entry.path)) {
            stamps[DiskPath(entry.path)] = (entry.modifiedMs, entry.sizeBytes)
        }
        var touched = Set<DiskPath>()
        for entry in now {
            let key = DiskPath(entry.path)
            guard let stamp = stamps[key], stamp.0 != entry.modifiedMs || stamp.1 != entry.sizeBytes else { continue }
            touched.insert(key)
        }
        return touched
    }

    private func filesChanged(_ changedPaths: [String]?, besides reloaded: Set<DiskPath>) {
        guard let changedPaths else {
            pane?.filesChanged(paths: nil)
            return
        }
        let files = Set(changedPaths.lazy.map(DiskPath.init)).subtracting(reloaded)
        if !files.isEmpty { pane?.filesChanged(paths: files) }
    }

    /// A folder that could not be read: its error shows, and nothing is selected.
    func showError(folder path: String, error: FolderReadError) {
        let sameFolder = DiskPath(path) == DiskPath(folderPath)
        ListedXMPSidecars.left(by: ObjectIdentifier(self))
        if !ratingsWaiting.isEmpty || !ratingsKept.isEmpty { forgetRatingsWaiting() }
        if searchDisplay != nil, var kept = keptFolder, sameFolder {
            kept.listedWhole = []
            kept.sidecars = .none
            kept.loadState = .failed(error)
            keptFolder = kept
            return
        }
        endLoading()
        readError = nil
        if !sameFolder {
            listFilter.clear()
            typedNameEnded()
        }
        folderPath = path
        listNothing()
        startDetailsOver()
        settle(.failed(error))
        setSelection(.empty, notify: true)
        closeRenameIfItemLeft()
        reloadPane(scrollToTop: true)
        refreshState()
        updateStatus()
    }

    /// Nothing listed, and nothing made of what was: the rows, their order and keys, and the groups, which are made
    /// only as the items are ordered and so would otherwise stay over an empty list (the last folder's Today and
    /// September over a Trash that couldn't be read).
    private func listNothing() {
        listed = []
        listedWhole = []
        sidecars = .none
        rowsCache = nil
        entries = []
        entryPaths = []
        entryKeys = []
        positionsCache = nil
        groups = []
    }

    /// With no folder at all.
    func showNoFolder() {
        folderPath = ""
        readError = nil
        // The folder it showed no longer says which of its pictures have an XMP sidecar.
        ListedXMPSidecars.left(by: ObjectIdentifier(self))
        // Nothing of the folder stays, as for another folder: its tags, filter and hidden count, and its rows.
        tags.startOver()
        listFilter.clear()
        typedNameEnded()
        hiddenItemCount = 0
        startDetailsOver()
        listNothing()
        settle(.idle)
        setSelection(.empty, notify: true)
        closeRenameIfItemLeft()
        reloadPane(scrollToTop: true)
        refreshState()
        updateStatus()
    }

    private func loadHiddenCount() {
        let path = folderPath
        Task { @MainActor [weak self] in
            guard let self, let count = Optional(await self.loaders.hiddenCount(path)),
                DiskPath(path) == DiskPath(self.folderPath), self.listed.isEmpty
            else { return }
            self.hiddenItemCount = count
            self.refreshState()
        }
    }

    // MARK: Order, filter and the states

    /// How the folder is ordered and shown. The window re-reads the folder for a new order; a size order is finished
    /// here, as folder sizes arrive.
    func setView(
        sortBy: SortByPreference, direction: SortDirectionPreference, foldersFirst: Bool, includeHidden: Bool,
        groupBy: GroupByPreference = .none, groupReversed: Bool = false
    ) {
        self.sortBy = sortBy
        sortDirection = direction
        self.foldersFirst = foldersFirst
        self.includeHidden = includeHidden
        // The folder is read again for other groups, with the values they need.
        self.groupBy = groupBy
        // The same groups the other way round need no read: they are put in order again at once.
        if groupReversed != self.groupReversed {
            self.groupReversed = groupReversed
            if searchDisplay == nil, !listed.isEmpty { regroup() }
        }
        barScaleCache = nil
        pane?.refreshLook()
    }

    /// Sets the whole filter text at once, with its mode (a tab started from this one); the selection stays.
    func setFilter(_ text: String, mode: NameMatchMode? = nil) {
        guard text != filter || (mode != nil && mode != filterMode) else { return }
        startFilter(mode, ifEmpty: false)
        listFilter.set(text)
        filterChanged(.kept(previousPaths: entryPaths))
    }

    /// A filter starting from nothing takes the default mode, or the one it is given.
    private func startFilter(_ mode: NameMatchMode? = nil, ifEmpty: Bool = true) {
        if !ifEmpty || filter.isEmpty { typedFilterMode = mode ?? viewFilterMode }
    }

    /// Esc, the ✕, or leaving the folder: the whole list returns and the selection is kept, so something found by
    /// filtering can then be seen among its neighbours.
    func clearFilter() {
        guard !filter.isEmpty else { return }
        let previous = entryPaths
        listFilter.clear()
        typedNameEnded()
        filterChanged(.kept(previousPaths: previous))
    }

    /// The typed name ended (Esc, Backspace to nothing, another folder): a bar that typing alone opened goes with it,
    /// unless something is chosen in it.
    private func typedNameEnded() {
        guard barOpenedByTyping else { return }
        barOpenedByTyping = false
        guard !paneFilters.hasChoices else { return }
        paneFilters.isShown = false
    }

    // MARK: The filter bar's filters

    /// The pane's filter bar: whether it shows, the names added to it and the values chosen in its menus. Shown, they
    /// narrow every folder the pane goes to; hidden, they are kept and nothing filters.
    private(set) var paneFilters = PaneFilters() {
        didSet { if paneFilters != oldValue { onFiltersChanged?() } }
    }
    /// The bar shows only because a name was typed while it was hidden: it goes again when the name ends, unless
    /// something was chosen in it meanwhile.
    private var barOpenedByTyping = false {
        didSet { if barOpenedByTyping != oldValue { onFiltersChanged?() } }
    }
    /// The bar was shown or hidden, or a filter in it changed: the tab keeps it (`keptFilters`), at once, as quit
    /// writes only what the tab last kept.
    var onFiltersChanged: (() -> Void)?

    /// The bar as the pane keeps it, at quit, in a tab view and in a copy of the tab: as it shows, but for a bar that
    /// only a typed name opened, which goes with the name.
    var keptFilters: PaneFilters {
        var kept = paneFilters
        if barOpenedByTyping { kept.isShown = false }
        return kept
    }
    /// The bar is on screen and the folder was read without its items' tags, which only the bar needs: it is to be
    /// read again with them.
    var onNeedsTagNames: (() -> Void)?
    /// A read for the tags was asked for this listing: asked once, until the next listing comes.
    private var tagNamesAsked = false
    /// The bar's Tags menu was opened since the bar was last shown: its values need the items' tags.
    private var tagsMenuOpened = false

    /// The folder's items' tags are needed: the bar was shown on purpose (not only by typing), a tag is chosen, or
    /// its Tags menu was opened. Typing alone never reads them, as it opens the bar at every first letter.
    var wantsTagNames: Bool {
        searchDisplay == nil && paneFilters.isShown
            && (!barOpenedByTyping || tagsMenuOpened || !paneFilters.chosenIDs(.tags).isEmpty)
    }

    /// The bar's Tags menu opens: the folder is read with its items' tags if it wasn't.
    func tagsMenuOpening() {
        tagsMenuOpened = true
        askForTagNames()
    }

    /// Whether View ▸ Add Name to Filters can act: a name is typed in a folder.
    var canTogglePin: Bool { !filter.isEmpty && searchDisplay == nil }
    /// Whether View ▸ Clear Filters can act: something is chosen or added in the bar, or a name is typed.
    /// Over search results the bar is hidden, so Clear Filters clears only the results' typed name: the folder's bar
    /// keeps its choices for when its folder shows again.
    var canClearFilters: Bool { !filter.isEmpty || (searchDisplay == nil && paneFilters.hasChoices) }
    /// The bar is on screen: shown, or opened by typing.
    var filterBarShows: Bool { searchDisplay == nil && (paneFilters.isShown || !filter.isEmpty) }

    /// View ▸ Add Name to Filters and the bar's button: the name typed joins the bar's filters, matching as it did, so
    /// nothing on screen changes; the bar stays from then on.
    func togglePin() {
        guard canTogglePin else { return }
        let previous = entryPaths
        paneFilters.names.append(NameFilter(text: filter, mode: filterMode))
        barOpenedByTyping = false
        paneFilters.isShown = true
        listFilter.clear()
        filterChanged(.kept(previousPaths: previous))
    }

    /// View ▸ Show Filters (⇧⌘F) and the toolbar's funnel: the bar shows with the choices it had, or hides, which turns
    /// them off and keeps them. A name typed ends with it.
    /// Show or Hide Filters: the folder's bar. Over search results it isn't shown, and its key there (the item is
    /// dimmed, and a dimmed item's key still runs the command) does nothing but beep, so it never flips the folder's
    /// bar unseen nor clears the results' typed name.
    func toggleFilterBar() {
        guard searchDisplay == nil else {
            NSSound.beep()
            return
        }
        setFilterBarShown(!paneFilters.isShown || barOpenedByTyping)
    }

    func setFilterBarShown(_ shown: Bool) {
        let wasOnScreen = filterBarShows
        barOpenedByTyping = false
        guard shown != paneFilters.isShown || (!shown && wasOnScreen) else { return }
        let previous = entryPaths
        paneFilters.isShown = shown
        if !shown {
            listFilter.clear()
            tagsMenuOpened = false
        }
        // Shown again, what its filters hide leaves the selection, so nothing out of sight is acted on.
        filterChanged(shown ? .keptWhereShown(previousPaths: previous) : .kept(previousPaths: previous))
    }

    /// Clear and View ▸ Clear Filters: every name and value goes, and the name typed; the bar stays as it is.
    func clearFilters() {
        guard canClearFilters else { return }
        let previous = entryPaths
        if searchDisplay == nil { paneFilters.clear() }
        listFilter.clear()
        filterChanged(.kept(previousPaths: previous))
    }

    /// A value of one of the bar's menus chosen, or taken off.
    func toggleFilterValue(_ id: String, in group: FilterGroup) {
        let previous = entryPaths
        paneFilters.toggle(id, in: group)
        if paneFilters.isChosen(id, in: group) { chosenTitles[id] = filterValueTitle(id, in: group) }
        barOpenedByTyping = false
        filterChanged(.keptWhereShown(previousPaths: previous))
    }

    /// A menu's Clear: its values all come off.
    func clearFilterGroup(_ group: FilterGroup) {
        guard !paneFilters.chosenIDs(group).isEmpty else { return }
        let previous = entryPaths
        paneFilters.chosen[group] = nil
        filterChanged(.kept(previousPaths: previous))
    }

    /// A name filter of the bar changed (its way of matching, Matches or Doesn't match) or was removed (nil).
    func setNameFilter(at index: Int, to name: NameFilter?) {
        guard paneFilters.names.indices.contains(index) else { return }
        let previous = entryPaths
        if let name { paneFilters.names[index] = name } else { paneFilters.names.remove(at: index) }
        filterChanged(.keptWhereShown(previousPaths: previous))
    }

    /// Remove All Names: every name filter of the bar goes; the name typed and the menus' values stay.
    func removeAllNameFilters() {
        guard !paneFilters.names.isEmpty else { return }
        let previous = entryPaths
        paneFilters.names = []
        filterChanged(.keptWhereShown(previousPaths: previous))
    }

    /// A pane started from another (Duplicate Tab, a tab moved to another window) takes its bar as it was.
    func setPaneFilters(_ filters: PaneFilters) {
        guard filters != paneFilters else { return }
        let previous = entryPaths
        barOpenedByTyping = false
        paneFilters = filters
        filterChanged(.kept(previousPaths: previous))
    }

    /// An item a filter hides is to be shown (Reveal, Go To a file, a paste, a rename): what hides it goes, and only
    /// that. When the bar's filters hide it they are hidden, kept for when the bar is shown again, and a toast says
    /// so; the typed name (the results' own, over search results) is cleared when it hides the item.
    private func showHidden(_ path: String) {
        guard position(of: path) == nil, let entry = rowsByPath[DiskPath(path)],
            !filter.isEmpty || paneFilters.isFiltering
        else { return }
        var barHidden = false
        if searchDisplay == nil, paneFilters.isFiltering,
            !paneFilters.keeps(
                filterFacts(entry, groups: groupsRead()), matchers: paneFilters.nameMatchers(), cache: foldedNames)
        {
            barHidden = true
            paneFilters.isShown = false
            barOpenedByTyping = false
            // Whether the typed name hides it too shows once the bar's filters are off.
            if !filter.isEmpty { reorder() }
        }
        if !filter.isEmpty, !barHidden || position(of: path) == nil { listFilter.clear() }
        filterChanged(.untouched)
        if barHidden {
            _ = NotificationOverlay.push(
                .info, title: "Filters hidden to show “\(entry.name)”",
                message: filterBarKey.map { "Show Filters (\($0)) brings them back." }
                    ?? "View ▸ Show Filters brings them back.",
                in: view.window)
        }
    }

    // MARK: What the bar's filters read of each item

    /// The titles of the values chosen, kept so a value chosen in another folder is still named in its menu.
    private var chosenTitles: [String: String] = [:]
    /// The list as the typed name left it, before the bar's filters: what the next letter typed narrows.
    private var beforeBarFilters: [DirectoryEntry] = []

    /// What the bar's filters ask of an entry, from what the folder read gave: its tags (read while the bar shows),
    /// its category, its Date Modified in Group By's date groups, its extension. Only
    /// the groups in `groups` are worked out, a pass over thousands of items asking only those it reads; the others
    /// are left as `FilterValue.unread`.
    func filterFacts(
        _ entry: DirectoryEntry, groups: Set<FilterGroup> = Set(FilterGroup.allCases), dates: DateGroups? = nil
    ) -> FilterFacts {
        let isFolder = entry.isDirectoryLike
        let changed = tagNamesChangedHere.isEmpty ? nil : tagNamesChangedHere[DiskPath(entry.path)]
        let tags = groups.contains(.tags) ? changed ?? entry.tagNames ?? (entry.firstTag.map { [$0] } ?? []) : []
        let category: FilterValue =
            groups.contains(.category)
            ? .category(FileCategory.of(kind: entry.kind, fileExtension: entry.fileExtension)) : .unread
        let date: FilterValue =
            groups.contains(.date)
            ? .date((dates ?? DateGroups(now: now())).key(milliseconds: entry.modifiedMs, missing: "No Date")) : .unread
        let fileExtension: FilterValue? =
            isFolder ? nil : groups.contains(.fileExtension) ? .fileExtension(entry.fileExtension) : .unread
        let rating = groups.contains(.rating) ? ratingValues(of: entry) : []
        return FilterFacts(
            name: entry.name, isFolder: isFolder, tags: tags.map(FilterValue.tag), category: category, date: date,
            fileExtension: fileExtension, rating: rating)
    }

    /// The groups the bar's filters read of each item: those with something chosen, and `menu`'s own for its values.
    private func groupsRead(adding menu: FilterGroup? = nil) -> Set<FilterGroup> {
        var groups = Set(paneFilters.chosen.keys)
        if let menu { groups.insert(menu) }
        return groups
    }

    /// Date groups for a pass, made once, when the pass reads dates.
    private func dateGroups(for groups: Set<FilterGroup>) -> DateGroups? {
        groups.contains(.date) ? DateGroups(now: now()) : nil
    }

    /// Whether the bar's filters hide the item at `path` once it has the tags `names`, as a tag key just left it. Search
    /// results aren't filtered by them.
    func filtersHide(_ path: String, withTags names: [String]) -> Bool {
        guard searchDisplay == nil, paneFilters.isFiltering, let entry = rowsByPath[DiskPath(path)] else {
            return false
        }
        var facts = filterFacts(entry)
        facts.tags = names.isEmpty ? [.noTags] : names.map(FilterValue.tag)
        return !paneFilters.keeps(facts, matchers: paneFilters.nameMatchers(), cache: foldedNames)
    }

    /// The rows of one of the bar's menus, counted over the folder as the typed name leaves it.
    func filterMenuRows(_ group: FilterGroup) -> [FilterMenuRow] {
        let groups = groupsRead(adding: group)
        let dates = dateGroups(for: groups)
        // Every item of the folder gives its values, so a name typed changes the counts and not the menu.
        let typed = searchDisplay == nil && !filter.isEmpty ? NameMatcher(filter, mode: filterMode) : nil
        let all = searchDisplay == nil ? listed : beforeBarFilters
        var rows = paneFilters.menu(
            group, items: all.map { filterFacts($0, groups: groups, dates: dates) },
            counted: typed.map { matcher in all.map { matcher.matches($0.name, cache: foldedNames) } },
            titles: chosenTitles, cache: foldedNames, listing: group == .rating ? FilterValue.ratingChoices : [])
        // The Rating menu's choices are there before the ratings are read, which they are only once one is chosen,
        // and then of the items the typed name shows: until those are read its counts aren't every picture's, and none
        // is shown. One the typed name hides isn't waited for.
        let counted = typed.map { matcher in all.filter { matcher.matches($0.name, cache: foldedNames) } } ?? all
        if group == .rating, counted.contains(where: ratingUnknown) {
            rows = rows.map { row in
                var row = row
                row.countKnown = false
                return row
            }
        }
        for row in rows where row.isChosen && !row.isMissing { chosenTitles[row.value.id] = row.value.title }
        return rows
    }

    private func filterValueTitle(_ id: String, in group: FilterGroup) -> String? {
        filterMenuRows(group).first { $0.value.id == id }?.value.title
    }

    /// What becomes of the selection when the filter changes.
    private enum SelectionAfterFilter {
        /// Kept, without what is no longer listed; `previousPaths` is the order the items that left stood in.
        case kept(previousPaths: [String])
        /// Kept as far as it still shows: the chip switched the mode, or the bar was shown, which can hide an
        /// item selected by hand.
        case keptWhereShown(previousPaths: [String])
        /// The name the text fits best, as typing selects; kept when the text is empty.
        case bestMatch
        /// Left as it is: whoever changed the filter sets it next.
        case untouched
    }

    /// The typed name, its mode or the bar's filters changed, whatever changed them: the list is narrowed again and
    /// drawn, and the results bar's field and the View menu's filter items are told, so neither is left showing what
    /// was.
    private func filterChanged(_ after: SelectionAfterFilter, coalescing: Bool = false) {
        let deferred = coalescing && listed.count >= Self.coalescedFilterMinimum && keyIsWaiting()
        if deferred { redrawFilteredSoon() }
        onFilterChanged?(filter)
        reorder()
        if case .kept(let previousPaths) = after { resanitizeSelection(previousPaths: previousPaths) }
        // What the filter comes to hide leaves the selection: nothing unseen is left for Return, ⌘⌫ or a drag to
        // act on.
        if case .keptWhereShown(let previousPaths) = after {
            resanitizeSelection(previousPaths: previousPaths, keepingHidden: false)
        }
        if !deferred {
            pendingFilterRedraw = nil
            pane?.reload(scrollToTop: false)
        }
        if case .bestMatch = after, !filter.isEmpty {
            let match = ListFilter.selection(in: entries, query: filter, mode: filterMode, cache: foldedNames)
            setSelection(match.map { ContentSelection.single($0.path) } ?? .empty, notify: !deferred)
        }
        if !deferred {
            pane?.syncSelection()
            // A list left undrawn for keys that were waiting owes its selection's news to whoever follows it.
            announceOwedSelection()
        }
        refreshState()
        updateStatus()
        onFilterStateChanged?()
        askForTagNames()
    }

    /// While the bar is on screen, the folder's items need their tags for its Tags menu and filter: a listing read
    /// without them is read again, once.
    private func askForTagNames() {
        guard wantsTagNames, !tagNamesAsked, let first = listed.first, first.tagNames == nil else { return }
        tagNamesAsked = true
        onNeedsTagNames?()
    }

    // MARK: Typing a filter in a large folder

    /// From this many items, a typed key's list isn't drawn while more keys are already waiting: drawing every item on
    /// screen again took 70 to 220 ms a key in a folder of thousands at the smallest sizes, and keys typed meanwhile
    /// waited behind it, each to draw a list the next one replaced. The list itself, its order and its selection
    /// follow each key at once; the last key waiting draws it.
    static let coalescedFilterMinimum = 500
    /// A list left undrawn for a key that then went elsewhere is drawn this long after, at most.
    static let filterRedrawLongest: TimeInterval = 0.15

    /// The redraw left for the keys waiting, and the timer that draws it if none of them does.
    private var pendingFilterRedraw: TimerToken? {
        didSet { if pendingFilterRedraw !== oldValue { oldValue?.cancel() } }
    }

    private func redrawFilteredSoon() {
        guard pendingFilterRedraw == nil else { return }
        pendingFilterRedraw = timers.schedule(after: Self.filterRedrawLongest) { [weak self] in
            self?.applyPendingFilter()
        }
    }

    /// Whether another key is already waiting to be handled: the app is behind the typing. The queue is looked at in a
    /// run-loop mode of its own, which nothing else is scheduled in: looked at in the default mode, the run loop ran the
    /// work waiting there (a block, a timer) in the middle of a key, before the list was ordered again.
    var keyIsWaiting: () -> Bool = {
        NSApp.nextEvent(matching: .keyDown, until: .distantPast, inMode: ContentPaneController.peekMode, dequeue: false)
            != nil
    }

    /// The run-loop mode the event queue is looked at in.
    static let peekMode = RunLoop.Mode("com.filetrail.native.filterKeyPeek")

    /// The list drawn for the filter typed, if it waits: before a key, a click, a context menu or a selection made
    /// from outside acts on what the list shows.
    func applyPendingFilter() {
        guard pendingFilterRedraw != nil else { return }
        pendingFilterRedraw = nil
        pane?.reload(scrollToTop: false)
        pane?.syncSelection()
        announceOwedSelection()
    }

    /// How many times every row was drawn again, for a test.
    private(set) var wholeRedraws = 0

    /// Every item drawn again, by anything but a filter's key: it takes the place of a redraw waiting for the typing.
    private func reloadPane(scrollToTop: Bool) {
        wholeRedraws += 1
        pendingFilterRedraw = nil
        pane?.reload(scrollToTop: scrollToTop)
        announceOwedSelection()
        // A measured run (scripts/stalls.sh) looks for when the list is drawn whole: by the next turn of the run loop.
        if StallLog.isOn {
            let fields: [String: any Sendable] = ["items": entries.count, "folder": DiskPath(folderPath).name]
            RunLoop.main.perform(inModes: [.common]) { StallLog.mark("drawn", fields) }
        }
    }

    /// A selection made while the list waited to be drawn, not told yet.
    private var selectionAnnouncementOwed = false

    private func announceOwedSelection() {
        guard selectionAnnouncementOwed else { return }
        selectionAnnouncementOwed = false
        onSelectionChanged?(selection)
    }

    /// A key typed into the list: the text narrows it and selects the first name that starts with it, otherwise the
    /// first match; Backspace takes a character back; Esc brings the list back.
    func applyFilterKey(_ key: ListFilterKey) {
        switch key {
        case .clear:
            clearFilter()
            return
        case .type(let text):
            startFilter()
            // A name typed with the bar hidden opens it, the choices it kept back on and in sight.
            if filter.isEmpty, !paneFilters.isShown, searchDisplay == nil {
                paneFilters.isShown = true
                barOpenedByTyping = true
            }
            listFilter.type(text)
        case .erase:
            listFilter.eraseCharacter()
            if filter.isEmpty { typedNameEnded() }
        case .eraseWord:
            listFilter.eraseWord()
            if filter.isEmpty { typedNameEnded() }
        }
        filterChanged(.bestMatch, coalescing: true)
    }

    /// The mode the view starts in, as it opens: a filter already typed keeps its own.
    /// The mode of the folder's own view, which the pane is saved with: while search results show, the one the folder
    /// comes back in.
    var folderFilterMode: NameMatchMode { keptFolder?.filterMode ?? viewFilterMode }

    func setViewFilterMode(_ mode: NameMatchMode) {
        viewFilterMode = mode
    }

    /// The other mode, from the filter bar or a chip: the view takes it, and the typed filter switches to it and
    /// narrows the list again, the selection kept. Returns the mode, which the caller makes the one new views start
    /// with; other views keep theirs.
    func toggleFilterMode() -> NameMatchMode {
        let next = filterMode.toggled
        viewFilterMode = next
        guard !filter.isEmpty else { return next }
        typedFilterMode = next
        filterChanged(.keptWhereShown(previousPaths: entryPaths))
        return next
    }

    /// The letters to mark in a name: what the filter matched while one is typed, otherwise what the search matched.
    /// Over search results a name the filter didn't match (its folder did) keeps the search's marks.
    func nameMarks(_ name: String) -> [HighlightRange] {
        if let filterMatcher {
            let key = StoredName(name)
            let found = filterMarks[key] ?? filterMatcher.marks(in: name)
            if filterMarks.count >= 10_000 { filterMarks.removeAll(keepingCapacity: true) }
            filterMarks[key] = found
            if !found.isEmpty { return found }
        }
        return search?.marks(in: name) ?? []
    }

    /// The filter's matcher for the text and mode now (the first name kept in the bar's filters while none is typed),
    /// its marks forgotten when either changed.
    private func refreshFilterMatcher() {
        let kept = paneFilters.isFiltering && searchDisplay == nil ? paneFilters.names.first { !$0.excludes } : nil
        let matcher =
            filter.isEmpty
            ? kept.flatMap { NameMatcher($0.text, mode: $0.mode) } : NameMatcher(filter, mode: filterMode)
        if matcher?.text != filterMatcher?.text || matcher?.mode != filterMatcher?.mode { filterMarks.removeAll() }
        filterMatcher = matcher
    }

    private func reorder() {
        refreshFilterMatcher()
        // Text that only grew, in the same mode over the same items, finds among what it kept before.
        let narrowing =
            lastFiltered.map {
                $0.mode == filterMode && $0.version == sourceVersion && ListFilter.narrows($0.text, to: filter)
            } ?? false
        if let searchDisplay {
            // Results narrow by name or by the folder they are in; their order is the search's own. Those shown, without
            // the sidecars folded into their pictures.
            let shown =
                foldsInView && !sidecars.isEmpty
                ? searchDisplay.results.filter {
                    !SidecarIndex.extensions.contains($0.fileExtension) || !sidecars.foldsAway(DiskPath($0.path))
                } : searchDisplay.results
            let pool = narrowing ? lastFiltered?.results ?? shown : shown
            let filtered = ListFilter.filterSearchResults(pool, query: filter, mode: filterMode, cache: foldedNames)
            lastFiltered = filter.isEmpty ? nil : (filter, filterMode, sourceVersion, filtered)
            entries = filter.isEmpty ? listed : filtered.map(SearchResults.entry)
            beforeBarFilters = []
            orderByValues(searchDisplay)
            applyGroups()
            keyEntries()
            barScaleCache = nil
            updateFilterBar()
            return
        }
        var contents = FolderContents(path: folderPath, listed: listed, filter: filter, filterMode: filterMode)
        contents.candidates = narrowing ? beforeBarFilters : nil
        contents.foldedNames = foldedNames
        lastFiltered = filter.isEmpty ? nil : (filter, filterMode, sourceVersion, nil)
        let sizes = folderSizes
        entries = contents.shown(
            sortBy: sortBy, direction: sortDirection, foldersFirst: foldersFirst
        ) { sizes.readySize($0) }
        applyBarFilters()
        applyGroups()
        keyEntries()
        barScaleCache = nil
        updateFilterBar()
    }

    /// The entries were put in order: each one's path is kept as its bytes, once, for the rows and the selection to
    /// be found by.
    private func keyEntries() {
        entryKeys = entries.map { DiskPath($0.path) }
        entryPaths = entryKeys.map(\.string)
        positionsCache = nil
    }

    /// Search results ordered by a date, the size, the kind or the tags: by the values read for them, in the order's direction,
    /// those not read yet or without one last either way; among the same value, as the search ordered them (by name).
    private func orderByValues(_ display: ContentSearchDisplay) {
        guard let field = display.sortBy.valueField else { return }
        let ascending = display.sortDirection == .asc
        let values = entries.map { searchValues.value(field, of: $0.path) }
        let order = NameOrder.current
        // Negative, zero or positive; nil when only one has a value, which then comes first.
        func compare(_ left: ItemValue?, _ right: ItemValue?) -> Int? {
            switch (left, right) {
            case (.number(let l?)?, .number(let r?)?): return l == r ? 0 : (l < r ? -1 : 1)
            case (.text(let l?)?, .text(let r?)?): return TagNameList.compare(l, r, order: order)
            default: return 0
            }
        }
        func has(_ value: ItemValue?) -> Bool { value?.number != nil || value?.text != nil }
        let positions = entries.indices.sorted { left, right in
            switch (has(values[left]), has(values[right])) {
            case (true, false): return true
            case (false, true): return false
            case (false, false): return left < right
            case (true, true):
                let compared = compare(values[left], values[right]) ?? 0
                if compared == 0 { return left < right }
                return ascending ? compared < 0 : compared > 0
            }
        }
        entries = positions.map { entries[$0] }
    }

    /// What search results' order and groups need read for every result: the field of an order or of groups by a
    /// date, the size, the kind or the tags. Nothing for a folder, or for search results ordered and
    /// grouped by what they carry.
    var searchFieldsNeeded: Set<ItemValueField> {
        guard let searchDisplay else { return [] }
        return Set([searchDisplay.sortBy.valueField, searchGroupBy.valueField].compactMap { $0 })
    }

    /// The results' order or groups need values not read yet: they are read, and those no longer needed go.
    private func readSearchValues() {
        searchValues.need(searchFieldsNeeded, paths: listed.map(\.path))
    }

    /// Values came in (their read ended, or has gone on a while): the results are ordered and grouped again with
    /// them, where the list is scrolled.
    private func searchValuesArrived() {
        guard searchDisplay != nil else { return }
        let before = entryPaths
        let keysBefore = entryKeys
        let groupsBefore = groups
        reorder()
        guard entryKeys != keysBefore || groups != groupsBefore else { return }
        resanitizeSelection(previousPaths: before)
        reloadPane(scrollToTop: false)
        pane?.syncSelection()
        updateStatus()
    }

    /// The entries in their groups: each group's items together, in the order shown, the groups in their order.
    private func applyGroups() {
        let by = activeGroupBy
        guard by != .none, !entries.isEmpty else {
            groups = []
            return
        }
        let spans = EntryGroups.make(
            keys: groupKeys(entries, by: by), groupBy: by, foldersFirst: searchDisplay == nil && foldersFirst,
            reversed: activeGroupReversed)
        var ordered: [DirectoryEntry] = []
        ordered.reserveCapacity(entries.count)
        var shown: [ShownGroup] = []
        for span in spans {
            let start = ordered.count
            for position in span.positions { ordered.append(entries[position]) }
            shown.append(ShownGroup(group: span.group, range: start..<ordered.count))
        }
        entries = ordered
        groups = shown
    }

    /// The group of each entry: by its name, its category, the kind or the date or the size or the tag its listing
    /// read, or the folder a search result is in.
    private func groupKeys(_ shown: [DirectoryEntry], by: GroupByPreference) -> [EntryGroupKey] {
        switch by {
        case .none:
            return []
        case .name:
            var names = NameGroupCache()
            return shown.map { names.key(name: $0.name) }
        case .kind:
            // The kind the system calls each item: a search result's is the one read for it, a folder's item's its
            // listing's.
            if searchDisplay != nil {
                return shown.map {
                    KindGroups.key(label: searchValues.value(.kind, of: $0.path)?.text, isFolder: $0.kind == .directory)
                }
            }
            return shown.map { KindGroups.key(label: $0.kindLabel, isFolder: $0.kind == .directory) }
        case .category:
            return shown.map { FileCategory.of(kind: $0.kind, fileExtension: $0.fileExtension).groupKey }
        case .dateTaken:
            // Each day by its own date: a search result's is the one read for it, a folder's item's its listing's.
            let days = DayGroups(now: now())
            if searchDisplay != nil {
                return shown.map { days.key(milliseconds: searchValues.value(.dateTaken, of: $0.path)?.number) }
            }
            return shown.map { days.key(milliseconds: $0.dateTakenMs) }
        case .modified, .created, .added, .lastOpened:
            let dates = DateGroups(now: now())
            let missing =
                by == .lastOpened ? "Never Opened" : by == .added ? "No Date Added" : "No Date"
            // A search result's date is the one read for it; a folder's item's, its listing's.
            if searchDisplay != nil, let field = by.valueField {
                return shown.map {
                    dates.key(milliseconds: searchValues.value(field, of: $0.path)?.number, missing: missing)
                }
            }
            return shown.map { dates.key(milliseconds: $0.groupTimeMs, missing: missing) }
        case .size:
            if searchDisplay != nil {
                return shown.map { SizeGroups.key(bytes: searchValues.value(.size, of: $0.path)?.number) }
            }
            let sizes = folderSizes
            return shown.map {
                SizeGroups.key(bytes: FolderContents.sizeBytes(of: $0) { sizes.readySize($0) })
            }
        case .tags:
            if searchDisplay != nil {
                return shown.map {
                    TagGroups.key(firstTag: TagNameList.first(of: searchValues.value(.tags, of: $0.path)?.text))
                }
            }
            return shown.map { TagGroups.key(firstTag: $0.firstTag) }
        case .folder:
            guard let search, let root = searchDisplay?.rootPath else {
                return shown.map { _ in FolderGroups.key(label: "", parent: "", isSearchedFolder: true) }
            }
            let rootKey = DiskPath(root)
            return shown.map {
                let key = DiskPath($0.path)
                return FolderGroups.key(
                    label: search.folderLabel(key), parent: key.parent.string, isSearchedFolder: key.parent == rootKey)
            }
        }
    }

    // MARK: Groups

    /// The groups made again over the same items (the day changed, search results grouped otherwise): every row is
    /// drawn again where the list is scrolled.
    private func regroup() {
        let previousPaths = entryPaths
        reorder()
        resanitizeSelection(previousPaths: previousPaths)
        reloadPane(scrollToTop: false)
        pane?.syncSelection()
        refreshState()
        updateStatus()
    }

    /// Midnight: the date groups move on a day, Today's items into Yesterday.
    private func dayChanged() {
        guard activeGroupBy.isDate, !groups.isEmpty else { return }
        regroup()
    }

    /// Search results' groups the other way round, or back.
    func setSearchGroupReversed(_ reversed: Bool) {
        guard reversed != searchGroupReversed else { return }
        searchGroupReversed = reversed
        if searchDisplay != nil { regroup() }
    }

    /// Search results' Group By: they are grouped again at once, as they carry what their groups need.
    func setSearchGroupBy(_ by: GroupByPreference) {
        guard by != searchGroupBy else { return }
        searchGroupBy = by
        guard searchDisplay != nil else { return }
        readSearchValues()
        regroup()
    }

    /// The bar's filters narrow what the typed name left, while the bar shows; what they narrowed is kept for their
    /// menus' counts and for the next typed letter to narrow.
    private func applyBarFilters() {
        beforeBarFilters = entries
        readingRatings = false
        // The ratings are read only while a rating is chosen, of a folder: taken off, hidden, or search results shown,
        // what is left to read stops.
        let ratingChosen = paneFilters.isFiltering && !paneFilters.chosenIDs(.rating).isEmpty && searchDisplay == nil
        if !ratingChosen, !ratingsWaiting.isEmpty || !ratingsKept.isEmpty { forgetRatingsWaiting() }
        guard paneFilters.isFiltering else { return }
        var filters = paneFilters
        if !filters.chosenIDs(.rating).isEmpty, searchDisplay == nil {
            // A picture whose rating was never read holds the Rating filter off: the list stays as it was until every
            // one is read, then changes once (`ratingsRead`).
            if readRatings(of: entries) {
                filters.chosen[.rating] = nil
                readingRatings = true
            }
        }
        let groups = Set(filters.chosen.keys)
        let dates = dateGroups(for: groups)
        entries = filters.filter(
            entries, facts: { filterFacts($0, groups: groups, dates: dates) }, cache: foldedNames)
    }

    // MARK: Ratings

    /// Whether the Rating filter waits for pictures whose ratings were never read.
    private(set) var readingRatings = false
    /// The pictures whose ratings are being read for the Rating filter, by the stamp they are read for.
    private var ratingsWaiting: [DiskPath: PreviewFactsCache.Stamp] = [:]
    /// The ratings the Rating filter read of the folder's pictures, by the stamp they were read for, kept while a
    /// rating is chosen: a folder of more pictures than the facts kept for the app hold (`PreviewFactsCache`), or those
    /// facts halved as macOS is short of memory, is filtered by what was read, and a picture is read again only once it
    /// changed, never over and over. A rating for now (a sidecar in iCloud only, not read) is asked for again once a
    /// listing, as the stamp stays when the sidecar comes down (`ratingsAskedThisListing`).
    private var ratingsKept: [DiskPath: KeptRating] = [:]
    private struct KeptRating {
        var stamp: PreviewFactsCache.Stamp
        var rating: XMPRating?
        var forNow: Bool
    }
    /// The pictures whose ratings for now were asked for again since the folder was last listed.
    private var ratingsAskedThisListing = Set<DiskPath>()
    /// How many pictures' ratings were asked for, for a test: each once, unless it changed or its rating is for now.
    private(set) var ratingsAskedCount = 0
    private lazy var ratingsReading: PreviewFactsReading = {
        let reading = PreviewFactsReading(read: PreviewsViewController.factsReader(), disk: PreviewThumbnails.factsDisk)
        reading.onRead = { [weak self] read in self?.ratingsRead(read) }
        return reading
    }()

    /// A picture's values in the Rating menu, as its facts say: the facts of the picture as it is now, or as it was
    /// while it is read again (a sidecar Lightroom rewrote); none for a folder, any other file, or a picture never
    /// read.
    /// A picture whose rating isn't read as it is now, nor before.
    private func ratingUnknown(_ entry: DirectoryEntry) -> Bool {
        guard !entry.isDirectoryLike, PreviewFacts.kind(ofExtension: entry.fileExtension) == .picture else {
            return false
        }
        let key = DiskPath(entry.path)
        let cache = PreviewFactsCache.shared
        return cache.facts(of: key, factsStamp(of: entry, key: key)) == nil && cache.lastFacts(of: key) == nil
            && ratingsKept[key] == nil
    }

    private func ratingValues(of entry: DirectoryEntry) -> [FilterValue] {
        guard !entry.isDirectoryLike, PreviewFacts.kind(ofExtension: entry.fileExtension) == .picture else {
            return []
        }
        let key = DiskPath(entry.path)
        let cache = PreviewFactsCache.shared
        let stamp = factsStamp(of: entry, key: key)
        let kept = ratingsKept[key].flatMap { $0.stamp == stamp ? $0 : nil }
        // What was read whole comes before a rating for now: the filter's, then the app's.
        if let kept, !kept.forNow { return FilterValue.ratings(kept.rating) }
        let known = cache.known(key, stamp)
        if case .read(let facts) = known { return FilterValue.ratings(facts?.rating) }
        if let kept { return FilterValue.ratings(kept.rating) }
        if case .forNow(let facts) = known { return FilterValue.ratings(facts?.rating) }
        if let last = cache.lastFacts(of: key) { return FilterValue.ratings(last?.rating) }
        guard let kept = ratingsKept[key] else { return [] }
        return FilterValue.ratings(kept.rating)
    }

    /// Reads the ratings of the pictures among `items` not known as they are now, at the facts' priority; says whether
    /// any was never read, which holds the Rating filter off until it is.
    private func readRatings(of items: [DirectoryEntry]) -> Bool {
        let cache = PreviewFactsCache.shared
        // Room for the facts of every picture of the folder, as Previews makes it.
        cache.makeRoom(for: items.count)
        var wanted: [PreviewFactsReading.Wanted] = []
        var neverRead = false
        for entry in items where !entry.isDirectoryLike {
            guard PreviewFacts.kind(ofExtension: entry.fileExtension) == .picture else { continue }
            let key = DiskPath(entry.path)
            let sidecars = sidecarFiles(for: key)
            let stamp = PreviewFactsCache.Stamp(entry, sidecars: sidecars)
            let kept = ratingsKept[key].flatMap { $0.stamp == stamp ? $0 : nil }
            if let kept, !kept.forNow { continue }
            // A rating for now (a sidecar in iCloud only) is asked for again once a listing, which may have brought
            // the sidecar down: its stamp is the same either way.
            switch cache.known(key, stamp) {
            case .read: continue
            case .forNow: guard ratingsAskedThisListing.insert(key).inserted else { continue }
            case .unknown:
                guard ratingsAskedThisListing.insert(key).inserted || kept == nil else { continue }
                if cache.lastFacts(of: key) == nil, ratingsKept[key] == nil { neverRead = true }
            }
            guard ratingsWaiting[key] != stamp else { continue }
            ratingsWaiting[key] = stamp
            ratingsAskedCount += 1
            wanted.append(.init(key: key, path: entry.path, stamp: stamp, sidecars: sidecars.map(\.path)))
        }
        // Those kept on disk from a read before come from there at once, the rest are read.
        if !wanted.isEmpty { ratingsReading.add(wanted, lookingUp: true) }
        return neverRead
    }

    /// Ratings came: once none is left to read the list is filtered again, in one change; a rating that changed shows
    /// or hides its picture alone.
    private func ratingsRead(_ read: [PreviewFactsReading.Read]) {
        for item in read {
            // Read for the version waited for; one read for an earlier one is passed over.
            guard let stamp = ratingsWaiting[item.key], stamp == item.stamp else { continue }
            ratingsWaiting[item.key] = nil
            // Kept here as found, whatever the facts kept for the app let go of since; one for now as such.
            let forNow: Bool
            switch item.found {
            case .facts, .none: forNow = false
            case .forNow, .inCloudOnly: forNow = true
            }
            ratingsKept[item.key] = KeptRating(stamp: stamp, rating: item.found.facts?.rating, forNow: forNow)
        }
        guard ratingsWaiting.isEmpty, searchDisplay == nil, !paneFilters.chosenIDs(.rating).isEmpty else { return }
        filterChanged(.keptWhereShown(previousPaths: entryPaths))
    }

    /// The pictures' ratings left to read go with the folder.
    private func forgetRatingsWaiting() {
        ratingsWaiting.removeAll()
        ratingsKept.removeAll()
        ratingsAskedThisListing.removeAll()
        ratingsReading.stop()
    }

    /// Show and Hide Filters' key as Settings → Shortcuts has it; nil with none.
    private var filterBarKey: String? { ShortcutDisplay(shortcuts: shortcuts).label(.toggleFilterBar) }

    private func updateFilterBar() {
        container.filterBar.hideKey = filterBarKey
        var state = FilterBarState()
        state.query = searchDisplay == nil ? filter : ""
        state.mode = filterMode
        state.shown = entries.count
        state.total = listed.count
        state.filters = paneFilters
        // Rating where there are pictures, in a folder: the bar's menus never apply to search results.
        if !(searchDisplay == nil && offersRating) { state.offered.remove(.rating) }
        state.spaceCommand = spaceCommandOverFilter
        state.typedIsReadOnly = mode == .viewer
        let titles = chosenTitles
        state.title = { titles[$0] }
        container.filterBar.show(filterBarShows, state: state, theme: theme)
        container.layoutFilterBar()
    }

    /// The name of the command Space runs while a filter is typed, when ⇧Space is left to type the spaces
    /// (`ContentKeys`); nil while Space types them itself.
    private var spaceCommandOverFilter: String? {
        let keys = shortcuts
        guard let command = keys.command(pressed: "Space"), keys.command(pressed: "Shift+Space") == nil else {
            return nil
        }
        return ShortcutCommands.definition(command).label
    }

    private func refreshState() {
        var kind: ContentStateKind
        switch loadState {
        case .idle:
            kind = .empty(text: ContentStateText.noFolder)
        case .loading:
            kind = entries.isEmpty && loading?.cardShown == true ? .loading : .none
        case .failed(let error):
            kind =
                FolderReadFailure.isTrashRefused(path: folderPath, error: error, homePath: loaders.homePath)
                ? .fullDiskAccess : .error(message: error.message)
        case .loaded:
            if listed.isEmpty {
                kind = .empty(text: ContentStateText.empty(path: folderPath, hiddenItemCount: hiddenItemCount))
            } else if entries.isEmpty, !filter.isEmpty {
                kind = .noMatches(query: filter)
            } else if entries.isEmpty, paneFilters.isFiltering {
                kind = .filtersMatchNothing(
                    folder: DiskPath(folderPath).name, hidden: listed.count, hideKey: filterBarKey)
            } else {
                kind = .none
            }
        }
        if let readError {
            kind =
                FolderReadFailure.isTrashRefused(path: folderPath, error: readError, homePath: loaders.homePath)
                ? .fullDiskAccess : .error(message: readError.message)
        }
        if let searchDisplay {
            kind =
                SearchResultsState.make(
                    isRunning: searchDisplay.isRunning, shownCount: entries.count, totalCount: listed.count,
                    error: searchDisplay.error, errorIsQuiet: searchDisplay.errorIsQuiet, filterQuery: filter
                ).map { .search($0) } ?? .none
        }
        // The Viewer view keeps a file with edits not saved on screen, so they can be saved, whatever the list holds
        // meanwhile (the file gone from an empty folder, a filter or a search that matches nothing).
        if let viewer = viewerPane?.viewer, viewer.isDirty, viewer.path != nil { kind = .none }
        container.stateView.onSearchSubfolders = onSearchSubfolders
        // A filter nothing matches is said in place of the whole view, the List's column header too.
        if case .noMatches = kind { nothingMatches = true } else { nothingMatches = false }
        pane?.showNothingMatches(nothingMatches)
        stateShown = kind != .none
        pane?.showPaneState(stateShown)
        container.topInset = nothingMatches ? 0 : pane?.contentTopInset ?? 0
        let background = pane?.itemsBackground ?? .window
        if container.stateView.kind != kind {
            container.stateView.show(kind, theme: theme, over: background)
            container.needsLayout = true
        } else {
            container.stateView.setBackground(background)
        }
    }

    // MARK: Selection

    /// The selected items' own entries: each found by its path's bytes, so of two names that differ only in how an
    /// accent is encoded, the one selected is the one a command acts on.
    var selectedEntries: [DirectoryEntry] { selection.paths.compactMap { rowsByPath[DiskPath($0)] } }

    /// The listed entry at `path`, shown or left out by the filter.
    func listedEntry(at path: String) -> DirectoryEntry? { rowsByPath[DiskPath(path)] }

    func position(of path: String?) -> Int? {
        guard let path else { return nil }
        let asked = DiskPath(path)
        if let positionsCache { return positionsCache[asked] }
        var made: [DiskPath: Int] = [:]
        made.reserveCapacity(entryKeys.count)
        for (index, key) in entryKeys.enumerated() where made[key] == nil { made[key] = index }
        positionsCache = made
        return made[asked]
    }

    private func setSelection(_ next: ContentSelection, notify: Bool) {
        guard next != selection else { return }
        orderBeforeRemoval = nil
        selection = next
        // A list left undrawn for the keys waiting takes the selection as it's drawn, and tells it then.
        if pendingFilterRedraw == nil { pane?.syncSelection() }
        updateStatus()
        if notify {
            selectionAnnouncementOwed = false
            // The selection as it is now: the Viewer view may have changed it again as it took this one.
            onSelectionChanged?(selection)
        } else if pendingFilterRedraw != nil {
            selectionAnnouncementOwed = true
        }
    }

    /// Whenever the visible entries change (a folder, a sort, a filter), every selected path that is no longer in the
    /// list is dropped, and a selection whose items all left keeps their place for the arrow keys. A renamed, pasted or
    /// new item outside the filter is selected on purpose, and is kept (`keepingHidden`); one the filter itself came
    /// to hide, by another mode or by the bar's filters shown, is not.
    private func resanitizeSelection(previousPaths: [String], keepingHidden: Bool = true) {
        guard !selection.isEmpty || selection.gapIndex != nil else { return }
        if keepingHidden, let lead = selection.leadPath, position(of: lead) == nil, rowsByPath[DiskPath(lead)] != nil {
            return
        }
        setSelection(selection.sanitized(entryPaths: entryPaths, previousPaths: previousPaths), notify: true)
    }

    /// Items a write took away leave the selection before the read that follows it comes in, keeping their place for the
    /// arrow keys. Selected items the filter hides stay.
    func dropFromSelection(_ paths: [String]) {
        let left = Set(paths.lazy.map(DiskPath.init))
        guard selection.paths.contains(where: { left.contains(DiskPath($0)) }) else { return }
        let order = takeOrderBeforeRemoval() ?? entryPaths
        let listed = order + selection.paths.filter { position(of: $0) == nil }
        let staying = listed.filter { !left.contains(DiskPath($0)) }
        droppedByWrite = left
        defer { droppedByWrite = [] }
        setSelection(selection.sanitized(entryPaths: staying, previousPaths: order), notify: true)
    }

    /// The items a write is taking away, while the selection lets go of them (`dropFromSelection`): a view that shows
    /// the selection tells their going from an item merely deselected.
    private(set) var droppedByWrite: Set<DiskPath> = []

    /// Called just before the sizes of what a write or a drag took away are forgotten: the order on screen is kept for
    /// where the selected items that left stood.
    func keepOrderBeforeRemoval() {
        orderBeforeRemoval = selection.isEmpty ? nil : entryPaths
    }

    /// The order kept before a removal, when the list still holds the same items and was only sorted again since.
    private func takeOrderBeforeRemoval() -> [String]? {
        guard let order = orderBeforeRemoval else { return nil }
        orderBeforeRemoval = nil
        guard order.count == entryKeys.count, Set(order.lazy.map(DiskPath.init)) == Set(entryKeys) else { return nil }
        return order
    }

    /// Selects the paths that are listed; the view keeps their lead in view (`RevealKeeper`). A lead a filter hides is
    /// shown: the filter that hides it goes (`showHidden`).
    func select(paths: [String], leadingWithFirstListed: Bool = false) {
        applyPendingFilter()
        let existing = paths.filter { rowsByPath[DiskPath($0)] != nil }
        var selecting = ContentSelection.of(existing)
        // Every one a filter hides is shown, not only the lead: one left hidden would stay selected unseen, and be
        // deleted or moved with the others.
        for path in existing where position(of: path) == nil { showHidden(path) }
        // Led by the first in the list's order, once every one shows: the Viewer view opens on its first page.
        if leadingWithFirstListed,
            let first = existing.compactMap({ path in position(of: path).map { (path, $0) } }).min(by: { $0.1 < $1.1 })
        {
            selecting.leadPath = first.0
        }
        setSelection(selecting, notify: true)
        pane?.syncSelection()
    }

    /// `selection` back as it was, what has left the list since left out, `lead` leading when it is still selected:
    /// the items a viewer stepped through, its last file leading, or those a double-click's first click narrowed.
    func restoreSelection(_ selection: ContentSelection, lead: String?) {
        applyPendingFilter()
        var next = selection.sanitized(entryPaths: entryPaths)
        if let lead, next.paths.contains(where: { DiskPath($0) == DiskPath(lead) }) { next.leadPath = lead }
        for path in next.paths where position(of: path) == nil { showHidden(path) }
        setSelection(next, notify: true)
        pane?.syncSelection()
    }

    /// The pane reports a selection from a click, a key or the marquee: the lead is brought into view when it changes.
    func selectionChanged(_ selection: ContentSelection) {
        restoredScroll = nil
        setSelection(selection, notify: true)
    }

    /// ⌘A with the list focused: every entry on screen (only the matching ones while a filter is typed).
    func selectAllEntries() {
        applyPendingFilter()
        selectionChanged(.all(entryPaths: entryPaths))
    }

    /// Edit ▸ Deselect All.
    func deselectAllEntries() {
        applyPendingFilter()
        selectionChanged(.empty)
    }

    /// Edit ▸ Invert Selection: every entry on screen that isn't selected, and none of those that are, nor any a
    /// filter hides.
    func invertSelection() {
        applyPendingFilter()
        selectionChanged(selection.inverted(entryPaths: entryPaths))
    }

    /// Focuses the view of the folder.
    func focusList() {
        if let focus = pane?.focusView { view.window?.makeFirstResponder(focus) }
    }

    /// The status bar under a viewer whose bars take the dark look (a picture over Neutral Grey or Black) takes it too,
    /// so the picture isn't framed by a light bar; the theme's again otherwise.
    func viewerChromeIsDark(_ dark: Bool) {
        let look = dark ? NSAppearance(named: .darkAqua) : nil
        guard shell.pathBarRow.appearance?.name != look?.name else { return }
        shell.pathBarRow.appearance = look
    }

    var focusView: NSView? { pane?.focusView }

    // MARK: Keys

    var shortcuts: ResolvedShortcuts { shortcutsProvider() }

    func pressedReturn() { onReturn?() }

    func switchPane() { onSwitchPane?() }

    func runCommand(_ command: ShortcutCommandID) -> Bool { onCommand?(command) ?? false }

    // MARK: Rename

    /// Starts renaming the item in its row. The item is shown first: the filter that hides it goes (`showHidden`).
    /// Whether the item is listed.
    @discardableResult
    func beginRename(path: String) -> Bool {
        applyPendingFilter()
        let key = DiskPath(path)
        guard rowsByPath[key] != nil else { return false }
        showHidden(path)
        Self.renameSessions += 1
        inlineRename = InlineRenameState(key: key, error: nil, refusalCount: 0, sessionID: Self.renameSessions)
        pane?.syncRename()
        onRenameStateChanged?()
        return true
    }

    func renameSubmitted(_ name: String) {
        guard let rename = inlineRename else { return }
        onRenameSubmit?(rename.path, name)
    }

    func renameCancelled() { endRename() }

    /// The name was refused: the field stays open with the reason under it.
    func refuseRename(_ message: String) {
        guard var rename = inlineRename else { return }
        rename.error = message
        rename.refusalCount += 1
        inlineRename = rename
        pane?.syncRename()
    }

    /// The rename is over (done, cancelled, or its item left).
    func endRename() {
        guard inlineRename != nil else { return }
        inlineRename = nil
        pane?.syncRename()
        refreshRows()
        onRenameStateChanged?()
    }

    private func refreshRows() {
        pane?.refresh(paths: nil)
    }

    /// A rename field whose item has left the list (another folder opened, the item removed) closes; a refusal it was
    /// showing is said in a dialog so it is not lost.
    private func closeRenameIfItemLeft() {
        guard let rename = inlineRename, rowsByPath[rename.key] == nil else { return }
        let refusal = rename.error
        endRename()
        onRenameLost?(rename.path, refusal)
    }

    // MARK: Search results

    /// Shows search results in place of the folder, or shows them again as they changed. The folder is kept
    /// as it was, to come back when they are put away. A new query or root starts the list at the top and drops the
    /// filter and the details read so far; the selection is the search session's to apply.
    func showSearch(_ display: ContentSearchDisplay) {
        let entering = searchDisplay == nil
        // The Rating filter narrows folders alone: what it was reading stops.
        if !ratingsWaiting.isEmpty || !ratingsKept.isEmpty { forgetRatingsWaiting() }
        let newList = entering || searchDisplay.map { NameKeys.Exact($0.viewKey) } != NameKeys.Exact(display.viewKey)
        if newList { restoredScroll = nil }
        if entering {
            endLoading()
            keptFolder = KeptFolder(
                filterMode: viewFilterMode, listedWhole: listedWhole, sidecars: sidecars,
                loadState: settled, hiddenItemCount: hiddenItemCount, details: details,
                scroll: pane?.scrollPosition ?? (0, 0))
        }
        // What was read for the results' order and groups stays while the same folder is searched: another query,
        // narrowed or changed, reads only the results that have no value yet. The same search run again finds the
        // files as they are now: the dates, sizes and tags read for the last run go.
        let runAgain = !newList && searchDisplay?.run != display.run
        if searchDisplay.map({ DiskPath($0.rootPath) }) != DiskPath(display.rootPath) || runAgain {
            searchValues.reset()
        }
        if newList {
            if !filter.isEmpty {
                listFilter.clear()
                onFilterChanged?(filter)
            }
            startDetailsOver()
        }
        searchDisplay = display
        search = ContentSearchContext(
            display: display, requestSort: { [weak self] key in self?.onSearchSort?(key) },
            setSort: { [weak self] key, direction in self?.onSearchSortSet?(key, direction) })
        settle(.loaded)
        let previousKeys = entryKeys
        let groupsBefore = groups
        // The results whole and their sidecars, paired by folder as a folder's listing is, with those of their
        // pictures the walk found; without the sidecars while the results' own choice folds them.
        listedWhole = display.results.map(SearchResults.entry)
        if newList || runAgain { resultsPairing = ResultsPairing() }
        // Run again, the results are found as they are now: what was read of a sidecar with no time and size holds no
        // longer.
        if runAgain { forgetUnstampedNames() }
        let sidecarsBefore = sidecars
        sidecars = ListingSidecars.ofResults(
            listedWhole, found: display.found, companions: display.companions, folders: display.sidecarFolders,
            caseSensitive: display.caseSensitive, cache: &resultsPairing)
        narrowSharedSidecars()
        // The pictures shown whose sidecars came or went since (a folder listed whole on a later poll, a write), or,
        // run again, any picture with sidecars, which may have changed: their rows are drawn again and their facts
        // read with their sidecars, as a folder read again does. A poll compares only the pictures of the folders it
        // paired anew.
        let picturesTouched =
            newList
            ? []
            : Self.picturesTouched(
                by: runAgain ? nil : [], before: sidecarsBefore, now: sidecars,
                among: runAgain ? nil : resultsPairing.repaired)
        listed = foldedListing
        rowsCache = nil
        reorder()
        readSearchValues()
        // Run again, the results with no time and size (links) are read again too: nothing would tell they changed.
        var readAgain = picturesTouched
        if runAgain {
            for entry in listed where entry.modifiedMs == nil && entry.sizeBytes == nil && !entry.isDirectoryLike {
                readAgain.insert(DiskPath(entry.path))
            }
        }
        // The views see the results' columns and order.
        if newList || previousKeys != entryKeys || groups != groupsBefore {
            selection = selection.sanitized(entryPaths: entryPaths)
            reloadPane(scrollToTop: newList)
        } else {
            pane?.refreshLook()
            if !readAgain.isEmpty { pane?.reloadRows(paths: readAgain) }
        }
        if !picturesTouched.isEmpty { onSidecarsChanged?(picturesTouched.map(\.string)) }
        pane?.syncSelection()
        refreshState()
        updateStatus()
    }

    /// The results are put away: the folder comes back as it was, scrolled where it was.
    func endSearch() {
        guard searchDisplay != nil else { return }
        let kept = keptFolder
        restoredScroll = nil
        searchValues.reset()
        searchDisplay = nil
        search = nil
        keptFolder = nil
        if !filter.isEmpty {
            listFilter.clear()
            onFilterChanged?(filter)
        }
        // The folder's view comes back in its own mode, whatever the results' was.
        if let kept { viewFilterMode = kept.filterMode }
        listedWhole = kept?.listedWhole ?? []
        sidecars = kept?.sidecars ?? .none
        // Narrowed again by what was read of them, the folder's own read under the results having made them anew.
        narrowSharedSidecars()
        // As the pane shows sidecars now, which may have been chosen while the results showed.
        listed = kept == nil ? [] : foldedListing
        settle(kept?.loadState ?? .idle)
        hiddenItemCount = kept?.hiddenItemCount ?? 0
        startDetailsOver(keeping: kept?.details)
        rowsCache = nil
        reorder()
        selection = selection.sanitized(entryPaths: entryPaths)
        reloadPane(scrollToTop: false)
        if let scroll = kept?.scroll { pane?.scrollPosition = scroll }
        pane?.syncSelection()
        refreshState()
        updateStatus()
    }

    /// The results bar's filter field: every change selects one result, the first whose name starts with the text,
    /// else the first match. Emptied, it brings every result back and keeps the selection, as Esc does in a folder, so a
    /// result the filter hid comes back selected.
    func setSearchFilter(_ text: String) {
        guard text != filter else { return }
        startFilter()
        listFilter.set(text)
        filterChanged(.bestMatch)
    }

    /// The results come back as they were left: narrowed by the filter's text in its own mode and scrolled where they
    /// were. The selection is left to whoever brings them back, and the list stays scrolled where it was when that
    /// selection is applied, also when its lead was out of view.
    func restoreSearchView(filter text: String, mode: NameMatchMode, scroll: (top: Double, left: Double)?) {
        guard searchDisplay != nil else { return }
        viewFilterMode = mode
        if text != filter || (!text.isEmpty && mode != filterMode) {
            startFilter(mode, ifEmpty: false)
            listFilter.set(text)
            filterChanged(.untouched)
        }
        guard let scroll else { return }
        view.layoutSubtreeIfNeeded()
        pane?.scrollPosition = scroll
        restoredScroll = scroll
    }

    /// Where results that came back were scrolled, until their selection is applied: selecting brings the lead into
    /// view, and the list is then put back where it was.
    private var restoredScroll: (top: Double, left: Double)?

    /// Applies a selection to the list on screen, bringing its lead into view; results just brought back stay
    /// scrolled where they were left.
    func applySelection(_ next: ContentSelection) {
        applyPendingFilter()
        setSelection(next, notify: true)
        pane?.syncSelection()
        if let scroll = restoredScroll {
            restoredScroll = nil
            pane?.scrollPosition = scroll
        }
    }

    // MARK: Host

    var paneHasKeyboard: Bool { pane?.hasKeyboard ?? false }
    /// The keyboard is in this pane: its list has it (or a dialog keeps the list's focused look), or a field in the pane
    /// does, as a name being renamed.
    var keyboardIsInPane: Bool {
        if paneHasKeyboard { return true }
        let responder = view.window?.firstResponder
        // A field's keyboard is its editor's.
        let field = (responder as? NSTextView)?.delegate as? NSView ?? responder as? NSView
        return field?.isDescendant(of: view) ?? false
    }
    var windowIsActive: Bool {
        guard let window = view.window else { return windowActive }
        #if DEBUG
            // A capture run may not be the app in front, so no window is key: the window then counts as in front,
            // and another window being key still makes this one inactive.
            if Self.isAutomated, NSApp.keyWindow == nil { return true }
        #endif
        return window.isKeyWindow
    }

    private static let isAutomated = CommandLine.arguments.contains("--automation")

    func metadata(for path: String) -> EntryMetadata? { details[path] }

    func folderSizeEntry(_ path: String) -> FolderSizeEntry { folderSizes.entry(path) }

    /// Bars show only while the folder is sorted by size; the largest size among all of its entries, not
    /// only those on screen.
    var sizeBarScale: Int64? {
        guard sortBy == .size, searchDisplay == nil else { return nil }
        if let cache = barScaleCache, cache.listedCount == listed.count, cache.version == folderSizes.version {
            return cache.scale
        }
        let contents = FolderContents(path: folderPath, listed: listed)
        let sizes = folderSizes
        let scale = contents.largestSize { sizes.readySize($0) }
        barScaleCache = (listed.count, folderSizes.version, scale)
        return scale
    }

    func sizeBytes(of entry: DirectoryEntry) -> Int64? {
        FolderContents.sizeBytes(of: entry) { folderSizes.readySize($0) }
    }

    func activate(_ entries: [DirectoryEntry], newTab: Bool) {
        onActivate?(entries, newTab)
    }

    func doubleClicked(_ entry: DirectoryEntry, newTab: Bool, option: Bool) {
        var entries = [entry]
        // The first click narrowed a selection of several to this item: they come back, the item leading, and the
        // double-click acts on them all.
        if let narrowed = narrowedFrom, narrowed.path == DiskPath(entry.path), !newTab {
            narrowedFrom = nil
            let kept = narrowed.selection.paths.compactMap { rowsByPath[DiskPath($0)] }
            if kept.count > 1 {
                entries = kept
                restoreSelection(narrowed.selection, lead: entry.path)
            }
        }
        guard let onDoubleClick else { return activate([entry], newTab: newTab) }
        onDoubleClick(entries, entry, newTab, option)
    }

    func narrowSelection(to entry: DirectoryEntry) {
        narrowedFrom = (DiskPath(entry.path), selection)
        selectionChanged(.single(entry.path))
    }

    func clickBegan() {
        narrowedFrom = nil
    }

    func requestSort(_ sortBy: SortByPreference) {
        onSortRequested?(sortBy)
    }

    func sortSetFromOutside(_ sortBy: SortByPreference, ascending: Bool) {
        onSortSetFromOutside?(sortBy, ascending)
    }

    func columnWidthsChanged(_ widths: [DetailColumn: Double]) {
        columnState.widths = widths
        pane?.columnsChanged()
        onColumnWidthsChanged?(widths)
    }

    func headerMenu(for column: DetailColumn?) -> NSMenu? { onHeaderMenu?(column) }

    /// Size All Columns to Fit, from the header's menu.
    func fitAllColumns() { (pane as? ListViewController)?.fitAllColumns() }

    func columnMoved(_ column: DetailColumn, before: DetailColumn?) { onColumnMoved?(column, before) }

    /// The status bar's slider set the Compact List's column width: the columns follow it while it moves, and the
    /// width is saved once it is let go (or set by a click or a key).
    func compactListWidthChanged(_ width: Double, save: Bool) {
        let clamped = AppPreferenceLimits.clampPaneWidth(width, AppPreferenceLimits.compactListWidthRange)
        shell.pathBarRow.sizeValue = clamped
        if clamped != columnState.compactListWidth {
            columnState.compactListWidth = clamped
            pane?.columnsChanged()
        }
        if save { onCompactListWidthChanged?(clamped) }
    }

    /// The status bar's slider set the Icons view's icon size, in steps of 8 points: the icons follow it while it
    /// moves, and the size is saved once it is let go (or set by a click or a key).
    func iconSizeChanged(_ size: Double, save: Bool) {
        let stepped = AppPreferenceLimits.clampIconSize(size)
        shell.pathBarRow.sizeValue = stepped
        if stepped != columnState.iconSize {
            columnState.iconSize = stepped
            pane?.columnsChanged()
        }
        if save {
            syncSizeSlider()
            onIconSizeChanged?(stepped)
        }
    }

    /// The status bar's slider, or a pinch, set the Previews view's size, in steps of 8 points: the size of the layout
    /// it shows, as each layout has its own. The previews follow it while it moves, and the size is saved once it is
    /// let go (or set by a click or a key).
    func previewSizeChanged(_ size: Double, save: Bool) {
        let layout = shownLayout
        let stepped = AppPreferenceLimits.clampPreviewSize(size)
        shell.pathBarRow.sizeValue = stepped
        if stepped != columnState.previewSizes[layout] {
            columnState.previewSizes[layout] = stepped
            pane?.columnsChanged()
        }
        if save {
            syncSizeSlider()
            onPreviewSizeChanged?(layout, stepped)
        }
    }

    /// The Previews view's size in the layout it shows.
    var previewSize: Int { columnState.previewSizes[shownLayout] }

    func previewSizePinched(to size: Double, done: Bool) {
        guard mode.isPreviews else { return }
        previewSizeChanged(size, save: done)
        shell.pathBarRow.flashSizeValue()
    }

    /// The preview view on screen, or the one the pane would show: its options are the ones the size, the captions
    /// and the sidecars act on. Preview Grid's in the other views; in the Viewer, whose background and sidecars are its
    /// own, the captions several shown take.
    var shownLayout: PreviewsLayout { mode.previewsLayout ?? .grid }

    /// The captions of the preview view on screen, as the pane keeps them.
    var previewLook: PreviewLook { columnState.previewLooks[shownLayout] }

    /// View ▸ Captions, or the status bar's options, gave the preview view on screen other captions: it lays its items
    /// out again, keeping its place, and the pane keeps them as it keeps its size, for that view alone.
    func previewLookChanged(_ look: PreviewLook) {
        let layout = shownLayout
        guard look != columnState.previewLooks[layout] else { return }
        let lookBefore = previewLook
        let backgroundBefore = pictureBackground
        columnState.previewLooks[layout] = look
        lookMayHaveChanged(from: lookBefore, background: backgroundBefore)
        pane?.columnsChanged()
        syncSizeSlider()
        onPreviewLookChanged?(layout, look)
    }

    /// The size shows over the status text for a moment, as it does after Make Bigger.
    func flashViewSize() {
        guard viewSize != nil else { return }
        shell.pathBarRow.flashSizeValue()
    }

    /// The size of the view on screen, which View ▸ Make Bigger, Make Smaller and Default Size change; nil in the List.
    var viewSize: ViewSize? {
        ViewSize.of(
            mode, iconSize: columnState.iconSize, compactListWidth: columnState.compactListWidth,
            previewSize: columnState.previewSizes[shownLayout])
    }

    /// View ▸ Make Bigger, Make Smaller or Default Size: the icons or the columns go a step bigger or smaller, or back
    /// to their default, and are saved. The slider follows, and the size shows over the status text as it does while
    /// the slider moves, even when it is already at its end.
    func stepViewSize(_ change: ViewSize.Change) {
        guard let size = viewSize else { return }
        // Rows go by one picture more or fewer a row.
        let rows = change == .reset ? nil : previews?.previewSize(after: size.value, bigger: change == .bigger)
        let next = Double(rows ?? size.stepped(change))
        switch mode {
        case .icons: iconSizeChanged(next, save: true)
        case .list: compactListWidthChanged(next, save: true)
        case .previewGrid, .previewRows: previewSizeChanged(next, save: true)
        case .details, .viewer: return
        }
        syncSizeSlider()
        shell.pathBarRow.flashSizeValue()
    }

    /// The slider moved: the icon size goes in steps of 8 points, the column width in steps of 40, as Make Bigger and
    /// Make Smaller step them.
    private func sizeSlid(to value: Double, save: Bool) {
        switch mode {
        case .icons: iconSizeChanged(value, save: save)
        case .list:
            compactListWidthChanged(Double(AppPreferenceLimits.stepCompactListWidth(value)), save: save)
            if save { syncSizeSlider() }
        case .previewGrid, .previewRows:
            // Any size, in Rows as in Grid: Make Bigger and Make Smaller step by the pictures a row holds.
            previewSizeChanged(value, save: save)
        case .details, .viewer: break
        }
    }

    /// The pane, while it shows the Previews view.
    private var previews: PreviewsViewController? { pane as? PreviewsViewController }

    /// The slider shows the icon size in the Icons view and the column width in the Compact List; the List has none.
    private func syncSizeSlider() {
        let bar = shell.pathBarRow
        let slider = bar.sizeSlider
        // The Viewer view's options are its background and sidecars, held as a look of no captions.
        bar.previewOptions.isViewer = mode == .viewer
        bar.previewLook =
            mode.isPreviews
            ? previewLook
            : mode == .viewer ? PreviewLook(caption: .none, background: columnState.viewerBackground) : nil
        bar.sidecarMode = sidecarModeShown
        switch mode {
        case .icons:
            let range = AppPreferenceLimits.iconSizeRange
            slider.minValue = Double(range.lowerBound)
            slider.maxValue = Double(range.upperBound)
            slider.doubleValue = Double(columnState.iconSize)
            bar.sizeValue = columnState.iconSize
            slider.toolTip = Tooltips.sizeSliderTooltip(.icons, shortcuts: sizeShortcuts)
            bar.showsSizeSlider = true
        case .list:
            let range = AppPreferenceLimits.compactListWidthRange
            slider.minValue = Double(range.lowerBound)
            slider.maxValue = Double(range.upperBound)
            slider.doubleValue = Double(columnState.compactListWidth)
            bar.sizeValue = columnState.compactListWidth
            slider.toolTip = Tooltips.sizeSliderTooltip(.list, shortcuts: sizeShortcuts)
            bar.showsSizeSlider = true
        case .previewGrid, .previewRows:
            let range = AppPreferenceLimits.previewSizeRange
            slider.minValue = Double(range.lowerBound)
            slider.maxValue = Double(range.upperBound)
            slider.doubleValue = Double(previewSize)
            bar.sizeValue = previewSize
            slider.toolTip = Tooltips.sizeSliderTooltip(mode, shortcuts: sizeShortcuts)
            bar.showsSizeSlider = true
        // The List has no size, and the Viewer's file has its own zoom, in its bar.
        case .details, .viewer:
            bar.showsSizeSlider = false
        }
    }

    func contextMenu(for entries: [DirectoryEntry]?) -> NSMenu? {
        contextMenuProvider?(entries)
    }

    func clipboardMark(for path: String) -> ContentClipboardMark? {
        clipboardMarks?.mark(for: path).map { $0.isCut ? .cut : .copy }
    }

    /// The kinds of file whose previews the Icons view doesn't show, from the preferences.
    var previewKindsOff: Set<PreviewKind> = [] {
        didSet { if previewKindsOff != oldValue { pane?.previewKindsChanged() } }
    }

    /// Whether the Previews view's pictures show their format where the folder has more than one (Settings →
    /// Previews): the items on screen are drawn again with or without it.
    var showsFormatBadges = false {
        didSet { if showsFormatBadges != oldValue { pane?.refreshLook() } }
    }

    /// What is behind the pictures of the preview view on screen, or Preview Grid's in the other views: the pane keeps
    /// it with the view's captions. The Viewer view has its own, a passing look too (the owner, 2026-12-04 and
    /// 2026-12-05).
    var pictureBackground: PictureBackground { mode == .viewer ? columnState.viewerBackground : previewLook.background }

    /// View ▸ Background Behind Pictures in the Viewer view: its own, which the pane keeps, as it keeps a preview
    /// view's with its captions.
    func viewerBackgroundChanged(_ background: PictureBackground) {
        guard background != columnState.viewerBackground else { return }
        let lookBefore = previewLook
        let backgroundBefore = pictureBackground
        columnState.viewerBackground = background
        lookMayHaveChanged(from: lookBefore, background: backgroundBefore)
        syncSizeSlider()
        onViewerBackgroundChanged?(background)
    }

    /// The Viewer view's background was chosen: the pane keeps it, and the app's from then on.
    var onViewerBackgroundChanged: ((PictureBackground) -> Void)?

    /// What the viewer draws with changed: the background behind its pictures (the Viewer's own), or the captions
    /// several shown take (Preview Grid's).
    var onViewerLookChanged: (() -> Void)?

    private func lookMayHaveChanged(from before: PreviewLook, background backgroundBefore: PictureBackground) {
        // Another view may draw over another background, the same as before or not: the messages are written on it.
        container.stateView.setBackground(pane?.itemsBackground ?? .window)
        let now = previewLook
        let background = pictureBackground
        if background != backgroundBefore { pane?.pictureBackgroundChanged() }
        guard
            background != backgroundBefore || now.caption != before.caption || now.captionPlace != before.captionPlace
        else { return }
        onViewerLookChanged?()
    }

    /// Settings → General ▸ Show available space in every folder, from the preferences: off, the status bar says the
    /// room left on the disk only at a disk's top folder and for a disk selected.
    var showsAvailableSpace = false {
        didSet { if showsAvailableSpace != oldValue { updateStatus() } }
    }

    /// Where the status bar's room left on the disk is read: the app's, shared by every window; tests give their own.
    var availableSpace = AvailableSpace.shared {
        didSet {
            oldValue.unwatch(self)
            updateStatus()
        }
    }

    /// Settings → General ▸ Use more memory, disk and processor for speed, from the preferences: how far ahead the
    /// Previews view reads (`PreviewThumbnails.memory` is the app's, which the budgets follow).
    var memoryForSpeed = MemoryForSpeed.standard {
        didSet { if memoryForSpeed != oldValue { pane?.memoryForSpeedChanged() } }
    }

    /// The columns and the views' sizes, from the preferences.
    func setColumns(_ state: ListColumnState) {
        guard state != columnState else { return }
        let foldedBefore = foldsSidecars
        let lookBefore = previewLook
        let backgroundBefore = pictureBackground
        columnState = state
        lookMayHaveChanged(from: lookBefore, background: backgroundBefore)
        pane?.columnsChanged()
        syncSizeSlider()
        if foldsSidecars != foldedBefore { refold() }
    }

    // MARK: Details of the rows on screen

    /// Whether the details of rows asked for are still being read.
    var isReadingDetails: Bool { details.isReading }

    /// Another folder or other search results: nothing is known of the new rows, or what `kept` knew.
    /// Another folder or other search results: what was read of the items before goes, and the names the filter
    /// folded with it.
    private func startDetailsOver(keeping kept: PathReadCache<EntryMetadata>? = nil) {
        details.startOver(keeping: kept)
        metadataQueue = []
        queuedAdded = [:]
        foldedNames.removeAll()
    }

    func requestMetadata(for entries: [DirectoryEntry]) {
        // Search results came from no folder read, and are asked for their own date.
        if searchDisplay == nil {
            for entry in entries { queuedAdded[DiskPath(entry.path)] = (entry.addedMs, entry.kind) }
        }
        requestMetadata(for: entries.map(\.path))
    }

    func requestMetadata(for paths: [String]) {
        metadataQueue += details.begin(paths)
        guard !metadataQueue.isEmpty, !metadataFlushQueued else { return }
        metadataFlushQueued = true
        Task { @MainActor [weak self] in self?.flushMetadata() }
    }

    private func flushMetadata() {
        metadataFlushQueued = false
        let batch = metadataQueue
        metadataQueue = []
        guard !batch.isEmpty else { return }
        // Search results are spread over many folders, and the Trash over the disks: one batch per folder, each shown
        // as it comes, so a slow folder keeps only its own rows waiting.
        var byFolder: [DiskPath: [String]] = [:]
        var order: [DiskPath] = []
        for path in batch {
            let parent = DiskPath(path).parent
            if byFolder[parent] == nil { order.append(parent) }
            byFolder[parent, default: []].append(path)
        }
        for parent in order { readMetadata(in: parent.string, byFolder[parent] ?? []) }
    }

    private func readMetadata(in folder: String, _ paths: [String]) {
        let listKey = listKey
        let generation = details.generation
        // A folder's rows have their Date Added from the folder read, the one the folder is sorted by, and their kind,
        // so no folder is asked again whether it is a package; search results came from no folder read.
        var listedAdded: [DiskPath: Int64?] = [:]
        var listedKinds: [DiskPath: FTFileSystem.EntryKind] = [:]
        if searchDisplay == nil {
            // A row asked for by its path alone (read again after it changed) is found among the folder's rows.
            var rows: [DiskPath: DirectoryEntry]?
            for path in paths {
                let key = DiskPath(path)
                if let queued = queuedAdded.removeValue(forKey: key) {
                    listedAdded.updateValue(queued.addedMs, forKey: key)
                    listedKinds[key] = queued.kind
                } else {
                    if rows == nil { rows = rowsByPath }
                    if let row = rows?[key] {
                        listedAdded.updateValue(row.addedMs, forKey: key)
                        listedKinds[key] = row.kind
                    }
                }
            }
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let items = await self.loaders.metadata(folder, paths, listedAdded, listedKinds)
            let belongs = NameKeys.Exact(listKey) == NameKeys.Exact(self.listKey)
            let answers = Dictionary(items.map { (DiskPath($0.path), $0) }) { $1 }
            let known = paths.filter { self.details[$0] != nil }
            guard let readAgain = self.details.finish(paths, from: generation, answers: belongs ? answers : nil),
                belongs
            else { return }
            // The rows that changed: those read, and those found gone that showed details from before. Nothing found
            // for a row that showed none (the folder is gone) changes no row.
            var changed = Set(answers.keys)
            for path in known where self.details[path] == nil { changed.insert(DiskPath(path)) }
            if !changed.isEmpty { self.pane?.refresh(paths: changed) }
            self.updateStatus()
            if !readAgain.isEmpty { self.requestMetadata(for: readAgain) }
        }
    }

    // MARK: Finder tags

    /// What is listed: the search results shown, or the folder. An answer read for another list doesn't count.
    private var listKey: String { searchDisplay?.viewKey ?? folderPath }

    /// What was read for the item on screen, unless it changed since and its listing read it again; then what the
    /// listing read, which an item with a colored tag has from its first frame.
    func tagColors(for entry: DirectoryEntry) -> [FinderTagColor] {
        if let read = tags.current(entry.path) { return FinderTags.colors(of: read) }
        return entry.tagColors ?? tags[entry.path].map(FinderTags.colors(of:)) ?? []
    }

    /// The tags of the item listed at `path` as the pane knows them now, colors and names, as `tagColors(for:)` says;
    /// nil for an item it doesn't list.
    func tagsNow(at path: String) -> (colors: [FinderTagColor], names: [String])? {
        guard let entry = listedEntry(at: path) else { return nil }
        if let read = tags.current(entry.path) { return (FinderTags.colors(of: read), read.map(\.name)) }
        let read = tags[entry.path]
        return (
            entry.tagColors ?? read.map(FinderTags.colors(of:)) ?? [], entry.tagNames ?? read?.map(\.name) ?? []
        )
    }

    func dateTaken(of entry: DirectoryEntry) -> Date? {
        if let taken = entry.listedDateTakenAt { return taken }
        let created = ListCellText.createdAt(entry, details[entry.path])
        guard !entry.isDirectoryLike, PreviewFacts.kind(ofExtension: entry.fileExtension) == .picture else {
            return created
        }
        let key = DiskPath(entry.path)
        switch PreviewFactsCache.shared.known(key, factsStamp(of: entry, key: key)) {
        case .read(let facts): return facts?.dateTaken ?? created
        case .forNow(let facts):
            // Its own date, or its creation date, for now; read again once a new listing may have brought it down, as
            // Previews reads it, but once a listing, so the rows drawn again as dates come don't ask for it over and
            // over.
            if datesTakenAskedThisListing.insert(key).inserted { askDateTaken(key, entry) }
            return facts?.dateTaken ?? created
        case .unknown:
            datesTakenAskedThisListing.insert(key)
            askDateTaken(key, entry)
            return nil
        }
    }

    /// The pictures whose dates taken were asked for since the folder was last listed: one in iCloud only is asked for
    /// again only after the next listing.
    private var datesTakenAskedThisListing = Set<DiskPath>()

    /// The photos whose dates taken were asked for and aren't read yet, in the order they were asked (the rows on
    /// screen first): read off the main thread as one list, once the main loop turns, and their rows drawn again as
    /// they come. Forgotten with the folder (`forgetDatesTakenWanted`).
    private var datesTakenWanted: [DiskPath: PreviewFactsReading.Wanted] = [:]
    private var datesTakenOrder: [DiskPath] = []
    private var datesTakenFlushQueued = false
    private lazy var datesTaken: PreviewFactsReading = {
        let reading = PreviewFactsReading()
        reading.onRead = { [weak self] read in
            guard let self else { return }
            for item in read { self.datesTakenWanted[item.key] = nil }
            self.datesTakenOrder.removeAll { self.datesTakenWanted[$0] == nil }
            self.pane?.refresh(paths: Set(read.map(\.key)))
        }
        return reading
    }()

    /// A picture's facts as they are now, its sidecars' stamp with its own, as the Previews view keeps them: the one
    /// cache serves both.
    private func factsStamp(of entry: DirectoryEntry, key: DiskPath) -> PreviewFactsCache.Stamp {
        PreviewFactsCache.Stamp(entry, sidecars: sidecarFiles(for: key))
    }

    private func askDateTaken(_ key: DiskPath, _ entry: DirectoryEntry) {
        guard datesTakenWanted[key] == nil else { return }
        let sidecars = sidecarFiles(for: key)
        datesTakenWanted[key] = .init(
            key: key, path: entry.path, stamp: PreviewFactsCache.Stamp(entry, sidecars: sidecars),
            sidecars: sidecars.map(\.path))
        datesTakenOrder.append(key)
        guard !datesTakenFlushQueued else { return }
        datesTakenFlushQueued = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.datesTakenFlushQueued = false
            self.datesTaken.read(self.datesTakenOrder.compactMap { self.datesTakenWanted[$0] })
        }
    }

    /// Another folder: the dates asked for in the last one are no longer wanted, and their read stops.
    private func forgetDatesTakenWanted() {
        datesTakenAskedThisListing.removeAll()
        guard !datesTakenWanted.isEmpty else { return }
        datesTakenWanted = [:]
        datesTakenOrder = []
        datesTaken.stop()
    }

    /// The item's tags, names and all, as a read of the rows on screen found them; nil until one has.
    func tags(for entry: DirectoryEntry) -> [FinderTag]? {
        tags.current(entry.path) ?? tags[entry.path]
    }

    /// Tags are read for the items on screen in every view, which draw them: reading them for a whole folder would
    /// cost a call per item for what is rarely there.
    func requestTags(for paths: [String]) {
        let wanted = tags.begin(paths)
        guard !wanted.isEmpty else { return }
        let listKey = listKey
        let generation = tags.generation
        Task { @MainActor [weak self] in
            guard let self else { return }
            let colors = await self.loaders.tags(wanted)
            let belongs = NameKeys.Exact(listKey) == NameKeys.Exact(self.listKey)
            guard let readAgain = self.tags.finish(wanted, from: generation, answers: belongs ? colors : nil), belongs
            else { return }
            self.tagsRead(colors)
            self.pane?.refresh(paths: Set(wanted.lazy.map(DiskPath.init)))
            self.onTagsRead?()
            if !readAgain.isEmpty { self.requestTags(for: readAgain) }
        }
    }

    /// An Undo or Redo changed items in place (their tags, their permissions), perhaps through a link to them or by
    /// another of their names: the tags of every item read so far, which are those near the rows on screen, are read
    /// again. Search results aren't watched, and a folder read again marks no tags as changed.
    func readTagsAgain() {
        let known = tags.values.keys.map(\.string)
        tags.markChanged(nil)
        if !known.isEmpty { requestTags(for: known) }
        // The Info panel reads the tags of what it shows itself, whatever the rows read.
        onTagsChanged?()
    }

    /// This window changed the items' tags: they are read again now, before the change on disk is heard of, and the
    /// bar's filters take them as they come, so a disk that sends no word of the change still filters the list again.
    func tagsChanged(_ paths: [String]) {
        tags.markChanged(paths)
        tagNamesAwaited.formUnion(paths.map(DiskPath.init))
        requestTags(for: paths)
        onTagsChanged?()
    }

    /// Items whose tags this window changed, awaited from their read.
    private var tagNamesAwaited = Set<DiskPath>()
    /// The tags read of items this window changed since the folder was last listed, which the bar's filters take
    /// over the listing's; the next listing has them, and this starts over.
    private var tagNamesChangedHere: [DiskPath: [String]] = [:]

    /// A read of tags came: those of items this window changed are the filters' now, and a list filtered by tags is
    /// filtered again.
    private func tagsRead(_ answers: [DiskPath: [FinderTag]]) {
        guard !tagNamesAwaited.isEmpty else { return }
        var any = false
        for (key, found) in answers where tagNamesAwaited.remove(key) != nil {
            tagNamesChangedHere[key] = found.map(\.name)
            any = true
        }
        guard any, searchDisplay == nil, !paneFilters.chosenIDs(.tags).isEmpty else { return }
        // What its new tags hide leaves the selection, so no key acts on an item out of sight (Tags…, the colors).
        filterChanged(.keptWhereShown(previousPaths: entryPaths))
    }

    /// Whether a selected item the list doesn't show is among `changed` (nil: every item changed).
    private func selectedHidden(among changed: Set<DiskPath>?) -> Bool {
        selection.paths.contains { path in
            let key = DiskPath(path)
            return position(of: path) == nil && rowsByPath[key] != nil && changed.map { $0.contains(key) } ?? true
        }
    }

    // MARK: Folder sizes

    private func folderSizesChanged() {
        barScaleCache = nil
        if sortBy == .size || (groupBy == .size && searchDisplay == nil), !listed.isEmpty {
            // The list is ordered, and grouped, again as each folder size arrives.
            let before = entryKeys
            let groupsBefore = groups
            reorder()
            if entryKeys != before || groups != groupsBefore {
                reloadPane(scrollToTop: false)
                pane?.syncSelection()
                updateStatus()
                return
            }
        }
        pane?.refresh(paths: nil)
        updateStatus()
    }

    // MARK: Status

    /// "240 items", "3 of 240 items" while the typed name or the bar's filters hide some, "2 of 240 selected", then
    /// what stands in the size's place: the size, Calculate size, or Stop while it is measured. Search results have
    /// the same place for their selection's size, with no Calculate size.
    func updateStatus() {
        var line: PathBarRowView.StatusLine
        let selectedItems = PathBarRowView.StatusSizeOf.items(Set(selection.paths.map(DiskPath.init)))
        if let searchDisplay {
            line = .init(
                text: StatusSummary.search(
                    isSearching: searchDisplay.isRunning, shown: entries.count, totalCount: listed.count,
                    selectedCount: selection.paths.count, itemsRead: searchDisplay.itemsRead,
                    withSidecars: sidecarPicturesShown),
                size: selection.isEmpty ? nil : StatusSummary.selectionSlot(selectionSize(), offersCalculate: false),
                sizeOf: selectedItems)
        } else {
            let text = StatusSummary.content(
                itemCount: listed.count,
                shownCount: filter.isEmpty && !paneFilters.isFiltering ? nil : entries.count,
                selectedCount: selection.paths.count, withSidecars: sidecarPicturesShown,
                readingRatings: readingRatings)
            if selection.isEmpty {
                let size = statusFolderPath.flatMap {
                    StatusSummary.folderSlot(
                        folderSizes.entryNow($0), offersCalculate: !VolumePaths.isVolumeRootPath($0))
                }
                line = .init(
                    text: text, size: size, calculateTooltip: "Calculate the Size of This Folder",
                    sizeOf: .folder(DiskPath(folderPath)))
            } else {
                let summary = selectionSize()
                var size = StatusSummary.selectionSlot(
                    summary, offersCalculate: !summary.folderPaths.contains(where: VolumePaths.isVolumeRootPath))
                // Why a selected folder couldn't be measured, which the selection's sum doesn't keep.
                if case .calculate? = size {
                    let failure = summary.folderPaths.lazy.compactMap { [folderSizes] path -> String? in
                        if case .error(let message) = folderSizes.entryNow(path) { return message }
                        return nil
                    }.first
                    size = .calculate(failure: failure)
                }
                line = .init(
                    text: text, size: size,
                    calculateTooltip: summary.folderPaths.count == 1
                        ? "Calculate the Size of the Selected Folder" : "Calculate the Size of the Selected Folders",
                    sizeOf: selectedItems)
            }
        }
        if let space = availableSpacePath {
            availableSpace.watch(self, path: space) { [weak self] in self?.updateStatus() }
            line.available = availableSpace.bytes(for: space).map { "\(SizeText.size($0)) available" }
        } else {
            availableSpace.unwatch(self)
        }
        shell.pathBarRow.statusLine = line
        // The status bar's options offer the choice of how sidecars show, sidecars or not, for a folder and for search
        // results, each its own, as the toolbar's view menu does.
        shell.pathBarRow.sidecarMode = sidecarModeShown
        shell.pathBarRow.needsLayout = true
        onDetailsChanged?()
    }

    /// The folder on screen, when its size is the status bar's with nothing selected: not one that couldn't be read,
    /// of which nothing is known, and not a Trash that also lists what is on other disks, which a folder's size says
    /// nothing of.
    private var statusFolderPath: String? {
        guard !folderPath.isEmpty else { return nil }
        if case .failed = settled { return nil }
        let folder = DiskPath(folderPath)
        let listsOtherFolders =
            Paths.isTrashFolder(folderPath, homePath: loaders.homePath)
            && listed.contains { DiskPath($0.path).parent != folder }
        return listsOtherFolders ? nil : folderPath
    }

    /// Whose room left on the disk the status bar says: a disk that is the one item selected; else, with Show available
    /// space in every folder, the folder on screen's, or without it only a disk's top folder with nothing selected.
    /// None over search results, or in a Trash that also lists what is on other disks.
    private var availableSpacePath: String? {
        guard searchDisplay == nil else { return nil }
        if selection.paths.count == 1, let one = selectedEntries.first, VolumePaths.isVolumeRootPath(one.path) {
            return one.path
        }
        guard let folder = statusFolderPath else { return nil }
        if showsAvailableSpace { return folder }
        return selection.isEmpty && VolumePaths.isVolumeRootPath(folder) ? folder : nil
    }

    /// The selection's size: known once every item's is. Only the List reads the details of what is on screen: a
    /// selected file whose size no read gave yet, in another view or off screen, is read for the status text.
    private func selectionSize() -> SelectionSize {
        let items = selectedEntries.map { SelectionItem(path: $0.path, isFolderSizeEligible: $0.isFolderSizeEligible) }
        var unread: [String] = []
        let summary = SelectionSizing.summarize(
            items,
            fileSize: { [weak self] path in
                guard let self else { return nil }
                let size = self.details[path]?.sizeBytes ?? self.rowsByPath[DiskPath(path)]?.sizeBytes
                if size == nil { unread.append(path) }
                return size
            },
            folderSize: { [folderSizes] in folderSizes.entryNow($0) })
        if !unread.isEmpty { requestMetadata(for: unread) }
        return summary
    }

    /// What the status bar's size place asks of the folders it sums: the folder on screen with nothing selected, else
    /// the selected folders. Calculate size measures those not measured; the refresh button measures them all again.
    /// A disk's top folder, or a selection with a disk in it, is never measured from here (a walk of the whole disk),
    /// as the bar offers no Calculate size or refresh for it; a measurement of it under way can be stopped.
    func askStatusSize(_ ask: WindowFolderSizes.Ask) {
        let paths =
            selection.isEmpty
            ? statusFolderPath.map { [$0] } ?? [] : selectedEntries.filter(\.isFolderSizeEligible).map(\.path)
        if ask != .stop, paths.contains(where: VolumePaths.isVolumeRootPath) { return }
        folderSizes.ask(ask, of: paths)
    }
}

// MARK: Sidecars

extension ContentPaneController {
    /// Whether the pane folds sidecars into their pictures now: View ▸ Sidecar Files says so, for a folder or for search
    /// results, each with its own choice, and the pane shows the Previews view; or the Viewer view's own choice, while it
    /// shows. The other views are about files, and show every sidecar as one, whatever the pane's choice.
    var foldsSidecars: Bool { foldsInView }

    /// The view on screen is a preview view or the Viewer view, the only ones that fold, and its own choice is to fold.
    private var foldsInView: Bool {
        if mode == .viewer { return columnState.viewerSidecars == .fold }
        return mode.previewsLayout.map { columnState.previewSidecars[$0] == .fold } ?? false
    }

    /// How the view on screen shows sidecars: the preview view's own, or the Viewer view's.
    var sidecarModeShown: SidecarMode {
        mode == .viewer ? columnState.viewerSidecars : columnState.previewSidecars[shownLayout]
    }

    /// The folder's items as the pane shows them: without their sidecars while it folds them.
    fileprivate var foldedListing: [DirectoryEntry] {
        foldsInView && !sidecars.isEmpty ? sidecars.folded : listedWhole
    }

    /// A folder's listing, read, with sidecars in it: what shows can be taken again from it with or without them.
    private var canRefold: Bool {
        !sidecars.isEmpty && (searchDisplay != nil || (!folderPath.isEmpty && loadState == .loaded))
    }

    /// The mark on a picture whose sidecars are folded into it: the first one's extension in capitals ("XMP"); nil for
    /// any other item, and while sidecars show as files.
    /// How many of the pictures shown have sidecars, for the status bar: the whole folder's count unless a filter shows
    /// fewer than it lists, when those shown are counted.
    private var sidecarPicturesShown: Int {
        guard foldsSidecars, !sidecars.byPicture.isEmpty else { return 0 }
        guard entries.count != listed.count else { return sidecars.pictureCount }
        return entries.reduce(0) { $0 + (sidecars.byPicture[DiskPath($1.path)] == nil ? 0 : 1) }
    }

    func sidecarFiles(for key: DiskPath) -> [DirectoryEntry] {
        sidecars.byName[key] ?? []
    }

    func sidecarMark(for key: DiskPath) -> String? {
        guard foldsSidecars, let first = sidecars.byPicture[key]?.first else { return nil }
        return SidecarNames.mark(first.name)
    }

    /// The sidecars a write on `paths` carries with them while the pane folds them (`ListingSidecars.carried`), in a
    /// folder or search results; none while it shows them as files.
    func sidecarsCarried(with paths: [String], onlyWhenAllGo: Bool) -> [DirectoryEntry] {
        guard foldsSidecars else { return [] }
        return sidecars.carried(with: paths, onlyWhenAllGo: onlyWhenAllGo)
    }

    /// The sidecars folded into the pictures among `paths`, each with every picture it belongs to
    /// (`ListingSidecars.sidecarsWithPictures`); none while they show as files.
    func sidecarsWithPictures(of paths: [String]) -> [(sidecar: DirectoryEntry, pictures: [DiskPath])] {
        guard foldsSidecars else { return [] }
        return sidecars.sidecarsWithPictures(of: paths)
    }

    /// View ▸ Sidecar Files or the status bar's toggle chose how the pane shows sidecars: in the Previews view and the
    /// Viewer view the folder's items are shown again with or without them, the selection and the scroll kept, and the
    /// pane keeps the choice, each view's its own.
    func sidecarModeChanged(_ mode: SidecarMode) {
        // The Viewer view's own: its strip folds them, or shows them, as the list would.
        if self.mode == .viewer {
            guard mode != columnState.viewerSidecars else { return }
            let foldedBefore = foldsSidecars
            columnState.viewerSidecars = mode
            if foldsSidecars != foldedBefore { refold() }
            if foldsSidecars { narrowSharedSidecars() }
            syncSizeSlider()
            onViewerSidecarsChanged?(mode)
            return
        }
        let layout = shownLayout
        guard mode != columnState.previewSidecars[layout] else { return }
        let foldedBefore = foldsSidecars
        columnState.previewSidecars[layout] = mode
        if foldsSidecars != foldedBefore { refold() }
        syncSizeSlider()
        onSidecarModeChanged?(layout, mode)
    }

    /// The shared sidecars of the folder or the results shown: one that names one of its pictures' extensions becomes
    /// that picture's alone, for its stars, its mark and the writes that carry it. What was read of each before narrows
    /// them at once (`sidecarsNamed`); the rest are read after they show, away from the main thread, each once while it
    /// is unchanged and once at a time (a search's next poll, or the folder read again, doesn't read again those being
    /// read), in the preview views and the Viewer view only, where the narrowing shows or what is carried follows it;
    /// nothing waits for them.
    private func narrowSharedSidecars() {
        let (known, unread, entries) = namesKnown()
        applyNarrowing(known)
        guard mode.isPreviews || mode == .viewer else { return }
        let toRead = unread.filter { !sidecarsReading.contains($0) }
        guard !toRead.isEmpty else { return }
        sidecarsReading.formUnion(toRead)
        let stamps = toRead.map { (path: $0, modified: entries[$0]?.modifiedMs, size: entries[$0]?.sizeBytes) }
        Task { [weak self] in
            if let wait = self?.sidecarsReadWaits { await wait() }
            // A sidecar in iCloud only says nothing for now, which isn't kept: downloaded, it keeps its time and size.
            let read = await BlockingWork.run(qos: .utility) {
                stamps.map { stamp in
                    let path = stamp.path.string
                    return (
                        stamp, XMPLookup.cachedSidecar(path)?.sidecarForExtension,
                        !QuickLookThumbnailRenderer.isInCloudOnly(path)
                    )
                }
            }
            guard let self else { return }
            // What was read is kept though the pairing changed meanwhile (the next poll of a search, another folder):
            // it isn't read again, and the pairing shown now is narrowed by what is known of it.
            for (stamp, ext, local) in read {
                self.sidecarsReading.remove(stamp.path)
                if local { self.sidecarsNamed[stamp.path] = (stamp.modified, stamp.size, ext) }
            }
            // A sidecar whose entry changed while it was read (the folder read again with it rewritten) was passed
            // over by that read's narrowing, as it was being read: it is read again now, as it is.
            let entries = self.namesKnown().entries
            let changed = read.contains { stamp, _, _ in
                entries[stamp.path].map { $0.modifiedMs != stamp.modified || $0.sizeBytes != stamp.size } ?? false
            }
            if changed { self.narrowSharedSidecars() } else { self.narrowByWhatIsKnown() }
        }
    }

    /// What is known of the shared sidecars of the pairing shown: the picture's extension each names, where it was read
    /// and hasn't changed since; those not read, or changed; and their entries.
    private func namesKnown() -> (known: [DiskPath: String], unread: [DiskPath], entries: [DiskPath: DirectoryEntry]) {
        let shared = sidecars.shared
        guard !shared.isEmpty else { return ([:], [], [:]) }
        var entries: [DiskPath: DirectoryEntry] = [:]
        let wanted = Set(shared)
        for sidecar in sidecars.byPicture.values.joined() where wanted.contains(DiskPath(sidecar.path)) {
            entries[DiskPath(sidecar.path)] = sidecar
        }
        var known: [DiskPath: String] = [:]
        var unread: [DiskPath] = []
        for sidecar in shared {
            let entry = entries[sidecar]
            // Read under the time and size it has now. One with neither (a link) holds until the folder is listed, or
            // the search run, again (`forgetUnstampedNames`).
            if let read = sidecarsNamed[sidecar], read.modified == entry?.modifiedMs, read.size == entry?.sizeBytes {
                if let ext = read.ext { known[sidecar] = ext }
            } else {
                unread.append(sidecar)
            }
        }
        return (known, unread, entries)
    }

    /// What was read of the sidecars with no time and size goes: nothing would tell it changed.
    private func forgetUnstampedNames() {
        guard sidecarsNamed.values.contains(where: { $0.modified == nil && $0.size == nil }) else { return }
        sidecarsNamed = sidecarsNamed.filter { $0.value.modified != nil || $0.value.size != nil }
    }

    /// The pairing shown narrowed by what is known of its shared sidecars, reading none.
    private func narrowByWhatIsKnown() {
        applyNarrowing(namesKnown().known)
    }

    /// The pairings narrowed by what `named` says each shared sidecar is for, the pictures that lost a sidecar losing
    /// its mark, and the status bar counting them again.
    private func applyNarrowing(_ named: [DiskPath: String]) {
        guard !named.isEmpty else { return }
        let before = sidecars
        sidecars = before.narrowed(named)
        let changed = Set(
            before.byPicture.keys.filter { before.byPicture[$0]?.count != sidecars.byPicture[$0]?.count })
        // Search results: a shared sidecar given to a picture out of sight (a companion) is an item again.
        if searchDisplay != nil, !changed.isEmpty {
            let refolded = sidecars.refolded(listedWhole)
            if refolded.folded.count != sidecars.folded.count {
                sidecars = refolded
                if foldsInView {
                    lastFiltered = nil
                    listed = foldedListing
                    rowsCache = nil
                    reorder()
                    selection = selection.sanitized(entryPaths: entryPaths)
                    reloadPane(scrollToTop: false)
                    pane?.syncSelection()
                }
            } else {
                sidecars = refolded
            }
        }
        // Their facts were read with the sidecars they had: those no longer known for the sidecars they have now are
        // read again, the stars and details kept on screen meanwhile.
        if !changed.isEmpty { pane?.reloadRows(paths: changed) }
        updateStatus()
    }

    private func refold() {
        guard canRefold else { return }
        if let display = searchDisplay {
            // The results shown again with or without their sidecars, the selection kept where it is still shown; a
            // filter typed over them finds among them anew.
            lastFiltered = nil
            showSearch(display)
        } else {
            show(
                folder: folderPath, entries: listedWhole, sidecars: sidecars, selecting: nil, keepingScroll: true,
                changedPaths: [])
        }
        // The pictures that stayed put gain or lose their mark.
        pane?.refresh(paths: Set(sidecars.byPicture.keys))
    }
}
