import FTFoundation
import Foundation

/// A tab as the window opens it: where it starts and how it shows its folder (`StartupTab`).
public struct StartupTab: Equatable, Sendable {
    public var path: String
    public var rootPath: String
    public var favoritePath: String?
    public var viewMode: ExplorerViewMode
    public var searchViewMode: ExplorerViewMode
    public var sortBy: SortByPreference
    public var sortDirection: SortDirectionPreference
    public var includeHidden: Bool
    public var foldersFirst: Bool
    public var favoritesExpanded: Bool
    public var locationsExpanded: Bool
    /// The tab's second pane, its active pane and where the divider sits, while it shows two.
    public var secondPane: OpenPanePreference? = nil
    public var activePane: Int? = nil
    public var paneSplit: Double? = nil
    /// The sizes its pane shows its views at; nil to start from the app's.
    public var viewSizes: PaneViewSizes? = nil
    /// How typing filters its pane's folders, for a pane that comes back; nil for a new one, which starts with the
    /// mode chosen last.
    public var filterMode: NameMatchMode? = nil
    /// What its pane groups folders by, and search results by.
    public var groupBy: GroupByPreference = .none
    public var searchGroupBy: GroupByPreference = .none
    public var groupReversed = false
    public var searchGroupReversed = false
    /// The file its first pane shows in place of its folder.
    public var viewer: ViewerPreference? = nil
    /// Its first pane's filter bar and what is chosen in it.
    public var filters: PaneFilters? = nil
    /// Its tree's top was set by Use as Tree Root.
    public var treeRootFixed = false
    /// The folders pinned in its tree.
    public var treePins: [String] = []

    /// The tab as it is saved between launches.
    public var openTab: OpenTabPreference {
        OpenTabPreference(
            path: path.isEmpty ? nil : path, treeRootPath: rootPath.isEmpty ? nil : rootPath,
            favoritePath: favoritePath, viewMode: viewMode, searchViewMode: searchViewMode, sortBy: sortBy,
            sortDirection: sortDirection, includeHidden: includeHidden, foldersFirst: foldersFirst,
            favoritesExpanded: favoritesExpanded, locationsExpanded: locationsExpanded, secondPane: secondPane,
            activePane: activePane, paneSplit: paneSplit, viewSizes: viewSizes, filterMode: filterMode,
            groupBy: groupBy, searchGroupBy: searchGroupBy, groupReversed: groupReversed,
            searchGroupReversed: searchGroupReversed, viewer: viewer, filters: filters, treeRootFixed: treeRootFixed,
            treePins: treePins)
    }
}

public enum StartupTabs {
    /// Whether `path` is `rootPath` or inside it, compared byte for byte; everything is inside `/`.
    static func isPathWithinRoot(_ path: String, _ rootPath: String) -> Bool {
        if rootPath == "/" { return true }
        return path.utf16.elementsEqual(rootPath.utf16) || path.utf16.starts(with: (rootPath + "/").utf16)
    }

    static func persistedRoot(_ persistedRootPath: String?, homePath: String, startupPath: String) -> String {
        let volumeRoot = ExplorerTabs.volumeRootPath(startupPath)
        // The startup disk's tree holds its own folders only: a folder on another disk is shown from that disk's top.
        if let persistedRootPath, persistedRootPath == homePath || (persistedRootPath == "/" && volumeRoot == "/") {
            return persistedRootPath
        }
        // A folder the tree was rooted at by hand is kept while the startup folder is inside it.
        if let persistedRootPath, !persistedRootPath.isEmpty, persistedRootPath != "/",
            isPathWithinRoot(startupPath, persistedRootPath)
        {
            return persistedRootPath
        }
        return isPathWithinRoot(startupPath, homePath) ? homePath : volumeRoot
    }

    /// A saved tab in its folder, with the tree rooted where it was when the folder is still inside it.
    public static func startupTab(_ tab: OpenTabPreference, homePath: String) -> StartupTab {
        var start = firstPane(tab, homePath: homePath)
        start.secondPane = tab.secondPane
        start.activePane = tab.activePane
        start.paneSplit = tab.paneSplit
        start.viewSizes = tab.viewSizes
        start.filterMode = tab.filterMode
        start.groupBy = tab.groupBy ?? .none
        start.searchGroupBy = tab.searchGroupBy ?? .none
        start.groupReversed = tab.groupReversed == true
        start.searchGroupReversed = tab.searchGroupReversed == true
        start.viewer = tab.viewer
        start.filters = tab.filters
        start.treePins = tab.treePins ?? []
        // A top fixed by hand stays fixed where the tab starts in it.
        start.treeRootFixed =
            tab.treeRootFixed == true && tab.treeRootPath.map { DiskPath($0) == DiskPath(start.rootPath) } == true
        return start
    }

    private static func firstPane(_ tab: OpenTabPreference, homePath: String) -> StartupTab {
        guard let path = tab.path, !path.isEmpty else {
            return StartupTab(
                path: homePath, rootPath: homePath, favoritePath: nil, viewMode: tab.viewMode,
                searchViewMode: tab.searchViewMode, sortBy: tab.sortBy, sortDirection: tab.sortDirection,
                includeHidden: tab.includeHidden, foldersFirst: tab.foldersFirst,
                favoritesExpanded: tab.favoritesExpanded, locationsExpanded: tab.locationsExpanded)
        }
        return StartupTab(
            path: path, rootPath: persistedRoot(tab.treeRootPath, homePath: homePath, startupPath: path),
            favoritePath: tab.favoritePath.map(DiskPath.init) == DiskPath(path) ? path : nil, viewMode: tab.viewMode,
            searchViewMode: tab.searchViewMode, sortBy: tab.sortBy, sortDirection: tab.sortDirection,
            includeHidden: tab.includeHidden, foldersFirst: tab.foldersFirst,
            favoritesExpanded: tab.favoritesExpanded, locationsExpanded: tab.locationsExpanded)
    }

