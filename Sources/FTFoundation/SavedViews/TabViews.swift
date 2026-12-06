import Foundation

/// A pane in the Viewer view, and how it starts: following the other pane's selection (Follow), read or edited.
public struct PaneViewer: Codable, Equatable, Sendable {
    /// Follow, as the viewer's bar has it: what the other pane selects, as its selection moves; off, the pane's own
    /// selection.
    public var follows: Bool
    /// Edit, as the viewer's bar has it: the file opens to be edited, not only read.
    public var editing: Bool

    public init(follows: Bool = true, editing: Bool = false) {
        self.follows = follows
        self.editing = editing
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            follows: (try? container.decode(Bool.self, forKey: .follows)) ?? true,
            editing: (try? container.decode(Bool.self, forKey: .editing)) ?? false)
    }
}

/// How a pane shows search results, kept whole by a tab view: their view, order, grouping, List columns (shown, their
/// order and widths), sizes, and how the preview views show sidecars.
public struct SearchResultsKeeps: Codable, Equatable, Sendable {
    public var view: ExplorerViewMode
    public var sortBy: SearchResultsSortByPreference
    public var sortDirection: SortDirectionPreference
    public var groupBy: GroupByPreference
    public var groupReversed: Bool
    public var columns: SearchColumnVisibility
    public var columnOrder: [OptionalSearchColumnKey]
    public var columnWidths: SearchColumnWidths
    public var iconSize: Int
    public var compactListWidth: Int
    /// The Previews view's sizes, Grid's and Rows'.
    public var previewSizes: PreviewSizes
    public var previewLooks: PreviewLooks
    /// How each preview view shows the results' sidecars: as files, or folded into their pictures.
    public var previewSidecars: PreviewSidecars

    /// As a pane with `preferences` (its own laid over the app's) and these view and groups shows results.
    public init(
        _ preferences: AppPreferences, view: ExplorerViewMode, groupBy: GroupByPreference, groupReversed: Bool
    ) {
        self.view = view
        sortBy = preferences.searchResultsSortBy
        sortDirection = preferences.searchResultsSortDirection
        self.groupBy = groupBy.isForSearch ? groupBy : .none
        self.groupReversed = self.groupBy != .none && groupReversed
        columns = preferences.searchColumns
        columnOrder = preferences.searchColumnOrder
        columnWidths = preferences.searchColumnWidths
        iconSize = preferences.searchIconSize
        compactListWidth = preferences.searchCompactListWidth
        previewSizes = preferences.searchPreviewSizes
        previewLooks = preferences.searchPreviewLooks
        previewSidecars = preferences.searchPreviewSidecars
    }

    /// Read part by part and checked, as a pane's own settings are (`PreferencesSanitizer.searchResultsKeeps`): a
    /// file changed by hand can't give a column twice, or a width or a size outside its range.
    public init(from decoder: any Decoder) throws {
        guard let keeps = PreferencesSanitizer.searchResultsKeeps(try JSONNode(from: decoder)) else {
            throw DecodingError.typeMismatch(
                SearchResultsKeeps.self,
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "not a record"))
        }
        self = keeps
    }

    /// What a new install shows results with.
    public static let defaults: SearchResultsKeeps = {
        let preferences = AppPreferences.defaults()
        return SearchResultsKeeps(
            preferences, view: preferences.searchViewMode, groupBy: .none, groupReversed: false)
    }()

    /// A pane's own settings with these in place of theirs.
    public func applied(to own: PaneViewSizes) -> PaneViewSizes {
        var next = own
        next.searchResultsSortBy = sortBy
        next.searchResultsSortDirection = sortDirection
        next.searchColumns = columns
        next.searchColumnOrder = columnOrder
        next.searchColumnWidths = columnWidths
        next.searchIconSize = iconSize
        next.searchCompactListWidth = compactListWidth
        next.searchPreviewSizes = previewSizes
        next.searchPreviewLooks = previewLooks
        next.searchPreviewSidecars = previewSidecars
        return next
    }

    /// Its view, order and grouping, as the list of tab views says them: "List, sorted by Folder, not grouped".
    public var summary: String {
        [view.menuName, "sorted by \(sortBy.title)", groupBy == .none ? "not grouped" : "grouped by \(groupBy.title)"]
            .joined(separator: ", ")
    }
}

