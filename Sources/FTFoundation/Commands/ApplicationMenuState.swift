import Foundation

/// What the application menu shows of the explorer window: which commands can run now (the rest are dimmed) and which
/// of its checkmarks are on. The window sends it whenever it changes.
public struct ApplicationMenuState: Equatable, Sendable {
    public var disabledCommands: [AppCommand]
    public var viewMode: ExplorerViewMode
    /// The active pane's captions in the preview view on screen, which View ▸ Captions checks.
    public var previewLook: PreviewLook
    /// What is behind pictures, which View ▸ Background Behind Pictures checks.
    public var pictureBackground: PictureBackground
    public var sortBy: SortByPreference
    /// The order of search results while they show, which View ▸ Sort By checks in place of `sortBy`.
    public var resultsSortBy: SearchResultsSortByPreference?
    /// What the list on screen is grouped by: search results' own while they show.
    public var groupBy = GroupByPreference.none
    /// The groups are in the reverse of their order (View ▸ Group By ▸ Reverse Group Order).
    public var groupReversed = false
    public var foldersFirst: Bool
    public var hiddenFilesShown: Bool
    /// How the active pane shows sidecar files, which View ▸ Sidecar Files checks.
    public var sidecarMode = SidecarMode.files
    public var folderTreeOpen: Bool
    public var infoPanelOpen: Bool
    public var infoRowOpen: Bool
    /// The tab shows two panes.
    public var twoPanesShown: Bool
    /// The active pane shows its filter bar.
    public var filterBarShown: Bool
    /// Whether the folder the Favorites item acts on is a favorite already.
    public var favoriteIsSet: Bool
    /// A text field has the keyboard: Undo and Redo are its own, and always on.
    public var textEditing: Bool
    /// What Paste as File would write, which its item names.
    public var pasteAsFileKind: PasteAsFileKind?
    /// What the selected file's name says Copy Contents would copy, which its item names.
    public var copyContentsGuess: CopyContentsGuess?
    /// Compress's title for the items selected: Compress “Photos”, Compress 3 Items; nil with none.
    public var compressTitle: String?
    /// How many images Convert Images would convert, which its item counts.
    public var convertImagesCount: Int
    /// The folder on screen has a view of its own, which Remember View for This Folder checks.
    public var folderViewRemembered: Bool
    /// The List's columns shown in the folder on screen, which View ▸ Columns checks.
    public var shownColumns: Set<OptionalDetailColumnKey>
    /// Search results' columns shown, while they show, which View ▸ Columns checks in place of `shownColumns`.
    public var shownSearchColumns: Set<OptionalSearchColumnKey>?
    /// How many items on the clipboard ⌘V would move, and how many it would copy, which Paste and Move Items Here say.
    public var clipboardCutCount: Int
    public var clipboardCopiedCount: Int
    /// The active pane shows a file: the size commands zoom it, and are named so.
    public var fileShown = false
    /// The file shown is text: the size commands change the text's size, and are named so.
    public var fileShowsText = false
    /// The folder tree's options, which View ▸ Folder Tree checks.
    public var folderTree = FolderTreeOptions.defaults
    /// The folder tree's Expand Folders with a Single Click.
    public var treeSingleClickExpand = false
    /// Favorites and Locations in a list of their own above the tree.
    public var treeFavoritesApart = false