    /// The tabs that wait unread behind the one in front, as they open: one whose folder is gone is left out (nil).
    /// One with two panes whose first pane's folder is gone, and whose second pane's is there, stays, with that pane
    /// alone. `keeps` says of each folder whether a tab may wait on it, all of them asked at once.
    public static func waitingTabs(_ tabs: [StartupTab], homePath: String, keeps: ([String]) -> [Bool]) -> [StartupTab?]
    {
        var paths: [String] = []
        var asked: [(first: Int, second: Int?)] = []
        for tab in tabs {
            let first = paths.count
            paths.append(tab.path)
            guard let second = tab.secondPane?.path, !second.isEmpty else {
                asked.append((first, nil))
                continue
            }
            asked.append((first, paths.count))
            paths.append(second)
        }
        let kept = keeps(paths)
        return zip(tabs, asked).map { tab, index in
            if kept[index.first] { return tab }
            guard let second = index.second, kept[second] else { return nil }
            return onSecondPane(tab, homePath: homePath)
        }
    }

    /// A tab of two panes with its second pane alone: that pane's folder, shown as the pane showed it.
    static func onSecondPane(_ tab: StartupTab, homePath: String) -> StartupTab? {
        guard let second = tab.secondPane, let path = second.path, !path.isEmpty else { return nil }
        return StartupTab(
            path: path, rootPath: persistedRoot(tab.rootPath, homePath: homePath, startupPath: path),
            favoritePath: nil, viewMode: second.viewMode, searchViewMode: second.searchViewMode,
            sortBy: second.sortBy, sortDirection: second.sortDirection, includeHidden: second.includeHidden,
            foldersFirst: second.foldersFirst, favoritesExpanded: tab.favoritesExpanded,
            locationsExpanded: tab.locationsExpanded, viewSizes: second.viewSizes, filterMode: second.filterMode,
            groupBy: second.groupBy ?? .none, searchGroupBy: second.searchGroupBy ?? .none,
            groupReversed: second.groupReversed == true, searchGroupReversed: second.searchGroupReversed == true,
            filters: second.filters)
    }

    /// A tab saved on a favorite removed since opens as the folder it is, so a row is selected and the tree follows it.
    /// A favorite is the tab's by its path's bytes.
    public static func withoutRemovedFavorite(_ tab: StartupTab, _ preferences: AppPreferences) -> StartupTab {
        guard preferences.favoritesInitialized, let favorite = tab.favoritePath,
            !Favorites.contains(preferences.favorites, path: favorite)
        else { return tab }
        var plain = tab
        plain.favoritePath = nil
        return plain
    }

    /// "Reopen the last folder and tabs" brings back the tabs that were open; without it the
    /// window opens one tab at home. A window opened while the app runs (`restoreTabs`) always opens the tabs it was
    /// given. A folder the app was launched with is shown in a tab of its own, unless a restored tab already has it.
    public static func resolve(
        _ preferences: AppPreferences, homePath: String, startupFolderPath: String?, restoreTabs: Bool
    ) -> (tabs: [StartupTab], activeIndex: Int) {
        // A tab with none to copy: the app's, search results' view and groups as set last in any pane.
        func tab(_ path: String, root: String, favorite: String?) -> StartupTab {
            var start = StartupTab(
                path: path, rootPath: root, favoritePath: favorite, viewMode: preferences.viewMode,
                searchViewMode: preferences.searchViewMode, sortBy: preferences.sortBy,
                sortDirection: preferences.sortDirection, includeHidden: preferences.includeHidden,
                foldersFirst: preferences.foldersFirst, favoritesExpanded: preferences.favoritesExpanded,
                locationsExpanded: preferences.locationsExpanded)
            start.searchGroupBy = preferences.searchGroupBy
            start.searchGroupReversed = preferences.searchGroupReversed
            return start
        }
        if !(preferences.restoreSessionOnStartup || restoreTabs) || preferences.openTabs.isEmpty {
            if let startupFolderPath, !startupFolderPath.isEmpty {
                // Launch targets from the system always win.
                return (
                    [
                        tab(
                            startupFolderPath,
                            root: persistedRoot(nil, homePath: homePath, startupPath: startupFolderPath), favorite: nil)
                    ],
                    0
                )
            }
            guard preferences.restoreSessionOnStartup, let last = preferences.lastVisitedPath, !last.isEmpty else {
                return ([tab(homePath, root: homePath, favorite: nil)], 0)
            }
            let root = persistedRoot(preferences.treeRootPath, homePath: homePath, startupPath: last)
            let onFavorite = preferences.lastVisitedFavoritePath.map(DiskPath.init) == DiskPath(last)
            return ([tab(last, root: root, favorite: onFavorite ? last : nil)], 0)
        }
        var tabs = preferences.openTabs.map { startupTab($0, homePath: homePath) }
        var activeIndex = min(preferences.activeTabIndex, tabs.count - 1)
        if let startupFolderPath, !startupFolderPath.isEmpty {
            if let existing = tabs.firstIndex(where: { DiskPath($0.path) == DiskPath(startupFolderPath) }) {
                activeIndex = existing
            } else {
                tabs.append(
                    tab(
                        startupFolderPath, root: persistedRoot(nil, homePath: homePath, startupPath: startupFolderPath),
                        favorite: nil))
                activeIndex = tabs.count - 1
            }
        }
        return (tabs, max(0, activeIndex))
    }
}