/// What a tab view keeps of one pane, each part only if kept.
public struct PaneKeeps: Codable, Equatable, Sendable {
    /// The folder the pane goes to; nil: it stays on its folder.
    @SavedPathIfAny public var folder: String?
    /// The view it starts in, its grouping, order, Folders First and the List's columns, kept as a folder's view
    /// keeps them; never the sizes, which are `sizes`. The view the Viewer opens over, where it opens it
    /// (`opensViewer`).
    public var view: FolderViewKeeps
    /// Each view's size, each kept apart.
    public var sizes: ViewSizesKeeps?
    /// The pane opens the viewer, over its own list; nil (not written) otherwise.
    public var opensViewer: Bool?
    /// The pane's Follow and Read or Edit: how a viewer in it starts, the one it opens and any opened after.
    public var viewerFollows: Bool?
    public var viewerEditing: Bool?
    /// How the pane shows search results, all of it or nothing.
    public var searchResults: SearchResultsKeeps?
    /// The pane's filter bar, shown or hidden, and what is chosen in it, all of it or nothing.
    public var filters: PaneFilters?
    /// The viewer's picture tools in the pane (Filmstrip, Histogram, Exposure Warnings, Info, Navigator), all of them
    /// or nothing; the pointer tool apart, theirs always none here.
    public var pictureTools: PictureToolsShown? {
        didSet { if let tools = pictureTools, tools.pointer != .none { pictureTools = tools.with(pointer: .none) } }
    }
    /// The viewer's pointer tool in the pane.
    public var pointerTool: PointerTool?
    /// How the pane's viewer shows RAW files, all of it or nothing.
    public var rawFiles: RawFilesOptions?

    /// The sizes `view` keeps, as a folder's view keeps them, are kept as `sizes` where it has none.
    public init(
        folder: String? = nil, view: FolderViewKeeps = FolderViewKeeps(), sizes: ViewSizesKeeps? = nil,
        opensViewer: Bool = false, viewerFollows: Bool? = nil,
        viewerEditing: Bool? = nil, searchResults: SearchResultsKeeps? = nil, filters: PaneFilters? = nil,
        pictureTools: PictureToolsShown? = nil, pointerTool: PointerTool? = nil, rawFiles: RawFilesOptions? = nil
    ) {
        self.folder = folder?.isEmpty == true ? nil : folder
        var view = view
        let sizes = sizes ?? (view.sizes.isEmpty ? nil : view.sizes)
        view.sizes = ViewSizesKeeps()
        self.view = view
        self.sizes = sizes?.isEmpty == false ? sizes : nil
        self.opensViewer = opensViewer ? true : nil
        self.viewerFollows = viewerFollows
        self.viewerEditing = viewerEditing
        self.searchResults = searchResults
        self.filters = filters
        self.pictureTools = pictureTools?.with(pointer: .none)
        self.pointerTool = pointerTool
        self.rawFiles = rawFiles
    }

    private enum CodingKeys: String, CodingKey {
        case folder, view, sizes, opensViewer, viewerFollows, viewerEditing, searchResults, filters, pictureTools
        case pointerTool, rawFiles
    }

