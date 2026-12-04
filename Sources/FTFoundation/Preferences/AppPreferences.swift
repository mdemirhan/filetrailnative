import Foundation

/// The durable shape written to `app-state.json`. A saved value the loader does not recognize falls back to
/// its default.
public struct AppPreferences: Codable, Equatable, Sendable {
    public var theme: ThemePreference
    /// `system` to follow the accent of System Settings, or a `#rrggbb` color.
    public var accent: String
    public var viewMode: ExplorerViewMode
    /// The view search results are shown in, for the tab on screen; List to begin with.
    public var searchViewMode: ExplorerViewMode
    public var sortBy: SortByPreference
    public var sortDirection: SortDirectionPreference
    public var foldersFirst: Bool
    /// The folder tree's Expand Folders with a Single Click (View ▸ Folder Tree, the tree's options bar).
    public var singleClickExpandTreeItems: Bool
    /// How the folder tree behaves: its other options.
    public var folderTree: FolderTreeOptions
    public var detailColumns: DetailColumnVisibility
    public var detailColumnOrder: [OptionalDetailColumnKey]
    public var detailColumnWidths: DetailColumnWidths
    public var searchColumns: SearchColumnVisibility
    public var searchColumnOrder: [OptionalSearchColumnKey]
    public var searchColumnWidths: SearchColumnWidths
    /// The Compact List's column width.
    public var compactListWidth: Int
    /// The Icons view's icon size.
    public var iconSize: Int
    /// The Previews view's sizes, Grid's (a place's side) and Rows' (a row's height). Saved as
    /// previewPointSizes: 2.1.1 retired previewSizes, an earlier meaning, and would drop the new sizes at its next
    /// write.
    public var previewPointSizes: PreviewSizes
    /// Each preview view's captions.
    public var previewLooks: PreviewLooks
    /// The same for search results, which have sizes of their own.
    public var searchCompactListWidth: Int
    public var searchIconSize: Int
    public var searchPreviewSizes: PreviewSizes
    public var searchPreviewLooks: PreviewLooks
    /// How each preview view shows a picture's sidecar files, as set last in any pane: as files at first.
    public var previewSidecars: PreviewSidecars
    /// The same for search results, apart from folders': as files at first.
    public var searchPreviewSidecars: PreviewSidecars
    /// The Viewer view's own background behind pictures and how its strip shows sidecar files, as set last in any
    /// pane: the window's background and the files at first.
    public var viewerBackground: PictureBackground
    public var viewerSidecars: SidecarMode
    public var notificationsEnabled: Bool
    /// Items that were copied or cut flash and keep a mark, in the folder tree and the file list.
    public var markClipboardItems: Bool
    /// The kinds of file whose previews the Icons view doesn't show, each file showing its kind's icon instead
    /// (Settings → Previews); none at first, as in Finder.
    public var iconPreviewKindsOff: [PreviewKind]
    /// Preview Grid and Preview Rows show each picture's format at its top left ("RAW", "JPG") where the folder has
    /// pictures of more than one format (Settings → Previews); off at first, as the name already says it.
    public var previewFormatBadges: Bool
    /// With the Info panel open, the one folder selected in the home folder is measured by itself.
    public var autoCalculateFolderSizes: Bool
    /// The room left on the disk in every folder's status bar; off, only at a disk's top folder and for a disk
    /// selected (Settings → General).
    public var showAvailableSpace: Bool
    /// The folder tree on the left (View > Hide Folder Tree).
    public var folderTreeOpen: Bool
    public var propertiesOpen: Bool
    /// The Info panel is a window of its own beside the app's windows rather than a column of each: ⌘I shows it there.
    public var infoPanelPoppedOut: Bool
    /// Whether that window is shown.
    public var infoPanelPopOutShown: Bool
    /// The Info panel's sections that are folded, for every window and item, kept from one launch to the next.
    public var infoFoldedSections: [InfoSection.ID]
    public var topToolbarItems: [ToolbarItemID]
    @NullEncoded public var terminalApp: ApplicationSelection?
    public var defaultTextEditor: ApplicationSelection
    public var openWithApplications: [OpenWithApplication]
    public var diskImageOpensIn: DiskImageOpensIn
    /// What Return does in Icons, List and Compact List, and in Previews; what a double-click on a file does in each
    /// (Settings → Files → Opening Files, the app's, not each pane's: the owner, 2026-11-30).
    public var returnKeyAction: ReturnKeyAction
    public var previewsReturnKeyAction: ReturnKeyAction
    public var doubleClickAction: DoubleClickAction
    public var previewsDoubleClickAction: DoubleClickAction
    /// The keyboard shortcuts that differ from their defaults, by command.
    public var shortcutOverrides: ShortcutOverrides
    /// The tag chosen for each tag key in Settings → Shortcuts → Tags, by its command, where it is not the slot's
    /// default. A slot not chosen puts on its default color's tag (`TagKeys.defaultColors`); `tagKeysInUse` is what the
    /// keys put on.
    public var tagKeys: TagKeyTags
    /// The tag keys set to None in Settings, by command: they put nothing on, their default never coming back.
    public var tagKeysCleared: [String]
    /// After a tag key, the next item shown is selected, or the next file shown in a viewer; off at first.
    public var selectNextAfterTagKey: Bool
    public var openItemLimit: Int
    public var includeHidden: Bool
    public var searchPatternMode: SearchPatternModePreference
    public var searchMatchScope: SearchMatchScopePreference
    public var searchRecursive: Bool
    public var searchSkipGitFolders: Bool
    public var searchResultsSortBy: SearchResultsSortByPreference
    public var searchResultsSortDirection: SortDirectionPreference
    /// What search results are grouped by, and whether the groups are reversed, as set last in any pane: with
    /// `searchViewMode`, what a pane with none to copy starts from.
    public var searchGroupBy: GroupByPreference
    public var searchGroupReversed: Bool
    public var treeWidth: Int
    public var inspectorWidth: Int
    /// Start where the last session ended: its folder, and its tabs.
    public var restoreSessionOnStartup: Bool
    /// The tabs that were open, in order, and which one was on screen.
    public var openTabs: [OpenTabPreference]
    public var activeTabIndex: Int
    @NullEncodedPath public var treeRootPath: String?
    @NullEncodedPath public var lastVisitedPath: String?
    @NullEncodedPath public var lastVisitedFavoritePath: String?
    public var favorites: [FavoritePreference]
    public var favoritesPlacement: FavoritesPlacement
    public var favoritesExpanded: Bool
    /// The sidebar's Locations (the disks), shown or folded.
    public var locationsExpanded: Bool
    public var favoritesInitialized: Bool
    /// The Rename sheet for several items: its settings as last used, and the ones saved by name.
    public var batchRenameSettings: BatchRenameSettings
    public var batchRenamePresets: [BatchRenamePreset]
    /// How typing in the file list, or over search results, finds names: letters in order, or the text as a run.
    public var listFilterMatch: NameMatchMode
    /// How typing in the folder tree finds names, as chosen last in any tree: a new tab's tree starts with it.
    public var treeFilterMatch: NameMatchMode
    /// The Convert Images sheet as last used.
    public var convertImagesSettings: ConvertImagesSettings
    /// The text viewer's own look: its appearance, themes, font size, wrapping and line numbers.
    public var textViewerSettings: TextViewerSettings
    /// Tabs' settings saved by name (Layout ▸ Tab Views), in the order the menu lists them.
    public var tabViews: [TabView]
    /// Windows made of tab views, saved by name (Layout ▸ Window Views), in the order the menu lists them.
    public var windowViews: [WindowView]
    /// The tab view New Tab and New Window open with; nil for none, and a new tab has one pane as before.
    @NullEncoded public var newTabViewID: String?
    /// Settings → General ▸ Use more memory, disk and processor for speed: how far the viewer and the Previews view read
    /// ahead and what their caches keep, in memory and on disk.
    public var memoryForSpeed: MemoryForSpeed