    public init(
        disabledCommands: [AppCommand] = [], viewMode: ExplorerViewMode = .list,
        previewLook: PreviewLook = PreviewLooks.defaults.grid, pictureBackground: PictureBackground = .window,
        sortBy: SortByPreference = .name, foldersFirst: Bool = true, hiddenFilesShown: Bool = false,
        folderTreeOpen: Bool = true,
        infoPanelOpen: Bool = false, infoRowOpen: Bool = false, twoPanesShown: Bool = false,
        filterBarShown: Bool = false, favoriteIsSet: Bool = false,
        textEditing: Bool = false, pasteAsFileKind: PasteAsFileKind? = nil, copyContentsGuess: CopyContentsGuess? = nil,
        compressTitle: String? = nil, convertImagesCount: Int = 0, folderViewRemembered: Bool = false,
        shownColumns: Set<OptionalDetailColumnKey> = [], clipboardCutCount: Int = 0, clipboardCopiedCount: Int = 0
    ) {
        self.clipboardCutCount = clipboardCutCount
        self.clipboardCopiedCount = clipboardCopiedCount
        self.disabledCommands = disabledCommands
        self.viewMode = viewMode
        self.previewLook = previewLook
        self.pictureBackground = pictureBackground
        self.sortBy = sortBy
        self.foldersFirst = foldersFirst
        self.hiddenFilesShown = hiddenFilesShown
        self.folderTreeOpen = folderTreeOpen
        self.infoPanelOpen = infoPanelOpen
        self.infoRowOpen = infoRowOpen
        self.twoPanesShown = twoPanesShown
        self.filterBarShown = filterBarShown
        self.favoriteIsSet = favoriteIsSet
        self.textEditing = textEditing
        self.pasteAsFileKind = pasteAsFileKind
        self.copyContentsGuess = copyContentsGuess
        self.compressTitle = compressTitle
        self.convertImagesCount = convertImagesCount
        self.folderViewRemembered = folderViewRemembered
        self.shownColumns = shownColumns
    }

    /// Before the window has reported: everything is available and nothing checked.
    public static let initial = ApplicationMenuState()

    /// What the application menu is told about the window: every command that can not
    /// run now, and what its checkmarks show.
    public static func build(
        viewMode: ExplorerViewMode, previewLook: PreviewLook = PreviewLooks.defaults.grid,
        pictureBackground: PictureBackground = .window, sortBy: SortByPreference,
        resultsSortBy: SearchResultsSortByPreference? = nil, groupBy: GroupByPreference = .none,
        groupReversed: Bool = false, foldersFirst: Bool, hiddenFilesShown: Bool,
        folderTreeOpen: Bool, infoPanelOpen: Bool, infoRowOpen: Bool, twoPanesShown: Bool = false,
        filterBarShown: Bool = false, favoriteIsSet: Bool, textEditing: Bool,
        pasteAsFileKind: PasteAsFileKind? = nil,
        copyContentsGuess: CopyContentsGuess? = nil, compressTitle: String? = nil, convertImagesCount: Int = 0,
        folderViewRemembered: Bool = false, shownColumns: Set<OptionalDetailColumnKey> = [],
        shownSearchColumns: Set<OptionalSearchColumnKey>? = nil,
        clipboardCutCount: Int = 0, clipboardCopiedCount: Int = 0, fileShown: Bool = false,
        fileShowsText: Bool = false, sidecarMode: SidecarMode = .files, folderTree: FolderTreeOptions = .defaults,
        treeSingleClickExpand: Bool = false, treeFavoritesApart: Bool = false, canRun: (AppCommand) -> Bool
    ) -> ApplicationMenuState {
        // A text field's Undo and Redo are always there, even in a dialog or while a file operation runs: they only
        // change its text.
        let disabled = AppCommand.allCases.filter { command in
            !(textEditing && (command == .undo || command == .redo)) && !canRun(command)
        }
        var state = ApplicationMenuState(
            disabledCommands: disabled, viewMode: viewMode, previewLook: previewLook,
            pictureBackground: pictureBackground, sortBy: sortBy, foldersFirst: foldersFirst,
            hiddenFilesShown: hiddenFilesShown, folderTreeOpen: folderTreeOpen, infoPanelOpen: infoPanelOpen,
            infoRowOpen: infoRowOpen, twoPanesShown: twoPanesShown, filterBarShown: filterBarShown,
            favoriteIsSet: favoriteIsSet,
            textEditing: textEditing, pasteAsFileKind: pasteAsFileKind, copyContentsGuess: copyContentsGuess,
            compressTitle: compressTitle, convertImagesCount: convertImagesCount,
            folderViewRemembered: folderViewRemembered, shownColumns: shownColumns,
            clipboardCutCount: clipboardCutCount, clipboardCopiedCount: clipboardCopiedCount)
        state.resultsSortBy = resultsSortBy
        state.shownSearchColumns = shownSearchColumns
        state.groupBy = groupBy
        state.groupReversed = groupReversed
        state.fileShown = fileShown
        state.fileShowsText = fileShowsText
        state.folderTree = folderTree
        state.treeSingleClickExpand = treeSingleClickExpand
        state.treeFavoritesApart = treeFavoritesApart
        state.sidecarMode = sidecarMode
        return state
    }
}

