// The table of keyboard shortcuts: the groups Settings and Help list commands under, and every command with its
// default keys.

public enum ShortcutGroup: String, CaseIterable, Sendable, Hashable {
    case navigation
    case tabs
    case files
    case tags
    case search
    case view
    case viewer
    case standard

    /// The heading the group's commands are listed under in Settings and Help.
    public var label: String {
        switch self {
        case .navigation: "Navigation"
        case .tabs: "Windows, Tabs and Panes"
        case .files: "Files"
        case .tags: "Tags"
        case .search: "Search"
        case .view: "View"
        case .viewer: "Viewer"
        case .standard: "Standard"
        }
    }
}

/// The id of a command in the shortcut table; the raw value is its id.
public enum ShortcutCommandID: String, Codable, CaseIterable, Sendable, Hashable {
    case goBack
    case goForward
    case goEnclosingFolder
    case goHomeRootTree
    case goDocuments
    case goDesktop
    case goDownloads
    case goLibrary
    case goMacintoshHD
    case goApplications
    case goTrash
    case openLocationSheet
    case goToPage
    case rootTreeAtSelection
    case refreshOrApplySearchSort
    case focusTreePane
    case focusContentPane
    case pageUp
    case pageDown
    case halfPageUp
    case halfPageDown
    case newWindow
    case newTab
    case duplicateTab
    case closePane
    case closeTab
    case reopenClosedTab
    case selectNextTab
    case selectPreviousTab
    case openSelectionInNewTab
    case openSelectionInNewWindow
    case moveTabToNewWindow
    case mergeAllWindows
    case saveTabView
    case applyTabView1
    case applyTabView2
    case applyTabView3
    case applyTabView4
    case applyTabView5
    case saveWindowView
    case openWindowView1
    case openWindowView2
    case openWindowView3
    case openWindowView4
    case openWindowView5
    case openWindowView1InThisWindow
    case openWindowView2InThisWindow
    case openWindowView3InThisWindow
    case openWindowView4InThisWindow
    case openWindowView5InThisWindow
    case toggleTwoPanes
    case duplicatePane
    case switchToOtherPane
    case openSelectionInOtherPane
    case copyToOtherPane
    case moveToOtherPane
    case swapPanes
    case closeOtherPane
    case showFolderInOtherPane
    case goToOtherPaneFolder
    case equalizePanes
    case openSelection
    case openSelectedItem
    case editSelection
    case quickLookSelection
    case viewFile
    case deselectAll
    case invertSelection
    case calculateSize
    case renameSelection
    case duplicateSelection
    case makeAlias
    case showOriginal
    case convertImages
    case moveSelection
    case compressSelection
    case extractSelection
    case extractSelectionTo
    case newFolder
    case newFolderWithSelection
    case newTextFile
    case openTemplatesFolder
    case saveAsTemplate
    case pasteAsFile
    case trashSelection
    case deleteImmediately
    case ejectVolume
    case emptyTrash
    case copyPath
    case copyContents
    case shareSelection
    case addToCopied
    case addToCut
    case moveItemsHere
    case removeFromClipboard
    case showClipboard
    case clearClipboard
    case openInTerminal
    case showInFinder
    case toggleFavorite
    case editTags
    case removeAllTags
    case tagKey1
    case tagKey2
    case tagKey3
    case tagKey4
    case tagKey5
    case focusFileSearch
    case showLastSearchResults
    case advancedSearch
    case clearSearchConditions
    case revealInFolder
    case viewAsIcons
    case viewAsDetails
    case viewAsList
    case viewAsPreviewGrid
    case viewAsPreviewRows
    case viewAsViewer
    case togglePreviewLayout
    case compare
    case previewCaptionNone
    case previewCaptionName
    case previewCaptionDetails
    case previewCaptionsUnder
    case previewCaptionsOver
    case pictureBackgroundWindow
    case pictureBackgroundNeutralGrey
    case pictureBackgroundBlack
    case increaseSize
    case decreaseSize
    case resetSize
    case zoomToFit
    case groupByNone
    case groupByName
    case groupByModified
    case groupByCreated
    case groupByLastOpened
    case groupByAdded
    case groupByDateTaken
    case groupBySize
    case groupByKind
    case groupByCategory
    case groupByTags
    case groupByFolder
    case reverseGroupOrder
    case sortByName
    case sortByFolder
    case sortByKind
    case sortByCategory
    case sortByModified
    case sortByCreated
    case sortByAdded
    case sortByLastOpened
    case sortByDateTaken
    case sortBySize
    case sortByTags
    case toggleFoldersFirst
    case toggleHiddenFiles
    case sidecarsAsFiles
    case sidecarsFolded
    case showFolderColumn
    case showModifiedColumn
    case showSizeColumn
    case showKindColumn
    case showCategoryColumn
    case showTagsColumn
    case showCreatedColumn
    case showAddedColumn
    case showLastOpenedColumn
    case showDateTakenColumn
    case showPermissionsColumn
    case rememberFolderView
    case updateFolderView
    case revertFolderView
    case folderViewOptions
    case resetFolderView
    case manageFolderViews
    case togglePinFilter
    case toggleFilterBar
    case clearFilters
    case toggleFolderTree
    case toggleInfoPanel
    case toggleTreeFolding
    case toggleTreeShortening
    case toggleTreePinnedParents
    case toggleTreeBackButton
    case toggleTreeSingleClickExpand
    case toggleTreeFavoritesApart
    case customizeToolbar
    case showCommandPalette
    case openHelp
    case openKeyboardShortcuts
    case saveViewerFile
    case nextViewerFile
    case previousViewerFile
    case firstViewerFile
    case lastViewerFile
    case closeViewer
    case viewerEditing
    case viewerFollow
    case viewerZoom
    case viewerZoomActual
    case viewerZoom25
    case viewerZoom50
    case viewerZoom200
    case viewerZoomToFace
    case viewerZoomToPreviousFace
    case viewerZoomToFocusPoint
    case viewerRawPreview
    case viewerUseSavedEdits
    case viewerAutoAdjust
    case viewerHistogram
    case viewerExposureWarnings
    case viewerFocusPeaking
    case viewerFocusPoint
    case viewerScores
    case viewerInfo
    case viewerZoomTool
    case viewerSelectArea
    case viewerLiveText
    case viewerNavigator
    case viewerCompare
    case viewerMakeSelect
    case viewerSwapCompare
    case viewerSyncPictures
    case viewerExtendSelectionRight
    case viewerExtendSelectionLeft
    case viewerFilmstrip
    case viewerRotateRight
    case viewerRotateLeft
    case viewerTagKey1
    case viewerTagKey2
    case viewerTagKey3
    case viewerTagKey4
    case viewerTagKey5
    case viewerRemoveAllTags
    case undo
    case redo
    case cut
    case copy
    case paste
    case selectAll
    case settings
    case closeWindow
    case minimize
    case fullScreen
    case hide
    case hideOthers
    case quit
}

