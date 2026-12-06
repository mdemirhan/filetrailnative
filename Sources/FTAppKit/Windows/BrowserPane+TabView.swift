// A tab view in a pane: what it sees of the pane, and the settings it gives it
import AppKit
import FTFoundation

extension BrowserPane {
    // MARK: The viewer's own

    /// How a viewer in this pane starts: its own Follow and Read or Edit, or, before it has its own, the app's; the
    /// Read or Edit of the folder's view where it keeps the Viewer's.
    var viewerDefaults: PaneViewer {
        var defaults = ownViewerDefaults
        if let editing = folderViewer?.editing { defaults.editing = editing }
        return defaults
    }

    /// The pane's own Follow and Read or Edit, whatever the folder's view keeps: what a tab view sees and keeps of the
    /// pane, and what it writes back to it.
    var ownViewerDefaults: PaneViewer {
        guard let own = viewSizes ?? tab.map({ PaneViewSizes($0.preferences) }) else { return PaneViewer() }
        return PaneViewer(follows: own.viewerFollows, editing: own.viewerEditing)
    }

    /// The viewer's settings in this pane: the app's look, with its own picture tools and RAW options, or, before it
    /// has its own, the app's; the folder's view's where it keeps the Viewer's, unless `own`.
    func viewerSettings(_ preferences: AppPreferences, own: Bool = false) -> TextViewerSettings {
        var settings = preferences.textViewerSettings
        if let own = viewSizes {
            settings.pictureTools = own.pictureTools
            settings.rawFiles = own.rawFiles
        }
        if !own, let viewer = folderViewer { settings.pictureTools = viewer.tools(over: settings.pictureTools) }
        if !own, let raw = folderViewer?.rawFiles { settings.rawFiles = raw }
        return settings
    }

    /// A viewer open in the pane shows the picture tools and Read or Edit that now apply (`viewerSettings`,
    /// `viewerDefaults`): the folder's view keeping the Viewer's, or no longer, or another folder's. A text with edits
    /// not saved stays as it is, the next opening as now applies.
    func syncViewerSettings() {
        guard let viewer, let tab else { return }
        let settings = viewerSettings(tab.preferences)
        if viewer.settings.pictureTools != settings.pictureTools {
            viewer.settings.pictureTools = settings.pictureTools
        }
        if viewer.settings.rawFiles != settings.rawFiles { viewer.settings.rawFiles = settings.rawFiles }
        let editing = viewerDefaults.editing
        guard viewer.opensForEditing != editing else { return }
        viewer.opensForEditing = editing
        if !viewer.isDirty { viewer.setEditing(editing, focus: false) }
    }

    /// A tab view's Follow, Read or Edit, picture tools and RAW options for this pane: its own from then on, and the
    /// app's Read or Edit, picture tools and RAW options, as those chosen by hand are; a viewer open in it shows the
    /// tools and the RAW options at once.
    func takeViewerDefaults(_ keeps: PaneKeeps) {
        if keeps.pictureTools != nil || keeps.pointerTool != nil, let tab {
            let kept = ViewerKeeps(pictureTools: keeps.pictureTools, pointerTool: keeps.pointerTool)
            changeOwnSettings { $0.pictureTools = kept.tools(over: $0.pictureTools) }
            viewer?.settings = viewerSettings(tab.preferences)
        }
        if let raw = keeps.rawFiles, let tab {
            changeOwnSettings { $0.rawFiles = raw }
            viewer?.settings = viewerSettings(tab.preferences)
        }
        if let editing = keeps.viewerEditing {
            changeOwnSettings { $0.viewerEditing = editing }
            // The Viewer view open in it opens the next text that way, or as the folder's view keeps it.
            viewer?.opensForEditing = viewerDefaults.editing
        }
        if let follows = keeps.viewerFollows { setViewSize { $0.viewerFollows = follows } }
    }

    // MARK: What a tab view sees and gives

    /// The pane as a tab view sees it: its folder and its settings as on screen, the folder's view laid over what the
    /// pane carries, its sizes and columns included. Tab View Options starts from these,
    /// so a setting checked there keeps what the folder shows. The viewer's Read or Edit and picture tools are the
    /// pane's own, which a tab view keeps and gives back, whatever the folder's view keeps of the Viewer.
    var tabViewState: PaneState {
        var settings = shownKeeps
        // The folder's Viewer closed for now: the view on screen, as a look's is.
        if keptMode == .viewer, carriedMode != .viewer, !viewerIsPassing { settings.setView(carriedMode) }
        // A Viewer view following the other pane's selection; one on its own selection is the folder's, for a tab
        // view: the Viewer view chosen is the pane's view (`settings.view`), a passing look over another view is that
        // view, opening the Viewer over it (`viewerInPlace`), as a saved session brings it back.
        let viewer = self.viewer.flatMap { viewer in
            viewer.follows ? PaneViewer(follows: true, editing: viewer.isEditing) : nil
        }
        return PaneState(
            folder: folderLetGo ? nil : folderPath, settings: settings, viewer: viewer,
            viewerInPlace: self.viewer != nil && viewer == nil && viewerIsPassing, viewerDefaults: ownViewerDefaults,
            searchResults: searchResultsState, filters: content.keptFilters,
            pictureTools: tab.map { viewerSettings($0.preferences, own: true).pictureTools } ?? PictureToolsShown(),
            rawFiles: tab.map { viewerSettings($0.preferences, own: true).rawFiles } ?? RawFilesOptions())
    }