/// What one menu item should show; a field left nil is left as it is.
public struct ApplicationMenuItemState: Equatable, Sendable {
    public var id: String
    public var enabled: Bool?
    public var checked: Bool?
    public var title: String?
    /// A second, smaller line under the title ("Moves 4, copies 3"); "" takes one away.
    public var subtitle: String?

    public init(
        id: String, enabled: Bool? = nil, checked: Bool? = nil, title: String? = nil, subtitle: String? = nil
    ) {
        self.id = id
        self.enabled = enabled
        self.checked = checked
        self.title = title
        self.subtitle = subtitle
    }
}

/// The menu's enable, check and title rules.
public enum ApplicationMenu {
    /// The commands that still do something while a window other than an explorer window (Settings) has the keyboard:
    /// the edit commands act on its text field, ⌘W closes it, New Window opens one beside the explorer window in
    /// front, and Help and Keyboard Shortcuts open Help, as from anywhere.
    public static let commandsForAnyWindow: Set<AppCommand> = [
        .undo, .redo, .editCut, .editCopy, .editPaste, .editSelectAll, .closePane, .closeTab,
        .newWindow, .openHelp, .openKeyboardShortcuts,
    ]

    /// What the menu still does with no explorer window open, as Finder's does: New Window, the Go menu's places,
    /// which open a window there, and Help.
    public static let commandsWithoutExplorerWindow: Set<AppCommand> = [
        .newWindow, .goHomeRootTree, .goDocuments, .goDesktop, .goDownloads, .goLibrary, .goMacintoshHD,
        .goApplications, .goTrash, .openLocationSheet, .openHelp, .openKeyboardShortcuts,
    ]

    /// What the files' Undo and Redo say: the file operation they would undo or redo, or that the one Undo meets next
    /// can't be undone (choosing it then says which, and why, and the item names the operation before it). While a text field (or another window) has the keyboard, `itemStates` says just "Undo" and "Redo".
    public static func undoLabels(undo: String?, redo: String?, cantUndo: Bool) -> (undo: String, redo: String) {
        let undoLabel: String
        if cantUndo {
            undoLabel = "Can’t Undo"
        } else if let undo, !undo.isEmpty {
            undoLabel = "Undo \(undo)"
        } else {
            undoLabel = "Undo"
        }
        let redoLabel = redo.flatMap { $0.isEmpty ? nil : "Redo \($0)" } ?? "Redo"
        return (undoLabel, redoLabel)
    }

    /// The window the menu acts on (`itemStates`' second argument).
    public struct WindowFacts: Equatable, Sendable {
        /// Whether the explorer window is the one the menu acts on (false while Settings is).
        public var explorerFocused: Bool
        /// How many explorer windows are open (nil: one). Merging needs two; with none, only
        /// `commandsWithoutExplorerWindow` do anything, besides another window's own.
        public var explorerWindowCount: Int?
        /// Whether a window other than an explorer window (Settings) has the keyboard, rather than no window at all
        /// (nil: it has, when the explorer isn't focused).
        public var otherWindowFocused: Bool?
        /// Whether there is a file operation to undo and to redo (nil: there is).
        public var undoAvailable: (undo: Bool, redo: Bool)?
        /// What the files' Undo and Redo say (`undoLabels`; nil: plain "Undo" and "Redo").
        public var undoLabels: (undo: String, redo: String)?

