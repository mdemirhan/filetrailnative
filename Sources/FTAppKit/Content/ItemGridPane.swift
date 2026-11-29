// The items on screen, the selection drawn from the shared model, the keys, the presses, drag-to-select, the rename
// field and the items brought into view
import AppKit
import FTFileSystem
import FTFoundation

/// A group's header in a grid's scrolling content: which group, where, and whether it goes on with the group from the
/// column before (the Compact List's).
struct GroupHeaderPlace: Equatable {
    var group: Int
    var frame: NSRect
    var continued: Bool
}

/// An item view of the Icons or Compact List view.
@MainActor
protocol GridItemView: AnyObject {
    /// The path of the entry it shows.
    var path: String? { get }
    /// Whether a point (in the item's view) is on a part that takes clicks: the tile or the name of an icon, a list item.
    func takesClick(at point: NSPoint) -> Bool
    /// The size of the part that depends on the name, as drag-to-select measures it.
    var measuredSize: DragSelectionSize? { get }
}

/// A view of the folder that lays its items out in a grid: Icons and Compact List. Subclasses place the items and draw
/// them; this keeps the rest.
class ItemGridPane: NSViewController, FolderPane, NSCollectionViewDataSource, NSCollectionViewDelegate, GridPlacement,
    LayoutNavigation, RevealScroller
{
    /// Weakly: the host (the content pane) holds this pane as its child.
    weak var host: (any ContentPaneHost)? {
        didSet {
            keyboard = host.map { ContentKeyboard(host: $0, navigation: self) }
            refreshLook()
        }
    }
    private(set) var keyboard: ContentKeyboard?

    let root = ItemGridRootView()
    private(set) lazy var scroll = makeScrollView()
    let collection = ItemGridView()
    let gridLayout = ItemGridLayout()
    /// The marquee box, in the collection's content so it scrolls with the items.
    let marquee = MarqueeBoxView()
    var renameField: InlineRenameField?
    /// The item being renamed, by its path as its row spells it.
    var renamingPath: DiskPath?
    var lastRefusalCount = 0

    var entries: [DirectoryEntry] = []
    /// Each entry's path as the disk spells it, as the host made them with the order: an item is found by its own,
    /// and told from another byte for byte, so two names that differ only in how an accent is encoded are two items.
    private(set) var keys: [DiskPath] = []
    /// The groups shown, while the items are grouped (View ▸ Group By).
    private(set) var groups: [ShownGroup] = []
    /// The headers on screen, one for each group whose header shows, made again as the view scrolls.
    private var headerViews: [GroupHeaderView] = []
    private var indexCache: [DiskPath: Int]?
    var indexByPath: [DiskPath: Int] {
        if let indexCache { return indexCache }
        let made = Dictionary(keys.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        indexCache = made
        return made
    }
    private var pathsCache: [String]?
    /// The entries' paths, in order, kept until the entries change: a drag-to-select reads them per mouse move.
    var entryPaths: [String] {
        if let pathsCache { return pathsCache }
        let made = entries.map(\.path)
        pathsCache = made
        return made
    }
    /// The paths selected, for drawing.
    private(set) var selectedPaths = Set<DiskPath>()
    /// Stands for this reading of the folder: previews are checked against their files once for each
    /// (`listing` of IconGridView).
    private(set) var listing = NSObject()
    private var scrollObserver: (any NSObjectProtocol)?

    var focusView: NSView { collection }
    private(set) var hasKeyboard = false

    // MARK: What a subclass says

    /// The view mode, for the keys.
    var navigationViewMode: ExplorerViewMode { .icons }
    var itemIdentifier: NSUserInterfaceItemIdentifier { NSUserInterfaceItemIdentifier("grid.item") }
    func makeItem() -> NSCollectionViewItem { NSCollectionViewItem() }
    func makeScrollView() -> ItemGridScrollView { ItemGridScrollView() }
    /// Shows `entry` in `item`.
    func configure(_ item: NSCollectionViewItem, entry: DirectoryEntry, index: Int) {}
    /// Draws the selection and focus of the item at a place in `entries` again.
    func refreshLook(of item: NSCollectionViewItem, at index: Int) {}
    /// The density or another metric changed: the items are placed again.
    func metricsChanged() -> Bool { false }
    var placedCount: Int { entries.count }
    func contentSize(viewport: NSSize) -> NSSize { .zero }
    func itemFrame(at index: Int, viewport: NSSize) -> NSRect { .zero }
    func items(in rect: NSRect, viewport: NSSize) -> Range<Int> { 0..<0 }
    func placesChange(from old: NSSize, to new: NSSize) -> Bool { old != new }
    /// Before the items are placed in a pane of this size: a grid that follows the pane's size (the Previews view's)
    /// is fitted to it.
    func fitGrid(to size: NSSize) {}
    /// The items the box touches; the box is in the collection's coordinates.
    func marqueeHits(box: DragSelectionBox, sizes: [DiskPath: DragSelectionSize]) -> [DragSelectionHit] { [] }
    /// The scroll offset that brings the item into view, or nil to leave it.
    func revealOffset(for index: Int) -> NSPoint? { nil }
    /// The rename field over an item, in the collection's coordinates, and its font and alignment.
    func renameFrame(at index: Int) -> NSRect { .zero }
    func renameFont() -> NSFont { NSFont.systemFont(ofSize: NSFont.systemFontSize) }
    var renameAlignment: NSTextAlignment { .left }
    /// Where the rename field goes and how it grows: it wraps a long name onto lines over the items under it, at most
    /// `renameMaxWidth` wide and inside what is in view, moved up over the item where it would go below it.
    func renamePlacement(at index: Int) -> RenamePlacement {
        let base = renameFrame(at: index)
        return RenamePlacement(
            base: base, growth: .wrap(maxWidth: renameMaxWidth(base: base), maxLines: SelectionLayout.Rename.maxLines),
            room: collection.visibleRect.insetBy(
                dx: CGFloat(SelectionLayout.Rename.roomMargin), dy: CGFloat(SelectionLayout.Rename.roomMargin)))
    }

    /// How wide the field may grow: the name's own place (the Compact List's column), unless a view gives it more.
    func renameMaxWidth(base: NSRect) -> CGFloat { base.width }
    /// The pane's width is about to change (the Icons view moves its items when the Info panel slides).
    func paneWidthWillChange() {}
    /// The items were placed again after a change of the pane's size.
    func didPlaceItems() {}
    /// Where each group's header goes in the scrolling content, before it stays at the edge as its group scrolls;
    /// none for a view that draws no headers (Previews).
    func headerFrames(viewport: NSSize) -> [NSRect] { [] }
    /// The headers in the scrolling content, in order: by default one for each group, at `headerFrames`. The Compact
    /// List has one for each column a group is in.
    func headerPlaces(viewport: NSSize) -> [GroupHeaderPlace] {
        headerFrames(viewport: viewport).enumerated().map { GroupHeaderPlace(group: $0, frame: $1, continued: false) }
    }
    /// Whether a header placed at `frame`, its group's items going on until `end`, shows in the view scrolled to
    /// `clip`: it meets the view, or is held at its top.
    func headerShows(_ frame: NSRect, until end: Double, in clip: NSRect) -> Bool {
        frame.minY < clip.maxY && CGFloat(end) > clip.minY
    }
    /// A header's place as the view is scrolled: at its own place, or held at the top while its group scrolls under it,
    /// until the next group's header pushes it away.
    func pinned(_ frame: NSRect, until end: Double, in clip: NSRect, header: GroupHeaderView) -> NSRect {
        header.leadingInset = 16
        var pinned = frame
        if frame.minY < clip.minY { pinned.origin.y = min(clip.minY, CGFloat(end) - frame.height) }
        return pinned
    }
    /// Where the scrolling content ends along its axis: what the last group's header is held until.
    var groupsEnd: Double { Double(collection.frame.height) }
    /// The lines of the groups, while the items are grouped (the Icons view's rows).
    var groupedLines: GroupedLines? { nil }
    /// The layout of the groups, while the items are grouped, for the arrow keys.
    var groupNavigation: (any GroupNavigation)? { groupedLines }
    var itemsPerLine: Int { 1 }
    var pageGeometry: (viewportSize: Double, lineExtent: Double) { (0, 1) }
    /// Where a page key goes in a view whose lines don't all hold as many items (Previews' rows); nil to go by
    /// `itemsPerLine`.
    func item(page size: SelectionNavigation.PageSize, from index: Int, forward: Bool) -> (
        index: Int, distance: Double
    )? { nil }
    /// What a grid's group headers are drawn over, and whether their titles are light on it: the pane's own
    /// background unless a view has another (the Previews view's grey or black).
    var groupHeaderBackground: NSColor? { nil }
    var groupHeaderLightText: Bool { false }
    /// A pinch on the trackpad: whether the view took it (the Previews view's size follows it).
    func magnify(_ event: NSEvent) -> Bool { false }
    func isWhollyInView(index: Int) -> Bool { true }
    @discardableResult
    func scroll(by delta: Double) -> Bool { false }

    // MARK: View

    override func loadView() {
        root.pane = self
        collection.pane = self
        gridLayout.placement = self
        collection.collectionViewLayout = gridLayout
        collection.isSelectable = false
        collection.allowsMultipleSelection = false
        collection.backgroundColors = [.clear]
        collection.dataSource = self
        collection.delegate = self
        collection.focusRingType = .none
        registerForFileDrops()
        scroll.documentView = collection
        scroll.drawsBackground = false
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.borderType = .noBorder
        scroll.contentView.postsBoundsChangedNotifications = true
        scrollObserver = NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification, object: scroll.contentView, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                // The scrollers show while a pane scrolls, by the keyboard too.
                self?.scroll.flashScrollers()
                self?.scrolled()
            }
        }
        root.addSubview(scroll)
        view = root
    }

    isolated deinit {
        if let scrollObserver { NotificationCenter.default.removeObserver(scrollObserver) }
    }

    private var lastViewport = NSSize.zero

    func layoutPane() {
        let room = root.roomAboveRows
        let frame = NSRect(x: 0, y: room, width: root.bounds.width, height: max(0, root.bounds.height - room))
        if scroll.frame != frame { scroll.frame = frame }
        let resized = lastViewport != viewport
        fitGrid(to: viewport)
        if placesChange(from: lastViewport, to: viewport) { gridLayout.invalidateLayout() }
        lastViewport = viewport
        placeItems()
        if resized { keepInView(.layout) }
        didPlaceItems()
        positionRenameField()
    }

    var viewport: NSSize { scroll.contentView.bounds.size }

    /// Sizes the collection to its content (every item's place, as the layout reckons it) and places the items on
    /// screen.
    func placeItems() {
        let size = gridLayout.collectionViewContentSize
        if collection.frame.size != size { collection.setFrameSize(size) }
        collection.layoutSubtreeIfNeeded()
        placeGroupHeaders()
        reportVisiblePaths()
    }

    /// The headers that show, each at its place or held at the edge.
    func placeGroupHeaders() {
        let places = groups.isEmpty ? [] : headerPlaces(viewport: viewport)
        let clip = scroll.contentView.bounds
        guard let host, !places.isEmpty else {
            for header in headerViews { header.removeFromSuperview() }
            headerViews = []
            return
        }
        // Those that meet the view, and the one held at its edge.
        var shown: [(place: GroupHeaderPlace, end: Double)] = []
        for (number, place) in places.enumerated() {
            let end = number + 1 < places.count ? Double(places[number + 1].frame.minY) : groupsEnd
            if headerShows(place.frame, until: end, in: clip) { shown.append((place, end)) }
        }
        while headerViews.count < shown.count {
            let header = GroupHeaderView()
            collection.addSubview(header)
            headerViews.append(header)
        }
        while headerViews.count > shown.count { headerViews.removeLast().removeFromSuperview() }
        for (header, (place, end)) in zip(headerViews, shown) where groups.indices.contains(place.group) {
            header.configure(
                groups[place.group], style: .grid, theme: host.theme, background: groupHeaderBackground,
                lightText: groupHeaderLightText, continued: place.continued)
            header.frame = pinned(place.frame, until: end, in: clip, header: header)
            // Over the items that scroll under it.
            collection.addSubview(header, positioned: .above, relativeTo: nil)
        }
    }

    // MARK: Pane

    /// Takes the host's entries, and the keys it made for them.
    private func readEntries() {
        entries = host?.entries ?? []
        keys = host?.entryKeys ?? []
        // One for each entry, whatever the host is.
        if keys.count != entries.count { keys = entries.map { DiskPath($0.path) } }
        groups = host?.groups ?? []
        indexCache = nil
        pathsCache = nil
        listing = NSObject()
    }

    func reload(scrollToTop: Bool) {
        readEntries()
        _ = metricsChanged()
        readSelection()
        collection.reloadData()
        if scrollToTop {
            scroll.contentView.scroll(to: .zero)
            scroll.reflectScrolledClipView(scroll.contentView)
            revealKeeper.forget()
        }
        // Only what is on screen is made now: AppKit kept the larger area a scroll had prepared, and going back into a
        // folder after scrolling made 600 items where the screen showed 230. The viewport is the area, as the
        // collection may not be the new folder's size yet; AppKit grows it again itself as the view scrolls.
        collection.prepareContent(in: scroll.contentView.bounds)
        placeItems()
        keepInView(.list)
        syncRename()
    }

    /// Items put in and taken out of the one section there is while nothing is grouped.
    func apply(_ change: ListChange) -> Bool {
        guard groups.isEmpty, host?.groups.isEmpty != false, let host,
            collection.numberOfItems(inSection: 0) == keys.count, host.entries.count == host.entryKeys.count,
            change.takes(keys, to: host.entryKeys)
        else { return false }
        // The same listing: the previews of the items that stay aren't checked against their files again; those of the
        // files that changed are (`filesChanged`).
        let sameListing = listing
        readEntries()
        listing = sameListing
        collection.performBatchUpdates {
            collection.deleteItems(at: Set(change.removed.map { IndexPath(item: $0, section: 0) }))
            collection.insertItems(at: Set(change.inserted.map { IndexPath(item: $0, section: 0) }))
        }
        placeItems()
        syncSelection()
        keepInView(.list)
        syncRename()
        return true
    }

    func reloadRows(paths: Set<DiskPath>) {
        readEntries()
        let indexPaths = Set(paths.compactMap { indexByPath[$0] }.map { IndexPath(item: $0, section: 0) })
        collection.reloadItems(at: indexPaths)
        syncSelection()
        keepInView(.list)
    }

    /// Only the Icons and the Previews views draw previews.
    func filesChanged(paths: Set<DiskPath>?) {}

    /// Only the Icons view leaves kinds of file without previews.
    func previewKindsChanged() {}

    /// Only the Previews view draws a background behind its pictures.
    func pictureBackgroundChanged() {}

    /// Only the Previews view reads its previews further ahead as Settings → General says.
    func memoryForSpeedChanged() {}

    func refresh(paths: Set<DiskPath>?) {
        forEachVisibleIndex { item, index in
            if paths == nil || paths?.contains(self.keys[index]) == true { self.refreshLook(of: item, at: index) }
        }
        reportVisiblePaths()
    }

    func syncSelection() {
        keepInView(.ask)
        let before = selectedPaths
        readSelection()
        guard before != selectedPaths else { return }
        let changed = before.symmetricDifference(selectedPaths)
        forEachVisibleIndex { item, index in
            if changed.contains(self.keys[index]) { self.refreshLook(of: item, at: index) }
        }
    }

    private func readSelection() {
        selectedPaths = Set((host?.selection.paths ?? []).lazy.map(DiskPath.init))
    }

    func refreshLook() {
        marquee.apply(theme: host?.theme ?? AppearanceModel.shared.theme)
        renameField?.applyTheme(host?.theme ?? AppearanceModel.shared.theme)
        forEachVisibleIndex { item, index in self.refreshLook(of: item, at: index) }
    }

    /// The clipboard's marks changed: the items are drawn again.
    func clipboardMarksChanged() {
        refresh(paths: nil)
    }

    /// The icon size, the column width or the density changed: the items are placed again, the view keeps its place
    /// (`scrollAnchor`), and the lead is kept in view if it was.
    func columnsChanged() {
        let leadWasInView = leadIsInView
        let restoreScroll = scrollAnchor()
        guard metricsChanged() else { return }
        collection.reloadData()
        placeItems()
        restoreScroll?()
        keepInViewAfterStep(leadWasInView)
        syncRename()
    }

    /// Before the items are placed again for another size: what puts the view back where it was on screen once they
    /// are, or nil to leave it.
    func scrollAnchor() -> (() -> Void)? { nil }

    /// Scrolls to `origin`, kept inside the content.
    func scrollClamped(to origin: NSPoint) {
        let clip = scroll.contentView
        let document = collection.frame.size
        let maxX = max(0, document.width - clip.bounds.width)
        let maxY = max(0, document.height - clip.bounds.height)
        clip.scroll(to: NSPoint(x: min(maxX, max(0, origin.x)), y: min(maxY, max(0, origin.y))))
        scroll.reflectScrolledClipView(clip)
    }

    func reveal(index: Int) {
        placeItems()
        guard let offset = revealOffset(for: index) else { return }
        let clip = scroll.contentView
        guard abs(offset.x - clip.bounds.origin.x) > 1 || abs(offset.y - clip.bounds.origin.y) > 1 else { return }
        clip.scroll(to: offset)
        scroll.reflectScrolledClipView(clip)
    }

    /// Whether the view keeps the item being renamed in view, and brings back a refused name.
    var keepsRenameInView: Bool { true }

    private let revealKeeper = RevealKeeper()

    /// The item being renamed, or else the selection's lead, is kept in view as `RevealKeeper` says.
    func keepInView(_ change: RevealKeeper.Change) {
        guard let host else { return }
        let ask = host.revealAsk(followingRename: keepsRenameInView)
        revealKeeper.keepInView(change, ask: ask, index: ask.path.flatMap { indexByPath[$0] }, scroller: self)
    }

    /// Whether the item `keepInView` follows is in view now.
    var leadIsInView: Bool {
        guard let host, let path = host.revealAsk(followingRename: keepsRenameInView).path,
            let index = indexByPath[path]
        else { return false }
        return isInView(index: index)
    }

    /// `keepInView` after a size step, as `RevealKeeper.keepInViewAfterStep` says.
    func keepInViewAfterStep(_ wasInView: Bool) {
        guard let host else { return }
        let ask = host.revealAsk(followingRename: keepsRenameInView)
        revealKeeper.keepInViewAfterStep(
            wasInView: wasInView, ask: ask, index: ask.path.flatMap { indexByPath[$0] }, scroller: self)
    }

    /// Brings the item `keepInView` follows on screen, wherever the pane is scrolled to.
    func revealLead() {
        keepInViewAfterStep(true)
    }

    var scrollOrigin: NSPoint { scroll.contentView.bounds.origin }

    func isInView(index: Int) -> Bool { isWhollyInView(index: index) }

    func bringIntoView(index: Int) {
        guard viewport.width > 0, viewport.height > 0 else { return }
        reveal(index: index)
    }

    var scrollPosition: (top: Double, left: Double) {
        get {
            let origin = scroll.contentView.bounds.origin
            return (Double(origin.y), Double(origin.x))
        }
        set {
            placeItems()
            let clip = scroll.contentView
            let document = collection.frame.size
            let maxX = max(0, document.width - clip.bounds.width)
            let maxY = max(0, document.height - clip.bounds.height)
            clip.scroll(to: NSPoint(x: min(maxX, max(0, newValue.left)), y: min(maxY, max(0, newValue.top))))
            scroll.reflectScrolledClipView(clip)
        }
    }

    func keyboardChanged(_ has: Bool) {
        hasKeyboard = has
        forEachVisibleIndex { item, index in self.refreshLook(of: item, at: index) }
    }

    // MARK: Items

    var paneFocused: Bool { hasKeyboard }
    var windowActive: Bool { host?.windowIsActive ?? true }

    /// Whether the item with this key (one of `keys`) is selected.
    func isSelected(_ path: DiskPath) -> Bool { selectedPaths.contains(path) }

    func forEachVisibleItem(_ body: (NSCollectionViewItem, DirectoryEntry) -> Void) {
        forEachVisibleIndex { item, index in body(item, entries[index]) }
    }

    /// The items on screen, each with its place in `entries` and `keys`.
    func forEachVisibleIndex(_ body: (NSCollectionViewItem, Int) -> Void) {
        for indexPath in collection.indexPathsForVisibleItems() {
            guard entries.indices.contains(indexPath.item), let item = collection.item(at: indexPath) else { continue }
            body(item, indexPath.item)
        }
    }

    func visibleItem(at index: Int) -> NSCollectionViewItem? {
        collection.item(at: IndexPath(item: index, section: 0))
    }

    func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int {
        entries.count
    }

    func collectionView(_ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath)
        -> NSCollectionViewItem
    {
        let item = collectionView.makeItem(withIdentifier: itemIdentifier, for: indexPath)
        if entries.indices.contains(indexPath.item) {
            configure(item, entry: entries[indexPath.item], index: indexPath.item)
        }
        return item
    }

    /// The item under a point of the collection, on a part of it that takes clicks.
    func itemIndex(at point: NSPoint) -> Int? {
        // A group's title held at the edge covers the items scrolled under it: a press on it is on no item.
        if headerViews.contains(where: { $0.frame.contains(point) }) { return nil }
        for indexPath in collection.indexPathsForVisibleItems() {
            guard let item = collection.item(at: indexPath), item.view.frame.contains(point),
                let gridItem = item as? GridItemView
            else { continue }
            if gridItem.takesClick(at: item.view.convert(point, from: collection)) { return indexPath.item }
        }
        return nil
    }

    /// The entry under a point of the collection, for drops.
    func entry(at point: NSPoint) -> DirectoryEntry? {
        itemIndex(at: point).map { entries[$0] }
    }

    var selectedEntries: [DirectoryEntry] {
        (host?.selection.paths ?? []).compactMap { indexByPath[DiskPath($0)].map { entries[$0] } }
    }

    /// A scenario's `select` step: these items, in the list's order.
    func selectFromOutside(_ indices: [Int]) {
        let paths = indices.filter { entries.indices.contains($0) }.map { entries[$0].path }
        host?.selectionChanged(ContentSelection.of(paths))
    }

    // MARK: Scrolling

    // The details of a folder's items on screen are read only in the List, which shows them; search results' are read
    // in every view, so sizes
    // reach the status line and the Info panel. Finder tags
    // are read in every view, which all draw them.
    private func scrolled() {
        // Scrolling moves the item away from the reason a name was refused, so it is dropped until the next try.
        renameField?.hideError()
        placeGroupHeaders()
        reportVisiblePaths()
    }

    /// The tags (and a search's details) of the items made, and as many again either side of them: read ahead of the
    /// scroll ("What the folder on screen needs is read for it, ahead of the scroll").
    private func reportVisiblePaths() {
        guard let host, !entries.isEmpty else { return }
        let visible = collection.indexPathsForVisibleItems().map(\.item).filter { entries.indices.contains($0) }
        guard let lower = visible.min(), let upper = visible.max() else { return }
        let ahead = upper - lower + 1
        let paths = entries[max(0, lower - ahead)...min(entries.count - 1, upper + ahead)].map(\.path)
        host.requestTags(for: paths)
        if host.search != nil { host.requestMetadata(for: paths) }
        itemsOnScreenChanged()
    }

    /// The items made changed: scrolled, or the folder shown again.
    func itemsOnScreenChanged() {}
}
