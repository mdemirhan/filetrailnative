import AppKit
import FTFileSystem
import FTFoundation

/// The List's columns as it draws them: which are shown (Name first) and how wide each is as saved; with the sizes of
/// the other views of the folder.
struct ListColumnState: Equatable {
    var columns: [DetailColumn]
    var widths: [DetailColumn: Double]
    /// The Compact List's column width.
    var compactListWidth = AppPreferenceLimits.compactListWidthDefault
    /// The Icons view's icon size.
    var iconSize = AppPreferenceLimits.iconSizeDefault
    /// Each preview view's size, and its captions.
    var previewSizes = PreviewSizes.defaults
    var previewLooks = PreviewLooks.defaults
    /// How each preview view shows a picture's sidecar files.
    var previewSidecars = PreviewSidecars.defaults
    /// The Viewer view's own background behind pictures, and how its strip shows sidecar files.
    var viewerBackground = PictureBackground.window
    var viewerSidecars = SidecarMode.fold

    /// A folder's columns, from Settings, at the widths and sizes in `preferences` (a pane puts its own there).
    init(preferences: AppPreferences) {
        columns = DetailsColumns.visible(
            visibility: preferences.detailColumns, order: preferences.detailColumnOrder)
        widths = DetailsColumns.widths(preferences.detailColumnWidths)
        compactListWidth = preferences.compactListWidth
        iconSize = preferences.iconSize
        previewSizes = preferences.previewPointSizes
        previewLooks = preferences.previewLooks
        previewSidecars = preferences.previewSidecars
        viewerBackground = preferences.viewerBackground
        viewerSidecars = preferences.viewerSidecars
    }

    init(columns: [DetailColumn], widths: [DetailColumn: Double]) {
        self.columns = columns
        self.widths = widths
    }

    static let standard = ListColumnState(preferences: .defaults())
}

/// Where the drag and drop package plugs in: the views of the folder call these.
struct ContentDragHooks {
    /// Starts a drag of the entries from a press on one of them, once the pointer has moved; answers whether a drag
    /// session began (a press that began one is not a click). The view hands the press, and the view it was in.
    var beginDrag: (([DirectoryEntry], NSEvent, NSView) -> Bool)?
    /// A drag of files is over the entry (nil: the folder on screen) at a point in window coordinates: what a drop
    /// would do (none: not taken).
    var dragUpdated: ((any NSDraggingInfo, DirectoryEntry?) -> NSDragOperation)?
    /// The drag was let go over the entry (nil: the folder on screen); whether it was taken.
    var performDrop: ((any NSDraggingInfo, DirectoryEntry?) -> Bool)?
    /// The drag left the view.
    var dragExited: (() -> Void)?
}

/// What a view of the folder (List, Icons, Compact List) takes from the content pane and reports to it.
@MainActor
protocol ContentPaneHost: AnyObject {
    var theme: Theme { get }
    var folderPath: String { get }
    /// The entries shown, in order.
    var entries: [DirectoryEntry] { get }
    var selection: ContentSelection { get }
    /// The paths of the entries shown, in order, and where one stands (the selection model works on these).
    var entryPaths: [String] { get }
    /// The same paths as the disk spells them, one for each of `entries`: a view finds its rows by these and tells
    /// one item from another by them, byte for byte, without making one as it draws.
    var entryKeys: [DiskPath] { get }
    func position(of path: String?) -> Int?
    var sortBy: SortByPreference { get }
    var sortDirection: SortDirectionPreference { get }
    /// The preview view on screen, whose size and captions the Previews pane lays out with.
    var shownLayout: PreviewsLayout { get }
    var columnState: ListColumnState { get }
    var iconStore: FileIconStore? { get }
    /// The kinds of file whose previews the Icons view doesn't show (Settings → Previews).
    var previewKindsOff: Set<PreviewKind> { get }
    /// Whether Preview Grid and Preview Rows show a picture's format where the folder has more than one.
    var showsFormatBadges: Bool { get }
    /// What is behind the pictures of the preview view on screen (View ▸ Background Behind Pictures), each view's own.
    var pictureBackground: PictureBackground { get }
    /// A pinch set the Previews view's size: followed as it goes, kept once it is `done`.
    func previewSizePinched(to size: Double, done: Bool)

    /// Whether the view of the pane has the keyboard, and whether the window is the one in front (selections turn
    /// grey otherwise).
    var paneHasKeyboard: Bool { get }
    var windowIsActive: Bool { get }

    func metadata(for path: String) -> EntryMetadata?
    /// Asks for the details of rows that came into view.
    func requestMetadata(for paths: [String])
    /// The same for rows in hand, whose listing already gave their Date Added.
    func requestMetadata(for entries: [DirectoryEntry])
    /// The colors of an item's Finder tags, as its listing or a read of the rows on screen found them.
    func tagColors(for entry: DirectoryEntry) -> [FinderTagColor]
    /// An item's tags, names and colors, as a read of the rows on screen found them; nil until one has.
    func tags(for entry: DirectoryEntry) -> [FinderTag]?
    /// When the item's photo was taken, for the List's Date Taken column: the listing's, read while sorted or grouped
    /// by it; a photo's EXIF, asked for when not known yet and read off the main thread; or else the item's creation
    /// date. Nil while a photo's is being read.
    func dateTaken(of entry: DirectoryEntry) -> Date?
    /// Asks for the tags of items that came into view.
    func requestTags(for paths: [String])
    func folderSizeEntry(_ path: String) -> FolderSizeEntry
    /// The largest size among the folder's entries, while the folder is sorted by size and not searched; nil when the
    /// list draws no bars.
    var sizeBarScale: Int64? { get }
    /// A folder's size as the Size column and the bars use it: the text, once known.
    func sizeBytes(of entry: DirectoryEntry) -> Int64?

