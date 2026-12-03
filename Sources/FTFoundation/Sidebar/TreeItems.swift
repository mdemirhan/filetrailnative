import Foundation

/// A row of the sidebar, by what it is: a heading, a favorite, a place under Locations or a folder of the tree. The
/// raw form (`favorite:<path>`, `fs:<path>`) is what a tab keeps as its selection.
public enum TreeItemID: Hashable, Sendable {
    case favoritesRoot
    case locationsRoot
    case favorite(String)
    case location(String)
    case filesystem(String)
    /// A long folder's "N more": the subfolders of `parent` left out from the one at `first` on.
    case more(parent: String, first: Int)

    static let favoritePrefix = "favorite:"
    static let locationPrefix = "location:"
    static let filesystemPrefix = "fs:"
    static let morePrefix = "more:"

    public init?(rawValue: String) {
        /// What follows `prefix`, byte for byte: a path keeps every scalar it has, whatever it starts with.
        func path(after prefix: String) -> String? {
            guard rawValue.utf8.starts(with: prefix.utf8) else { return nil }
            return String(decoding: rawValue.utf8.dropFirst(prefix.utf8.count), as: UTF8.self)
        }
        if rawValue == "favorites-root" {
            self = .favoritesRoot
        } else if rawValue == "locations-root" {
            self = .locationsRoot
        } else if let path = path(after: Self.favoritePrefix) {
            self = .favorite(path)
        } else if let path = path(after: Self.locationPrefix) {
            self = .location(path)
        } else if let path = path(after: Self.filesystemPrefix) {
            self = .filesystem(path)
        } else if let rest = path(after: Self.morePrefix), let colon = rest.firstIndex(of: ":"),
            let first = Int(rest[..<colon])
        {
            self = .more(parent: String(rest[rest.index(after: colon)...]), first: first)
        } else {
            return nil
        }
    }

    public var rawValue: String {
        switch self {
        case .favoritesRoot: "favorites-root"
        case .locationsRoot: "locations-root"
        case .favorite(let path): Self.favoritePrefix + path
        case .location(let path): Self.locationPrefix + path
        case .filesystem(let path): Self.filesystemPrefix + path
        case .more(let parent, let first): "\(Self.morePrefix)\(first):\(parent)"
        }
    }

    /// A long folder's "N more" row: not a place, and the keys pass it by.
    public var isMore: Bool {
        if case .more = self { return true }
        return false
    }

    /// Favorites root and Locations root: section heads, not places.
    public var isHeading: Bool {
        self == .favoritesRoot || self == .locationsRoot
    }

    public var favoritePath: String? {
        if case .favorite(let path) = self { return path }
        return nil
    }

    public var locationPath: String? {
        if case .location(let path) = self { return path }
        return nil
    }

    public var filesystemPath: String? {
        if case .filesystem(let path) = self { return path }
        return nil
    }

    /// A favorite or a location: a sidebar row that goes to its folder.
    public var shortcutPath: String? {
        favoritePath ?? locationPath
    }

    /// The folder a row stands for, whatever the row (nil for a heading).
    public var path: String? {
        shortcutPath ?? filesystemPath
    }

    /// Two rows are one when their raw forms are, byte for byte: the two spellings of an accent in a path are two
    /// folders, and two rows. Each kind's raw form has a prefix of its own, so that is the same kind with the same
    /// path, byte for byte, told without making either raw form.
    public static func == (left: TreeItemID, right: TreeItemID) -> Bool {
        switch (left, right) {
        case (.favoritesRoot, .favoritesRoot), (.locationsRoot, .locationsRoot):
            true
        case (.favorite(let left), .favorite(let right)), (.location(let left), .location(let right)),
            (.filesystem(let left), .filesystem(let right)):
            ExactBytes.equal(left, right)
        case (.more(let left, let leftFirst), .more(let right, let rightFirst)):
            leftFirst == rightFirst && ExactBytes.equal(left, right)
        default:
            false
        }
    }

    /// By the kind and the path's bytes: two rows `==` calls one have the same hash.
    public func hash(into hasher: inout Hasher) {
        switch self {
        case .favoritesRoot: hasher.combine(0 as UInt8)
        case .locationsRoot: hasher.combine(1 as UInt8)
        case .favorite(let path):
            hasher.combine(2 as UInt8)
            ExactBytes.hash(path, into: &hasher)
        case .location(let path):
            hasher.combine(3 as UInt8)
            ExactBytes.hash(path, into: &hasher)
        case .filesystem(let path):
            hasher.combine(4 as UInt8)
            ExactBytes.hash(path, into: &hasher)
        case .more(let parent, let first):
            hasher.combine(5 as UInt8)
            hasher.combine(first)
            ExactBytes.hash(parent, into: &hasher)
        }
    }
}

/// What a sidebar row is (`TreePresentationItem["kind"]`).
public enum TreeItemKind: String, Sendable, Hashable {
    case favoritesRoot = "favorites-root"
    case favorite
    case locationsRoot = "locations-root"
    case location
    case filesystem
    /// A long folder's "N more" (Shorten Long Folders).
    case more
}

/// A place in the sidebar's Locations, as in Finder's: the home folder (under the account's name), the startup disk,
/// the other disks mounted, and the Trash. Like a favorite it is a place to go to, not a folder to expand. A disk
/// Finder would eject has an Eject button after its name.
public struct SidebarLocation: Equatable, Sendable {
    public var path: String
    public var label: String
    public var icon: FavoriteIconID
    public var canEject: Bool