    /// What a new install starts with, given the theme it starts in.
    public static func defaults(theme: ThemePreference = .auto) -> AppPreferences {
        AppPreferences(
            theme: theme, accent: AppPreferenceLimits.defaultAccent, viewMode: .icons,
            searchViewMode: .details, sortBy: .name, sortDirection: .asc, foldersFirst: true,
            singleClickExpandTreeItems: false, folderTree: .defaults, detailColumns: .defaults,
            detailColumnOrder: AppPreferenceLimits.defaultDetailColumnOrder, detailColumnWidths: .defaults,
            searchColumns: .defaults, searchColumnOrder: AppPreferenceLimits.defaultSearchColumnOrder,
            searchColumnWidths: .defaults, compactListWidth: AppPreferenceLimits.compactListWidthDefault,
            iconSize: AppPreferenceLimits.iconSizeDefault,
            previewPointSizes: .defaults, previewLooks: .defaults,
            searchCompactListWidth: AppPreferenceLimits.compactListWidthDefault,
            searchIconSize: AppPreferenceLimits.iconSizeDefault, searchPreviewSizes: .defaults,
            searchPreviewLooks: .defaults,
            previewSidecars: .defaults,
            searchPreviewSidecars: .defaults,
            viewerBackground: .window, viewerSidecars: .files,
            notificationsEnabled: true,
            markClipboardItems: true, iconPreviewKindsOff: [], previewFormatBadges: false,
            autoCalculateFolderSizes: true, showAvailableSpace: false, folderTreeOpen: true, propertiesOpen: false,
            infoPanelPoppedOut: false, infoPanelPopOutShown: false, infoFoldedSections: [.more],
            topToolbarItems: ToolbarItems.defaultTopItems, terminalApp: nil,
            defaultTextEditor: AppPreferenceLimits.defaultTextEditor, openWithApplications: [],
            diskImageOpensIn: .window, returnKeyAction: .rename, previewsReturnKeyAction: .rename,
            doubleClickAction: .open, previewsDoubleClickAction: .viewer, shortcutOverrides: [:],
            tagKeys: [:], tagKeysCleared: [], selectNextAfterTagKey: false,
            openItemLimit: 5, includeHidden: false, searchPatternMode: .text, searchMatchScope: .name,
            searchRecursive: true, searchSkipGitFolders: true,
            searchResultsSortBy: .path, searchResultsSortDirection: .asc, searchGroupBy: .none,
            searchGroupReversed: false, treeWidth: 280, inspectorWidth: 320,
            restoreSessionOnStartup: true, openTabs: [], activeTabIndex: 0, treeRootPath: nil, lastVisitedPath: nil,
            lastVisitedFavoritePath: nil, favorites: [], favoritesPlacement: .integrated, favoritesExpanded: true,
            locationsExpanded: true, favoritesInitialized: false,
            batchRenameSettings: .defaults, batchRenamePresets: [], listFilterMatch: .fuzzy,
            treeFilterMatch: .fuzzy, convertImagesSettings: .defaults, textViewerSettings: .defaults, tabViews: [],
            windowViews: [],
            newTabViewID: nil, memoryForSpeed: .standard)
    }