    /// Written part by part, the picture tools without the pointer tool, which is written on its own where kept.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(_folder, forKey: .folder)
        try container.encode(view, forKey: .view)
        try container.encodeIfPresent(sizes, forKey: .sizes)
        try container.encodeIfPresent(opensViewer, forKey: .opensViewer)
        try container.encodeIfPresent(viewerFollows, forKey: .viewerFollows)
        try container.encodeIfPresent(viewerEditing, forKey: .viewerEditing)
        try container.encodeIfPresent(searchResults, forKey: .searchResults)
        try container.encodeIfPresent(filters, forKey: .filters)
        try container.encodeIfPresent(pictureTools.map(PictureToolsShown.ToolsAlone.init), forKey: .pictureTools)
        try container.encodeIfPresent(pointerTool, forKey: .pointerTool)
        try container.encodeIfPresent(rawFiles, forKey: .rawFiles)
    }

    /// The keys a file written before the viewer had rows of its own may have: `viewer`, with its Follow and Read or
    /// Edit, which opened the viewer and kept nothing else.
    private enum EarlierKeys: String, CodingKey { case viewer }

    /// Each part is read on its own: one that can't be read is not kept, and the others are.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let earlier = try decoder.container(keyedBy: EarlierKeys.self)
        let viewer = try? earlier.decode(PaneViewer.self, forKey: .viewer)
        let tools = try? container.decode(JSONNode.self, forKey: .pictureTools)
        var view = viewer != nil ? nil : try? container.decode(FolderViewKeeps.self, forKey: .view)
        if view != nil, let layout = Self.earlierPreviewsLayout((try? JSONNode(from: decoder))?.object) {
            view?.setView(ExplorerViewMode(saved: "previews", layout: layout))
        }
        self.init(
            folder: (try? container.decode(SavedPathIfAny.self, forKey: .folder))?.wrappedValue,
            view: view ?? FolderViewKeeps(),
            sizes: viewer != nil ? nil : try? container.decode(ViewSizesKeeps.self, forKey: .sizes),
            opensViewer: viewer != nil || (try? container.decode(Bool.self, forKey: .opensViewer)) == true,
            viewerFollows: viewer?.follows ?? (try? container.decode(Bool.self, forKey: .viewerFollows)),
            viewerEditing: viewer?.editing ?? (try? container.decode(Bool.self, forKey: .viewerEditing)),
            searchResults: viewer != nil ? nil : try? container.decode(SearchResultsKeeps.self, forKey: .searchResults),
            filters: PaneFilters.keeps(try? container.decode(JSONNode.self, forKey: .filters)),
            pictureTools: tools.flatMap { $0.object == nil ? nil : PictureToolsShown.sanitize($0) },
            // On its own; in a file written before it was kept apart, with the picture tools, kept with them.
            pointerTool: ViewerKeeps.pointerTool(container, key: .pointerTool, tools: tools),
            rawFiles: (try? container.decode(JSONNode.self, forKey: .rawFiles)).flatMap {
                $0.object == nil ? nil : RawFilesOptions.sanitize($0)
            })
    }

    /// The layout an earlier file's one Previews view had when the pane kept its sizes beside the view, in `sizes`,
    /// rather than in the view's own: Preview Grid or Preview Rows by it. Nil when the view isn't that Previews view
    /// or its own sizes name the layout, which the view's decoder reads.
    private static func earlierPreviewsLayout(_ pane: [String: JSONNode]?) -> String? {
        guard let saved = pane?["view"]?.object, saved["view"]?.string == "previews",
            saved["size"]?.object?["previewLook"]?.object?["layout"] == nil
        else { return nil }
        return pane?["sizes"]?.object?["previewLook"]?.object?["layout"]?.string
    }

    /// Keeps nothing and changes nothing: not kept.
    public var isEmpty: Bool {
        folder == nil && view.isEmpty && sizes == nil && opensViewer == nil
            && viewerFollows == nil && viewerEditing == nil && searchResults == nil && filters == nil
            && pictureTools == nil && pointerTool == nil && rawFiles == nil
    }

}

/// What a tab view keeps of a tab: each setting only if kept; nil carries over from the tab it is applied to.
public struct TabViewKeeps: Codable, Equatable, Sendable {
    /// The divider between two panes.
    public enum Divider: Equatable, Sendable {
        /// The room shared evenly.
        case even
        /// The left pane's share of the room, within what a drag of the divider allows.
        case share(Double)
        /// The left pane's width in points; the right pane takes the rest.
        case leftWidth(Double)
    }

