import Foundation

/// How the folder tree behaves: the app's, the same in every window and tab (View ▸ Folder Tree, and the options bar at
/// the foot of the tree). Each option is on or off on its own; none needs another.
public struct FolderTreeOptions: Codable, Equatable, Sendable {
    /// After a trip outside the home folder, the tree goes back to Home when a folder in Home is opened again.
    public var returnsHome = false
    /// Open folders not used for two moves fold into one row that keeps what was open inside them.
    public var foldsLeftFolders = false
    /// A long folder the path goes through shows the folders near the path, the rest behind "N more".
    public var shortensLongFolders = false
    /// The folders that hold the rows at the top stay pinned at the top as the tree scrolls.
    public var pinsParents = true
    /// A button points back to the folder on screen when its row is scrolled out of sight.
    public var showsBackButton = true
    /// The tree's scroll bar marks where the folder on screen and the other pane's folder are.
    public var marksScrollBar = false

    public static let defaults = FolderTreeOptions()

    public init(
        returnsHome: Bool = false, foldsLeftFolders: Bool = false, shortensLongFolders: Bool = false,
        pinsParents: Bool = true, showsBackButton: Bool = true, marksScrollBar: Bool = false
    ) {
        self.returnsHome = returnsHome
        self.foldsLeftFolders = foldsLeftFolders
        self.shortensLongFolders = shortensLongFolders
        self.pinsParents = pinsParents
        self.showsBackButton = showsBackButton
        self.marksScrollBar = marksScrollBar
    }

    /// Each option the file has, the others at their defaults: a value of another type is its default too.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func flag(_ key: CodingKeys, _ fallback: Bool) -> Bool {
            (try? container.decodeIfPresent(Bool.self, forKey: key)) ?? fallback
        }
        let defaults = Self.defaults
        self.init(
            returnsHome: flag(.returnsHome, defaults.returnsHome),
            foldsLeftFolders: flag(.foldsLeftFolders, defaults.foldsLeftFolders),
            shortensLongFolders: flag(.shortensLongFolders, defaults.shortensLongFolders),
            pinsParents: flag(.pinsParents, defaults.pinsParents),
            showsBackButton: flag(.showsBackButton, defaults.showsBackButton),
            marksScrollBar: flag(.marksScrollBar, defaults.marksScrollBar))
    }

    /// The options a saved record holds, each one checked; anything else is the default.
    public static func sanitize(_ value: JSONNode?) -> FolderTreeOptions {
        guard let record = value?.object else { return .defaults }
        func flag(_ key: String, _ fallback: Bool) -> Bool { record[key]?.bool ?? fallback }
        let defaults = Self.defaults
        return FolderTreeOptions(
            returnsHome: flag("returnsHome", defaults.returnsHome),
            foldsLeftFolders: flag("foldsLeftFolders", defaults.foldsLeftFolders),
            shortensLongFolders: flag("shortensLongFolders", defaults.shortensLongFolders),
            pinsParents: flag("pinsParents", defaults.pinsParents),
            showsBackButton: flag("showsBackButton", defaults.showsBackButton),
            marksScrollBar: flag("marksScrollBar", defaults.marksScrollBar))
    }
}

/// One of the folder tree's options, as the bar, the View menu and Help name it.
public enum FolderTreeOption: String, CaseIterable, Sendable, Hashable {
    case returnsHome, foldsLeftFolders, shortensLongFolders, pinsParents, showsBackButton, marksScrollBar
    case singleClickExpands

    /// The groups the options are listed in, in order, each with its options.
    public static let groups: [(title: String, options: [FolderTreeOption])] = [
        ("Tree Root", [.returnsHome]),
        ("Keep the Tree Short", [.foldsLeftFolders, .shortensLongFolders]),
        ("Show Where You Are", [.pinsParents, .showsBackButton, .marksScrollBar]),
        ("Clicking a Folder", [.singleClickExpands]),
    ]

    public var title: String {
        switch self {
        case .returnsHome: "Return to Home Automatically"
        case .foldsLeftFolders: "Fold Folders You’ve Left"
        case .shortensLongFolders: "Shorten Long Folders"
        case .pinsParents: "Pin Parent Folders While Scrolling"
        case .showsBackButton: "Button Back to Your Folder"
        case .marksScrollBar: "Mark Your Folder on the Scroll Bar"
        case .singleClickExpands: "Expand Folders with a Single Click"
        }
    }

    /// What it does, as its tooltip and the line under its name in the options bar's panel say it.
    public var summary: String {
        switch self {
        case .returnsHome:
            "After you open a folder outside your home folder, the tree goes back to Home as soon as you open a folder "
                + "in Home again."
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
        case .marksScrollBar:
            "Marks on the scroll bar show where your folder (filled) and the other pane’s (outlined) are."
        case .singleClickExpands:
            "A click opens the folder and also opens or closes its branch. When this is off, a double-click does that."
        }
    }

    /// The command that turns it on or off.
    public var command: AppCommand {
        switch self {
        case .returnsHome: .toggleTreeReturnsHome
        case .foldsLeftFolders: .toggleTreeFolding
        case .shortensLongFolders: .toggleTreeShortening
        case .pinsParents: .toggleTreePinnedParents
        case .showsBackButton: .toggleTreeBackButton
        case .marksScrollBar: .toggleTreeScrollMarks
        case .singleClickExpands: .toggleTreeSingleClickExpand
        }
    }

    public init?(command: AppCommand) {
        guard let option = Self.allCases.first(where: { $0.command == command }) else { return nil }
        self = option
    }

    /// Whether it is on in `options`, with single-click expand as `singleClick` says.
    public func isOn(in options: FolderTreeOptions, singleClick: Bool) -> Bool {
        switch self {
        case .returnsHome: options.returnsHome
        case .foldsLeftFolders: options.foldsLeftFolders
        case .shortensLongFolders: options.shortensLongFolders
        case .pinsParents: options.pinsParents
        case .showsBackButton: options.showsBackButton
        case .marksScrollBar: options.marksScrollBar
        case .singleClickExpands: singleClick
        }
    }

    /// `options` with this one turned on or off; single-click expand is a preference of its own.
    public func set(_ on: Bool, in options: inout FolderTreeOptions) {
        switch self {
        case .returnsHome: options.returnsHome = on
        case .foldsLeftFolders: options.foldsLeftFolders = on
        case .shortensLongFolders: options.shortensLongFolders = on
        case .pinsParents: options.pinsParents = on
        case .showsBackButton: options.showsBackButton = on
        case .marksScrollBar: options.marksScrollBar = on
        case .singleClickExpands: break
        }
    }
}