    /// How the pane shows search results now, whether they show or not.
    var searchResultsState: SearchResultsKeeps {
        SearchResultsKeeps(
            shownPreferences(tab.preferences), view: searchViewMode, groupBy: searchGroupBy,
            groupReversed: searchGroupReversed)
    }

    /// How a tab view shows search results in this pane, taken whole: the pane's own from now on, and the app's, as
    /// a change by hand over them is. Results on screen show it at once.
    func takeSearchResultsView(_ keeps: SearchResultsKeeps) {
        // Only what it changes goes to the app's, as with the rest below.
        let before = (searchViewMode, searchGroupBy, searchGroupReversed)
        searchViewMode = keeps.view
        searchGroupBy = keeps.groupBy
        searchGroupReversed = keeps.groupReversed
        tab?.updatePreferences {
            if before.0 != keeps.view { $0.searchViewMode = keeps.view }
            if before.1 != keeps.groupBy { $0.searchGroupBy = keeps.groupBy }
            if before.2 != keeps.groupReversed { $0.searchGroupReversed = keeps.groupReversed }
        }
        changeOwnSettings { $0 = keeps.applied(to: $0) }
        guard let search = searchStore else { return }
        search.session.setSort(keeps.sortBy, keeps.sortDirection)
        guard search.showsResults else { return }
        viewerIsPassing = false
        content.setMode(keeps.view)
        content.setSearchGroupBy(keeps.groupBy)
        content.setSearchGroupReversed(keeps.groupReversed)
        refreshColumns()
    }

    /// The settings a tab view keeps of this pane, taken as a change by hand would take them, but into what the pane
    /// carries whatever the folder's view keeps: the view, order, grouping and Folders First are the pane's; columns
    /// and each view's size kept the pane's own and the app's from now on, as ones set by hand are.
    /// `keepsViewer`: the tab view opens the Viewer view in this pane, which shows it already: the view given is the one
    /// under it, the Viewer view staying a passing look over it, with its file and its edits.
    func takeTabViewSettings(_ keeps: FolderViewKeeps, sizes: ViewSizesKeeps?, keepsViewer: Bool = false) {
        if let view = keeps.view {
            // A view a tab view gives the folder is chosen: a passing look at the folder gives way to it; one at search
            // results, which the folder's view doesn't show, stays.
            if keepsViewer, view != .viewer, shownViewMode == .viewer {
                viewerIsPassing = true
            } else if searchStore?.showsResults != true {
                viewerIsPassing = false
            }
            viewMode = view
        }
        if let field = keeps.groupBy {
            groupBy = field
            groupReversed = keeps.groupReversed == true
        }
        if let sort = keeps.sort {
            sortBy = sort.by
            sortDirection = sort.direction
        }
        if let first = keeps.foldersFirst { foldersFirst = first }
        if let columns = keeps.columns {
            changeOwnSettings {
                $0.detailColumns = columns.visibility
                $0.detailColumnOrder = columns.order
                $0.detailColumnWidths = columns.widths
            }
        }
        if let sizes {
            changeOwnSettings {
                if let icon = sizes.iconSize { $0.iconSize = icon }
                if let width = sizes.compactListWidth { $0.compactListWidth = width }
                for layout in PreviewsLayout.allCases {
                    guard let kept = sizes[layout] else { continue }
                    if let size = kept.size { $0.previewSizes[layout] = size }
                    $0.previewLooks[layout] = kept.look(over: $0.previewLooks[layout])
                    if let sidecars = kept.sidecars { $0.previewSidecars[layout] = sidecars }
                }
            }
        }
        if let look = keeps.viewer {
            changeOwnSettings {
                if let background = look.background { $0.viewerBackground = background }
                if let sidecars = look.sidecars { $0.viewerSidecars = sidecars }
            }
        }
    }

    /// The pane shows what it now carries and what the override decides, reading its folder again where the order
    /// changed.
    func showTabViewSettings(orderBefore: ShownOrder) {
        refreshColumns()
        showFolderView()
        if orderBefore != shownOrder { viewChanged() }
        tab.paneChanged(.view, in: self)
    }
}
