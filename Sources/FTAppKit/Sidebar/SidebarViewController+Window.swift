// What the explorer window asks of its sidebar: the state a tab keeps, the folders it opens, and the commands
import AppKit
import FTFileSystem
import FTFoundation

extension SidebarViewController {
    // MARK: What a tab keeps

    var treeRootPath: String { model.rootPath }

    /// The favorite the tab was opened on, if its favorite row is the selection.
    var favoritePath: String? { model.selected?.favoritePath }

    var selectedTreeItemID: String? { model.selected?.rawValue }

    var leftPaneSubview: SidebarSubview { model.subview }

    var favoritesExpanded: Bool { model.favoritesExpanded }

    var locationsExpanded: Bool { model.locationsExpanded }

    /// A tab opens with the sidebar it was saved with: the tree's top, the row selected and the sections open.
    func restore(
        rootPath: String, folder: String, favoritePath: String?, favoritesExpanded: Bool, locationsExpanded: Bool,
        includeHidden: Bool
    ) {
        model.homePath = DiskPath.home.string
        model.includeHidden = includeHidden
        model.currentPath = folder
        let selected: TreeItemID? =
            favoritePath.map { TreeItemID.favorite($0) } ?? (folder.isEmpty ? nil : TreeItemID.filesystem(folder))
        model.restore(
            rootPath: rootPath, selected: selected,
            subview: favoritePath != nil && model.placement == .separate ? .favorites : .tree,
            favoritesExpanded: favoritesExpanded, locationsExpanded: locationsExpanded)
    }

    /// A tab starts with the tree of the tab it came from, and its selected row.
    func restoreView(nodes: TreeNodes, selectedItem: String?, subview: SidebarSubview) {
        model.restoreView(nodes: nodes, selected: selectedItem.flatMap(TreeItemID.init(rawValue:)), subview: subview)
    }

    /// A new tab's first layout has the tree and the separate lists scrolled to these places, with the selected row in
    /// view if `revealsSelection`.
    func startScrolled(tree treeTop: Double, sections sectionsTop: Double, revealsSelection: Bool = false) {
        tree.start(at: treeTop, revealing: revealsSelection ? model.selected : nil)
        sections.start(at: sectionsTop)
    }

    /// The tree and the separate lists scrolled as that tab had them, once their rows are laid out.
    func restoreScroll(tree treeTop: Double, sections sectionsTop: Double) {
        tree.scrollTop = treeTop
        sections.scrollTop = sectionsTop
    }

    // MARK: Opening folders

    /// The window opened a folder. `open` says how it was reached. `path` is the folder's as its pane knows it
    /// (`BrowserPane.folderPath`), which is how the tree's rows spell it: the tree tells its folders apart byte for byte.
    func folderOpened(_ path: String, _ open: SidebarOpen = .other) {
        Task { await model.folderOpened(path, open) }
    }

    /// Another pane of the tab became the active one (`SidebarModel.activePaneChanged`), with where the tree started
    /// while it was last active. Hidden Files is the tab's, so the tree's hidden folders stay as they are.
    func activePaneChanged(to path: String, root: String? = nil) {
        // What clicks in the tree left waiting tidies first (`SidebarModel.activePaneChanged`).
        Task { await model.activePaneChanged(to: path, root: root) }
    }

    /// The window opened a folder it can't read, showing why.
    func folderOpenedWithError(_ path: String, _ open: SidebarOpen) {
        Task { await model.folderOpenedWithError(path, open) }
    }

    /// The folder asked for could not be opened.
    func openFailed() {
        model.openFailed()
    }

    func openDeclined() {
        model.openDeclined()
    }

    /// The window kept its folder after a press on empty space emptied the selection.
    func releaseDeclined() {
        model.releaseDeclined()
    }

    func hiddenFilesChanged(_ include: Bool) {
        model.includeHidden = include
        model.hiddenFilesChanged()
    }