    // MARK: Keys

    /// The keys of the commands, as Settings has them.
    var shortcuts: ResolvedShortcuts { get }
    /// The text typed to narrow the list.
    var listFilter: ListFilterTyping { get }
    /// Typing, Backspace or Esc in the list.
    func applyFilterKey(_ key: ListFilterKey)
    /// Draws the list for a filter typed in a large folder, if that waits for the typing to pause: before a key or a
    /// click acts on what the list shows.
    func applyPendingFilter()
    /// Return with an item selected: Open or Rename, as the Return key setting says.
    func pressedReturn()
    /// Tab: the keyboard goes to the other pane.
    func switchPane()
    /// A command the window runs for a key the menu does not listen for; whether it took the key.
    func runCommand(_ command: ShortcutCommandID) -> Bool
    /// ⌘A in the list.
    func selectAllEntries()

    // MARK: Rename

    /// The rename going on, if one is.
    var inlineRename: InlineRenameState? { get }
    /// The field's name was handed over, or the rename was given up.
    func renameSubmitted(_ name: String)
    func renameCancelled()

    // MARK: Reports

    func selectionChanged(_ selection: ContentSelection)
    /// Open the entries (double-click, Return, ⌘O); `newTab` for ⌘-double-click on a folder.
    func activate(_ entries: [DirectoryEntry], newTab: Bool)
    /// A double-click on `entry`, with ⌘ (`newTab`) or ⌥ (`option`) held: the window opens it, or shows it in the
    /// viewer, as Settings says.
    func doubleClicked(_ entry: DirectoryEntry, newTab: Bool, option: Bool)
    /// A click narrows a selection of several to `entry`: a double-click that follows on it acts on them all, as in
    /// Finder.
    func narrowSelection(to entry: DirectoryEntry)
    /// A press that begins a click of its own, not the second of a double-click.
    func clickBegan()
    /// A header asked for the folder to be ordered by this column.
    func requestSort(_ sortBy: SortByPreference)
    /// The view's sort descriptor was set directly (a scenario's sort step): the folder is put in exactly this order.
    func sortSetFromOutside(_ sortBy: SortByPreference, ascending: Bool)
    /// A column was resized (drag, arrow keys or double-click): the widths to keep.
    func columnWidthsChanged(_ widths: [DetailColumn: Double])
    /// The menu for a right-click on the List's header: the columns to show, and what to do with the one clicked.
    func headerMenu(for column: DetailColumn?) -> NSMenu?
    /// A column's title was dragged to another place: it now comes before `before` (nil: last).
    func columnMoved(_ column: DetailColumn, before: DetailColumn?)
    /// The menu for a right-click on the entries, or on the background (nil entries).
    func contextMenu(for entries: [DirectoryEntry]?) -> NSMenu?
    var dragHooks: ContentDragHooks { get }

    // MARK: The clipboard and drops

    /// The items on the clipboard, while Settings marks them; nil for no marks.
    var clipboardMarks: ClipboardMarks? { get }
    /// What the clipboard holds of an item, for its mark (the Icons view's badge); nil while the clipboard does not
    /// hold it or marks are off.
    func clipboardMark(for path: String) -> ContentClipboardMark?
    /// The mark of a picture whose sidecars are folded into it ("XMP"), in the Previews view; nil for any other item.
    func sidecarMark(for key: DiskPath) -> String?
    /// A picture's sidecars as the folder read gave them, or as search results and what the walk found beside them
    /// pair them, folded or shown as files, whose XMP its rating and turn are read from; none for any other item.
    func sidecarFiles(for key: DiskPath) -> [DirectoryEntry]
    /// What a drop on the row of `path` would do, while a drag is over it.
    func dropState(for path: String) -> DropTargetState?
    /// While search results show: the Folder column, the marks in names and the results' order; nil for a
    /// folder.
    var search: ContentSearchContext? { get }
    /// The letters to mark in a name: the filter's while one is typed, else the search's; empty for none.
    func nameMarks(_ name: String) -> [HighlightRange]

    // MARK: Groups

    /// The groups shown (View ▸ Group By), each with where its items are in `entries`; none while the list isn't
    /// grouped.
    var groups: [ShownGroup] { get }
}

extension ContentPaneHost {
    var groups: [ShownGroup] { [] }
    var clipboardMarks: ClipboardMarks? { nil }
    func dropState(for path: String) -> DropTargetState? { nil }
    var search: ContentSearchContext? { nil }
    func nameMarks(_ name: String) -> [HighlightRange] { search?.marks(in: name) ?? [] }
}