        public init(
            explorerFocused: Bool, explorerWindowCount: Int? = nil, otherWindowFocused: Bool? = nil,
            undoAvailable: (undo: Bool, redo: Bool)? = nil, undoLabels: (undo: String, redo: String)? = nil
        ) {
            self.explorerFocused = explorerFocused
            self.explorerWindowCount = explorerWindowCount
            self.otherWindowFocused = otherWindowFocused
            self.undoAvailable = undoAvailable
            self.undoLabels = undoLabels
        }

        public static func == (left: WindowFacts, right: WindowFacts) -> Bool {
            left.explorerFocused == right.explorerFocused && left.explorerWindowCount == right.explorerWindowCount
                && left.otherWindowFocused == right.otherWindowFocused
                && left.undoAvailable?.undo == right.undoAvailable?.undo
                && left.undoAvailable?.redo == right.undoAvailable?.redo
                && left.undoLabels?.undo == right.undoLabels?.undo && left.undoLabels?.redo == right.undoLabels?.redo
        }
    }

    /// What each menu item should show for the state the explorer window last
    /// reported.
    public static func itemStates(_ state: ApplicationMenuState, window: WindowFacts) -> [ApplicationMenuItemState] {
        let disabled = Set(state.disabledCommands)
        // While a text field (or another window) has the keyboard, Undo and Redo are its own: plainly named, and on
        // whenever there is a window to send them to.
        let textUndo = state.textEditing || !window.explorerFocused
        let clipboardCount = state.clipboardCutCount + state.clipboardCopiedCount
        // Paste names what it would paste only while it pastes files.
        let pastesFiles = !textUndo && clipboardCount > 0
        func isEnabled(_ type: AppCommand) -> Bool {
            if type == .undo || type == .redo, textUndo {
                return window.explorerFocused || window.otherWindowFocused != false
            }
            if !window.explorerFocused {
                if window.explorerWindowCount == 0 || window.otherWindowFocused == false,
                    commandsWithoutExplorerWindow.contains(type)
                {
                    return true
                }
                return window.otherWindowFocused != false && commandsForAnyWindow.contains(type)
            }
            if disabled.contains(type) {
                return false
            }
            if type == .mergeAllWindows {
                return (window.explorerWindowCount ?? 1) > 1
            }
            // The files' Undo and Redo only when there is one.
            if type == .undo || type == .redo {
                let available = window.undoAvailable
                return (type == .undo ? available?.undo : available?.redo) ?? true
            }
            return true
        }
        func checked(_ type: AppCommand) -> Bool? {
            // Search results' own order while they show, Folder among it.
            if let results = state.resultsSortBy, let field = SearchResultsSortByPreference(command: type) {
                return field == results
            }
            if let shown = state.shownSearchColumns, let key = OptionalSearchColumnKey(columnCommand: type) {
                return shown.contains(key)
            }
            return switch type {
            case .viewAsIcons: state.viewMode == .icons
            case .viewAsList: state.viewMode == .list
            case .viewAsDetails: state.viewMode == .details
            case .viewAsPreviewGrid: state.viewMode == .previewGrid
            case .viewAsPreviewRows: state.viewMode == .previewRows
            // The pane's own, which shows while it is in Previews; the items are dimmed in the other views.
            case .previewCaptionNone: state.previewLook.caption == .none
            case .previewCaptionName: state.previewLook.caption == .name
            case .previewCaptionDetails: state.previewLook.caption == .details
            case .previewCaptionsUnder: state.previewLook.captionPlace == .under
            case .previewCaptionsOver: state.previewLook.captionPlace == .over
            case .pictureBackgroundWindow: state.pictureBackground == .window
            case .pictureBackgroundNeutralGrey: state.pictureBackground == .neutralGrey
            case .pictureBackgroundBlack: state.pictureBackground == .black
            case .groupByNone, .groupByName, .groupByModified, .groupByCreated, .groupByLastOpened, .groupByAdded,
                .groupByDateTaken, .groupBySize, .groupByKind, .groupByCategory, .groupByTags, .groupByFolder:
                GroupByPreference(command: type) == state.groupBy
            case .reverseGroupOrder: state.groupReversed
            case .sortByFolder: false
            case .sortByName: state.sortBy == .name
            case .sortByModified: state.sortBy == .modified
            case .sortByCreated: state.sortBy == .created
            case .sortByAdded: state.sortBy == .added
            case .sortByLastOpened: state.sortBy == .lastOpened
            case .sortByDateTaken: state.sortBy == .dateTaken
            case .sortBySize: state.sortBy == .size
            case .sortByKind: state.sortBy == .kind
            case .sortByCategory: state.sortBy == .category
            case .sortByTags: state.sortBy == .tags
            case .toggleFoldersFirst: state.foldersFirst
            case .toggleHiddenFiles: state.hiddenFilesShown
            case .sidecarsAsFiles: state.sidecarMode == .files
            case .sidecarsFolded: state.sidecarMode == .fold
            case .toggleInfoPanel: state.infoPanelOpen
            case .toggleInfoRow: state.infoRowOpen
            case .toggleTreeFolding, .toggleTreeShortening, .toggleTreePinnedParents,
                .toggleTreeBackButton, .toggleTreeSingleClickExpand, .toggleTreeFavoritesApart:
                FolderTreeOption(command: type)?.isOn(
                    in: state.folderTree, singleClick: state.treeSingleClickExpand,
                    favoritesApart: state.treeFavoritesApart)
            case .toggleTwoPanes: state.twoPanesShown
            case .rememberFolderView: state.folderViewRemembered
            case .showModifiedColumn, .showSizeColumn, .showKindColumn, .showCategoryColumn, .showCreatedColumn,
                .showAddedColumn,
                .showLastOpenedColumn, .showDateTakenColumn, .showPermissionsColumn, .showTagsColumn:
                OptionalDetailColumnKey(columnCommand: type).map(state.shownColumns.contains)
            case .showFolderColumn: false
            default: nil
            }
        }

        func title(_ type: AppCommand) -> String? {
            switch type {
            case .undo: textUndo ? "Undo" : window.undoLabels?.undo ?? "Undo"
            case .redo: textUndo ? "Redo" : window.undoLabels?.redo ?? "Redo"
            case .toggleFavorite: state.favoriteIsSet ? "Remove from Favorites" : "Add to Favorites"
            case .toggleFolderTree: state.folderTreeOpen ? "Hide Folder Tree" : "Show Folder Tree"
            case .toggleFilterBar: state.filterBarShown ? "Hide Filters" : "Show Filters"
            // ⌘W closes the pane it is in while the tab shows two, and the tab otherwise. With another window in
            // front (Settings, Help) no pane is named: ⌘W closes that window.
            case .closePane: window.explorerFocused && state.twoPanesShown ? "Close Pane" : "Close Tab"
            // What it would write, while it can.
            case .pasteAsFile:
                PasteAsFile.menuTitle(isEnabled(type) ? state.pasteAsFileKind : nil)
            case .copyContents:
                CopyContents.menuTitle(isEnabled(type) ? state.copyContentsGuess : nil)
            case .compressSelection:
                isEnabled(type) ? state.compressTitle ?? "Compress" : "Compress"
            case .convertImages:
                ConvertImagesText.menuTitle(count: isEnabled(type) ? state.convertImagesCount : 0)
            // What is on the clipboard, while the files have the keyboard: a text field pastes text.
            case .editPaste:
                pastesFiles ? ClipboardTexts.pasteTitle(count: clipboardCount) : "Paste"
            case .moveItemsHere:
                ClipboardTexts.moveItemsHereTitle(count: isEnabled(type) ? clipboardCount : 0)
            // With no explorer window to act on, no view is named.
            case .increaseSize, .decreaseSize, .resetSize:
                window.explorerFocused && state.fileShown
                    ? ApplicationMenu.zoomTitle(type, text: state.fileShowsText)
                    : ApplicationMenu.sizeTitle(type, viewMode: window.explorerFocused ? state.viewMode : .details)
            default: nil
            }
        }

        func subtitle(_ type: AppCommand) -> String? {
            guard type == .editPaste else { return nil }
            return pastesFiles
                ? ClipboardTexts.pasteSubtitle(cut: state.clipboardCutCount, copied: state.clipboardCopiedCount) : ""
        }

        return AppCommand.allCases.map {
            ApplicationMenuItemState(
                id: $0.rawValue, enabled: isEnabled($0), checked: checked($0), title: title($0),
                subtitle: subtitle($0))
        }
    }