    /// One pane or two; nil: the panes are left as they are, and `pane` goes to the active one.
    public var panes: Int?
    /// With one pane: the second pane the tab keeps, closed, for Two Panes to bring back as it was, is forgotten, and
    /// where the divider was, so Two Panes opens a new one with the room shared evenly. Nil (not written) otherwise.
    public var forgetsSecondPane: Bool?
    /// Only with two panes.
    public var divider: Divider?
    public var includeHidden: Bool?
    /// The left and the right pane's, with two panes.
    public var left: PaneKeeps?
    public var right: PaneKeeps?
    /// The pane's, with one pane; or the active pane's, when `panes` is nil.
    public var pane: PaneKeeps?

    /// What makes sense of the parts is kept: forgetting the second pane only with one pane, a divider only with two,
    /// `left` and `right` only with two, `pane` only without; a share within the divider's limits; a pane that keeps
    /// nothing is not kept.
    public init(
        panes: Int? = nil, forgetsSecondPane: Bool = false, divider: Divider? = nil, includeHidden: Bool? = nil,
        left: PaneKeeps? = nil, right: PaneKeeps? = nil, pane: PaneKeeps? = nil
    ) {
        let panes = panes == 1 || panes == 2 ? panes : nil
        self.panes = panes
        self.forgetsSecondPane = panes == 1 && forgetsSecondPane ? true : nil
        self.includeHidden = includeHidden
        let two = panes == 2
        self.divider = two ? divider.flatMap(Self.valid) : nil
        self.left = two ? left.flatMap(Self.kept) : nil
        self.right = two ? right.flatMap(Self.kept) : nil
        self.pane = two ? nil : pane.flatMap(Self.kept)
    }

    private static func kept(_ pane: PaneKeeps) -> PaneKeeps? { pane.isEmpty ? nil : pane }

    private static func valid(_ divider: Divider) -> Divider? {
        switch divider {
        case .even: .even
        case .share(let share): share.isFinite ? .share(PaneSplit.clamp(share)) : nil
        case .leftWidth(let width): width.isFinite && width >= 1 ? .leftWidth(width.rounded()) : nil
        }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            panes: try? container.decode(Int.self, forKey: .panes),
            forgetsSecondPane: (try? container.decode(Bool.self, forKey: .forgetsSecondPane)) ?? false,
            divider: try? container.decode(Divider.self, forKey: .divider),
            includeHidden: try? container.decode(Bool.self, forKey: .includeHidden),
            left: try? container.decode(PaneKeeps.self, forKey: .left),
            right: try? container.decode(PaneKeeps.self, forKey: .right),
            pane: try? container.decode(PaneKeeps.self, forKey: .pane))
    }

    /// Keeps nothing at all.
    public var isEmpty: Bool {
        panes == nil && divider == nil && includeHidden == nil && left == nil && right == nil && pane == nil
    }

    /// The panes it gives settings to, each with what it keeps of it: by place with one or two panes kept, the
    /// active one otherwise. `active` is the tab's active pane once the panes are as the tab view keeps them.
    public func paneKeeps(active: Int) -> [(index: Int, keeps: PaneKeeps)] {
        switch panes {
        case 2:
            [(0, left), (1, right)].compactMap { pair -> (index: Int, keeps: PaneKeeps)? in
                pair.1.map { (index: pair.0, keeps: $0) }
            }
        case 1: pane.map { [(index: 0, keeps: $0)] } ?? []
        default: pane.map { [(index: active, keeps: $0)] } ?? []
        }
    }

    /// Every folder it opens, in order of the panes.
    public var folders: [String] {
        [left, right, pane].compactMap { $0?.folder }
    }
}

extension TabViewKeeps.Divider: Codable {
    private enum CodingKeys: String, CodingKey { case even, share, leftWidth }