extension ShortcutCommands {
    /// Every shortcut command, in the table's order.
    public static let all: [ShortcutCommandDefinition] = [
        ShortcutCommandDefinition(
            id: .goBack, label: "Back", group: .navigation, defaults: ["Cmd+[", "Cmd+Left"], menuPath: "Go > Back"),
        ShortcutCommandDefinition(
            id: .goForward, label: "Forward", group: .navigation, defaults: ["Cmd+]", "Cmd+Right"],
            menuPath: "Go > Forward"),
        ShortcutCommandDefinition(
            id: .goEnclosingFolder, label: "Enclosing Folder", group: .navigation, defaults: ["Cmd+Up"],
            menuPath: "Go > Enclosing Folder"),
        ShortcutCommandDefinition(
            id: .goHomeRootTree, label: "Home", group: .navigation, defaults: ["Cmd+Shift+H"], menuPath: "Go > Home"),
        // Documents, Desktop, Downloads and Applications have Finder's keys; Library, Macintosh HD and Trash have none,
        // as in Finder (its ⇧⌘L is Library's only while ⌥ is held, and ⇧⌘C is Copy Contents here).
        ShortcutCommandDefinition(
            id: .goDocuments, label: "Documents", group: .navigation, defaults: ["Cmd+Shift+O"],
            menuPath: "Go > Documents"),
        ShortcutCommandDefinition(
            id: .goDesktop, label: "Desktop", group: .navigation, defaults: ["Cmd+Shift+D"], menuPath: "Go > Desktop"),
        ShortcutCommandDefinition(
            id: .goDownloads, label: "Downloads", group: .navigation, defaults: ["Cmd+Option+L"],
            menuPath: "Go > Downloads"),
        ShortcutCommandDefinition(
            id: .goLibrary, label: "Library", group: .navigation, defaults: [], menuPath: "Go > Library"),
        ShortcutCommandDefinition(
            id: .goMacintoshHD, label: "Macintosh HD", group: .navigation, defaults: [], menuPath: "Go > Macintosh HD"),
        ShortcutCommandDefinition(
            id: .goApplications, label: "Applications", group: .navigation, defaults: ["Cmd+Shift+A"],
            menuPath: "Go > Applications"),
        ShortcutCommandDefinition(
            id: .goTrash, label: "Trash", group: .navigation, defaults: [], menuPath: "Go > Trash"),
        ShortcutCommandDefinition(
            id: .openLocationSheet, label: "Go to Folder…", group: .navigation, defaults: ["Cmd+K", "Cmd+Shift+G"],
            menuPath: "Go > Go to Folder…"),
        // Preview's key for the same command.
        ShortcutCommandDefinition(
            id: .goToPage, label: "Go to Page…", group: .navigation, defaults: ["Cmd+Option+G"],
            menuPath: "Go > Go to Page…"),
        ShortcutCommandDefinition(
            id: .rootTreeAtSelection, label: "Use as Tree Root", group: .navigation, defaults: ["Cmd+Shift+R"],
            menuPath: "Go > Use as Tree Root"),
        ShortcutCommandDefinition(
            id: .refreshOrApplySearchSort, label: "Refresh", group: .navigation, defaults: ["Cmd+R"],
            menuPath: "View > Refresh"),
        ShortcutCommandDefinition(id: .focusTreePane, label: "Focus Folder Tree", group: .navigation, defaults: []),
        ShortcutCommandDefinition(id: .focusContentPane, label: "Focus File List", group: .navigation, defaults: []),
        ShortcutCommandDefinition(id: .pageUp, label: "Move One Page Up", group: .navigation, defaults: ["PageUp"]),
        ShortcutCommandDefinition(
            id: .pageDown, label: "Move One Page Down", group: .navigation, defaults: ["PageDown"]),
        ShortcutCommandDefinition(
            id: .halfPageUp, label: "Move Half a Page Up", group: .navigation, defaults: ["Ctrl+U"]),
        ShortcutCommandDefinition(
            id: .halfPageDown, label: "Move Half a Page Down", group: .navigation, defaults: ["Ctrl+D"]),
        ShortcutCommandDefinition(
            id: .newWindow, label: "New Window", group: .tabs, defaults: ["Cmd+N"], menuPath: "File > New Window"),
        ShortcutCommandDefinition(
            id: .newTab, label: "New Tab", group: .tabs, defaults: ["Cmd+T"], menuPath: "File > New Tab"),
        ShortcutCommandDefinition(
            id: .duplicateTab, label: "Duplicate Tab", group: .tabs, defaults: [], menuPath: "File > Duplicate Tab"),
        ShortcutCommandDefinition(
            id: .closePane, label: "Close Pane", group: .tabs, defaults: ["Cmd+W"], menuPath: "File > Close Pane"),
        // The item ⌥ shows in Close Pane's place: the whole tab at once, both its panes.
        ShortcutCommandDefinition(
            id: .closeTab, label: "Close Tab", group: .tabs, defaults: ["Cmd+Option+W"],
            menuPath: "File > Close Tab, with Option"),
        ShortcutCommandDefinition(
            id: .reopenClosedTab, label: "Reopen Closed Tab", group: .tabs, defaults: ["Cmd+Shift+T"],
            menuPath: "File > Reopen Closed Tab"),
        ShortcutCommandDefinition(
            id: .selectNextTab, label: "Show Next Tab", group: .tabs, defaults: ["Ctrl+Tab", "Cmd+Shift+]"],
            menuPath: "Window > Show Next Tab"),
        ShortcutCommandDefinition(
            id: .selectPreviousTab, label: "Show Previous Tab", group: .tabs,
            defaults: ["Ctrl+Shift+Tab", "Cmd+Shift+["], menuPath: "Window > Show Previous Tab"),
        ShortcutCommandDefinition(
            id: .openSelectionInNewTab, label: "Open in New Tab", group: .tabs, defaults: [],
            menuPath: "File > Open in New Tab"),
        ShortcutCommandDefinition(
            id: .openSelectionInNewWindow, label: "Open in New Window", group: .tabs, defaults: [],
            menuPath: "File > Open in New Window"),
        ShortcutCommandDefinition(
            id: .moveTabToNewWindow, label: "Move Tab to New Window", group: .tabs, defaults: [],
            menuPath: "Window > Move Tab to New Window"),
        ShortcutCommandDefinition(
            id: .mergeAllWindows, label: "Merge All Windows", group: .tabs, defaults: [],
            menuPath: "Window > Merge All Windows"),
        ShortcutCommandDefinition(
            id: .saveTabView, label: "Save Tab View…", group: .tabs, defaults: [],
            menuPath: "Layout > Save Tab View…"),
        // The first five tab views in the list, whatever they are called.
        ShortcutCommandDefinition(
            id: .applyTabView1, label: "Tab View 1", group: .tabs, defaults: ["Cmd+Option+1"],
            menuPath: "Layout > Tab Views"),
        ShortcutCommandDefinition(
            id: .applyTabView2, label: "Tab View 2", group: .tabs, defaults: ["Cmd+Option+2"],
            menuPath: "Layout > Tab Views"),
        ShortcutCommandDefinition(
            id: .applyTabView3, label: "Tab View 3", group: .tabs, defaults: ["Cmd+Option+3"],
            menuPath: "Layout > Tab Views"),
        ShortcutCommandDefinition(
            id: .applyTabView4, label: "Tab View 4", group: .tabs, defaults: ["Cmd+Option+4"],
            menuPath: "Layout > Tab Views"),
        ShortcutCommandDefinition(
            id: .applyTabView5, label: "Tab View 5", group: .tabs, defaults: ["Cmd+Option+5"],
            menuPath: "Layout > Tab Views"),
        ShortcutCommandDefinition(
            id: .saveWindowView, label: "Save Window View…", group: .tabs, defaults: [],
            menuPath: "Layout > Save Window View…"),
        // The first five window views in the list, whatever they are called. No keys to begin with, as a whole window
        // is opened from a view far less often than a tab is given one; each can be given one in Settings → Shortcuts.
        ShortcutCommandDefinition(
            id: .openWindowView1, label: "Window View 1", group: .tabs, defaults: [],
            menuPath: "Layout > Window Views"),
        ShortcutCommandDefinition(
            id: .openWindowView2, label: "Window View 2", group: .tabs, defaults: [],
            menuPath: "Layout > Window Views"),
        ShortcutCommandDefinition(
            id: .openWindowView3, label: "Window View 3", group: .tabs, defaults: [],
            menuPath: "Layout > Window Views"),
        ShortcutCommandDefinition(
            id: .openWindowView4, label: "Window View 4", group: .tabs, defaults: [],
            menuPath: "Layout > Window Views"),
        ShortcutCommandDefinition(
            id: .openWindowView5, label: "Window View 5", group: .tabs, defaults: [],
            menuPath: "Layout > Window Views"),
        // The same five in place of the window the menu acts on: the items ⌥ shows in their place, with no keys to
        // begin with either.
        ShortcutCommandDefinition(
            id: .openWindowView1InThisWindow, label: "Window View 1 in This Window", group: .tabs, defaults: [],
            menuPath: "Layout > Window Views, with Option"),
        ShortcutCommandDefinition(
            id: .openWindowView2InThisWindow, label: "Window View 2 in This Window", group: .tabs, defaults: [],
            menuPath: "Layout > Window Views, with Option"),
        ShortcutCommandDefinition(
            id: .openWindowView3InThisWindow, label: "Window View 3 in This Window", group: .tabs, defaults: [],
            menuPath: "Layout > Window Views, with Option"),
        ShortcutCommandDefinition(
            id: .openWindowView4InThisWindow, label: "Window View 4 in This Window", group: .tabs, defaults: [],
            menuPath: "Layout > Window Views, with Option"),
        ShortcutCommandDefinition(
            id: .openWindowView5InThisWindow, label: "Window View 5 in This Window", group: .tabs, defaults: [],
            menuPath: "Layout > Window Views, with Option"),
        ShortcutCommandDefinition(
            id: .toggleTwoPanes, label: "Two Panes", group: .tabs, defaults: ["Cmd+\\"],
            menuPath: "View > Two Panes"),
        ShortcutCommandDefinition(
            id: .duplicatePane, label: "Duplicate Pane", group: .tabs, defaults: [],
            menuPath: "View > Duplicate Pane"),
        ShortcutCommandDefinition(
            id: .switchToOtherPane, label: "Switch to Other Pane", group: .tabs, defaults: [],
            menuPath: "Window > Switch to Other Pane"),
        ShortcutCommandDefinition(
            id: .openSelectionInOtherPane, label: "Open in Other Pane", group: .tabs,
            defaults: ["Cmd+Option+Down"],
            menuPath: "File > Open in Other Pane"),
        ShortcutCommandDefinition(
            id: .copyToOtherPane, label: "Copy to Other Pane", group: .tabs, defaults: ["F5"],
            menuPath: "Edit > Copy to Other Pane"),
        ShortcutCommandDefinition(
            id: .moveToOtherPane, label: "Move to Other Pane", group: .tabs, defaults: ["F6"],
            menuPath: "Edit > Move to Other Pane"),
        ShortcutCommandDefinition(
            id: .swapPanes, label: "Swap Panes", group: .tabs, defaults: ["Cmd+U"], menuPath: "View > Swap Panes"),
        ShortcutCommandDefinition(
            id: .closeOtherPane, label: "Close Other Pane", group: .tabs, defaults: [],
            menuPath: "View > Close Other Pane"),
        ShortcutCommandDefinition(
            id: .showFolderInOtherPane, label: "Show This Folder in Other Pane", group: .tabs, defaults: [],
            menuPath: "Go > Show This Folder in Other Pane"),
        ShortcutCommandDefinition(
            id: .goToOtherPaneFolder, label: "Go to Other Pane\u{2019}s Folder", group: .tabs, defaults: [],
            menuPath: "Go > Go to Other Pane\u{2019}s Folder"),
        ShortcutCommandDefinition(
            id: .equalizePanes, label: "Make Panes Equal Width", group: .tabs, defaults: [],
            menuPath: "View > Make Panes Equal Width"),
        ShortcutCommandDefinition(
            id: .openSelection, label: "Open", group: .files, defaults: ["Cmd+O"], menuPath: "File > Open"),
        ShortcutCommandDefinition(
            id: .openSelectedItem, label: "Open Selected Item", group: .files, defaults: ["Cmd+Down"]),
        ShortcutCommandDefinition(
            id: .editSelection, label: "Edit in Text Editor", group: .files, defaults: ["Cmd+E"],
            menuPath: "File > Edit in Text Editor"),
        ShortcutCommandDefinition(
            id: .quickLookSelection, label: "Quick Look", group: .files, defaults: ["Cmd+Y"],
            menuPath: "File > Quick Look", alsoAllowed: ["Space"]),
        ShortcutCommandDefinition(
            id: .viewFile, label: "Open in Viewer", group: .files, defaults: ["Space"],
            menuPath: "File > Open in Viewer"),
        ShortcutCommandDefinition(
            id: .deselectAll, label: "Deselect All", group: .files, defaults: ["Cmd+Option+A"],
            menuPath: "Edit > Deselect All"),
        ShortcutCommandDefinition(
            id: .invertSelection, label: "Invert Selection", group: .files, defaults: [],
            menuPath: "Edit > Invert Selection"),
        ShortcutCommandDefinition(
            id: .calculateSize, label: "Calculate Size", group: .files, defaults: [], menuPath: "File > Calculate Size"),
        ShortcutCommandDefinition(
            id: .renameSelection, label: "Rename", group: .files, defaults: ["F2"], menuPath: "File > Rename"),
        ShortcutCommandDefinition(
            id: .duplicateSelection, label: "Duplicate", group: .files, defaults: ["Cmd+D"],
            menuPath: "File > Duplicate"),
        // Make Alias has Finder's ⌃⌘A. Show Original has no key, as Finder's ⌘R is Refresh here; one can be given in
        // Settings.
        ShortcutCommandDefinition(
            id: .makeAlias, label: "Make Alias", group: .files, defaults: ["Ctrl+Cmd+A"],
            menuPath: "File > Make Alias"),
        ShortcutCommandDefinition(
            id: .showOriginal, label: "Show Original", group: .files, defaults: [], menuPath: "File > Show Original"),
        ShortcutCommandDefinition(
            id: .convertImages, label: "Convert Images\u{2026}", group: .files, defaults: [],
            menuPath: "File > Convert Images\u{2026}"),
        ShortcutCommandDefinition(
            id: .moveSelection, label: "Move to…", group: .files, defaults: ["Cmd+Shift+M"], menuPath: "File > Move to…"
        ),
        // No keys of their own, as in Finder; one can be given in Settings.
        ShortcutCommandDefinition(
            id: .compressSelection, label: "Compress", group: .files, defaults: [], menuPath: "File > Compress"),
        ShortcutCommandDefinition(
            id: .extractSelection, label: "Extract", group: .files, defaults: [], menuPath: "File > Extract"),
        ShortcutCommandDefinition(
            id: .extractSelectionTo, label: "Extract To…", group: .files, defaults: [],
            menuPath: "File > Extract To…"),
        ShortcutCommandDefinition(
            id: .newFolder, label: "New Folder", group: .files, defaults: ["Cmd+Shift+N"], menuPath: "File > New Folder"
        ),
        ShortcutCommandDefinition(
            id: .newFolderWithSelection, label: "New Folder with Selection", group: .files, defaults: ["Ctrl+Cmd+N"],
            menuPath: "File > New Folder with Selection"),
        ShortcutCommandDefinition(
            id: .newTextFile, label: "New Text File", group: .files, defaults: [],
            menuPath: "File > New File > Text File"),
        ShortcutCommandDefinition(
            id: .openTemplatesFolder, label: "Open Templates Folder", group: .files, defaults: [],
            menuPath: "File > New File > Open Templates Folder"),
        ShortcutCommandDefinition(
            id: .saveAsTemplate, label: "Save as Template", group: .files, defaults: [],
            menuPath: "File > Save as Template"),
        ShortcutCommandDefinition(
            id: .pasteAsFile, label: "Paste as File", group: .files, defaults: ["Cmd+Shift+V"],
            menuPath: "Edit > Paste as File"),
        ShortcutCommandDefinition(
            id: .trashSelection, label: "Move to Trash", group: .files, defaults: ["Cmd+Backspace"],
            menuPath: "File > Move to Trash"),
        // Finder's key and place: the item ⌥ shows in Move to Trash's, for what is in the Trash. It always asks first.
        ShortcutCommandDefinition(
            id: .deleteImmediately, label: "Delete Immediately…", group: .files, defaults: ["Cmd+Option+Backspace"],
            menuPath: "File > Delete Immediately…"),
        ShortcutCommandDefinition(
            id: .ejectVolume, label: "Eject", group: .files, defaults: [], menuPath: "File > Eject"),
        ShortcutCommandDefinition(
            id: .emptyTrash, label: "Empty Trash…", group: .files, defaults: ["Cmd+Shift+Backspace"],
            menuPath: "File Trail > Empty Trash…"),
        ShortcutCommandDefinition(
            id: .copyPath, label: "Copy Path", group: .files, defaults: ["Cmd+Option+C"], menuPath: "Edit > Copy Path"),
        ShortcutCommandDefinition(
            id: .copyContents, label: "Copy Contents", group: .files, defaults: ["Cmd+Shift+C"],
            menuPath: "Edit > Copy Contents"),
        ShortcutCommandDefinition(
            id: .shareSelection, label: "Share\u{2026}", group: .files, defaults: [], menuPath: "File > Share\u{2026}"),
        ShortcutCommandDefinition(
            id: .addToCopied, label: "Add to Copied Items", group: .files, defaults: ["Ctrl+Cmd+C"],
            menuPath: "Edit > Add to Copied Items"),
        ShortcutCommandDefinition(
            id: .addToCut, label: "Add to Cut Items", group: .files, defaults: ["Ctrl+Cmd+X"],
            menuPath: "Edit > Add to Cut Items"),
        ShortcutCommandDefinition(
            id: .moveItemsHere, label: "Move Items Here", group: .files, defaults: ["Cmd+Option+V"],
            menuPath: "Edit > Move Items Here"),
        ShortcutCommandDefinition(
            id: .removeFromClipboard, label: "Remove from Clipboard", group: .files, defaults: [],
            menuPath: "Edit > Remove from Clipboard"),
        ShortcutCommandDefinition(
            id: .showClipboard, label: "Show Clipboard", group: .files, defaults: [],
            menuPath: "Edit > Show Clipboard"),
        ShortcutCommandDefinition(
            id: .clearClipboard, label: "Clear Clipboard", group: .files, defaults: [],
            menuPath: "Edit > Clear Clipboard"),
        ShortcutCommandDefinition(
            id: .openInTerminal, label: "Open in Terminal", group: .files, defaults: ["Cmd+Option+T"],
            menuPath: "File > Open in Terminal"),
        ShortcutCommandDefinition(
            id: .showInFinder, label: "Show in Finder", group: .files, defaults: [], menuPath: "File > Show in Finder"),
        ShortcutCommandDefinition(
            id: .toggleFavorite, label: "Add to Favorites", group: .files, defaults: ["Ctrl+Cmd+T"],
            menuPath: "File > Add to Favorites"),
        ShortcutCommandDefinition(
            id: .editTags, label: "Tags\u{2026}", group: .tags, defaults: [], menuPath: "File > Tags\u{2026}"),
        // ⌥0 beside the tag keys' ⌥1 to ⌥5, which it undoes; ⌥ with a letter or a digit is enough, as for them.
        ShortcutCommandDefinition(
            id: .removeAllTags, label: "Remove All Tags", group: .tags, defaults: ["Option+0"],
            menuPath: "File > Remove All Tags",
            optionIsEnough: true),
        // Five places for the user's own tags, each put on by its key (Settings → Shortcuts → Tags): Finder's first five
        // colors on ⌥1 to ⌥5 to begin with (`TagKeys.defaultColors`), so culling with them needs no visit to Settings.
        // ⌥ with a letter or a digit is enough for them, as nothing types it into a list.
        ShortcutCommandDefinition(
            id: .tagKey1, label: "Tag Key 1", group: .tags, defaults: ["Option+1"], optionIsEnough: true),
        ShortcutCommandDefinition(
            id: .tagKey2, label: "Tag Key 2", group: .tags, defaults: ["Option+2"], optionIsEnough: true),
        ShortcutCommandDefinition(
            id: .tagKey3, label: "Tag Key 3", group: .tags, defaults: ["Option+3"], optionIsEnough: true),
        ShortcutCommandDefinition(
            id: .tagKey4, label: "Tag Key 4", group: .tags, defaults: ["Option+4"], optionIsEnough: true),
        ShortcutCommandDefinition(
            id: .tagKey5, label: "Tag Key 5", group: .tags, defaults: ["Option+5"], optionIsEnough: true),
        ShortcutCommandDefinition(
            id: .focusFileSearch, label: "Find Files…", group: .search, defaults: ["Cmd+F"],
            menuPath: "Edit > Find Files…"),
        ShortcutCommandDefinition(
            id: .showLastSearchResults, label: "Show Last Search Results", group: .search, defaults: [],
            menuPath: "Edit > Show Last Search Results"),
        ShortcutCommandDefinition(
            id: .advancedSearch, label: "Advanced Search…", group: .search, defaults: ["Cmd+Option+F"],
            menuPath: "Edit > Advanced Search…"),
        ShortcutCommandDefinition(
            id: .clearSearchConditions, label: "Clear Search Conditions", group: .search, defaults: [],
            menuPath: "Edit > Clear Search Conditions"),
        ShortcutCommandDefinition(
            id: .revealInFolder, label: "Reveal in Folder", group: .search, defaults: [],
            menuPath: "File > Reveal in Folder"),
        ShortcutCommandDefinition(
            id: .viewAsIcons, label: "View as Icons", group: .view, defaults: ["Cmd+1"], menuPath: "View > as Icons"),
        ShortcutCommandDefinition(
            id: .viewAsDetails, label: "View as List", group: .view, defaults: ["Cmd+2"], menuPath: "View > as List"),
        ShortcutCommandDefinition(
            id: .viewAsList, label: "View as Compact List", group: .view, defaults: ["Cmd+3"],
            menuPath: "View > as Compact List"),
        ShortcutCommandDefinition(
            id: .viewAsPreviewGrid, label: "View as Preview Grid", group: .view, defaults: ["Cmd+4"],
            menuPath: "View > as Preview Grid"),
        ShortcutCommandDefinition(
            id: .viewAsPreviewRows, label: "View as Preview Rows", group: .view, defaults: ["Cmd+5"],
            menuPath: "View > as Preview Rows"),
        // The sixth view, the next key after the five; Finder's Gallery view is its ⌘4, which is Preview Grid here
        // (the owner, 2026-12-04).
        ShortcutCommandDefinition(
            id: .viewAsViewer, label: "View as Viewer", group: .view, defaults: ["Cmd+6"], menuPath: "View > as Viewer"),
        // The one preview view to the other: no key until one is chosen. Their captions and what is behind their
        // pictures and the viewer's are chosen once and left, so they are never given a key (`keyless`).
        ShortcutCommandDefinition(
            id: .togglePreviewLayout, label: "Switch Preview Grid and Rows", group: .view, defaults: [],
            menuPath: "View > Switch Preview Grid and Rows"),
        // Compare from the list, beside Quick Look's ⌘Y; ⌥⌘Y is Finder's Quick Look slideshow
        // (the owner, 2026-12-04). C stays the viewer's own (`viewerCompare`), shown on this row.
        ShortcutCommandDefinition(
            id: .compare, label: "Compare", group: .view, defaults: ["Ctrl+Cmd+Y"], menuPath: "View > Compare"),
        ShortcutCommandDefinition(
            id: .previewCaptionNone, label: "Captions: None", group: .view, defaults: [],
            menuPath: "View > Captions > None", keyless: true),
        ShortcutCommandDefinition(
            id: .previewCaptionName, label: "Captions: Name", group: .view, defaults: [],
            menuPath: "View > Captions > Name", keyless: true),
        ShortcutCommandDefinition(
            id: .previewCaptionDetails, label: "Captions: Details", group: .view, defaults: [],
            menuPath: "View > Captions > Details", keyless: true),
        ShortcutCommandDefinition(
            id: .previewCaptionsUnder, label: "Captions Below", group: .view, defaults: [],
            menuPath: "View > Captions > Below", keyless: true),
        ShortcutCommandDefinition(
            id: .previewCaptionsOver, label: "Captions On Top", group: .view, defaults: [],
            menuPath: "View > Captions > On Top", keyless: true),
        ShortcutCommandDefinition(
            id: .pictureBackgroundWindow, label: "Background Behind Pictures: Window", group: .view, defaults: [],
            menuPath: "View > Background Behind Pictures > Window", keyless: true),
        ShortcutCommandDefinition(
            id: .pictureBackgroundNeutralGrey, label: "Background Behind Pictures: Neutral Grey", group: .view,
            defaults: [], menuPath: "View > Background Behind Pictures > Neutral Grey", keyless: true),
        ShortcutCommandDefinition(
            id: .pictureBackgroundBlack, label: "Background Behind Pictures: Black", group: .view, defaults: [],
            menuPath: "View > Background Behind Pictures > Black", keyless: true),
        // ⌘+ is pressed as ⌘= on most keyboards, so ⌘= is its other key.
        ShortcutCommandDefinition(
            id: .increaseSize, label: "Make Bigger", group: .view, defaults: ["Cmd+Plus", "Cmd+="],
            menuPath: "View > Make Bigger"),
        ShortcutCommandDefinition(
            id: .decreaseSize, label: "Make Smaller", group: .view, defaults: ["Cmd+-"],
            menuPath: "View > Make Smaller"),
        ShortcutCommandDefinition(
            id: .resetSize, label: "Default Size", group: .view, defaults: ["Cmd+0"], menuPath: "View > Default Size"),
        // Preview's key for the same command.
        ShortcutCommandDefinition(
            id: .zoomToFit, label: "Zoom to Fit", group: .view, defaults: ["Cmd+9"], menuPath: "View > Zoom to Fit"),
        ShortcutCommandDefinition(
            id: .groupByNone, label: "Group by None", group: .view, defaults: [],
            menuPath: "View > Group By > None"),
        ShortcutCommandDefinition(
            id: .groupByName, label: "Group by Name", group: .view, defaults: [],
            menuPath: "View > Group By > Name"),
        ShortcutCommandDefinition(
            id: .groupByModified, label: "Group by Date Modified", group: .view, defaults: [],
            menuPath: "View > Group By > Date Modified"),
        ShortcutCommandDefinition(
            id: .groupByCreated, label: "Group by Date Created", group: .view, defaults: [],
            menuPath: "View > Group By > Date Created"),
        ShortcutCommandDefinition(
            id: .groupByLastOpened, label: "Group by Date Last Opened", group: .view, defaults: [],
            menuPath: "View > Group By > Date Last Opened"),
        ShortcutCommandDefinition(
            id: .groupByAdded, label: "Group by Date Added", group: .view, defaults: [],
            menuPath: "View > Group By > Date Added"),
        ShortcutCommandDefinition(
            id: .groupByDateTaken, label: "Group by Date Taken", group: .view, defaults: [],
            menuPath: "View > Group By > Date Taken"),
        ShortcutCommandDefinition(
            id: .groupBySize, label: "Group by Size", group: .view, defaults: [],
            menuPath: "View > Group By > Size"),
        ShortcutCommandDefinition(
            id: .groupByKind, label: "Group by Kind", group: .view, defaults: [],
            menuPath: "View > Group By > Kind"),
        ShortcutCommandDefinition(
            id: .groupByCategory, label: "Group by Category", group: .view, defaults: [],
            menuPath: "View > Group By > Category"),
        ShortcutCommandDefinition(
            id: .groupByTags, label: "Group by Tags", group: .view, defaults: [],
            menuPath: "View > Group By > Tags"),
        ShortcutCommandDefinition(
            id: .groupByFolder, label: "Group by Folder", group: .view, defaults: [],
            menuPath: "View > Group By > Folder"),
        ShortcutCommandDefinition(
            id: .reverseGroupOrder, label: "Reverse Group Order", group: .view, defaults: [],
            menuPath: "View > Group By > Reverse Group Order"),
        ShortcutCommandDefinition(
            id: .sortByName, label: "Sort by Name", group: .view, defaults: [], menuPath: "View > Sort By > Name"),
        ShortcutCommandDefinition(
            id: .sortByFolder, label: "Sort by Folder", group: .view, defaults: [], menuPath: "View > Sort By > Folder"),
        ShortcutCommandDefinition(
            id: .sortByModified, label: "Sort by Date Modified", group: .view, defaults: [],
            menuPath: "View > Sort By > Date Modified"),
        ShortcutCommandDefinition(
            id: .sortByCreated, label: "Sort by Date Created", group: .view, defaults: [],
            menuPath: "View > Sort By > Date Created"),
        ShortcutCommandDefinition(
            id: .sortByLastOpened, label: "Sort by Date Last Opened", group: .view, defaults: [],
            menuPath: "View > Sort By > Date Last Opened"),
        ShortcutCommandDefinition(
            id: .sortByAdded, label: "Sort by Date Added", group: .view, defaults: [],
            menuPath: "View > Sort By > Date Added"),
        ShortcutCommandDefinition(
            id: .sortByDateTaken, label: "Sort by Date Taken", group: .view, defaults: [],
            menuPath: "View > Sort By > Date Taken"),
        ShortcutCommandDefinition(
            id: .sortBySize, label: "Sort by Size", group: .view, defaults: [], menuPath: "View > Sort By > Size"),
        ShortcutCommandDefinition(
            id: .sortByKind, label: "Sort by Kind", group: .view, defaults: [], menuPath: "View > Sort By > Kind"),
        ShortcutCommandDefinition(
            id: .sortByCategory, label: "Sort by Category", group: .view, defaults: [],
            menuPath: "View > Sort By > Category"),
        ShortcutCommandDefinition(
            id: .sortByTags, label: "Sort by Tags", group: .view, defaults: [], menuPath: "View > Sort By > Tags"),
        ShortcutCommandDefinition(
            id: .toggleFoldersFirst, label: "Folders First", group: .view, defaults: [],
            menuPath: "View > Folders First", keyless: true),
        ShortcutCommandDefinition(
            id: .toggleHiddenFiles, label: "Hidden Files", group: .view, defaults: ["Cmd+Shift+."],
            menuPath: "View > Hidden Files"),
        // How a pane shows a picture's sidecar files, and the List's columns: chosen once and left (`keyless`).
        ShortcutCommandDefinition(
            id: .sidecarsAsFiles, label: "Sidecar Files: Show as Files", group: .view, defaults: [],
            menuPath: "View > Sidecar Files > Show as Files", keyless: true),
        ShortcutCommandDefinition(
            id: .sidecarsFolded, label: "Sidecar Files: Fold into Pictures", group: .view, defaults: [],
            menuPath: "View > Sidecar Files > Fold into Pictures", keyless: true),
        ShortcutCommandDefinition(
            id: .showFolderColumn, label: "Folder Column", group: .view, defaults: [],
            menuPath: "View > Columns > Folder", keyless: true),
        ShortcutCommandDefinition(
            id: .showModifiedColumn, label: "Date Modified Column", group: .view, defaults: [],
            menuPath: "View > Columns > Date Modified", keyless: true),
        ShortcutCommandDefinition(
            id: .showCreatedColumn, label: "Date Created Column", group: .view, defaults: [],
            menuPath: "View > Columns > Date Created", keyless: true),
        ShortcutCommandDefinition(
            id: .showLastOpenedColumn, label: "Date Last Opened Column", group: .view, defaults: [],
            menuPath: "View > Columns > Date Last Opened", keyless: true),
        ShortcutCommandDefinition(
            id: .showAddedColumn, label: "Date Added Column", group: .view, defaults: [],
            menuPath: "View > Columns > Date Added", keyless: true),
        ShortcutCommandDefinition(
            id: .showDateTakenColumn, label: "Date Taken Column", group: .view, defaults: [],
            menuPath: "View > Columns > Date Taken", keyless: true),
        ShortcutCommandDefinition(
            id: .showSizeColumn, label: "Size Column", group: .view, defaults: [],
            menuPath: "View > Columns > Size", keyless: true),
        ShortcutCommandDefinition(
            id: .showKindColumn, label: "Kind Column", group: .view, defaults: [],
            menuPath: "View > Columns > Kind", keyless: true),
        ShortcutCommandDefinition(
            id: .showCategoryColumn, label: "Category Column", group: .view, defaults: [],
            menuPath: "View > Columns > Category", keyless: true),
        ShortcutCommandDefinition(
            id: .showTagsColumn, label: "Tags Column", group: .view, defaults: [],
            menuPath: "View > Columns > Tags", keyless: true),
        ShortcutCommandDefinition(
            id: .showPermissionsColumn, label: "Permissions Column", group: .view, defaults: [],
            menuPath: "View > Columns > Permissions", keyless: true),
        ShortcutCommandDefinition(
            id: .rememberFolderView, label: "Remember View for This Folder", group: .view, defaults: [],
            menuPath: "Layout > Remember View for This Folder"),
        ShortcutCommandDefinition(
            id: .updateFolderView, label: "Update Folder View", group: .view, defaults: [],
            menuPath: "Layout > Update Folder View", keyless: true),
        ShortcutCommandDefinition(
            id: .revertFolderView, label: "Revert to Saved View", group: .view, defaults: [],
            menuPath: "Layout > Revert to Saved View", keyless: true),
        ShortcutCommandDefinition(
            id: .folderViewOptions, label: "Folder View Options…", group: .view, defaults: ["Cmd+J"],
            menuPath: "Layout > Folder View Options…"),
        ShortcutCommandDefinition(
            id: .resetFolderView, label: "Reset Folder View", group: .view, defaults: [],
            menuPath: "Layout > Reset Folder View"),
        ShortcutCommandDefinition(
            id: .manageFolderViews, label: "Manage Folder Views…", group: .view, defaults: [],
            menuPath: "Layout > Manage Folder Views…", keyless: true),
        // Pin Filter's row, under its new name, so a key set for it keeps working.
        ShortcutCommandDefinition(
            id: .togglePinFilter, label: "Add Name to Filters", group: .view, defaults: [],
            menuPath: "View > Add Name to Filters"),
        ShortcutCommandDefinition(
            id: .toggleFilterBar, label: "Filters", group: .view, defaults: ["Cmd+Shift+F"],
            menuPath: "View > Show Filters"),
        ShortcutCommandDefinition(
            id: .clearFilters, label: "Clear Filters", group: .view, defaults: [], menuPath: "View > Clear Filters"),
        ShortcutCommandDefinition(
            id: .toggleFolderTree, label: "Folder Tree", group: .view, defaults: ["Ctrl+Cmd+S"],
            menuPath: "View > Hide Folder Tree"),
        ShortcutCommandDefinition(
            id: .toggleInfoPanel, label: "Info Panel", group: .view, defaults: ["Cmd+I"], menuPath: "View > Info Panel"),
        ShortcutCommandDefinition(
            id: .toggleTreeFolding, label: "Fold Folders You’ve Left", group: .view, defaults: [],
            menuPath: "View > Folder Tree > Fold Folders You’ve Left"),
        ShortcutCommandDefinition(
            id: .toggleTreeShortening, label: "Shorten Long Folders", group: .view, defaults: [],
            menuPath: "View > Folder Tree > Shorten Long Folders"),
        ShortcutCommandDefinition(
            id: .toggleTreePinnedParents, label: "Pin Parent Folders While Scrolling", group: .view, defaults: [],
            menuPath: "View > Folder Tree > Pin Parent Folders While Scrolling", keyless: true),
        ShortcutCommandDefinition(
            id: .toggleTreeBackButton, label: "Button Back to Your Folder", group: .view, defaults: [],
            menuPath: "View > Folder Tree > Button Back to Your Folder", keyless: true),
        ShortcutCommandDefinition(
            id: .toggleTreeSingleClickExpand, label: "Expand Folders with a Single Click", group: .view, defaults: [],
            menuPath: "View > Folder Tree > Expand Folders with a Single Click", keyless: true),
        ShortcutCommandDefinition(
            id: .toggleTreeFavoritesApart, label: "Favorites in Their Own Section", group: .view, defaults: [],
            menuPath: "View > Folder Tree > Favorites in Their Own Section", keyless: true),
        ShortcutCommandDefinition(
            id: .customizeToolbar, label: "Customize Toolbar…", group: .view, defaults: [],
            menuPath: "View > Customize Toolbar…", keyless: true),
        ShortcutCommandDefinition(
            id: .showCommandPalette, label: "Command Palette…", group: .view, defaults: ["Cmd+Shift+P"],
            menuPath: "View > Command Palette…"),
        ShortcutCommandDefinition(
            id: .openHelp, label: "File Trail Help", group: .view, defaults: [], menuPath: "Help > File Trail Help"),
        ShortcutCommandDefinition(
            id: .openKeyboardShortcuts, label: "Quick Reference", group: .view, defaults: [],
            menuPath: "Help > Quick Reference", keyless: true),
        // The viewer's own keys, taken while it has the keyboard; its Picture menu and ⋯ show them. A letter on its own and ← →
        // are theirs only there (`ShortcutCommands.isViewerOnlyKey`), and text being edited keeps them.
        ShortcutCommandDefinition(id: .saveViewerFile, label: "Save File", group: .viewer, defaults: ["Cmd+S"]),
        ShortcutCommandDefinition(
            id: .nextViewerFile, label: "Next Item", group: .viewer, defaults: ["Right", "Cmd+Option+]"]),
        ShortcutCommandDefinition(
            id: .previousViewerFile, label: "Previous Item", group: .viewer, defaults: ["Left", "Cmd+Option+["]),
        // What the viewer's bar does with a click, and Esc, for a key of one's own: none to begin with (the owner,
        // 2026-12-04). Esc still closes the viewer whatever Close Viewer is given.
        ShortcutCommandDefinition(id: .firstViewerFile, label: "First Item", group: .viewer, defaults: []),
        ShortcutCommandDefinition(id: .lastViewerFile, label: "Last Item", group: .viewer, defaults: []),
        ShortcutCommandDefinition(id: .closeViewer, label: "Close Viewer", group: .viewer, defaults: []),
        ShortcutCommandDefinition(id: .viewerEditing, label: "Read or Edit", group: .viewer, defaults: []),
        ShortcutCommandDefinition(id: .viewerFollow, label: "Follow", group: .viewer, defaults: []),
        // The picture's tools: Z and C are Lightroom's keys for Zoom and Compare, the rest a letter of the tool's name
        // (J for the JPEG the camera put in a RAW).
        // Z zooms to the zoom last chosen in the pane, 100% at first (the owner, 2026-12-04), as Lightroom's Z goes back
        // to the Navigator's zoom, and to the area drawn with Select Area (2026-12-06); 100% itself has a row of its own, ⌃Z, the Z keys being the zoom's (the owner,
        // 2026-12-04): no command has it, and ⌃Z is no undo on the Mac.
        ShortcutCommandDefinition(
            id: .viewerZoom, label: "Zoom to Fit or Last Zoom", group: .viewer, defaults: ["Z"]),
        ShortcutCommandDefinition(
            id: .viewerZoomActual, label: "Zoom to 100% or to Fit", group: .viewer, defaults: ["Ctrl+Z"]),
        // Scales of their own, with no keys to begin with: 200% to look closer than 100%, 50% and 25% to see more.
        ShortcutCommandDefinition(id: .viewerZoom25, label: "Zoom to 25%", group: .viewer, defaults: []),
        ShortcutCommandDefinition(id: .viewerZoom50, label: "Zoom to 50%", group: .viewer, defaults: []),
        ShortcutCommandDefinition(id: .viewerZoom200, label: "Zoom to 200%", group: .viewer, defaults: []),
        // ⇧ beside Z, as ⇧S is beside S: no other app's key for it to follow.
        ShortcutCommandDefinition(
            id: .viewerZoomToFace, label: "Zoom to Next Face or Subject", group: .viewer,
            defaults: ["Shift+Z"]),
        // ⌥ for the other way, as ⌥⇥ goes back where ⇥ goes on in many apps; no command has ⌥⇧Z.
        ShortcutCommandDefinition(
            id: .viewerZoomToPreviousFace, label: "Zoom to Previous Face or Subject", group: .viewer,
            defaults: ["Option+Shift+Z"]),
        // ⇧ beside A, as ⇧Z is beside Z (the owner, 2026-12-05).
        ShortcutCommandDefinition(
            id: .viewerZoomToFocusPoint, label: "Zoom to Focus Point", group: .viewer, defaults: ["Shift+A"]),
        ShortcutCommandDefinition(
            id: .viewerRawPreview, label: "Embedded JPEG", group: .viewer, defaults: ["J"]),
        // How a pane's RAWs are rendered: no keys to begin with, as none was asked for; Settings may give them some.
        ShortcutCommandDefinition(id: .viewerUseSavedEdits, label: "Use Saved Edits", group: .viewer, defaults: []),
        ShortcutCommandDefinition(id: .viewerAutoAdjust, label: "Auto-Adjust", group: .viewer, defaults: []),
        ShortcutCommandDefinition(id: .viewerHistogram, label: "Histogram", group: .viewer, defaults: ["H"]),
        ShortcutCommandDefinition(
            id: .viewerExposureWarnings, label: "Exposure Warnings", group: .viewer, defaults: ["E"]),
        // ⌃P: P is left for a Pick, and no command has ⌃P; never over text being edited, as it shows over a picture.
        ShortcutCommandDefinition(
            id: .viewerFocusPeaking, label: "Focus Peaking", group: .viewer, defaults: ["Ctrl+P"]),
        // A for the camera's AF point, Q for quality (the owner, 2026-12-05); P was left beside Focus Peaking's ⌃P.
        ShortcutCommandDefinition(id: .viewerFocusPoint, label: "Focus Point", group: .viewer, defaults: ["A"]),
        ShortcutCommandDefinition(id: .viewerScores, label: "Scores", group: .viewer, defaults: ["Q"]),
        ShortcutCommandDefinition(id: .viewerInfo, label: "Info over Picture", group: .viewer, defaults: ["I"]),
        // The pointer tools (the owner, 2026-12-06). Zoom Tool has no key: it is chosen once and left, as the Navigator
        // is. M is the marquee's key in most picture editors.
        ShortcutCommandDefinition(id: .viewerZoomTool, label: "Zoom Tool", group: .viewer, defaults: []),
        ShortcutCommandDefinition(id: .viewerSelectArea, label: "Select Area", group: .viewer, defaults: ["M"]),
        // T for text, a viewer key as H and E are; ⌘T (New Tab) is untouched (the owner, 2026-12-05).
        ShortcutCommandDefinition(id: .viewerLiveText, label: "Live Text", group: .viewer, defaults: ["T"]),
        // No key: none was asked for.
        ShortcutCommandDefinition(id: .viewerNavigator, label: "Navigator", group: .viewer, defaults: []),
        ShortcutCommandDefinition(id: .viewerCompare, label: "Compare", group: .viewer, defaults: ["C"]),
        // Compare's moves, Lightroom's Make Select and Swap: S for Select, and ⇧S beside it.
        ShortcutCommandDefinition(id: .viewerMakeSelect, label: "Make Select", group: .viewer, defaults: ["S"]),
        ShortcutCommandDefinition(
            id: .viewerSwapCompare, label: "Swap Select and Candidate", group: .viewer, defaults: ["Shift+S"]),
        // L, the Z keys being the zoom's (the owner, 2026-12-04, replacing ⌥Z; 2026-12-05 for Sync Pictures); ⌥ and
        // a letter may still be given it in Settings.
        ShortcutCommandDefinition(
            id: .viewerSyncPictures, label: "Sync Pictures", group: .viewer, defaults: ["L"], optionIsEnough: true),
        // ⇧ and an arrow extend the selection as they extend a list's (the owner, 2026-12-04): from the file shown, the
        // next comes in, and back toward it the last goes; the Viewer shows what is selected, together.
        ShortcutCommandDefinition(
            id: .viewerExtendSelectionRight, label: "Extend Selection Right", group: .viewer, defaults: ["Shift+Right"]),
        ShortcutCommandDefinition(
            id: .viewerExtendSelectionLeft, label: "Extend Selection Left", group: .viewer, defaults: ["Shift+Left"]),
        ShortcutCommandDefinition(id: .viewerFilmstrip, label: "Filmstrip", group: .viewer, defaults: ["F"]),
        // ⌘R is Refresh, so Preview's rotate keys can't be used.
        ShortcutCommandDefinition(id: .viewerRotateRight, label: "Rotate Right", group: .viewer, defaults: ["R"]),
        ShortcutCommandDefinition(id: .viewerRotateLeft, label: "Rotate Left", group: .viewer, defaults: ["Shift+R"]),
        // Each tag key, and Remove All Tags, with a key of its own in the viewer: the slot's tag, chosen under Tags, and
        // a key that may be a letter on its own, as the viewer never filters. No key to begin with.
        ShortcutCommandDefinition(
            id: .viewerTagKey1, label: "Tag Key 1 in Viewer", group: .viewer, defaults: [], optionIsEnough: true),
        ShortcutCommandDefinition(
            id: .viewerTagKey2, label: "Tag Key 2 in Viewer", group: .viewer, defaults: [], optionIsEnough: true),
        ShortcutCommandDefinition(
            id: .viewerTagKey3, label: "Tag Key 3 in Viewer", group: .viewer, defaults: [], optionIsEnough: true),
        ShortcutCommandDefinition(
            id: .viewerTagKey4, label: "Tag Key 4 in Viewer", group: .viewer, defaults: [], optionIsEnough: true),
        ShortcutCommandDefinition(
            id: .viewerTagKey5, label: "Tag Key 5 in Viewer", group: .viewer, defaults: [], optionIsEnough: true),
        ShortcutCommandDefinition(
            id: .viewerRemoveAllTags, label: "Remove All Tags in Viewer", group: .viewer, defaults: [],
            optionIsEnough: true),
        ShortcutCommandDefinition(id: .undo, label: "Undo", group: .standard, defaults: ["Cmd+Z"], fixed: true),
        ShortcutCommandDefinition(id: .redo, label: "Redo", group: .standard, defaults: ["Cmd+Shift+Z"], fixed: true),
        ShortcutCommandDefinition(id: .cut, label: "Cut", group: .standard, defaults: ["Cmd+X"], fixed: true),
        ShortcutCommandDefinition(id: .copy, label: "Copy", group: .standard, defaults: ["Cmd+C"], fixed: true),
        ShortcutCommandDefinition(id: .paste, label: "Paste", group: .standard, defaults: ["Cmd+V"], fixed: true),
        ShortcutCommandDefinition(
            id: .selectAll, label: "Select All", group: .standard, defaults: ["Cmd+A"], fixed: true),
        ShortcutCommandDefinition(
            id: .settings, label: "Settings…", group: .standard, defaults: ["Cmd+,"], fixed: true),
        ShortcutCommandDefinition(
            id: .closeWindow, label: "Close Window", group: .standard, defaults: ["Cmd+Shift+W"], fixed: true),
        ShortcutCommandDefinition(id: .minimize, label: "Minimize", group: .standard, defaults: ["Cmd+M"], fixed: true),
        ShortcutCommandDefinition(
            id: .fullScreen, label: "Enter Full Screen", group: .standard, defaults: ["Ctrl+Cmd+F"], fixed: true),
        ShortcutCommandDefinition(
            id: .hide, label: "Hide File Trail", group: .standard, defaults: ["Cmd+H"], fixed: true),
        ShortcutCommandDefinition(
            id: .hideOthers, label: "Hide Others", group: .standard, defaults: ["Cmd+Option+H"], fixed: true),
        ShortcutCommandDefinition(
            id: .quit, label: "Quit File Trail", group: .standard, defaults: ["Cmd+Q"], fixed: true),
    ]
}
