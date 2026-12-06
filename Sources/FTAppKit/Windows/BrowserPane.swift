// One pane of a tab: a folder, its history and how it is shown, its search and its file list
import AppKit
import FTFileSystem
import FTFoundation

/// One pane of a tab: the folder it shows and its history, the view, order and hidden files it shows it with, its
/// search, and the file list. The tab (`MainWindowController`) holds the window, the sidebar, the toolbar and the Info
/// panel, which follow the pane the tab has active.
/// The folder's order, Folders First and groups as on screen: what the folder is read in, so a change of any of them
/// reads it again.
struct ShownOrder: Equatable {
    var sortBy: SortByPreference
    var direction: SortDirectionPreference
    var foldersFirst: Bool
    var groupBy: GroupByPreference
}

/// Why a pane goes to a folder: only a command sends a pane somewhere, which asks about edits not saved first. What the
/// pane reads on its own (its first folder, the folder again, the folder above one that is gone, a folder followed to
/// its new name, Home for a disk that went) asks nothing.
enum NavigationCause: Equatable, Sendable {
    /// A command sends the pane there.
    case command
    /// The pane follows the disk, or reads its folder again.
    case followingDisk
}

extension GroupByPreference {
    /// What the listing reads for these groups besides what the order needs.
    var listingRead: DirectoryGroupRead {
        switch self {
        case .modified: .modified
        case .created: .created
        case .added: .added
        case .lastOpened: .lastOpened
        case .dateTaken: .dateTaken
        case .size: .size
        case .tags: .tags
        case .kind: .kind
        case .none, .name, .category, .folder: .none
        }
    }
}

extension GroupByPreference {
    /// The field a column of the List shows, to group by from its header (Folder in search results', the first tag in
    /// Tags'); nil for Permissions.
    static func of(_ column: DetailColumn) -> GroupByPreference? {
        switch column.rawValue {
        case "name": .name
        case "modified": .modified
        case "created": .created
        case "lastOpened": .lastOpened
        case "added": .added
        case "dateTaken": .dateTaken
        case "size": .size
        case "kind": .kind
        case "category": .category
        case "tags": .tags
        case "folder": .folder
        default: nil
        }
    }
}

@MainActor
final class BrowserPane {
    typealias HistoryMove = MainWindowController.HistoryMove
    typealias ReadFailure = MainWindowController.ReadFailure
    typealias NavigationOutcome = MainWindowController.NavigationOutcome
    typealias FolderChangeHold = FolderChangeGate.Hold

    /// The tab it is a pane of; set as the tab is made.
    weak var tab: MainWindowController!
    /// Where the tab's folder tree started while this pane was last the active one: it starts there again when the
    /// pane is active again, so the tree and the bar under it follow the active pane. Nil for a pane never left.
    var treeRootPath: String?
    /// Whether the pane is one of its tab's: one closed with Two Panes may still finish a read it started, and does
    /// nothing with it.
    var isInTab: Bool { tab?.panes.contains { $0 === self } == true }
    let content: ContentPaneController
    /// The pane's folder, by its path as the pane knows it: the real path its listing gave, spelled as the disk spells
    /// it, which is how its rows' paths start and how a write names what it made here. Until the folder has been
    /// listed, and for one that can't be, it is the spelling the pane was given. The pane keeps no `URL` of its
    /// folder: one made from a path gives an accent decomposed whatever the disk keeps, and paths are compared byte
    /// for byte. What needs a URL makes one from this path (`DiskPath.url(isDirectory:)`).
    private(set) var folderPath: String
    /// The Viewer view's viewer, while the pane shows its folder in the Viewer view; nil in any other view.
    var viewer: TextViewerController?
    /// The view the pane was in before the Viewer view, which Esc's last step and the bar's ✕ go back to; nil before it
    /// was ever in one.
    var viewBeforeViewer: ExplorerViewMode?
    /// The Viewer view shows as a passing look (Space, Return, a double-click, Compare from a list): the view
    /// the pane carries, its folder's own or its results', stays as it was and is saved as it was; it is what shows
    /// again as the Viewer view is left. A view chosen (⌘6 too) ends it (the owner, 2026-12-05).
    var viewerIsPassing = false
    /// The folder's own Viewer is closed for now (Esc, the ✕ or Close Viewer in a folder whose view saved is the
    /// Viewer): the view it closes to shows, the folder's view staying the Viewer, so closing it is no change to save,
    /// until a view is chosen for the folder, ⌘6 opens the Viewer again, the folder's view changes its view, or the
    /// pane leaves the folder. The view showing is always the folder's Closes To, never one of its own.
    private(set) var viewerClosed = false
    /// The folder where the Viewer view stays as the pane arrives, as a passing look over the folder's own view where it
    /// keeps one: the folder a Viewer view following the other pane is going to, Follow being a link between the panes,
    /// or the one a Viewer view saved there comes back in. Whoever sets it lets go of it once the pane has settled.
    var viewerStaysIn: DiskPath?
    /// The folder Follow last took the pane to: while the pane is still there, the next folder Follow takes it to
    /// takes its place in Back and Forward, so Back goes to where the pane was before it followed.
    var followedTo: DiskPath?
    /// The Viewer view the pane came back with (a saved session, a tab duplicated or reopened), until its first read
    /// shows its file: what is saved of it meanwhile, as the viewer shows nothing yet (a tab in the background).
    var viewerComingBack: ViewerPreference?
    /// The Viewer view, left with nothing selected, selects a file once the change that left nothing is over: not nil
    /// while it waits to, the items a write let go of meanwhile, still listed until the folder is read again.
    var viewerFileSoonSkips: Set<DiskPath>?
    /// The lead of the other pane's selection this pane's Viewer view last followed: the same set told again with that
    /// lead (a folder read again, a write) moves nothing, the page it opened on kept.
    var followedSourceLead: String?
    /// The selection in the list's order, as the Viewer view shows several items: kept while neither changes.
    let severalOrder = SeveralOrder()
    /// The Viewer view's selection names items File Trail just renamed or moved, not listed under those names until
    /// the folder is read again: what the selection shows waits for that read (`viewersFollow`).
    var viewerWaitsForRead = false
    /// The Viewer view's pane and viewer, kept from the pane's first Viewer view for the next ones, by the window that
    /// made and wired them.
    var keptViewer: KeptViewer?
    /// The Viewer view being made ready to come up in one go, the view before it still on screen meanwhile
    /// (`MainWindowController.openViewerWhenReady`).
    var viewerOpening: ViewerOpening?
    /// The file the Viewer view coming up read first, while it comes up: its viewer shows it in the same pass, or waits
    /// for that read where it isn't over.
    var viewerReadAhead: ViewerReadAhead?
    /// Where another app moved or renamed the file the Viewer view shows, until the list shows it there and selects
    /// it: the selection follows the file, as the viewer does.
    var viewerFileMovedTo: (from: String, to: String)?
    /// The zoom last chosen for a picture in the pane's viewer, a Zoom to Area's too, which Z, a double-click, the holds
    /// and the faces zoom to (the owner, 2026-12-04): kept while the app runs, through viewers closed and opened, and
    /// never saved.
    var viewerLastZoom: CGFloat?
    /// The place last zoomed to in the pane's viewer, the middle of what showed as a share of the picture, where Z zooms
    /// with the pointer off the picture (the owner, 2026-12-04): kept as the last zoom is.
    var viewerLastPlace: CGPoint?
    /// The pane let go of its folder: it shows none until one is opened, and keeps none: its label, snapshot and saved
    /// tab have an empty path (`shownFolderPath`). `folderPath` is then only where a new read would start from.
    private(set) var folderLetGo = false
    /// What the pane carries from folder to folder: its view, order and Folders First. A folder's view is laid over
    /// them while the pane shows that folder (`folderView`); what is shown is `shownMode`, `shownSortBy` and the rest.
    /// They are what the pane is saved and copied with.
    var viewMode: ExplorerViewMode
    var searchViewMode: ExplorerViewMode
    var sortBy: SortByPreference
    var sortDirection: SortDirectionPreference
    var includeHidden: Bool
    var foldersFirst: Bool
    /// What the pane groups folders by (View ▸ Group By), and search results by.
    var groupBy: GroupByPreference
    var searchGroupBy: GroupByPreference
    /// Whether those groups are in the reverse of their order.
    var groupReversed: Bool
    var searchGroupReversed: Bool
    /// The view of the folder on screen, if a folder's view covers it (View ▸ Folder View), with what is changed of it
    /// on screen and not saved yet.
    var folderView: FolderViewOnScreen? {
        didSet {
            // The folder's view changing its view (chosen in Folder View Options, Revert, Reset, its Keep box) ends
            // a Viewer closed for now.
            if viewerClosed, oldValue?.shown.view != folderView?.shown.view { viewerClosed = false }
        }
    }
    /// What the pane carried as it came into the folder on screen: what a setting goes back to in the pane once the
    /// folder keeps it, so a change made here before the folder was customized stays with the folder alone.
    var settingsOnArrival: PaneSettingsOnArrival?
    /// The pane's history: folder paths and the one on screen.
    var navigationHistory: NavigationHistory
    /// How the folders in the history were left, for Back and Forward.
    private(set) var folderMemories: FolderViewMemories = [:]
    /// The folder a search runs from while the pane shows its results (`TabSearch` sets it).
    var searchRootPath: String? {
        didSet {
            guard searchRootPath != oldValue else { return }
            updatePathBar()
            tab?.paneChanged(.search, in: self)
        }
    }
    private(set) var searchStore: TabSearch?
    /// The pane's search: its session, the toolbar field while the pane is active, the results bar.
    var search: TabSearch {
        if let searchStore { return searchStore }
        let made = TabSearch(pane: self)
        searchStore = made
        return made
    }
    private var navigationToken = 0
    private(set) var isNavigating = false
    /// The folder the navigation under way is opening, by the path it was asked for.
    private var navigationTarget: String?
    /// When changes made outside the app are read: see `FolderChangeGate`.
    private var folderChanges = FolderChangeGate(maxChangedPaths: FolderWatches.maxChangedPaths)
    /// The changes waiting to be read.
    var pendingChange: FolderChangeGate.Pending? { folderChanges.pending }
    /// A change from outside is being taken in: Get Info's item stays.
    private(set) var isTakingInOutsideChange = false
    /// The folder visits the Go To box counts, of this pane's folders: each pane decides on the folders it opens, so
    /// one opened in the other pane never makes this pane's folder a pass-through, nor takes its use.
    lazy var visitTracker = FolderVisitTracker { path, kind in
        MainWindowController.visitStore()?.recordFolderVisit(path, kind: kind)
    }
    /// Where the first read of the pane's folder stands. A tab brought back, or merged in, waits unread until it is
    /// first shown, or first sent somewhere.
    private enum FirstRead {
        case notStarted
        case reading
        /// Whether it showed the folder.
        case finished(read: Bool)
    }