    /// Written as one key: `{"even": true}`, `{"share": 0.62}` or `{"leftWidth": 420}`.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let share = try? container.decode(Double.self, forKey: .share) {
            self = .share(share)
        } else if let width = try? container.decode(Double.self, forKey: .leftWidth) {
            self = .leftWidth(width)
        } else if (try? container.decode(Bool.self, forKey: .even)) == true {
            self = .even
        } else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "No divider"))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .even: try container.encode(true, forKey: .even)
        case .share(let share): try container.encode(share, forKey: .share)
        case .leftWidth(let width): try container.encode(width, forKey: .leftWidth)
        }
    }
}

/// A tab's settings saved by name, to be applied to a tab.
public struct TabView: Codable, Equatable, Sendable, NamedSavedView {
    /// Kept while it is renamed and moved in the list, and when it is saved over; window views name it by it.
    public var id: String
    public var name: String
    public var keeps: TabViewKeeps

    public init(id: String, name: String, keeps: TabViewKeeps) {
        self.id = id
        self.name = name
        self.keeps = keeps
    }
}

// MARK: Applying

/// One pane as a tab view sees it: the folder it shows and the settings it carries from folder to folder, every one of
/// them set (the view the Viewer closes to too, where its view is the Viewer), its Viewer view following the other
/// pane, if it does, and how a Viewer view in it starts.
public struct PaneState: Equatable, Sendable {
    public var folder: String?
    public var settings: FolderViewKeeps
    /// Its Viewer view following the other pane's selection.
    public var viewer: PaneViewer?
    /// It shows its folder in the Viewer view as a passing look, as Open in Viewer does.
    public var viewerInPlace: Bool
    /// The pane's own Follow and Read or Edit, which a viewer opened in it starts with.
    public var viewerDefaults: PaneViewer
    /// How the pane shows search results now.
    public var searchResults: SearchResultsKeeps
    /// Its filter bar now, shown or hidden, and what is chosen in it.
    public var filters: PaneFilters
    /// The viewer's picture tools in it now.
    public var pictureTools: PictureToolsShown
    /// How its viewer shows RAW files now.
    public var rawFiles: RawFilesOptions

    public init(
        folder: String?, settings: FolderViewKeeps, viewer: PaneViewer? = nil, viewerInPlace: Bool = false,
        viewerDefaults: PaneViewer = PaneViewer(), searchResults: SearchResultsKeeps = .defaults,
        filters: PaneFilters = PaneFilters(), pictureTools: PictureToolsShown = PictureToolsShown(),
        rawFiles: RawFilesOptions = RawFilesOptions()
    ) {
        self.folder = folder
        self.settings = settings
        self.viewer = viewer
        self.viewerInPlace = viewerInPlace && viewer == nil
        self.viewerDefaults = viewerDefaults
        self.searchResults = searchResults
        self.filters = filters
        self.pictureTools = pictureTools
        self.rawFiles = rawFiles
    }
}

/// A tab as a tab view sees it: its panes, which is active, how the room is shared, hidden files, and the pane Two
/// Panes (⌘\) would bring back.
public struct TabState: Equatable, Sendable {
    /// One or two.
    public var panes: [PaneState]
    public var active: Int
    /// The left pane's share, while there are two.
    public var split: Double
    public var includeHidden: Bool
    /// The pane closed in this tab, which ⌘\ opens again where it was.
    public var closedPane: PaneState?

    public init(
        panes: [PaneState], active: Int = 0, split: Double = PaneSplit.even, includeHidden: Bool = false,
        closedPane: PaneState? = nil
    ) {
        self.panes = panes
        self.active = active
        self.split = split
        self.includeHidden = includeHidden
        self.closedPane = closedPane
    }
}

/// A tab view applied to a tab: the tab as it is after, and what the window has to do to show it.
public struct TabViewApplied: Equatable, Sendable {
    /// What happened to the second pane.
    public enum SecondPane: Equatable, Sendable {
        /// Opened as ⌘\ opens it: where it was last closed in the tab (`reopened`), or as a copy of the active pane.
        case opened(reopened: Bool)
        /// The pane at this place (before) closed, as ⌘\ closes it: the one not active, or a viewer that is; it is the
        /// tab's closed pane now.
        case closed(Int)
    }