    /// The tab is shown again after being away: its open branches are read again.
    func refreshBranches() {
        Task { await model.refreshBranches() }
    }

    // MARK: Focus

    /// The keyboard goes to the sidebar, on the row selected (in the list last used), else the first.
    @discardableResult
    func focusTree() -> Bool {
        guard let window = view.window else { return false }
        model.clearTypeahead()
        let favoritesVisible =
            !sections.isHidden
            && (model.favoritesExpanded && !model.favoriteRows.isEmpty
                || model.locationsExpanded)
        let subview: SidebarSubview = model.placement == .separate && favoritesVisible ? model.subview : .tree
        let target = outline(for: subview)
        window.makeFirstResponder(target)
        return true
    }

    func isInside(_ responder: NSResponder?) -> Bool {
        (responder as? NSView)?.isDescendant(of: view) == true
    }

    // MARK: Commands

    /// The folder "Use as Tree Root" roots the tree at.
    func rootTreeTarget(
        focusedPane: ExplorerPane?, lastFocusedPane: ExplorerPane?, selectedContentFolder: String?, currentPath: String
    ) -> String? {
        if let menu = model.menuTarget?.path { return menu }
        let active = focusedPane ?? lastFocusedPane
        let selected = active == .tree ? model.selectedTreeTargetPath : selectedContentFolder
        if let selected, !selected.isEmpty { return selected }
        return currentPath.isEmpty ? nil : currentPath
    }

    /// Opens the selected row again (Return).
    @discardableResult
    func openSelection() -> Bool {
        holdTidyForKeys()
        if model.isFiltering { return model.goToFilterSelection() }
        return model.openSelected()
    }

    /// ⌘↓: as Return, but a folded row with a trail goes where the trail goes.
    @discardableResult
    func openSelectedItem() -> Bool {
        holdTidyForKeys()
        if model.isFiltering { return model.goToFilterSelection() }
        return model.openSelectedItem()
    }

    /// File ▸ Open, ⌘O and the toolbar's Open.
    @discardableResult
    func openSelectedFolder() -> Bool {
        if model.isFiltering {
            holdTidyForKeys()
            return model.goToFilterSelection()
        }
        return model.openSelectedFolder()
    }

    /// ⌘↑ with the sidebar focused: the parent folder's row of the selected folder.
    @discardableResult
    func selectParent() -> Bool {
        // The filtered tree has no parent to go to: the rows above a match are shown with it.
        if model.isFiltering { return true }
        holdTidyForKeys()
        return model.selectParent()
    }

    /// A key's command acting on the tree (Return, ⌘↓, ⌘↑): it waits to tidy as a key pressed in it does.
    private func holdTidyForKeys() {
        if outlineList(for: model.subview) === tree { holdTidy() }
    }

    func rootTree(at path: String) {
        model.rootTree(at: path)
    }

    // MARK: The tree's options

    /// One of the tree's options turned on or off (View ▸ Folder Tree, the options bar): the app's, so every window
    /// takes it.
    func toggleOption(_ option: FolderTreeOption) {
        let before = preferences()
        var next = before
        option.set(!option.isOn(in: before), in: &next)
        // Only the preference the option is: the others are no change for the other tabs.
        updatePreferences { preferences in
            if next.folderTree != before.folderTree { preferences.folderTree = next.folderTree }
            if next.singleClickExpandTreeItems != before.singleClickExpandTreeItems {
                preferences.singleClickExpandTreeItems = next.singleClickExpandTreeItems
            }
            if next.favoritesPlacement != before.favoritesPlacement {
                preferences.favoritesPlacement = next.favoritesPlacement
            }
        }
        applyPreferences()
    }

    /// How the tree was used, which a tab started from this one in this run starts with.
    var treeTidy: TreeTidy { model.keptTidy }

    /// A tab started from another in this run, or shown again: its tree folds as that one's did.
    func restoreTreeState(tidy: TreeTidy) {
        model.restoreTreeState(tidy: tidy)
    }