    private var firstRead = FirstRead.notStarted
    /// Who waits for the first read to finish.
    private var afterFirstRead: [(Bool) -> Void] = []
    /// The folders `go(to:)` was asked for that haven't been taken or given up yet: counted when asked, before the
    /// task that reads them starts.
    private var navigationsAsked = 0
    /// Who waits for the pane's navigations to settle (`whenNavigationSettles`).
    private var afterNavigation: [() -> Void] = []
    /// Whether the pane's folder has been, or is being, read.
    var loaded: Bool {
        if case .notStarted = firstRead { return false }
        return true
    }
    /// Whether the pane's first read is over.
    var firstReadFinished: Bool {
        if case .finished = firstRead { return true }
        return false
    }
    /// The pane was sent to another folder while its tab was in the background (its folder moved, or its disk went):
    /// the folder is read when the tab is next shown.
    private(set) var stale = false
    /// The pane's place was taken while its tab was in the background (`takePlace`), and what is on screen, with the
    /// view laid over it, is still the folder it was on: the next folder to arrive is another folder, though its path
    /// is the one the pane now has.
    private var placeTaken = false
    /// A folder has been on screen in this pane.
    private(set) var hasShownFolder = false
    /// The view the pane was started with (`carry`), until its first folder has been shown that way.
    private(set) var carriedView: TabViewState?
    /// The pane on screen as its window opens, which falls back to Home.
    private let startsTheWindow: Bool
    /// What waits out `retryDelay`; tests move it by hand.
    var timers: any TimerScheduling = TaskTimerScheduler()
    /// The number the pane's folder watch is filed under: the tab's own for its first pane.
    var watchID = 0
    /// The Trash's bar over the list, while the pane shows the Trash.
    private(set) lazy var trashHeader: TrashHeaderView = {
        let header = TrashHeaderView()
        header.onEmpty = { [weak self] in _ = self?.tab?.performWriteCommand(.emptyTrash) }
        header.onFocusList = { [weak self] in self?.content.focusList() }
        header.onSwitchPane = { [weak self] in self?.content.switchPane() }
        return header
    }()

    /// The filter mode the pane was saved with, which its list starts in; nil for a new pane, which starts with the
    /// mode chosen last.
    let startFilterMode: NameMatchMode?
    /// The filter bar the pane was saved with, which it starts with; nil for none.
    let startFilters: PaneFilters?

    init(
        tab startup: StartupTab, history: (paths: [String], index: Int)?, folderSizes: WindowFolderSizes,
        startsTheWindow: Bool
    ) {
        self.startsTheWindow = startsTheWindow
        content = ContentPaneController(mode: startup.viewMode, folderSizes: folderSizes, loaders: .placeholder)
        folderLetGo = startup.path.isEmpty
        folderPath = startup.path.isEmpty ? startup.rootPath : startup.path
        viewMode = startup.viewMode
        searchViewMode = startup.searchViewMode
        sortBy = startup.sortBy
        sortDirection = startup.sortDirection
        includeHidden = startup.includeHidden
        foldersFirst = startup.foldersFirst
        groupBy = startup.groupBy.isForFolders ? startup.groupBy : .none
        searchGroupBy = startup.searchGroupBy.isForSearch ? startup.searchGroupBy : .none
        groupReversed = startup.groupReversed
        searchGroupReversed = startup.searchGroupReversed
        // Search results' groups are the content's own to apply when results show: it is told of them now, as a pane
        // brought back with them groups its first results so.
        content.setSearchGroupBy(searchGroupBy)
        content.setSearchGroupReversed(searchGroupReversed)
        viewSizes = startup.viewSizes
        startFilterMode = startup.filterMode
        startFilters = startup.filters
        if let history, history.paths.indices.contains(history.index) {
            navigationHistory = NavigationHistory(paths: history.paths, index: history.index)
        } else {
            navigationHistory = startup.path.isEmpty ? NavigationHistory() : NavigationHistory(startingAt: startup.path)
        }
    }

    /// The tab's sidebar follows this pane: the pane is the one the tab has active.
    var drivesSidebar: Bool { tab?.activePane === self }

    private var sidebar: SidebarViewController { tab.sidebarController }

    /// Runs `work` in a task that holds the tab until it ends, as the tab's own tasks did: a tab closed meanwhile is
    /// still there for what the work does after its read.
    private func holdingTab(_ work: @escaping @MainActor (BrowserPane) async -> Void) {
        let held = tab
        Task {
            await work(self)
            withExtendedLifetime(held) {}
        }
    }

    /// The folder on screen, by the path its listing gave (`folderPath`); empty while the pane shows none.
    var shownFolderPath: String { folderLetGo ? "" : folderPath }

    /// The folder's modification time when the listing on screen was read, for its watch to compare once it runs
    /// (`FolderWatches.watch`). Nil when the folder couldn't be read.
    private(set) var listedModifiedTime: Double?

    /// The view on screen: search results have one of their own; a passing Viewer view is over either.
    var shownViewMode: ExplorerViewMode {
        if viewerIsPassing { return .viewer }
        return searchStore?.showsResults == true ? searchViewMode : shownMode
    }

    /// The folder's view, order and Folders First as on screen: its view's where it keeps them, else the pane's; the
    /// Viewer view while it is a passing look over them.
    var shownMode: ExplorerViewMode { viewerIsPassing ? .viewer : carriedMode }
    /// The view the pane carries, its folder's own where it keeps one, the view the folder's Viewer closed to while it
    /// is closed for now: what a passing Viewer view leaves as it is.
    var carriedMode: ExplorerViewMode {
        if viewerClosed, keptMode == .viewer {
            return folderViewShown(.view)?.viewerClosesTo ?? FolderViewKeeps.viewerClosesToFirst
        }
        return keptMode
    }
    /// The view the folder's view keeps, where it keeps one, else the pane's: the Viewer while it is closed for now.
    var keptMode: ExplorerViewMode { folderViewShown(.view)?.view ?? viewMode }
    /// The view the Viewer view goes to as it closes (Esc's last step, the bar's ✕, Close Viewer): the view the
    /// folder's view keeps for it, where its view is the Viewer; else the view the pane was in before it; else List.
    var viewAfterViewer: ExplorerViewMode {
        if searchStore?.showsResults != true, let keeps = folderViewShown(.view), keeps.view == .viewer,
            let closesTo = keeps.viewerClosesTo
        {
            return closesTo
        }
        return viewBeforeViewer.flatMap { $0 == .viewer ? nil : $0 } ?? FolderViewKeeps.viewerClosesToFirst
    }
    /// The view the Viewer closes to as the View is chosen in Folder View Options, from `leaving`: none, to keep the one
    /// on screen, where the folder's view is the Viewer already; the one saved with it, where the folder's view saved
    /// is the Viewer, so choosing the Viewer again there is no change; else the view left. (⌘6 and the menus close it
    /// to the view left: `setMode`.)
    func viewerClosesTo(leaving: ExplorerViewMode?) -> ExplorerViewMode? {
        guard let view = folderView else { return leaving }
        guard view.shown.view != .viewer else { return nil }
        guard view.saved.view == .viewer else { return leaving }
        return view.saved.viewerClosesTo
    }
    /// What a passing look is over: the results' view while they show, else the view the pane carries.
    var viewUnderLook: ExplorerViewMode { searchStore?.showsResults == true ? searchViewMode : carriedMode }
    var shownSortBy: SortByPreference { folderViewShown(.sort)?.sort?.by ?? sortBy }
    var shownSortDirection: SortDirectionPreference { folderViewShown(.sort)?.sort?.direction ?? sortDirection }
    var shownFoldersFirst: Bool { folderViewShown(.foldersFirst)?.foldersFirst ?? foldersFirst }
    var shownGroupBy: GroupByPreference { folderViewShown(.groupBy)?.groupBy ?? groupBy }
    /// A folder's view that keeps its grouping keeps its direction with it.
    var shownGroupReversed: Bool {
        // No groups have no order: a Reverse left on from the last grouping waits for the next.
        guard shownGroupBy != .none else { return false }
        let view = folderViewShown(.groupBy)
        return view?.groupBy != nil ? view?.groupReversed == true : groupReversed
    }
    /// What Reverse Group Order shows checked: search results' own while they show.
    var activeGroupReversed: Bool {
        searchStore?.showsResults == true ? searchGroupReversed : shownGroupReversed
    }