    // MARK: Saved views

    /// How many tab views, and how many window views, Layout lists in itself: the ones that can be given keys (Tab
    /// View 1 to 5, Window View 1 to 5). The rest are in its More Tab Views and More Window Views.
    public static let savedViewsShown = TabViews.slotCommands.count

    /// The id of the Layout item that applies a tab view to the tab the menu acts on.
    public static func tabViewItemID(_ tabViewID: String) -> String {
        tabViewPrefix + tabViewID
    }

    /// The id of the Layout item that opens a window view in a new window, and of the one ⌥ shows in its place,
    /// which opens it in place of the window the menu acts on.
    public static func windowViewItemID(_ windowViewID: String, inThisWindow: Bool = false) -> String {
        (inThisWindow ? windowViewHerePrefix : windowViewPrefix) + windowViewID
    }

    /// Manage Tab Views… and Manage Window Views…, which open the Views window on their pane.
    public static let manageTabViewsItemID = "manageTabViews"
    public static let manageWindowViewsItemID = "manageWindowViews"

    /// The tab view a Layout item applies; nil for any other item.
    public static func tabViewItem(_ itemID: String) -> String? {
        guard itemID.hasPrefix(tabViewPrefix) else { return nil }
        let id = String(itemID.dropFirst(tabViewPrefix.count))
        return id.isEmpty ? nil : id
    }