    public var tab: TabState
    public var secondPane: SecondPane?
    /// The panes (after) the tab view gave settings to.
    public var panesGiven: [Int]
    /// The panes (after) whose folder the tab view changed: each goes there, and Back comes back.
    public var panesMoved: [Int]
    /// The panes (after) that open the viewer, with how it starts.
    public var viewers: [Int: PaneViewer] = [:]
    /// Of those, the ones whose viewer shows the file selected in their own list, in place of it, rather than
    /// following the other pane's list beside it.
    public var viewersInPlace: Set<Int> = []
    /// The panes (after) whose viewer closes: the tab view keeps a view of a folder for them and no viewer.
    public var viewersClosed: [Int] = []
}

/// The rules of the tab views: applying one, and its folders that are gone.
public enum TabViews {
    /// The commands that apply the first tab views in the list (Tab View 1 to 5), in order.
    public static let slotCommands: [ShortcutCommandID] = [
        .applyTabView1, .applyTabView2, .applyTabView3, .applyTabView4, .applyTabView5,
    ]

    /// Which tab view in the list a command applies, from 0; nil for any other command.
    public static func slot(of command: ShortcutCommandID) -> Int? {
        slotCommands.firstIndex(of: command)
    }

    /// The tab with `keeps` applied: in order, the panes, the divider, hidden files, each pane's settings and folder,
    /// and its viewer. The active pane stays the active pane. `columnWidth` is the room the two panes share,
    /// which a divider kept as a width is measured against.
    public static func applying(_ keeps: TabViewKeeps, to tab: TabState, columnWidth: Double) -> TabViewApplied {
        var tab = tab
        tab.active = min(max(0, tab.active), tab.panes.count - 1)
        var secondPane: TabViewApplied.SecondPane?
        if keeps.panes == 2, tab.panes.count == 1 {
            if let closed = tab.closedPane {
                tab.panes.append(closed)
                secondPane = .opened(reopened: true)
            } else {
                tab.panes.append(tab.panes[tab.active])
                secondPane = .opened(reopened: false)
            }
            tab.closedPane = nil
        } else if keeps.panes == 1, tab.panes.count == 2 {
            // The pane that isn't active closes, as Two Panes closes it. A Viewer view that followed it is a pane of
            // its own folder, left alone.
            let closing = tab.active == 0 ? 1 : 0
            if tab.panes[tab.active].viewer != nil {
                tab.panes[tab.active].viewer = nil
                tab.panes[tab.active].viewerInPlace = true
            }
            tab.closedPane = tab.panes.remove(at: closing)
            tab.active = 0
            secondPane = .closed(closing)
        }
        if keeps.forgetsSecondPane == true {
            // Nothing of the second pane is kept: where the divider was goes with it.
            tab.closedPane = nil
            tab.split = PaneSplit.even
        }
        if tab.panes.count == 2, let divider = keeps.divider {
            tab.split = share(divider, columnWidth: columnWidth)
        }
        if let hidden = keeps.includeHidden { tab.includeHidden = hidden }
        var given: [Int] = []
        var moved: [Int] = []
        var viewers: [Int: PaneViewer] = [:]
        var viewersClosed: [Int] = []
        for (index, paneKeeps) in keeps.paneKeeps(active: tab.active) where tab.panes.indices.contains(index) {
            given.append(index)
            if let follows = paneKeeps.viewerFollows { tab.panes[index].viewerDefaults.follows = follows }
            if let editing = paneKeeps.viewerEditing { tab.panes[index].viewerDefaults.editing = editing }
            if paneKeeps.opensViewer == true {
                // The viewer opens over the pane's own list, starting as the pane's Follow and Read or Edit now say;
                // where it shows is settled below, once every pane's is known. The list behind it takes the rest.
                viewers[index] = tab.panes[index].viewerDefaults
            } else if let view = paneKeeps.view.view, view != .viewer, tab.panes[index].viewer != nil {
                tab.panes[index].viewer = nil
                viewersClosed.append(index)
            }
            if let folder = paneKeeps.folder, tab.panes[index].folder.map({ DiskPath($0) }) != DiskPath(folder) {
                tab.panes[index].folder = folder
                moved.append(index)
            }
            for setting in paneKeeps.view.kept {
                tab.panes[index].settings.take(setting, from: paneKeeps.view)
            }
            if let sizes = paneKeeps.sizes {
                tab.panes[index].settings.sizes = sizes.applied(to: tab.panes[index].settings.sizes)
            }
        }
        // A Viewer view that follows shows what the other pane selects; any other its own pane's selection. One pane
        // follows the other at most: where both would, the one that isn't active does, the active one in place.
        var inPlace: Set<Int> = []
        for (index, viewer) in viewers {
            let other = index == 0 ? 1 : 0
            let otherFollows =
                viewers[other]?.follows == true && tab.panes.indices.contains(other) && other != tab.active
            if viewer.follows && tab.panes.indices.contains(other) && !(otherFollows && index == tab.active) {
                tab.panes[index].viewer = viewer
                tab.panes[index].viewerInPlace = false
                if viewers[other] == nil, tab.panes[other].viewer != nil {
                    tab.panes[other].viewer = nil
                    tab.panes[other].viewerInPlace = true
                }
            } else {
                tab.panes[index].viewer = nil
                tab.panes[index].viewerInPlace = true
                inPlace.insert(index)
            }
        }
        return TabViewApplied(
            tab: tab, secondPane: secondPane, panesGiven: given, panesMoved: moved,
            viewers: viewers, viewersInPlace: inPlace, viewersClosed: viewersClosed)
    }