    /// The order of the search results on screen; nil while the pane shows a folder.
    var resultsSortBy: SearchResultsSortByPreference? {
        guard let search = searchStore, search.showsResults else { return nil }
        return search.session.sortBy
    }

    /// What Group By shows checked: search results' own while they show.
    var activeGroupBy: GroupByPreference { searchStore?.showsResults == true ? searchGroupBy : shownGroupBy }

    /// The folder's order and groups as on screen, for telling whether a change needs the folder read again.
    var shownOrder: ShownOrder {
        ShownOrder(
            sortBy: shownSortBy, direction: shownSortDirection, foldersFirst: shownFoldersFirst, groupBy: shownGroupBy)
    }

    /// What the toolbar and the menus show: the view on screen.
    var viewState: ExplorerViewState {
        var state = ExplorerViewState(
            viewMode: shownMode, searchViewMode: viewerIsPassing ? .viewer : searchViewMode, sortBy: shownSortBy,
            sortDirection: shownSortDirection, includeHidden: includeHidden, foldersFirst: shownFoldersFirst,
            groupBy: shownGroupBy, searchGroupBy: searchGroupBy, groupReversed: shownGroupReversed,
            searchGroupReversed: searchGroupReversed)
        if let search = searchStore, search.showsResults {
            state.resultsSortBy = search.session.sortBy
            state.resultsSortDirection = search.session.sortDirection
        }
        return state
    }

    // MARK: What the pane keeps

    /// The pane starts with the view it had. Its folder is read as it first shows.
    func carry(_ view: TabViewState) {
        carriedView = view
        folderMemories = view.folderViewMemories
    }

    /// The view on screen: none for a pane whose folder is yet to be read somewhere else. A pane that has not read its
    /// first folder still has what it was started with. With search results showing, their selection, filter and
    /// scroll are what is taken: a pane has one set of them. The tree's part is the tab's to fill in.
    var liveView: TabViewState? {
        guard !stale else { return nil }
        if let carriedView { return carriedView }
        guard hasShownFolder else { return nil }
        var view = TabViewState()
        view.folderViewMemories = folderMemories
        if case .failed(let error) = content.loadState {
            view.directoryError = error
        } else {
            view.directoryError = content.readError
        }
        if let shown = content.captureFolderView() {
            view.contentSelection = shown.selection
            view.listFilterQuery = content.filter
            view.listFilterMode = content.filter.isEmpty ? nil : content.filterMode
            view.paneFilters = content.keptFilters
            view.contentScroll = CGPoint(x: shown.scrollLeft, y: shown.scrollTop)
        }
        return view
    }

    /// The pane shows search results.
    var showsSearchResults: Bool { searchStore?.showsResults == true }

    /// The view a pane closed comes back with (⌘\): as on screen, without what its search results had, as the search
    /// isn't brought back.
    var closedView: TabViewState? {
        guard let view = liveView else { return nil }
        return showsSearchResults ? view.leavingSearchResults() : view
    }

    // MARK: The first read

    /// Reads the pane's folder the first time it is shown, or again when it was sent elsewhere in the background.
    func ensureLoaded() {
        takeOwnViewSizes()
        if loaded {
            if stale {
                stale = false
                // At once: the pane is being read, and has no need to read again as it comes to the front.
                isNavigating = true
                let path = folderPath
                navigationTarget = path
                holdingTab { pane in
                    await pane.openNearestExistingFolder(
                        path, history: .none, keepingSearch: true, restoringView: true)
                    if pane.drivesSidebar { pane.sidebar.refreshBranches() }
                }
            }
            return
        }
        firstRead = .reading
        holdingTab { pane in
            let read: Bool
            if pane.folderLetGo {
                pane.showNoFolder()
                if pane.drivesSidebar { pane.sidebar.refreshBranches() }
                read = false
            } else if pane.startsTheWindow {
                read = await pane.readStartupFolder()
            } else {
                read = await pane.readFirstFolder()
            }
            pane.finishFirstRead(read)
        }
    }

    /// The first read ended: what waited for it goes on.
    private func finishFirstRead(_ read: Bool) {
        guard case .reading = firstRead else { return }
        tab?.paneFinishedFirstRead(self)
        firstRead = .finished(read: read)
        for action in afterFirstRead { action(read) }
        afterFirstRead = []
    }

    /// The sidebar's row of the tab's favorite stays selected as its folder opens, the tree filled in on its own: a
    /// favorite is not looked up in the tree.
    private func openKeepingFavoriteRow() -> SidebarOpen? {
        guard drivesSidebar, let favorite = tab.favoritePath, favorite == folderPath else { return nil }
        let root = tab.treeRootPath
        let model = sidebar.model
        Task { await model.loadChildren(root) }
        return SidebarOpen(origin: .alias)
    }

    /// A pane that carries a view has its tree and row as they were (`mode: "none"`): nothing follows the folder.
    private func openKeepingCarriedTree() -> SidebarOpen? {
        guard carriedView != nil else { return nil }
        if drivesSidebar {
            let root = tab.treeRootPath
            let model = sidebar.model
            Task { await model.loadChildren(root) }
        }
        return SidebarOpen(origin: .alias)
    }

    /// A pane shown for the first time, or one just opened: its folder, or the nearest one above it that can be read.
    /// Whether its own folder opened.
    private func readFirstFolder() async -> Bool {
        let open = openKeepingCarriedTree() ?? openKeepingFavoriteRow() ?? .other
        return await openNearestExistingFolder(
            folderPath, history: .none, open: open, readFailure: firstReadFailure, restoringView: true,
            arrives: tab.opensAsArrival)
    }

    /// What a failed read does to the pane's first folder. A carried folder stays on screen as it was, with its error
    /// if it had one; one that was fine and has since gone gives way.
    private var firstReadFailure: ReadFailure {
        guard let carriedView else { return .leavesFolderOnScreen }
        return carriedView.directoryError != nil ? .opens : .opensUnlessGone
    }

    /// The pane on screen as its window opens: a saved favorite opens even if it can't be read, showing why; any other
    /// folder that can't be read gives way to Home, with the tree at Home.
    private func readStartupFolder() async -> Bool {
        if let open = openKeepingFavoriteRow() {
            return await attemptNavigation(
                to: folderPath, history: .none, open: open, readFailure: .opens, cause: .followingDisk
            ).didOpen
        }
        switch await attemptNavigation(to: folderPath, history: .none, cause: .followingDisk) {
        case .opened: return true
        case .superseded, .declined: return false
        case .failed: break
        }
        let home = DiskPath.home.string
        guard folderPath != home else { return false }
        if drivesSidebar { sidebar.model.initializeTree(home) }
        return await attemptNavigation(to: home, history: .replace, cause: .followingDisk).didOpen
    }

    /// Runs `action` once the first read of the pane's folder has finished, with whether it showed the folder.
    func whenFirstReadFinished(_ action: @escaping (Bool) -> Void) {
        if case .finished(let read) = firstRead {
            action(read)
        } else {
            afterFirstRead.append(action)
        }
    }

    /// `followMovedItems` and `leaveUnmountedDisks` for a pane in the background: it takes the place a snapshot gives
    /// it (folder and history) and reads its folder when it is next shown. Whether its folder changed.
    @discardableResult
    func takePlace(path: String, historyPaths: [String], historyIndex: Int) -> Bool {
        historyIndexOnScreen = nil
        if historyPaths.indices.contains(historyIndex) {
            navigationHistory = NavigationHistory(paths: historyPaths, index: historyIndex)
        } else {
            navigationHistory = NavigationHistory(startingAt: path)
        }
        let moved = shownFolderPath != path
        if !path.isEmpty {
            folderPath = path
            folderLetGo = false
        }
        if moved, loaded {
            stale = true
            placeTaken = true
        }
        return moved
    }

    /// The folder on screen, or one it is inside, was renamed or moved: it is read at its new place, in place in the
    /// history.
    func followOnScreen(_ moves: [PathMove]) {
        let path = shownFolderPath
        let followed = ExplorerTabs.followMovedPath(path, moves)
        guard !path.isEmpty, followed != path else { return }
        if loaded {
            go(to: followed, history: .replace, cause: .followingDisk)
        } else {
            folderPath = followed
            tab.updateTitle()
            tab.group?.tabChanged(tab)
        }
    }

    // MARK: Changes from outside

    /// Reads the folder on screen again, quietly: something changed in it. `changedPaths` are the items the change
    /// touched (nil: anything in it may have).
    func reload(changedPaths: [String]? = nil) {
        guard loaded, !folderLetGo else { return }
        updateFolderChanges { $0.changed(folderPath, changedPaths, $1) }
    }