    /// The tag each tag key puts on: chosen, set to None, or its default, named by `colorNames` as macOS names it.
    public func tagKeysInUse(colorNames: TagColorNames) -> TagKeyTags {
        TagKeys.inUse(chosen: tagKeys, cleared: tagKeysCleared, colorNames: colorNames)
    }
}

extension AppPreferences {
    /// What Return does in views of `views`.
    public func returnKeyAction(in views: OpeningViews) -> ReturnKeyAction {
        views == .previews ? previewsReturnKeyAction : returnKeyAction
    }

    /// What a double-click on a file does in views of `views`.
    public func doubleClickAction(in views: OpeningViews) -> DoubleClickAction {
        views == .previews ? previewsDoubleClickAction : doubleClickAction
    }

    /// Return renames in every view, in some of them (which), or in none.
    public var viewsWhereReturnRenames: [OpeningViews] {
        OpeningViews.allCases.filter { returnKeyAction(in: $0) == .rename }
    }

    /// What Help and Settings → Shortcuts show for Rename, which no one view is on screen for: Return while it renames
    /// in any view.
    public var returnKeyActionForHelp: ReturnKeyAction {
        viewsWhereReturnRenames.isEmpty ? .viewer : .rename
    }
}

extension WindowSession {
    /// The keys each window keeps of its own, in the order the file writes them.
    public static let keys: [PreferenceKey] = [
        .openTabs, .activeTabIndex, .treeRootPath, .lastVisitedPath, .lastVisitedFavoritePath, .viewMode,
        .searchViewMode, .sortBy, .sortDirection, .searchResultsSortBy, .searchResultsSortDirection, .includeHidden,
        .foldersFirst, .favoritesExpanded, .locationsExpanded, .folderTreeOpen, .propertiesOpen,
        .treeWidth, .inspectorWidth,
    ]

