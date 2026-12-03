import Foundation

public enum Favorites {
    // MARK: Locations

    /// Home, the startup disk and the Trash always come first and keep their rows; the disks
    /// come and go after them.
    public static func locations(
        volumes: [SidebarVolume], homePath: String, startupDiskName: String = VolumePaths.defaultStartupDiskName
    ) -> [SidebarLocation] {
        var places: [SidebarLocation] = []
        if !homePath.isEmpty {
            places.append(
                SidebarLocation(
                    path: homePath, label: JSString.components(homePath, separator: 0x2F).last ?? homePath,
                    icon: .home))
        }
        places.append(SidebarLocation(path: "/", label: startupDiskName, icon: .drive))
        if !homePath.isEmpty {
            places.append(
                SidebarLocation(path: FavoriteLabel.trashPath(homePath: homePath), label: "Trash", icon: .trash))
        }
        for volume in volumes {
            places.append(
                SidebarLocation(
                    path: volume.path, label: volume.name,
                    // A network share is drawn as one; a drive or a disk image as a drive.
                    icon: volume.isLocal ? .drive : .server, canEject: volume.canEject))
        }
        return places
    }

    // MARK: Favorites

    public enum DropPosition: String, Sendable {
        case before, after
    }

    /// The favorites with one of them put just before or after another. The very same list comes
    /// back when nothing changes (the moved path is the target, is not a favorite, the target is not found, or the
    /// order stays), so nothing is saved.
    public static func reorder(
        _ favorites: [FavoritePreference], moved movedPath: String, target targetPath: String,
        position: DropPosition
    ) -> [FavoritePreference] {
        guard let from = favorites.firstIndex(where: { JSString.equals($0.path, movedPath) }),
            !JSString.equals(movedPath, targetPath)
        else { return favorites }
        var rest = favorites.filter { !JSString.equals($0.path, movedPath) }
        guard let targetIndex = rest.firstIndex(where: { JSString.equals($0.path, targetPath) }) else {
            return favorites
        }
        // Back where it was, the order stays. By its place, not by comparing the lists: two favorites whose paths
        // differ only in how an accent is stored are equal to `==`, and swapping them is a change.
        let to = position == .before ? targetIndex : targetIndex + 1
        if to == from { return favorites }
        rest.insert(favorites[from], at: to)
        return rest
    }

    /// Finder's sidebar places, all ordinary favorites the user can remove or reorder. Home,
    /// the startup disk and the Trash are under Locations, as in Finder.
    public static func defaults(homePath: String) -> [FavoritePreference] {
        if homePath.isEmpty {
            return [FavoritePreference(path: "/Applications", icon: .applications)]
        }
        return [
            FavoritePreference(path: "/Applications", icon: .applications),
            FavoritePreference(path: "\(homePath)/Desktop", icon: .desktop),
            FavoritePreference(path: "\(homePath)/Documents", icon: .documents),
            FavoritePreference(path: "\(homePath)/Downloads", icon: .downloads),
        ]
    }

    /// The icon a folder added to the favorites gets, from its path.
    public static func inferIcon(path: String, homePath: String) -> FavoriteIconID {
        if JSString.equals(path, homePath) { return .home }
        if JSString.equals(path, "/Applications") { return .applications }
        if JSString.equals(path, FavoriteLabel.trashPath(homePath: homePath)) { return .trash }
        if JSString.equals(path, "/") { return .drive }
        let leaf = leafName(path)
        switch leaf {
        case "Desktop": return .desktop
        case "Documents": return .documents
        case "Downloads": return .downloads
        case "Music": return .music
        case "Pictures", "Photos": return .photos
        case "Movies", "Videos": return .videos
        case "Projects": return .projects
        case "Applications": return .applications
        default: return .folder
        }
    }

    public static func create(path: String, homePath: String) -> FavoritePreference {
        FavoritePreference(path: path, icon: inferIcon(path: path, homePath: homePath))
    }

    public static func contains(_ favorites: [FavoritePreference], path: String) -> Bool {
        favorites.contains { JSString.equals($0.path, path) }
    }

    /// Add to Favorites: the folder at the end of the list, with its inferred icon. The Trash is refused, and a
    /// folder that already is a favorite stays where it is. Nil when nothing changes.
    public static func adding(_ path: String, to favorites: [FavoritePreference], homePath: String)
        -> [FavoritePreference]?
    {
        if JSString.equals(path, FavoriteLabel.trashPath(homePath: homePath)) || contains(favorites, path: path) {
            return nil
        }
        return favorites + [create(path: path, homePath: homePath)]
    }

    /// Change Icon…: the favorite at `path` with `icon`. Nil when no favorite is at `path`, or it has that icon.
    public static func changingIcon(of path: String, to icon: FavoriteIconID, in favorites: [FavoritePreference])
        -> [FavoritePreference]?
    {
        guard let index = favorites.firstIndex(where: { JSString.equals($0.path, path) }), favorites[index].icon != icon
        else { return nil }
        var next = favorites
        next[index].icon = icon
        return next
    }

    /// Remove from Favorites: that path only (a Trash favorite too).
    public static func removing(_ path: String, from favorites: [FavoritePreference]) -> [FavoritePreference]? {
        let next = favorites.filter { !JSString.equals($0.path, path) }
        return next.count == favorites.count ? nil : next
    }

    // MARK: The Trash