    /// The window view a Layout item opens, and whether in place of the window the menu acts on; nil for any other
    /// item.
    public static func windowViewItem(_ itemID: String) -> (windowViewID: String, inThisWindow: Bool)? {
        for (prefix, here) in [(windowViewHerePrefix, true), (windowViewPrefix, false)] where itemID.hasPrefix(prefix) {
            let id = String(itemID.dropFirst(prefix.count))
            return id.isEmpty ? nil : (id, here)
        }
        return nil
    }

    private static let tabViewPrefix = "tabView:"
    private static let windowViewPrefix = "windowView:"
    private static let windowViewHerePrefix = "windowViewHere:"

    private static let templatePrefix = "newFileFromTemplate:"

    /// The id of File ▸ New File's item for the template named `name`.
    public static func templateItemID(_ name: String) -> String {
        templatePrefix + name
    }

    /// The template a File ▸ New File item makes a file from, by its name; nil for any other item.
    public static func templateItem(_ itemID: String) -> String? {
        guard itemID.hasPrefix(templatePrefix) else { return nil }
        let name = String(itemID.dropFirst(templatePrefix.count))
        return name.isEmpty ? nil : name
    }

    /// The size commands while the active pane shows a file, which they zoom: a PDF, a picture, a document Quick Look
    /// draws; for text, the text's size.
    public static func zoomTitle(_ command: AppCommand, text: Bool = false) -> String? {
        switch (command, text) {
        case (.increaseSize, false): "Zoom In"
        case (.decreaseSize, false): "Zoom Out"
        case (.resetSize, false): "Actual Size"
        case (.increaseSize, true): "Bigger Text"
        case (.decreaseSize, true): "Smaller Text"
        case (.resetSize, true): "Default Text Size"
        default: nil
        }
    }

