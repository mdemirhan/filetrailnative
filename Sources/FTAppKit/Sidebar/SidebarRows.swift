import AppKit
import FTFoundation

/// A section header of the separate layout: the button that opens and closes Favorites or Locations.
struct SidebarHeaderState: Equatable {
    enum Section { case favorites, locations }
    var section: Section
    var title: String
    var expanded: Bool
    /// The first header sits just below the toolbar's bottom edge, 2 under it.
    var first: Bool
    var density: SidebarDensity
}

/// How a row would take what is dragged over it.
enum SidebarDropState: Equatable {
    case valid, invalid
}

/// Everything a row is drawn from: it is drawn again only when this changes.
struct SidebarRowState: Equatable {
    enum Selection: Equatable {
        case none
        /// The accent selection: the sidebar has the keyboard in the active window.
        case focused
        /// The gray one: the sidebar has not, or the window is in the background.
        case inactive
    }

    var item: TreePresentationItem
    var subview: SidebarSubview
    var selection: Selection
    /// A context menu is open for this row.
    var menuTarget: Bool
    var drop: SidebarDropState?
    /// Its disk is being ejected.
    var ejecting: Bool
    /// A favorite being dragged to a new place.
    var dragging: Bool
    /// Where the dragged favorite would land, drawn as a line on this row's edge.
    var dropLine: Favorites.DropPosition?
    /// "Loading folder…" shows (the read has lasted 400 ms).
    var showsLoading: Bool
    var density: SidebarDensity
    /// Favorites and Locations of the separate lists are flat rows without a disclosure button.
    var hasDisclosure: Bool
    /// The item is on the clipboard: a copy or cut glyph after its name.
    var clipboardMark: ClipboardMark? = nil
    /// The tab shows two panes and one of them, or both, shows this row's folder.
    var paneMark: SidebarPaneMark? = nil
    /// An open folder's row while Fold Folders You've Left is on: its pin shows under the pointer, and stays while on.
    var canPin = false

    var isFolder: Bool { item.kind == .filesystem }
}

/// Which of a tab's two panes show a row's folder.
struct SidebarPaneMark: Equatable {
    var left: Bool
    var right: Bool
}

/// One row of a list: padding, a section header, or a row.
enum SidebarListRow: Equatable {
    case spacer(id: String, height: Double)
    case header(SidebarHeaderState)
    case item(SidebarRowState)

    /// What tells the row from the others of its list, byte for byte: two folders whose paths differ only in how an
    /// accent is stored are two rows.
    var id: NameKeys.Exact {
        switch self {
        case .spacer(let id, _): NameKeys.Exact(id)
        case .header(let state): NameKeys.Exact("header:\(state.section == .favorites ? "favorites" : "locations")")
        case .item(let state): NameKeys.Exact("\(state.subview.rawValue):\(state.item.id.rawValue)")
        }
    }

    var itemID: TreeItemID? {
        if case .item(let state) = self { return state.item.id }
        return nil
    }
}

/// Colors the sidebar draws with, from the app's accent and the look of the view it is drawn in.
enum SidebarColors {
    /// The theme for a view: the palette of its appearance, the app's accent.
    @MainActor
    static func theme(for view: NSView?) -> Theme { Theme.of(view) }
}