    static let keySet = Set(keys)

    /// The keys a session is read with: its own, and the List's column widths, which a window kept before each pane
    /// had its own. A pane saved without them takes its window's, as it showed them.
    public static let readKeys: [PreferenceKey] = keys + [.detailColumnWidths, .searchColumnWidths]
}

/// What belongs to one explorer window rather than to the app: its tabs and where they are, how its front tab shows its
/// folder, and which of its panels are open and how wide. Each window keeps its own; the app's preferences hold the
/// values last set in any window, which a window opened without one of its own starts from.
public struct WindowSession: Codable, Equatable, Sendable {
    public var openTabs: [OpenTabPreference]
    public var activeTabIndex: Int
    @NullEncodedPath public var treeRootPath: String?
    @NullEncodedPath public var lastVisitedPath: String?
    @NullEncodedPath public var lastVisitedFavoritePath: String?
    public var viewMode: ExplorerViewMode
    public var searchViewMode: ExplorerViewMode
    public var sortBy: SortByPreference
    public var sortDirection: SortDirectionPreference
    public var searchResultsSortBy: SearchResultsSortByPreference
    public var searchResultsSortDirection: SortDirectionPreference
    public var includeHidden: Bool
    public var foldersFirst: Bool
    public var favoritesExpanded: Bool
    public var locationsExpanded: Bool
    public var folderTreeOpen: Bool
    public var propertiesOpen: Bool
    public var treeWidth: Int
    public var inspectorWidth: Int

    /// The whole session of whole preferences.
    public init(_ preferences: AppPreferences) {
        openTabs = preferences.openTabs
        activeTabIndex = preferences.activeTabIndex
        treeRootPath = preferences.treeRootPath
        lastVisitedPath = preferences.lastVisitedPath
        lastVisitedFavoritePath = preferences.lastVisitedFavoritePath
        viewMode = preferences.viewMode
        searchViewMode = preferences.searchViewMode
        sortBy = preferences.sortBy
        sortDirection = preferences.sortDirection
        searchResultsSortBy = preferences.searchResultsSortBy
        searchResultsSortDirection = preferences.searchResultsSortDirection
        includeHidden = preferences.includeHidden
        foldersFirst = preferences.foldersFirst
        favoritesExpanded = preferences.favoritesExpanded
        locationsExpanded = preferences.locationsExpanded
        folderTreeOpen = preferences.folderTreeOpen
        propertiesOpen = preferences.propertiesOpen
        treeWidth = preferences.treeWidth
        inspectorWidth = preferences.inspectorWidth
    }

    /// The preferences as a window with this session sees them: the session's values over `preferences`.
    public func applied(to preferences: AppPreferences) -> AppPreferences {
        var merged = preferences
        merged.openTabs = openTabs
        merged.activeTabIndex = activeTabIndex
        merged.treeRootPath = treeRootPath
        merged.lastVisitedPath = lastVisitedPath
        merged.lastVisitedFavoritePath = lastVisitedFavoritePath
        merged.viewMode = viewMode
        merged.searchViewMode = searchViewMode
        merged.sortBy = sortBy
        merged.sortDirection = sortDirection
        merged.searchResultsSortBy = searchResultsSortBy
        merged.searchResultsSortDirection = searchResultsSortDirection
        merged.includeHidden = includeHidden
        merged.foldersFirst = foldersFirst
        merged.favoritesExpanded = favoritesExpanded
        merged.locationsExpanded = locationsExpanded
        merged.folderTreeOpen = folderTreeOpen
        merged.propertiesOpen = propertiesOpen
        merged.treeWidth = treeWidth
        merged.inspectorWidth = inspectorWidth
        return merged
    }

    /// `frontTabIndex`: which of the window's tabs is in front; an index past its last tab is its last tab.
    public var frontTabIndex: Int {
        min(activeTabIndex, max(0, openTabs.count - 1))
    }
}

extension AppPreferences {
    /// The window session these preferences hold.
    public var windowSession: WindowSession { WindowSession(self) }
}