    /// The size commands name what they change in the view on screen: the icons in the Icons view, the columns in the
    /// Compact List. In the List, which has no size, they keep their names in Settings.
    public static func sizeTitle(_ command: AppCommand, viewMode: ExplorerViewMode) -> String? {
        switch (command, viewMode) {
        case (.increaseSize, .icons): "Make Icons Bigger"
        case (.decreaseSize, .icons): "Make Icons Smaller"
        case (.resetSize, .icons): "Default Icon Size"
        case (.increaseSize, .list): "Make Columns Wider"
        case (.decreaseSize, .list): "Make Columns Narrower"
        case (.resetSize, .list): "Default Column Width"
        case (.increaseSize, .previewGrid), (.increaseSize, .previewRows): "Make Previews Bigger"
        case (.decreaseSize, .previewGrid), (.decreaseSize, .previewRows): "Make Previews Smaller"
        case (.resetSize, .previewGrid), (.resetSize, .previewRows): "Default Preview Size"
        case (.increaseSize, .details): "Make Bigger"
        case (.decreaseSize, .details): "Make Smaller"
        case (.resetSize, .details): "Default Size"
        default: nil
        }
    }

    // MARK: Applying the states

    /// What `apply` needs of a menu item.
    public protocol ItemControl: AnyObject {
        var isEnabled: Bool { get set }
        var isChecked: Bool { get set }
        var title: String { get set }
        var subtitle: String { get set }
    }

    /// Sets what changed on the items the menu has, and skips the others.
    public static func apply<Item: ItemControl>(_ states: [ApplicationMenuItemState], item: (String) -> Item?) {
        for state in states {
            guard let control = item(state.id) else { continue }
            if let enabled = state.enabled, control.isEnabled != enabled {
                control.isEnabled = enabled
            }
            if let checked = state.checked, control.isChecked != checked {
                control.isChecked = checked
            }
            if let title = state.title, control.title != title {
                control.title = title
            }
            if let subtitle = state.subtitle, control.subtitle != subtitle {
                control.subtitle = subtitle
            }
        }
    }
}

extension OptionalSearchColumnKey {
    /// The column of search results View ▸ Columns' item shows or hides: Folder, or one a folder has too.
    public init?(columnCommand command: AppCommand) {
        if command == .showFolderColumn {
            self = .folder
            return
        }
        guard let key = OptionalDetailColumnKey(columnCommand: command) else { return nil }
        self.init(rawValue: key.rawValue)
    }
}

extension OptionalDetailColumnKey {
    /// The column View ▸ Columns' item shows or hides.
    public init?(columnCommand command: AppCommand) {
        switch command {
        case .showModifiedColumn: self = .modified
        case .showSizeColumn: self = .size
        case .showKindColumn: self = .kind
        case .showCategoryColumn: self = .category
        case .showCreatedColumn: self = .created
        case .showAddedColumn: self = .added
        case .showLastOpenedColumn: self = .lastOpened
        case .showDateTakenColumn: self = .dateTaken
        case .showPermissionsColumn: self = .permissions
        case .showTagsColumn: self = .tags
        default: return nil
        }
    }

    /// View ▸ Columns' item for the column.
    public var columnCommand: AppCommand {
        switch self {
        case .modified: .showModifiedColumn
        case .size: .showSizeColumn
        case .kind: .showKindColumn
        case .category: .showCategoryColumn
        case .created: .showCreatedColumn
        case .added: .showAddedColumn
        case .lastOpened: .showLastOpenedColumn
        case .dateTaken: .showDateTakenColumn
        case .permissions: .showPermissionsColumn
        case .tags: .showTagsColumn
        }
    }
}