/// A pane's root view, whose rows start below the card of a state (a folder left on screen under its error).
@MainActor
protocol RowsBelowCard: AnyObject {
    var roomAboveRows: CGFloat { get set }
}

/// A view of the folder in one mode (Icons, List, Compact List), as the content pane swaps them.
@MainActor
protocol FolderPane: NSViewController {
    var host: (any ContentPaneHost)? { get set }
    /// The view that takes the keyboard.
    var focusView: NSView { get }
    /// Whether it has the keyboard now.
    var hasKeyboard: Bool { get }
    /// Room the view keeps above its items (the List's column header), which the states below it start under.
    var contentTopInset: Double { get }
    /// The entries changed: shown again, from the top when asked.
    func reload(scrollToTop: Bool)
    /// The details of these paths changed (nil: of all). A path names the row spelled the same, byte for byte.
    func refresh(paths: Set<DiskPath>?)
    /// The entries at these paths changed, and no row moved: only their rows are drawn again.
    func reloadRows(paths: Set<DiskPath>)
    /// Items came and went, the others in the order they were: only they are put in and taken out. False when the view
    /// can't (groups, a list it holds that doesn't match), and then nothing changed.
    func apply(_ change: ListChange) -> Bool
    /// The files at these paths (nil: any in the folder) may have changed on disk though their entries did not, as
    /// an edit changes nothing an entry shows: the previews drawn of them are checked against the files again.
    func filesChanged(paths: Set<DiskPath>?)
    /// The selection model changed.
    func syncSelection()
    /// The look changed: the theme, the accent, which pane or window has the focus.
    func refreshLook()
    /// The columns or a view's size changed.
    func columnsChanged()
    /// The kinds of file whose previews are shown changed: the items on screen show their previews or their icons.
    func previewKindsChanged()
    /// The background behind pictures changed.
    func pictureBackgroundChanged()
    /// What the view's items are drawn over, which the pane's messages are written on too: the window's own, or the
    /// Previews view's grey or black.
    var itemsBackground: PictureBackground { get }
    /// Settings → General ▸ Use more memory, disk and processor for speed changed: how far ahead previews are read.
    func memoryForSpeedChanged()
    /// Where the view is scrolled (a folder left remembers it, Back puts it back).
    var scrollPosition: (top: Double, left: Double) { get set }
    /// The rename the host is told of began, changed or ended.
    func syncRename()
    /// A filter nothing matches is said in place of the view: what the view draws besides its items (the List's
    /// column header) goes meanwhile.
    func showNothingMatches(_ shown: Bool)
    /// The pane says something in place of the items (an empty folder, a filter nothing matches, a folder that
    /// can't be read): a view with a message of its own for having no items leaves it to the pane's meanwhile.
    func showPaneState(_ shown: Bool)
    /// The items on the clipboard changed, or marks were switched on or off: their rows are drawn again.
    func clipboardMarksChanged()
    /// The items on the clipboard were just copied or cut: their rows flash.
    func flashClipboardMarks()
    /// Where the rows of `paths` are drawn, in `dragView`'s coordinates, for the drag's images.
    func dragPlacements(for paths: [String]) -> [DiskPath: FileDragPlacement]
    /// The view a drag of items starts from.
    var dragView: NSView { get }
}

extension FolderPane {
    var contentTopInset: Double { 0 }
    var hasKeyboard: Bool { focusView.window?.firstResponder === focusView }
    func refresh(paths: Set<DiskPath>?) { reload(scrollToTop: false) }
    func reloadRows(paths: Set<DiskPath>) { reload(scrollToTop: false) }
    func apply(_ change: ListChange) -> Bool { false }
    func filesChanged(paths: Set<DiskPath>?) {}
    func syncSelection() {}
    func refreshLook() {}
    func columnsChanged() {}
    func previewKindsChanged() {}
    func pictureBackgroundChanged() {}
    var itemsBackground: PictureBackground { .window }
    func memoryForSpeedChanged() {}
    var scrollPosition: (top: Double, left: Double) {
        get { (0, 0) }
        set {}
    }
    func syncRename() {}
    func showNothingMatches(_ shown: Bool) {}
    func showPaneState(_ shown: Bool) {}
    func clipboardMarksChanged() { refresh(paths: nil) }
    func flashClipboardMarks() {}
    func dragPlacements(for paths: [String]) -> [DiskPath: FileDragPlacement] { [:] }
    var dragView: NSView { focusView }
}

/// The views of the content pane by mode: Icons, List and Compact List.
@MainActor
enum ContentViewRegistry {
    typealias Factory = @MainActor () -> any FolderPane

    private static var factories: [ExplorerViewMode: Factory] = [
        .details: { ListViewController() },
        .icons: { IconViewController() },
        .list: { CompactListViewController() },
        .previewGrid: { PreviewsViewController() },
        .previewRows: { PreviewsViewController() },
    ]

    /// A view for the mode; a mode with none registered shows the List.
    static func make(_ mode: ExplorerViewMode) -> any FolderPane {
        (factories[mode] ?? factories[.details]!)()
    }
}