    public init(path: String, label: String, icon: FavoriteIconID, canEject: Bool = false) {
        self.path = path
        self.label = label
        self.icon = icon
        self.canEject = canEject
    }
}

/// What the sidebar needs of a mounted disk.
public struct SidebarVolume: Equatable, Sendable {
    public var path: String
    public var name: String
    public var isLocal: Bool
    public var canEject: Bool

    public init(path: String, name: String, isLocal: Bool, canEject: Bool) {
        self.path = path
        self.name = name
        self.isLocal = isLocal
        self.canEject = canEject
    }
}

/// A folder of the tab's tree. A link to a folder is listed but never expands.
public struct TreeNodeState: Equatable, Sendable {
    public var path: String
    public var name: String
    public var isHidden: Bool
    public var isSymlink: Bool
    public var expanded: Bool
    public var loading: Bool
    public var loaded: Bool
    public var loadedIncludeHidden: Bool
    public var forcedVisibleHiddenChildPath: String?
    public var forcedVisiblePackageChildPath: String?
    public var error: String?
    public var childPaths: [String]

    public init(
        path: String, name: String, isHidden: Bool = false, isSymlink: Bool = false, expanded: Bool = false,
        loading: Bool = false, loaded: Bool = false, loadedIncludeHidden: Bool = false,
        forcedVisibleHiddenChildPath: String? = nil, forcedVisiblePackageChildPath: String? = nil,
        error: String? = nil, childPaths: [String] = []
    ) {
        self.path = path
        self.name = name
        self.isHidden = isHidden
        self.isSymlink = isSymlink
        self.expanded = expanded
        self.loading = loading
        self.loaded = loaded
        self.loadedIncludeHidden = loadedIncludeHidden
        self.forcedVisibleHiddenChildPath = forcedVisibleHiddenChildPath
        self.forcedVisiblePackageChildPath = forcedVisiblePackageChildPath
        self.error = error
        self.childPaths = childPaths
    }

    /// A folder not read yet. The tree draws `/` with the startup disk's name (`Favorites.presentation`).
    public init(path: String, expanded: Bool) {
        self.init(
            path: path,
            name: path == "/"
                ? VolumePaths.defaultStartupDiskName : (JSString.components(path, separator: 0x2F).last ?? path),
            expanded: expanded)
    }
}

/// The folders of a tab's tree by path, keyed by the exact code units of the path (the NFC and NFD spellings of a
/// name are two folders).
public struct TreeNodes: Equatable, Sendable {
    private var storage: [ExactKey: TreeNodeState] = [:]

    public init() {}

    public init(_ nodes: [TreeNodeState]) {
        for node in nodes { storage[ExactKey(node.path)] = node }
    }

    public subscript(path: String) -> TreeNodeState? {
        get { storage[ExactKey(path)] }
        set { storage[ExactKey(path)] = newValue }
    }

    public var isEmpty: Bool { storage.isEmpty }
    public var all: [TreeNodeState] { Array(storage.values) }
}

/// A row as the sidebar presents it (`TreePresentationItem`).
public struct TreePresentationItem: Equatable, Sendable {
    public var id: TreeItemID
    public var kind: TreeItemKind
    public var label: String
    public var depth: Int
    public var path: String?
    public var parentID: TreeItemID?
    public var expanded: Bool
    public var canExpand: Bool
    public var loading: Bool
    public var error: String?
    public var isSymlink: Bool
    public var isHidden: Bool
    public var childIDs: [TreeItemID]
    public var icon: FavoriteIconID?
    /// A disk's row in Locations that has an Eject button.
    public var canEject: Bool
    /// An open folder folded (Fold Folders You've Left): drawn closed, with its trail; it keeps its open folders.
    public var folded = false
    /// A folded row's trail: the names from the folder down to the one last opened inside it.
    public var trail: [String]?
    /// A "N more" row: how many folders it stands for.
    public var moreCount = 0
    /// While the tree is filtered: the letters of the label the text matched, empty for a row that doesn't match.
    public var marks: [HighlightRange] = []
    /// While the tree is filtered: a row shown only for the rows under it, or as the way to the folder on screen,
    /// drawn dimmed. A row that matches is not one.
    public var isFilterContext = false

    public init(
        id: TreeItemID, kind: TreeItemKind, label: String, depth: Int, path: String?, parentID: TreeItemID?,
        expanded: Bool, canExpand: Bool, loading: Bool = false, error: String? = nil, isSymlink: Bool = false,
        isHidden: Bool = false, childIDs: [TreeItemID] = [], icon: FavoriteIconID? = nil, canEject: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.label = label
        self.depth = depth
        self.path = path
        self.parentID = parentID
        self.expanded = expanded
        self.canExpand = canExpand
        self.loading = loading
        self.error = error
        self.isSymlink = isSymlink
        self.isHidden = isHidden
        self.childIDs = childIDs
        self.icon = icon
        self.canEject = canEject
    }
}

/// The rows to draw, in order, and each by id.
public struct TreePresentation: Equatable, Sendable {
    public var items: [TreeItemID: TreePresentationItem]
    public var visibleItemIDs: [TreeItemID]

    public init(items: [TreeItemID: TreePresentationItem] = [:], visibleItemIDs: [TreeItemID] = []) {
        self.items = items
        self.visibleItemIDs = visibleItemIDs
    }

    public var visibleItems: [TreePresentationItem] { visibleItemIDs.compactMap { items[$0] } }
}
