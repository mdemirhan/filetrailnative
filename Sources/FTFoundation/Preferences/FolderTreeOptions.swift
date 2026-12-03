import Foundation

/// How the folder tree behaves: the app's, the same in every window and tab (View ▸ Folder Tree, and the options bar at
/// the foot of the tree). Each option is on or off on its own; none needs another.
public struct FolderTreeOptions: Codable, Equatable, Sendable {
    /// Open folders not used for two moves fold into one row that keeps what was open inside them.
    public var foldsLeftFolders = false
    /// A long folder the path goes through shows the folders near the path, the rest behind "N more".
    public var shortensLongFolders = false
    /// The folders that hold the rows at the top stay pinned at the top as the tree scrolls.
    public var pinsParents = false
    /// A button points back to the folder on screen when its row is scrolled out of sight.
    public var showsBackButton = false

    public static let defaults = FolderTreeOptions()

    public init(
        foldsLeftFolders: Bool = false, shortensLongFolders: Bool = false,
        pinsParents: Bool = false, showsBackButton: Bool = false
    ) {
        self.foldsLeftFolders = foldsLeftFolders
        self.shortensLongFolders = shortensLongFolders
        self.pinsParents = pinsParents
        self.showsBackButton = showsBackButton
    }

    /// Each option the file has, the others at their defaults: a value of another type is its default too.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func flag(_ key: CodingKeys, _ fallback: Bool) -> Bool {
            (try? container.decodeIfPresent(Bool.self, forKey: key)) ?? fallback
        }
        let defaults = Self.defaults
        self.init(
            foldsLeftFolders: flag(.foldsLeftFolders, defaults.foldsLeftFolders),
            shortensLongFolders: flag(.shortensLongFolders, defaults.shortensLongFolders),
            pinsParents: flag(.pinsParents, defaults.pinsParents),
            showsBackButton: flag(.showsBackButton, defaults.showsBackButton))
    }

    /// The options a saved record holds, each one checked; anything else is the default.
    public static func sanitize(_ value: JSONNode?) -> FolderTreeOptions {
        guard let record = value?.object else { return .defaults }
        func flag(_ key: String, _ fallback: Bool) -> Bool { record[key]?.bool ?? fallback }
        let defaults = Self.defaults
        return FolderTreeOptions(
            foldsLeftFolders: flag("foldsLeftFolders", defaults.foldsLeftFolders),
            shortensLongFolders: flag("shortensLongFolders", defaults.shortensLongFolders),
            pinsParents: flag("pinsParents", defaults.pinsParents),
            showsBackButton: flag("showsBackButton", defaults.showsBackButton))
    }
}

/// One of the folder tree's options, as the bar, the View menu and Help name it.
public enum FolderTreeOption: String, CaseIterable, Sendable, Hashable {
    case foldsLeftFolders, shortensLongFolders, pinsParents, showsBackButton
    case singleClickExpands
    /// Favorites and Locations in a list of their own above the tree (`FavoritesPlacement.separate`).
    case favoritesApart

    /// The groups the options are listed in, in order, each with its options.
    public static let groups: [(title: String, options: [FolderTreeOption])] = [
        ("Keep the Tree Short", [.foldsLeftFolders, .shortensLongFolders]),
        ("Show Where You Are", [.pinsParents, .showsBackButton]),
        ("Clicking a Folder", [.singleClickExpands]),
        ("Favorites", [.favoritesApart]),
    ]

    public var title: String {
        switch self {
        case .foldsLeftFolders: "Fold Folders You’ve Left"
        case .shortensLongFolders: "Shorten Long Folders"
        case .pinsParents: "Pin Parent Folders While Scrolling"
        case .showsBackButton: "Button Back to Your Folder"
        case .singleClickExpands: "Expand Folders with a Single Click"
        case .favoritesApart: "Favorites in Their Own Section"
        }
    }

    /// What it does, as its tooltip and the line under its name in the options bar's panel say it.
    public var summary: String {
        switch self {
        case .foldsLeftFolders:
            "Open folders you haven’t used for two moves fold into one row, with a shortcut to where you last "
                + "were. Click to bring them back."
        case .shortensLongFolders:
            "In a folder with many subfolders that you’re passing through, only the ones near your path show. "
                + "The rest are behind “N more”."
        case .pinsParents:
            "The folders that hold the rows at the top stay at the top as you scroll, so you know which branch "
                + "you’re in."
        case .showsBackButton:
            "When the folder you’re in is scrolled out of sight, a button points to it. Click it to scroll back."
        case .singleClickExpands:
            "A click opens the folder and also opens or closes its branch. When this is off, a double-click does that."
        case .favoritesApart:
            "Favorites and Locations get a list of their own above the folders. When this is off, they are at the "
                + "top of the tree."
        }
    }

    /// The command that turns it on or off.
    public var command: AppCommand {
        switch self {
        case .foldsLeftFolders: .toggleTreeFolding
        case .shortensLongFolders: .toggleTreeShortening
        case .pinsParents: .toggleTreePinnedParents
        case .showsBackButton: .toggleTreeBackButton
        case .singleClickExpands: .toggleTreeSingleClickExpand
        case .favoritesApart: .toggleTreeFavoritesApart
        }
    }

    public init?(command: AppCommand) {
        guard let option = Self.allCases.first(where: { $0.command == command }) else { return nil }
        self = option
    }

    /// Whether it is on in `options`; single-click expand and Favorites in Their Own Section, which are preferences of
    /// their own, as `singleClick` and `favoritesApart` say.
    public func isOn(in options: FolderTreeOptions, singleClick: Bool, favoritesApart: Bool) -> Bool {
        switch self {
        case .foldsLeftFolders: options.foldsLeftFolders
        case .shortensLongFolders: options.shortensLongFolders
        case .pinsParents: options.pinsParents
        case .showsBackButton: options.showsBackButton
        case .singleClickExpands: singleClick
        case .favoritesApart: favoritesApart
        }
    }

    /// Whether it is on in `preferences`.
    public func isOn(in preferences: AppPreferences) -> Bool {
        isOn(
            in: preferences.folderTree, singleClick: preferences.singleClickExpandTreeItems,
            favoritesApart: preferences.favoritesPlacement == .separate)
    }

    /// `preferences` with this one turned on or off.
    public func set(_ on: Bool, in preferences: inout AppPreferences) {
        switch self {
        case .foldsLeftFolders: preferences.folderTree.foldsLeftFolders = on
        case .shortensLongFolders: preferences.folderTree.shortensLongFolders = on
        case .pinsParents: preferences.folderTree.pinsParents = on
        case .showsBackButton: preferences.folderTree.showsBackButton = on
        case .singleClickExpands: preferences.singleClickExpandTreeItems = on
        case .favoritesApart: preferences.favoritesPlacement = on ? .separate : .integrated
        }
    }
}