    /// The folder read again because the app asks, not because of a change from outside: Get Info's item goes.
    func readAgain() {
        if drivesSidebar { tab.infoController?.letShowInfosItemGo() }
        // Nothing is said to have changed: the rows keep the details they have, so a folder a write went into shows its
        // old date until something outside says otherwise.
        reload(changedPaths: [])
    }

    /// What the read that shows a write's end does once its listing is on screen.
    struct WriteEndRead {
        /// The folder the write's end shows in.
        var folder: String
        /// What the write made there, selected once it is listed; nil to keep the selection.
        var selecting: [String]?
        /// The item the write made whose name is to open in its row once it is listed, if there is one.
        var naming: String?
        /// Told once: true with the listing on screen, false when the pane left the folder or couldn't read it. With
        /// it, what the disk names the items of `selecting` and `naming` that no row is spelled as (`writeEndShown`).
        var finish: ((Bool, [DiskPath: DiskPath]) -> Void)?
    }

    /// What the disk names the item at a path, for one a write made that no row is spelled as; tests give their own.
    var nameOnDisk: @Sendable (DiskPath) -> DiskPath = { $0.namedAsOnDisk() }

    /// A write that ended is yet to show in this pane: it waits for the pane's own read of its folder, whichever
    /// other pane's read lands first.
    private var writeEndRead: WriteEndRead?

    /// The pane's next read of `waiting.folder` shows a write's end: what the write made is selected then, and the
    /// one it is to name has its name opened. One still waiting gives way.
    func showWriteEnd(_ waiting: WriteEndRead) {
        dropWriteEndRead()
        writeEndRead = waiting
    }

    /// The folder read again after a write that touched it, `selecting` what the write made there.
    func readAgain(selecting: [String]?) {
        if let selecting, !selecting.isEmpty {
            showWriteEnd(WriteEndRead(folder: shownFolderPath, selecting: selecting))
        }
        reload(changedPaths: [])
    }

    /// What a write made or brought back is selected, alone, as in any view, the Viewer view's too: a group moved to the
    /// Trash and brought back by Undo shows together again. Not while the Viewer view's file has edits not saved,
    /// which keeps the selection on it rather than asking about the edits for a write that didn't leave the file (a
    /// folder made goes on to be named all the same). The file itself renamed is selected with what was renamed with
    /// it, leading still.
    private func selectWritten(_ paths: [String]) {
        if let viewer, viewer.isDirty, content.viewerPane?.viewer === viewer {
            guard let shown = paths.first(where: { MainWindowController.isShown($0, in: viewer) }) else { return }
            var next = ContentSelection.of(paths)
            next.leadPath = shown
            return content.selectionChanged(next)
        }
        // The Viewer view showing more than it has places opens on the first page, as on entering it, told once.
        content.select(
            paths: paths, leadingWithFirstListed: shownViewMode == .viewer && paths.count > SeveralState.places)
    }

    /// The pane won't show the write's end: it left the folder, or couldn't read it.
    private func dropWriteEndRead() {
        guard let waiting = writeEndRead else { return }
        writeEndRead = nil
        waiting.finish?(false, [:])
    }

    /// A listing of `path` is on screen: what waited for the write's end is done, unless this read began before the
    /// write ended and the one asked for is still waiting. Another folder's listing ends the wait.
    ///
    /// A write names what it made as it was asked to, and a disk may store the name otherwise: HFS+ keeps an accent
    /// in two parts whatever was typed, so the row of a file renamed to "café" is spelled another way than the
    /// rename's own path. A path that has no row spelled as it is has the disk asked what it names the item, once
    /// and off the main thread, and is selected by that name. The disk is not asked when every path has its row, as
    /// on a disk that keeps names as given and for every name without an accent.
    private func writeEndShown(in path: String) {
        guard let waiting = writeEndRead else { return }
        guard samePath(path, waiting.folder) else {
            dropWriteEndRead()
            return
        }
        if let pending = folderChanges.pending, samePath(pending.path, path) { return }
        writeEndRead = nil
        let made = (waiting.selecting ?? []) + (waiting.naming.map { [$0] } ?? [])
        let unlisted = Array(Set(made.lazy.map(DiskPath.init)).filter { content.listedEntry(at: $0.string) == nil })
        guard !unlisted.isEmpty else {
            if let selecting = waiting.selecting { selectWritten(selecting) }
            waiting.finish?(true, [:])
            return
        }
        let selection = content.selection
        let nameOnDisk = nameOnDisk
        Task { [weak self] in
            let named = await BlockingWork.run { unlisted.map(nameOnDisk) }
            // The pane left the folder while the disk was asked: its write's end won't show.
            guard let self, !self.folderLetGo, samePath(self.shownFolderPath, waiting.folder) else {
                waiting.finish?(false, [:])
                return
            }
            let onDisk = Dictionary(uniqueKeysWithValues: zip(unlisted, named))
            // Something picked meanwhile stays picked.
            if let selecting = waiting.selecting, self.content.selection == selection {
                self.selectWritten(selecting.map { onDisk[DiskPath($0)]?.string ?? $0 })
            }
            waiting.finish?(true, onDisk)
        }
    }

    /// A folder didn't open, and the one on screen stays: with no read of it on its way, the write's end won't show.
    private func writeEndReadMissed() {
        if folderChanges.pending == nil, folderChanges.drain == .idle { dropWriteEndRead() }
    }

    var folderChangesHeld: Bool { folderChanges.isHeld }

    func folderChangesHeld(by hold: FolderChangeHold) -> Bool { folderChanges.holds.contains(hold) }

    func holdFolderChanges(_ hold: FolderChangeHold, _ held: Bool) {
        updateFolderChanges { $0.hold(hold, held, $1) }
    }

    func recheckFolderChanges() {
        updateFolderChanges { $0.recheck($1) }
    }

    func readFolderChanges(despite hold: FolderChangeHold) {
        updateFolderChanges { $0.readDespite(hold, $1) }
    }

    /// The pane as the gate asks about it: the folder on screen and what is going on in it.
    private var folderChangeSituation: FolderChangeGate.Situation {
        // By the pane's own path of its folder, which a read in place asks for: one asked for by another spelling of
        // it counts as another folder until its listing has said where it is.
        let opening: FolderChangeGate.Situation.Opening =
            !isNavigating
            ? .nothing : navigationTarget.map { samePath($0, folderPath) } == true ? .thisFolder : .anotherFolder
        // A file operation running here or in another window holds them too (WriteOperations/).
        return FolderChangeGate.Situation(
            folderPath: folderPath, opening: opening, renaming: content.inlineRename != nil,
            writeLocked: tab.isWriteLocked)
    }

    /// Tells the gate what happened, and does what it says.
    private func updateFolderChanges(
        _ event: (inout FolderChangeGate, FolderChangeGate.Situation) -> FolderChangeGate.Effect
    ) {
        switch event(&folderChanges, folderChangeSituation) {
        case .none:
            break
        case .scheduleRetry:
            _ = timers.schedule(after: MainWindowController.retryDelay) { [weak self] in
                self?.updateFolderChanges { $0.retryElapsed($1) }
            }
        case .read(let changedPaths):
            holdingTab { pane in
                await pane.quietRead(changedPaths.map { Array($0) })
                pane.updateFolderChanges { $0.readEnded($1) }
            }
        }
    }

    /// A folder read again in place: the selection, scroll and details stay; the error clears when the answer arrives.
    private func quietRead(_ changedPaths: [String]?) async {
        let path = folderPath
        let result = await readFolder(path, view: folderView)
        guard isInTab else { return }
        // The folder was left meanwhile: the user's folder wins. A folder being opened settles what waits for a
        // write's end itself.
        guard samePath(path, folderPath), !isNavigating, !folderLetGo else {
            if !isNavigating { dropWriteEndRead() }
            return
        }
        switch result {
        case .success(let snapshot):
            listedModifiedTime = snapshot.modifiedTime
            isTakingInOutsideChange = true
            defer { isTakingInOutsideChange = false }
            content.show(
                folder: path, entries: snapshot.entries, sidecars: sidecars(of: snapshot.entries), selecting: nil,
                keepingScroll: true, changedPaths: changedPaths)
            writeEndShown(in: path)
            tab.paneChanged(.folder, in: self)
        case .failure(let error):
            if FolderReadFailure.isGone(error) {
                await openNearestExistingFolder(above: path)
            } else {
                content.showError(folder: path, error: FolderReadFailure.readError(error))
            }
            dropWriteEndRead()
        }
    }

    /// The folder on screen is gone: the nearest folder above it that still exists is opened in its place, and the
    /// selection is not carried over.
    @discardableResult
    private func openNearestExistingFolder(above path: String) async -> Bool {
        for candidate in ExplorerTabs.pathAndAncestors(path).dropFirst() {
            switch await attemptNavigation(to: candidate, history: .replace, cause: .followingDisk) {
            case .opened: return true
            case .superseded, .declined: return false
            case .failed: continue
            }
        }
        return false
    }