    private static func leafName(_ path: String) -> String {
        var units = Array(path.utf16)
        while units.last == 0x2F { units.removeLast() }
        let trimmed = JSString.string(units)
        return JSString.components(trimmed, separator: 0x2F).last ?? trimmed
    }

    // MARK: Rows

    public static func locationItems(_ locations: [SidebarLocation], parent: TreeItemID?, depth: Int)
        -> [TreePresentationItem]
    {
        locations.map { location in
            TreePresentationItem(
                id: .location(location.path), kind: .location, label: location.label, depth: depth,
                path: location.path, parentID: parent, expanded: false, canExpand: false, icon: location.icon,
                canEject: location.canEject)
        }
    }

    /// What `presentation` takes.
    public struct PresentationInput {
        public var favorites: [FavoritePreference]
        public var favoritesExpanded: Bool
        public var homePath: String
        public var rootPath: String
        public var nodes: TreeNodes
        public var includeFavorites = true
        /// Shown as a Locations row after Favorites when `includeFavorites` is set.
        public var locations: [SidebarLocation] = []
        public var locationsExpanded = true
        /// What the favorite and the folder of the tree that are `/` are called.
        public var startupDiskName = VolumePaths.defaultStartupDiskName
        /// How tidying shapes the tree (folded rows, long folders shortened); every open folder shown when nil.
        public var shape: TreeShape?

        public init(
            favorites: [FavoritePreference], favoritesExpanded: Bool, homePath: String, rootPath: String,
            nodes: TreeNodes, includeFavorites: Bool = true, locations: [SidebarLocation] = [],
            locationsExpanded: Bool = true, startupDiskName: String = VolumePaths.defaultStartupDiskName
        ) {
            self.favorites = favorites
            self.favoritesExpanded = favoritesExpanded
            self.homePath = homePath
            self.rootPath = rootPath
            self.nodes = nodes
            self.includeFavorites = includeFavorites
            self.locations = locations
            self.locationsExpanded = locationsExpanded
            self.startupDiskName = startupDiskName
        }
    }

    /// Favorites and Locations as heading rows ahead of the tree (the integrated layout),
    /// then the tree itself from its root.
    public static func presentation(_ input: PresentationInput) -> TreePresentation {
        var result = TreePresentation()
        func add(_ item: TreePresentationItem) {
            result.items[item.id] = item
            result.visibleItemIDs.append(item.id)
        }

        if input.includeFavorites {
            let favoriteIDs = input.favorites.map { TreeItemID.favorite($0.path) }
            add(
                TreePresentationItem(
                    id: .favoritesRoot, kind: .favoritesRoot, label: "Favorites", depth: 0, path: nil, parentID: nil,
                    expanded: input.favoritesExpanded, canExpand: !favoriteIDs.isEmpty, childIDs: favoriteIDs,
                    icon: .star))
            if input.favoritesExpanded {
                for favorite in input.favorites {
                    add(
                        TreePresentationItem(
                            id: .favorite(favorite.path), kind: .favorite,
                            label: FavoriteLabel.label(
                                for: favorite.path, homePath: input.homePath, startupDiskName: input.startupDiskName),
                            depth: 1,
                            path: favorite.path, parentID: .favoritesRoot, expanded: false, canExpand: false,
                            icon: favorite.icon))
                }
            }
        }

        if input.includeFavorites, !input.locations.isEmpty {
            add(
                TreePresentationItem(
                    id: .locationsRoot, kind: .locationsRoot, label: "Locations", depth: 0, path: nil,
                    parentID: nil, expanded: input.locationsExpanded, canExpand: true,
                    childIDs: input.locations.map { .location($0.path) }, icon: .drive))
            if input.locationsExpanded {
                for item in locationItems(input.locations, parent: .locationsRoot, depth: 1) { add(item) }
            }
        }

        func addNode(_ path: String, depth: Int, parent: TreeItemID?) {
            guard let node = input.nodes[path] else { return }
            let id = TreeItemID.filesystem(path)
            // `/` is named when drawn, so a rename of the startup disk reaches a tree read before it.
            let label = path == "/" ? input.startupDiskName : node.name
            // The top of the tree never folds: it would hide the whole tree.
            let folded = node.expanded && depth > 0 && input.shape?.isFolded(path) == true
            var item = TreePresentationItem(
                id: id, kind: .filesystem, label: label, depth: depth, path: path, parentID: parent,
                expanded: node.expanded && !folded, canExpand: !node.isSymlink, loading: node.loading,
                error: node.error, isSymlink: node.isSymlink, isHidden: node.isHidden,
                childIDs: node.childPaths.map { .filesystem($0) })
            item.folded = folded
            item.trail = folded ? input.shape?.trail(path) : nil
            add(item)
            guard node.expanded, !folded else { return }
            // The top of the tree lists all its folders: they are where a person goes from, Home's above all.
            let shaped = depth > 0 ? input.shape?.rows(path, node.childPaths) : nil
            let rows = shaped ?? node.childPaths.map { .folder($0) }
            for row in rows {
                switch row {
                case .folder(let child):
                    addNode(child, depth: depth + 1, parent: id)
                case .more(let count, let first):
                    var more = TreePresentationItem(
                        id: .more(parent: path, first: first), kind: .more, label: "\(count) more", depth: depth + 1,
                        path: nil, parentID: id, expanded: false, canExpand: false)
                    more.moreCount = count
                    add(more)
                }
            }
        }
        if !input.rootPath.isEmpty { addNode(input.rootPath, depth: 0, parent: nil) }
        return result
    }
}