    /// The left pane's share a divider gives in a column `columnWidth` wide.
    public static func share(_ divider: TabViewKeeps.Divider, columnWidth: Double) -> Double {
        switch divider {
        case .even: PaneSplit.even
        case .share(let share): PaneSplit.clamp(share)
        case .leftWidth(let width): PaneSplit.share(leftWidth: width, columnWidth: columnWidth)
        }
    }

    /// The tab view with each of its folders in `gone` replaced as `nearest` says (the nearest folder above that is
    /// there), and how many were. A folder is one by its path's bytes.
    public static func replacingGoneFolders(
        _ keeps: TabViewKeeps, gone: Set<DiskPath>, nearest: (String) -> String
    ) -> (keeps: TabViewKeeps, replaced: Int) {
        guard !gone.isEmpty else { return (keeps, 0) }
        var result = keeps
        var replaced = 0
        func fix(_ pane: inout PaneKeeps?) {
            guard let folder = pane?.folder, gone.contains(DiskPath(folder)) else { return }
            pane?.folder = nearest(folder)
            replaced += 1
        }
        fix(&result.left)
        fix(&result.right)
        fix(&result.pane)
        return (result, replaced)
    }

    // MARK: Reading

    /// Tab views from a file, kept as far as they make sense: one with no id, an id or a name another has, no name, or
    /// nothing kept is left out; past `SavedViewNames.limit` the rest are.
    public static func sanitize(_ value: JSONNode?) -> [TabView] {
        guard let candidates = value?.array else { return [] }
        var views: [TabView] = []
        for candidate in candidates {
            guard let record = candidate.object, let id = record["id"]?.string, !id.isEmpty,
                SavedViewNames.index(id: id, in: views) == nil
            else { continue }
            let name = SavedViewNames.clean(record["name"]?.string ?? "")
            guard !name.isEmpty, SavedViewNames.index(named: name, in: views) == nil,
                let keeps = try? record["keeps"]?.decode(TabViewKeeps.self), !keeps.isEmpty
            else { continue }
            views.append(TabView(id: id, name: name, keeps: keeps))
            if views.count == SavedViewNames.limit { break }
        }
        return views
    }
}