    /// Opens `path`, or the nearest folder above it that can be read. A newer navigation that takes over ends the
    /// attempt. Whether `path` itself opened.
    @discardableResult
    private func openNearestExistingFolder(
        _ path: String, history: HistoryMove, open: SidebarOpen = .other, keepingSearch: Bool = false,
        readFailure: ReadFailure = .leavesFolderOnScreen, restoringView: Bool = false, arrives: Bool = false
    ) async -> Bool {
        let outcome = await attemptNavigation(
            to: path, history: history, open: open, keepingSearch: keepingSearch, readFailure: readFailure,
            restoringView: restoringView, arrives: arrives, cause: .followingDisk)
        if case .failed = outcome {
            finishCarrying(nil)
            await openNearestExistingFolder(above: path)
        }
        return outcome.didOpen
    }

    /// A pane that comes back reads its folder again where it stands, for it may have changed while another tab was
    /// in front. The selection, the search results and the place in the history stay; one that can't be read stays,
    /// showing why; one that is gone gives way to the nearest folder above it. `refreshingTree`: the tree's open
    /// branches are read again too.
    private func reloadFolderInPlace(refreshingTree: Bool) async {
        let path = folderPath
        let open = drivesSidebar ? sidebar.model.openReadingAgain(path) : SidebarOpen(origin: .alias)
        let outcome = await attemptNavigation(
            to: path, history: .none, open: open, keepingSearch: true, readFailure: .opensUnlessGone, quiet: true,
            keepingSelection: true, cause: .followingDisk)
        var opened = outcome.didOpen
        if case .failed = outcome { opened = await openNearestExistingFolder(above: path) }
        if refreshingTree, opened, drivesSidebar { await sidebar.model.refreshBranches() }
    }

    /// The tab came back: the folder is read again once the tab has been drawn. What it said: whether the tree's
    /// branches should be read again later instead.
    func cameBack(refreshingTree: Bool) {
        guard hasShownFolder, !isNavigating, !folderLetGo else { return }
        readAgainAfterDrawing(refreshingTree: refreshingTree)
    }

    /// The folder is read again once the tab has been drawn, so the switch doesn't wait for it, and not at all if another
    /// tab has come to the front by then.
    private(set) var waitingReadAgain: ReadAgain?

    enum ReadAgain {
        case folder
        /// The folder with its open tree branches.
        case folderAndTree
    }

    /// Another tab came to the front: what was waiting is dropped. Whether the tree's branches were waiting too.
    func dropWaitingReadAgain() -> Bool {
        defer { waitingReadAgain = nil }
        return waitingReadAgain == .folderAndTree
    }