    /// Folders were renamed or moved: what the tree knows of how each was used goes with them.
    func followMoves(_ moves: [PathMove]) { model.followMoves { ExplorerTabs.followMovedPath($0, moves) } }

    /// Adds `path` to the favorites, or takes it out when it is one; a change that would do nothing is not saved.
    func toggleFavorite(_ path: String) {
        let homePath = model.homePath
        if Favorites.contains(model.favorites, path: path) {
            guard let next = Favorites.removing(path, from: model.favorites) else { return }
            model.favorites = next
            updatePreferences { $0.favorites = next }
        } else {
            guard let next = Favorites.adding(path, to: model.favorites, homePath: homePath) else { return }
            model.favorites = next
            updatePreferences { $0.favorites = next }
        }
        refresh()
    }

    func isFavorite(_ path: String) -> Bool {
        Favorites.contains(model.favorites, path: path)
    }

    /// Change Icon…: the icon picker beside the favorite's row. What is chosen is the favorite's icon in every window.
    func changeIcon(ofFavorite path: String) {
        guard let favorite = model.favorites.first(where: { JSString.equals($0.path, path) }) else { return }
        let name = FavoriteLabel.label(for: path, homePath: model.homePath, startupDiskName: model.startupDiskName())
        let popover = FavoriteIconPopover(name: name, current: favorite.icon) { [weak self] icon in
            self?.setIcon(icon, ofFavorite: path)
        }
        if let place = favoriteRowPlace(path) { popover.show(relativeTo: place.rect, of: place.view) }
        shownIconPopover?(popover)
    }

    /// The favorite at `path` takes `icon`; nothing is saved when it has it already, or is no longer a favorite.
    func setIcon(_ icon: FavoriteIconID, ofFavorite path: String) {
        guard let next = Favorites.changingIcon(of: path, to: icon, in: model.favorites) else { return }
        model.favorites = next
        updatePreferences { $0.favorites = next }
        refresh()
    }

    /// Where the favorite's row is in view, in the list that shows it: the tree, or Favorites in their own section.
    func favoriteRowPlace(_ path: String) -> (rect: NSRect, view: NSView)? {
        for list in [sections, tree] {
            guard let index = list.index(ofItem: .favorite(path)) else { continue }
            let visible = list.outline.visibleRect
            let rect = list.frame(ofRow: index)
            return rect.intersects(visible) ? (rect.intersection(visible), list.outline) : nil
        }
        return nil
    }

    /// `revealFavoriteInTree`: the menu's Reveal in Tree, and taking a favorite out from its own menu.
    func revealFavoriteInTree(_ path: String) {
        model.selectItem(.filesystem(path), replacingFolderOnScreen: true)
    }

    var selectedTreeTargetPath: String? { model.selectedTreeTargetPath }

    /// What kind of row the selection is, for the rules of which commands act (`selectedTreeTargetKind`).
    var selectedTreeTargetKind: SelectedTreeTargetKind? {
        guard let selected = model.commandRow else { return nil }
        if selected.favoritePath != nil { return .favorite }
        if selected.filesystemPath != nil { return .filesystemFolder }
        return nil
    }

    /// Go ▸ the startup disk and Go ▸ Trash: as a click on the Locations row.
    func openLocation(_ path: String) {
        model.selectItem(.location(path))
    }

    #if DEBUG
        /// Opens or closes Favorites or Locations (a capture scenario sets what a person clicks).
        func setSection(favorites: Bool, open: Bool) {
            model.setSections(
                favorites: favorites ? open : model.favoritesExpanded,
                locations: favorites ? model.locationsExpanded : open)
            let (favorites, locations) = (model.favoritesExpanded, model.locationsExpanded)
            updatePreferences {
                $0.favoritesExpanded = favorites
                $0.locationsExpanded = locations
            }
            stateChanged()
        }
    #endif

    var typeaheadQuery: String { model.typeaheadQuery }
}