    private func readAgainAfterDrawing(refreshingTree: Bool) {
        waitingReadAgain = refreshingTree || waitingReadAgain == .folderAndTree ? .folderAndTree : .folder
        // The main queue takes what is added while it runs on its next turn of the run loop, after this turn's drawing.
        DispatchQueue.main.async { [weak self] in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, let waiting = self.waitingReadAgain else { return }
                    let refreshingTree = waiting == .folderAndTree
                    self.waitingReadAgain = nil
                    guard self.hasShownFolder, !self.isNavigating, !self.folderLetGo else {
                        if refreshingTree { self.tab?.treeOutOfDate = true }
                        return
                    }
                    self.holdingTab { await $0.reloadFolderInPlace(refreshingTree: refreshingTree) }
                }
            }
        }
    }

    // MARK: Navigation

    /// Opens the folder at `path` (`navigate`). The path may spell the folder any way that leads to it (through a link,
    /// with an accent encoded either way): the pane knows the folder by the path its listing gives.
    func go(
        to path: String, history: HistoryMove = .push, open: SidebarOpen = .other, keepingSearch: Bool = false,
        cause: NavigationCause
    ) {
        navigationsAsked += 1
        holdingTab { pane in
            await pane.navigate(to: path, history: history, open: open, keepingSearch: keepingSearch, cause: cause)
            pane.navigationsAsked -= 1
            pane.navigationSettledIfSo()
        }
    }

    /// Runs `action` once the pane has read its first folder and taken, or given up, every folder it was sent to: at
    /// once when nothing is under way. What it shows and selects is then the folder's it ends on.
    func whenNavigationSettles(_ action: @escaping () -> Void) {
        whenFirstReadFinished { [weak self] _ in
            guard let self else { return }
            if navigationsAsked == 0, !isNavigating {
                action()
            } else {
                afterNavigation.append(action)
            }
        }
    }

    /// Nothing is under way any more: who waited for that goes on.
    private func navigationSettledIfSo() {
        guard navigationsAsked == 0, !isNavigating, !afterNavigation.isEmpty else { return }
        let waiting = afterNavigation
        afterNavigation = []
        for action in waiting { action() }
    }

    /// Reads a folder through the directory service: in the order the pane keeps, with hidden files and folders first
    /// as the pane has them.
    private func readFolder(_ path: String, view: FolderViewOnScreen?) async -> Result<DirectorySnapshot, any Error> {
        let service = tab.services.directoryService
        let order = readOrder(view, at: path)
        let key = DirectorySortKey(rawValue: order.by.rawValue) ?? .name
        let direction: SortDirection = order.direction == .asc ? .ascending : .descending
        let hidden = includeHidden
        let first = order.foldersFirst
        let groupRead = order.groupBy.listingRead
        // Every item's tags, only while the filter bar needs them for its Tags menu and filter.
        let tagNames = content.wantsTagNames
        let read = await Result {
            try await service.snapshot(
                path: path, includeHidden: hidden, sortBy: key, sortDirection: direction, foldersFirst: first,
                groupRead: groupRead, tagNames: tagNames)
        }
        // Which items are sidecars of which pictures, worked out with the listing and away from the main thread.
        if case .success(let snapshot) = read {
            let found = await ListingSidecars.make(snapshot.entries, folder: snapshot.path)
            readSidecars.append((snapshot.entries, found))
            if readSidecars.count > 4 { readSidecars.removeFirst() }
        }
        return read
    }

    /// The sidecars of the listings read last (`readFolder`), each with the listing it was worked out from.
    private var readSidecars: [(entries: [DirectoryEntry], sidecars: ListingSidecars)] = []

    /// The sidecars of `entries`, a listing `readFolder` gave: the same array, not merely an equal one, which takes no
    /// longer to tell for thousands of items than for one. Those of it and of the listings read before it are let go.
    private func sidecars(of entries: [DirectoryEntry]) -> ListingSidecars {
        func same(_ left: [DirectoryEntry], _ right: [DirectoryEntry]) -> Bool {
            left.count == right.count
                && left.withUnsafeBufferPointer { kept in
                    right.withUnsafeBufferPointer { kept.baseAddress == $0.baseAddress }
                }
        }
        guard let found = readSidecars.lastIndex(where: { same($0.entries, entries) }) else { return .none }
        let sidecars = readSidecars[found].sidecars
        readSidecars.removeFirst(found + 1)
        return sidecars
    }

    /// The order `path` is read in with `view` laid over the pane.
    private func readOrder(_ view: FolderViewOnScreen?, at path: String) -> (
        by: SortByPreference, direction: SortDirectionPreference, foldersFirst: Bool, groupBy: GroupByPreference
    ) {
        func shown(_ setting: FolderViewSetting) -> FolderViewKeeps? {
            PaneViewResolution.folderViewDecides(setting, onScreen: view) ? view?.shown : nil
        }
        return (
            shown(.sort)?.sort?.by ?? sortBy, shown(.sort)?.sort?.direction ?? sortDirection,
            shown(.foldersFirst)?.foldersFirst ?? foldersFirst, shown(.groupBy)?.groupBy ?? groupBy
        )
    }

    /// Reads `path`, then shows it. False when a later navigation replaced this one or the folder didn't open. `open`
    /// says how the sidebar reached it, which decides how the sidebar's tree follows and which of its rows is selected.
    /// The listing in front stays on screen until the new one arrives.
    /// With `goToFailure` it is Go To (`viaGoTo`): a folder that can't be read leaves the one on screen, and the
    /// read's message goes there instead.
    @discardableResult
    func navigate(
        to path: String, history move: HistoryMove = .push, open: SidebarOpen = .other, keepingSearch: Bool = false,
        goToFailure: ((String) -> Void)? = nil, cause: NavigationCause
    ) async -> Bool {
        let outcome = await attemptNavigation(
            to: path, history: move, open: open, keepingSearch: keepingSearch, goToFailure: goToFailure, cause: cause)
        if case .opened = outcome { return true }
        return false
    }

    /// What the folder just shown takes from the view the pane was started with, besides what `content.show` restored.
    private func showCarried(_ carried: TabViewState, folderWasRead: Bool) {
        content.setPaneFilters(carried.paneFilters ?? PaneFilters())
        content.setFilter(carried.listFilterQuery, mode: carried.listFilterMode)
        // Something selected outside the filter shows the whole list again.
        if let lead = content.selection.leadPath.map(DiskPath.init), !content.filter.isEmpty,
            !content.entries.contains(where: { DiskPath($0.path) == lead }),
            content.listed.contains(where: { DiskPath($0.path) == lead })
        {
            content.clearFilter()
        }
        // A folder with a message over it (a Go To that failed) has it still.
        if folderWasRead, let error = carried.directoryError {
            content.showReadError(error)
        }
    }

    /// The pane's first folder has been shown, as `carried` had it if that was its folder.
    private func finishCarrying(_ carried: TabViewState?) {
        if drivesSidebar { sidebar.holdsScrollPosition = false }
        guard carriedView != nil else { return }
        carriedView = nil
        if let carried, drivesSidebar {
            sidebar.restoreScroll(tree: carried.treeScrollTop, sections: carried.sidebarSectionsScrollTop)
        }
    }

    /// Search results were left at the place in the history `move` goes to, and that place still holds the same folder.
    private func searchResultsWereLeft(at move: HistoryMove) -> Bool {
        guard let session = searchStore?.session, session.hasCachedSearch, let place = session.returnPlace,
            place.index == move.target(from: navigationHistory.index)
        else { return false }
        return navigationHistory.holds(place)
    }

    /// `readFailure` is what a folder that can't be read does; by default only the sidebar's favorites, locations and
    /// links open anyway. `quiet`: the folder is on screen and is only read again, so no "Loading…". `keepingSelection`:
    /// it is read in place, its selection and scroll staying. `arrives`: the pane's first folder counts as gone to (the
    /// one step of its history is there already).
    /// Where the folder on screen is in the history, while a Back, Forward or jump that hasn't arrived yet has moved
    /// the history ahead of it; nil when the two agree.
    private var historyIndexOnScreen: Int?

    /// The history goes back to the folder on screen, when a move within it that didn't arrive had left it ahead.
    private func putHistoryBackOnScreen() {
        guard let index = historyIndexOnScreen else { return }
        historyIndexOnScreen = nil
        navigationHistory.jump(to: index)
    }

    func attemptNavigation(
        to path: String, history move: HistoryMove = .push, open: SidebarOpen = .other, keepingSearch: Bool = false,
        goToFailure: ((String) -> Void)? = nil, readFailure: ReadFailure? = nil, quiet: Bool = false,
        keepingSelection: Bool = false, restoringView: Bool = false, arrives: Bool = false, cause: NavigationCause
    ) async -> NavigationOutcome {
        // A pane sent somewhere before it was first read takes this as its first read.
        if !loaded {
            takeOwnViewSizes()
            firstRead = .reading
            let outcome = await attemptNavigation(
                to: path, history: move, open: open, keepingSearch: keepingSearch, goToFailure: goToFailure,
                readFailure: readFailure, quiet: quiet, keepingSelection: keepingSelection,
                restoringView: restoringView, arrives: arrives, cause: cause)
            finishFirstRead(outcome.didOpen)
            return outcome
        }
        // A command sending the pane to another folder asks about the edits of the file it shows before anything
        // moves: Cancel leaves the pane, its file and the sidebar's row as they were. So does one choosing the folder
        // search results show the items of, which puts the results away for it (below).
        let leavesResults = cause == .command && !keepingSearch && searchStore?.session.isSearchMode == true
        if cause == .command, let viewer, viewer.isDirty, !samePath(path, folderPath) || leavesResults {
            guard await viewer.confirmLeave() else {
                if drivesSidebar { sidebar.openDeclined() }
                return .declined
            }
        }
        navigationToken += 1
        let token = navigationToken
        isNavigating = true
        navigationTarget = path
        defer {
            if token == navigationToken {
                isNavigating = false
                navigationSettledIfSo()
            }
        }
        let move = open.pushesHistory ? move : HistoryMove.none
        // A Back, Forward or jump still under way moved the history ahead of the folder on screen. Another of them
        // goes on from where the history is, so two quick Backs go two folders back; anything else (a folder
        // opened, a read in place) starts from the folder on screen, whose place the history takes again first.
        switch move {
        case .back, .forward, .jump: break
        case .push, .replace, .none: putHistoryBackOnScreen()
        }
        // The folder on screen asked for by the very path the pane has of it is read in place. Asked for by another
        // spelling of its path (through a link, an accent encoded the other way, a slash at its end), it is known for
        // the folder on screen once its listing has said where it is, as nothing but the disk can say that.
        let asksForFolderOnScreen = samePath(path, folderPath)
        // The folder being left is remembered first: what was selected and where the list was scrolled.
        // Nothing is remembered when search results are showing.
        if !folderLetGo, !asksForFolderOnScreen, searchRootPath == nil, let memory = content.captureFolderView() {
            folderMemories = folderMemories.remembering(
                memory, at: folderPath, historyPaths: navigationHistory.paths + [folderPath])
        }
        // Read before anything moves: the place being left is the one in the history now, and the results to come back
        // are those left where this goes.
        let bringsResultsBack = !keepingSearch && searchResultsWereLeft(at: move)
        // (The folder on screen's place, which a Back still under way has moved the history away from.)
        let leftPlace = NavigationHistory.Place(
            index: historyIndexOnScreen ?? navigationHistory.index, path: folderPath)
        // Back, Forward and the hold menus move within the history at once, before the folder is read. The place of
        // the folder on screen is kept until one of them arrives.
        switch move {
        case .back, .forward, .jump:
            if historyIndexOnScreen == nil { historyIndexOnScreen = navigationHistory.index }
        case .push, .none, .replace: break
        }
        switch move {
        case .back: navigationHistory.goBack()
        case .forward: navigationHistory.goForward()
        case .jump(let index): navigationHistory.jump(to: index)
        case .push, .none, .replace: break
        }
        let keepsSearch = keepingSearch
        // A folder opened (not read again in place) shows its own view, or the one above it that covers it, over what
        // the pane carries; what was changed of the view left and not saved is dropped.
        // So is the folder a pane arrives at after its place was taken in the background: the folder it follows to
        // its new name has its view there, and the folder it was sent to instead has its own or none.
        var opensAnotherFolder = !hasShownFolder || folderLetGo || placeTaken || !asksForFolderOnScreen
        // Looked up by the path as it was asked for, before the read, which needs the order the view keeps.
        var view = opensAnotherFolder ? folderViewUse(for: path).map(FolderViewOnScreen.init) : folderView
        content.beginLoading(quiet: quiet)
        var read = await readFolder(path, view: view)
        guard token == navigationToken else { return .superseded }
        // What an earlier launch saved under another spelling of the path this listing gives (a view, a favorite, its
        // visits) is this folder's from here on, before its view is looked for and its row selected.
        let takenOver = await takeOverSavedSpellings(of: read, open: open)
        guard token == navigationToken else { return .superseded }
        let open = takenOver.open
        // A folder asked for by another spelling of its path (a link, `/tmp`, an accent encoded the other way) is
        // known by its real path, which its listing gives. Where that is the folder on screen, it is read in place
        // after all, and the view on screen stays; any other folder has the view saved for its real path. Where the
        // view isn't the one the folder was read with, it is the one shown, and where its order is another the folder
        // is read once more, in that order, before anything shows.
        if opensAnotherFolder, case .success(let snapshot) = read,
            takenOver.views || !samePath(snapshot.path, path)
        {
            let isOnScreen = hasShownFolder && !folderLetGo && !placeTaken && samePath(snapshot.path, folderPath)
            if isOnScreen { opensAnotherFolder = false }
            let real = isOnScreen ? folderView : folderViewUse(for: snapshot.path).map(FolderViewOnScreen.init)
            if real != view {
                let sameOrder = readOrder(real, at: snapshot.path) == readOrder(view, at: snapshot.path)
                view = real
                if !sameOrder {
                    read = await readFolder(snapshot.path, view: real)
                    guard token == navigationToken else { return .superseded }
                }
            }
        }
        // A pane closed with Two Panes while it read is no longer the tab's: what it read changes nothing.
        guard let tab, isInTab else { return .superseded }

        var entries: [DirectoryEntry] = []
        // The folder is known by the real path its listing gives (`response.path`), spelled as the disk spells it, not
        // by the spelling it was asked by; one that can't be listed has only that spelling.
        var shownPath = path
        var opensWithError = false
        switch read {
        case .success(let snapshot):
            entries = snapshot.entries
            shownPath = snapshot.path
            listedModifiedTime = snapshot.modifiedTime
        case .failure(let error):
            let readError = FolderReadFailure.readError(error)
            if let goToFailure {
                content.showReadError(readError)
                goToFailure(readError.message)
                putHistoryBackOnScreen()
                writeEndReadMissed()
                return .failed
            }
            switch readFailure ?? (open.origin.opensWhenUnreadable ? .opens : .leavesFolderOnScreen) {
            case .opens: opensWithError = true
            case .opensUnlessGone: opensWithError = !FolderReadFailure.isGone(error)
            case .leavesFolderOnScreen: opensWithError = false
            }
            if opensWithError { listedModifiedTime = nil }
            guard opensWithError else {
                // A quiet read shows nothing: the search for a folder that can be read goes on from it.
                if !quiet { content.showReadError(readError) }
                if drivesSidebar { sidebar.openFailed() }
                // The folder it came from is still the one on screen: the history is where that folder is, so Back
                // and Forward go on from it, not from a folder that never opened.
                putHistoryBackOnScreen()
                tab.paneChanged(.history, in: self)
                writeEndReadMissed()
                return .failed
            }
        }

        // The folder that arrived is the one on screen: asked for by the pane's own path of it, or found there by its
        // listing.
        let arrivesWhereItWas = samePath(path, folderPath) || samePath(shownPath, folderPath)
        // Opening a folder puts search results away, once it has arrived, the folder on screen too (Reveal in
        // Folder there); only a read in place that asks to keep them (an order, hidden files, a tab coming back)
        // leaves them.
        if !keepsSearch, let search = searchStore, search.session.isSearchMode {
            // Back and Forward can bring them back; choosing the folder they cover closes them.
            search.session.hideResults(returnPlace: arrivesWhereItWas ? nil : leftPlace)
        }

        // The folder arrived: the history is where the folder on screen is again.
        historyIndexOnScreen = nil
        // A folder is added to the history only after its listing has arrived and been applied.
        let visits = visitTracker
        switch move {
        case .push:
            navigationHistory.record(shownPath, mode: .push)
            if !opensWithError { visits.arrive(shownPath, viaGoTo: goToFailure != nil) }
        case .replace:
            navigationHistory.record(shownPath, mode: .replace)
        case .back, .forward, .jump:
            // Back and Forward never count as a visit.
            if !opensWithError { visits.showing(shownPath) }
        case .none:
            // A pane that starts on a folder by another spelling: its one step is the folder as it is. An accent
            // encoded another way is another spelling too (a tab saved with it decomposed), so byte for byte.
            if let step = navigationHistory.current, step == path, !samePath(step, shownPath) {
                navigationHistory.record(shownPath, mode: .replace)
            }
            if arrives, !opensWithError { visits.arrive(shownPath, viaGoTo: false) }
        }
        // What the pane was started with is for the folder it was started on, not one that took its place.
        let carried = arrivesWhereItWas ? carriedView : nil
        folderPath = shownPath
        folderLetGo = false
        placeTaken = false
        if opensAnotherFolder {
            settingsOnArrival = PaneSettingsOnArrival(self)
            forgetViewerClosed()
        }
        // By the path asked for, or by the one the disk gave (a link's folder).
        let staysHere = viewerStaysIn.map { $0 == DiskPath(shownPath) || $0 == DiskPath(path) } ?? false
        let followedHere = staysHere && shownViewMode == .viewer
        // Arrived in another folder by any other way, the next folder Follow takes the pane to is a step of Back of its
        // own.
        if !staysHere, opensAnotherFolder { followedTo = nil }
        viewerStaysIn = nil
        // Nothing to show where neither the folder left nor this one has a view: the common case does no more work.
        if opensAnotherFolder, folderView != nil || view != nil {
            folderView = view
            // A folder's own view wins over a passing look, as it wins over a view chosen; but not over a Viewer view
            // following the other pane there, which stays as a passing look over it.
            if followedHere, carriedMode != .viewer {
                // Over the view the pane now carries: the folder's own, or the pane's where the folder left kept the
                // Viewer as its own.
                viewerIsPassing = true
            } else if viewerIsPassing, folderViewShown(.view) != nil {
                viewerIsPassing = false
            }
            showFolderView()
        } else if opensAnotherFolder {
            folderViewChanged()
        }

        // Opening a folder normally starts with nothing selected, and the list at the top.
        let memory =
            carried.map {
                FolderViewMemory(
                    selection: $0.contentSelection, scrollTop: $0.contentScroll.y, scrollLeft: $0.contentScroll.x)
            }
            ?? ((move.restoresView && !bringsResultsBack) || restoringView
                ? folderMemories[DiskPath(shownPath)] : nil)
        tab.updateTitle()
        if !keepsSearch, let search = searchStore, !search.session.isSearchMode { search.session.setDraft("") }
        // A folder opened from the sidebar leaves the keyboard there. The pane's first folder wasn't: AppKit gives a
        // window that comes to the front its first key view, which is the sidebar's, and a fresh tab focuses the list.
        let isFirstFolder = !hasShownFolder
        hasShownFolder = true
        let window = tab.window
        let sidebarKeyboard = drivesSidebar && sidebar.isFocused && !isFirstFolder ? window?.firstResponder : nil
        switch read {
        case .success:
            // The rows of a folder read again keep the details they have, and not only when it is read in place:
            // nothing is said to have changed (hidden files shown, a new sort).
            content.show(
                folder: shownPath, entries: entries, sidecars: sidecars(of: entries),
                selecting: keepingSelection ? nil : [],
                keepingScroll: keepingSelection, changedPaths: [], restoring: memory)
            // Before the window draws, so the folder underneath does not flash by. The folder is what they lie over: the
            // tree and the path bar show it.
            if bringsResultsBack { searchStore?.session.showCachedResults() }
        case .failure(let error):
            content.showError(folder: shownPath, error: FolderReadFailure.readError(error))
        }
        if let carried { showCarried(carried, folderWasRead: !opensWithError) }
        if drivesSidebar {
            if let sidebarKeyboard {
                window?.makeFirstResponder(sidebarKeyboard)
            } else if let window, isFirstFolder, tab.startingPane == .tree, tab.panels.folderTreeOpen {
                // The keyboard goes back to the pane the tab had it in.
                sidebar.focusTree()
                window.initialFirstResponder = window.firstResponder as? NSView
            } else if let window, isFirstFolder || window.firstResponder == nil || window.firstResponder === window {
                // When no pane has the keyboard it goes to the file list (a fresh tab focuses the list).
                content.focusList()
                if isFirstFolder { window.initialFirstResponder = content.focusView }
            }
            if opensWithError {
                sidebar.folderOpenedWithError(shownPath, open)
            } else {
                sidebar.folderOpened(shownPath, open)
            }
        }
        tab.paneChanged(.history, in: self)
        updatePathBar()
        // A write's end waiting for this folder shows now; one that waited for the folder just left never will.
        if opensWithError { dropWriteEndRead() } else { writeEndShown(in: shownPath) }
        tab.paneChanged(.folder, in: self)
        window?.contentView?.layoutSubtreeIfNeeded()
        if let carried { content.pane?.scrollPosition = (carried.contentScroll.y, carried.contentScroll.x) }
        if isFirstFolder { finishCarrying(carried) }
        // The results' list has only now been laid out, so their selection can be brought into view.
        if bringsResultsBack, searchStore?.session.isSearchMode == true { content.applySelection(content.selection) }
        window?.displayIfNeeded()
        tab.group?.tabChanged(tab)
        return .opened
    }

    /// Where the pane is, history and sidebar row with it (`TabPlace`).
    var place: MainWindowController.TabPlace {
        MainWindowController.TabPlace(
            path: folderPath, history: navigationHistory, sidebarRow: drivesSidebar ? sidebar.model.selected : nil)
    }

    /// A drag's springs are undone: the folder opens as it was left, and its history and sidebar row come back with it,
    /// once it has opened. A folder that can't (gone meanwhile) leaves the pane where the drag left it.
    func comeBack(to place: MainWindowController.TabPlace) async {
        // Undoing a drag's springs takes the pane back as the springs took it: a command.
        let outcome = await attemptNavigation(
            to: place.path, history: .none, open: SidebarOpen(origin: .alias),
            readFailure: .leavesFolderOnScreen, restoringView: true, cause: .command)
        guard outcome.didOpen, let tab else { return }
        navigationHistory = place.history
        if drivesSidebar { sidebar.model.restoreSelected(place.sidebarRow) }
        tab.paneChanged(.history, in: self)
        tab.group?.tabChanged(tab)
    }

    /// A link to a folder was looked up: nothing has opened in the pane since `token` was taken.
    var navigationCount: Int { navigationToken }

    // MARK: How the folder is shown

    /// The folder on screen is let go of: the file list shows nothing.
    func showNoFolder() {
        folderLetGo = true
        folderChanges.letGo()
        dropWriteEndRead()
        content.showNoFolder()
        tab.updateTitle()
        updatePathBar()
        // No folder is no folder to customize: the status bar's symbol goes.
        folderViewChanged()
    }

    /// The view search results show in, whether they show now or not. It is the pane's, and the app's from now on
    /// (as their groups are, below): what a pane with none to copy starts from.
    func setSearchViewMode(_ mode: ExplorerViewMode) {
        // Over results a passing look gives way to the view chosen for them; over a folder it stays.
        if searchStore?.showsResults == true { viewerIsPassing = false }
        searchViewMode = mode
        tab.updatePreferences { $0.searchViewMode = mode }
        if let search = searchStore, search.showsResults { content.setMode(mode) }
        tab.paneChanged(.view, in: self)
        tab.group?.tabChanged(tab)
    }

    func setMode(_ mode: ExplorerViewMode) {
        // A view chosen, the Viewer view too, is the pane's own from now on.
        viewerIsPassing = false
        // Search results have a view of their own in each pane (`searchViewMode`): one chosen for them leaves the
        // folder's Viewer closed for now as it is, for when they end.
        if let search = searchStore, search.showsResults {
            searchViewMode = mode
            tab.updatePreferences { $0.searchViewMode = mode }
        } else if folderView?.shown.keeps(.view) == true {
            // A Viewer closed for now is open again, or gives way to the view chosen.
            viewerClosed = false
            // A folder's view that keeps the view: changed on screen only, until Save. Into the Viewer it closes to the
            // view left, Esc going back where it came from; the folder's Viewer opened again keeps what it closes to.
            let closesTo = folderView?.shown.view == .viewer ? nil : viewBeforeViewer
            folderView?.shown.setView(mode, closingTo: closesTo)
        } else {
            viewerClosed = false
            viewMode = mode
        }
        content.setMode(mode)
        tab.paneChanged(.view, in: self)
        tab.group?.tabChanged(tab)
        folderViewChanged()
    }

    /// Esc's last step, the ✕ or Close Viewer in a folder whose own view is the Viewer, saved so: the view it closes to
    /// shows, the folder's view staying the Viewer, nothing to save (`viewerClosed`). False where the folder's view
    /// isn't the Viewer, or is only on screen (⌘6 in a folder kept in another view: closing it goes back to that view,
    /// as a change undone), or search results show.
    func closeFolderViewer() -> Bool {
        guard searchStore?.showsResults != true, !viewerIsPassing, folderViewShown(.view)?.view == .viewer,
            folderView?.saved.view == .viewer
        else { return false }
        viewerClosed = true
        content.setMode(shownViewMode)
        tab.paneChanged(.view, in: self)
        tab.group?.tabChanged(tab)
        folderViewChanged()
        return true
    }

    /// The pane arrived in another folder: a Viewer closed for now was the folder's left.
    func forgetViewerClosed() { viewerClosed = false }

    /// The passing look ends, the view the pane carries showing again, nothing written (Esc, the ✕).
    func leaveViewerPassing() {
        guard viewerIsPassing else { return }
        viewerIsPassing = false
        content.setMode(shownViewMode)
        tab.paneChanged(.view, in: self)
        tab.group?.tabChanged(tab)
        folderViewChanged()
    }

    /// Read or Edit, as a saved pane or a tab view has it, for this pane alone: brought back, it changes no other
    /// pane's, nor what the app's next pane starts with (as a choice in the viewer's bar does).
    func keepsOwnViewerEditing(_ editing: Bool) {
        guard let tab else { return }
        var own = viewSizes ?? PaneViewSizes(tab.preferences)
        own.viewerEditing = editing
        viewSizes = own
    }

    /// Space, Return or a double-click: the Viewer view as a passing look, nothing of it saved as the pane's view, its
    /// folder's or its results' (`viewerIsPassing`).
    func showViewerPassing() {
        guard shownViewMode != .viewer else { return }
        viewerIsPassing = true
        content.setMode(.viewer)
        tab.paneChanged(.view, in: self)
        tab.group?.tabChanged(tab)
        folderViewChanged()
    }

    /// The sort commands and the column headers: the field already in use reverses the direction;
    /// another sorts by it, descending for Date Modified and Size and ascending for Name and Kind.
    func sort(by field: SortByPreference) {
        let next = DetailsSorting.next(current: shownSortBy, direction: shownSortDirection, requested: field)
        setSort(next.sortBy, next.direction)
    }

    /// Puts the folder in this order: it is read again ("replace"), and the selection is not kept.
    func setSort(_ field: SortByPreference, _ direction: SortDirectionPreference) {
        if folderView?.shown.keeps(.sort) == true {
            folderView?.shown.sort = FolderViewSort(by: field, direction: direction)
        } else {
            sortBy = field
            sortDirection = direction
        }
        viewChanged()
        folderViewChanged()
    }

    /// View ▸ Group By: the folder's items, or search results while they show, are put in groups by `field`. A folder
    /// is read again, as for a new order; the folder's view takes it where it keeps it.
    func setGroupBy(_ field: GroupByPreference) {
        if let search = searchStore, search.showsResults {
            guard field.isForSearch, field != searchGroupBy else { return }
            searchGroupBy = field
            tab.updatePreferences { $0.searchGroupBy = field }
            content.setSearchGroupBy(field)
            tab.paneChanged(.view, in: self)
            tab.group?.tabChanged(tab)
            return
        }
        guard field.isForFolders, field != shownGroupBy else { return }
        if folderView?.shown.keeps(.groupBy) == true {
            folderView?.shown.groupBy = field
            // No groups have no order: a folder's view keeps none with them, as it is saved.
            if field == .none { folderView?.shown.groupReversed = nil }
        } else {
            groupBy = field
        }
        viewChanged()
        folderViewChanged()
    }

    /// View ▸ Group By ▸ Reverse Group Order: the groups the other way round, or back; the folder's view takes it where
    /// it keeps the grouping. Nothing is read again.
    func toggleGroupReversed() {
        if let search = searchStore, search.showsResults {
            searchGroupReversed.toggle()
            let reversed = searchGroupReversed
            tab.updatePreferences { $0.searchGroupReversed = reversed }
            content.setSearchGroupReversed(searchGroupReversed)
        } else {
            // Read before the view is written.
            let reversed = !shownGroupReversed
            if folderView?.shown.keeps(.groupBy) == true {
                folderView?.shown.groupReversed = reversed ? true : nil
            } else {
                groupReversed.toggle()
            }
            showFolderView()
        }
        tab.paneChanged(.view, in: self)
        tab.group?.tabChanged(tab)
    }

    /// Folders First on or off, for the folder's view where it keeps it.
    func toggleFoldersFirst() {
        // The other way from what is on screen.
        let turned = !shownFoldersFirst
        if folderView?.shown.keeps(.foldersFirst) == true {
            folderView?.shown.foldersFirst = turned
        } else {
            foldersFirst = turned
        }
        viewChanged()
        folderViewChanged()
    }

    /// The pane's order, Folders First or hidden files changed: the content pane shows it, the folder is read again in
    /// place and the choice is saved with the tab.
    /// `keepingTree`: the tree sees to itself, and the folder read again leaves it alone.
    /// `keepingSelection`: the items are the same but for the hidden ones, so what is selected stays selected, and
    /// the list stays where it was scrolled, with the lead item still in view if it was; another order starts at the
    /// top with nothing selected, but in the Viewer view, which shows the selection: what is on screen stays, in its
    /// new place in the strip (the owner, 2026-12-05).
    func viewChanged(keepingTree: Bool = false, keepingSelection: Bool = false) {
        let keepingSelection = keepingSelection || shownViewMode == .viewer
        content.setView(
            sortBy: shownSortBy, direction: shownSortDirection, foldersFirst: shownFoldersFirst,
            includeHidden: includeHidden, groupBy: shownGroupBy, groupReversed: shownGroupReversed)
        tab.paneChanged(.view, in: self)
        tab.group?.tabChanged(tab)
        // No folder to read again (`toggleHiddenFiles` with an empty currentPath).
        guard loaded, !folderLetGo else { return }
        // The row of a favorite, a location or a link stays, and the tree where it is.
        let open =
            keepingTree || !drivesSidebar
            ? SidebarOpen(origin: .alias) : sidebar.model.openKeepingRow(folderPath) ?? .other
        let path = folderPath
        holdingTab {
            _ = await $0.attemptNavigation(
                to: path, history: .replace, open: open, keepingSearch: true, keepingSelection: keepingSelection,
                cause: .followingDisk)
        }
    }

    /// The folder on screen read again brings the tree along; a folder being opened now will do that itself.
    var treeFollowsReadingAgain: Bool { loaded && !folderLetGo && !isNavigating }

    /// The columns and the views' sizes again, from the preferences: the search's own columns while results show.
    func refreshColumns() {
        guard let tab else { return }
        content.sizeShortcuts = tab.sizeShortcuts
        content.setColumns(columns(from: tab.preferences))
    }

    /// The sizes the pane shows its views at (the icon size, the Compact List's column width, the Previews count, the
    /// List's column widths): its own. Nil until its first folder is read, when it takes the app's, which are those
    /// set last in any pane; until then it shows the app's as they are.
    private(set) var viewSizes: PaneViewSizes?

    /// The pane's sizes are its own from here on: the app's as they are now, unless it came with some.
    private func takeOwnViewSizes() {
        guard viewSizes == nil, let tab else { return }
        viewSizes = PaneViewSizes(tab.preferences)
        refreshColumns()
    }

    /// The columns and the views' sizes from the preferences, the search's own columns while results show, at the pane's
    /// own sizes.
    func columns(from preferences: AppPreferences) -> ListColumnState {
        if let search = searchStore, search.showsResults {
            return search.columnState(viewSizes?.applied(to: preferences) ?? preferences)
        }
        // A folder's view lays its columns and sizes over the pane's.
        return ListColumnState(preferences: shownPreferences(preferences))
    }

    /// A size was set in the pane: it is the pane's own from now on.
    func setViewSize(_ change: (inout PaneViewSizes) -> Void) {
        guard var sizes = viewSizes ?? tab.map({ PaneViewSizes($0.preferences) }) else { return }
        change(&sizes)
        viewSizes = sizes
    }

    /// A change of what the pane keeps of its own (a size, its columns, its search results' and searches' settings):
    /// the pane's, and the app's from now on, what a pane with nothing to copy starts from. Only what the change made
    /// different goes to the app's, so what another pane set there meanwhile stays.
    func changeOwnSettings(_ change: (inout PaneViewSizes) -> Void) {
        guard let tab else { return }
        let before = viewSizes ?? PaneViewSizes(tab.preferences)
        var after = before
        change(&after)
        viewSizes = after
        guard after != before else { return }
        changeSharedSettings { edited in
            edited.apply { $0 = after.changes(from: before, appliedTo: $0) }
        }
    }

    /// The path bar shows the folder on screen; in search mode where the one selected result is, as Finder's does, or
    /// else the folder the search runs from.
    func updatePathBar() {
        let bar = content.contentShell.pathBarRow
        guard let searchRootPath else {
            bar.path = shownFolderPath
            return
        }
        let selected = content.selectedEntries
        bar.path = content.selection.paths.count == 1 && selected.count == 1 ? selected[0].path : searchRootPath
    }
}
