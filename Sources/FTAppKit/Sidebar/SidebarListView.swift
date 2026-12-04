import AppKit
import FTFoundation

/// What a list of the sidebar reports to the sidebar that owns it.
@MainActor
protocol SidebarListDelegate: AnyObject {
    /// The primary button went down on a row's label or whitespace (not on its chevron or Eject button).
    func sidebarList(_ list: SidebarListView, pointerDown state: SidebarRowState, event: NSEvent)
    /// It came up again on the same row; `clickCount` is 2 for the second click of a double-click.
    func sidebarList(_ list: SidebarListView, click state: SidebarRowState, event: NSEvent, clickCount: Int)
    /// It came up somewhere else: the press opens nothing.
    func sidebarListPressCancelled(_ list: SidebarListView)
    func sidebarList(_ list: SidebarListView, doubleClick state: SidebarRowState)
    /// The button went down on empty space (not a row, not a scrollbar).
    func sidebarList(_ list: SidebarListView, pressEmptySpaceIn subview: SidebarSubview)
    func sidebarList(_ list: SidebarListView, toggle state: SidebarRowState)
    func sidebarList(_ list: SidebarListView, eject state: SidebarRowState)
    /// The trail of a folded row was clicked.
    func sidebarList(_ list: SidebarListView, openTrail state: SidebarRowState)
    /// A "N more" row was pressed by an assistive app.
    func sidebarList(_ list: SidebarListView, showMore state: SidebarRowState)
    func sidebarList(_ list: SidebarListView, menuFor state: SidebarRowState, event: NSEvent) -> NSMenu?
    /// A key went down in the list; true when the sidebar took it.
    func sidebarList(_ list: SidebarListView, keyDown event: NSEvent) -> Bool
    func sidebarList(_ list: SidebarListView, focusChanged focused: Bool)
    func sidebarList(_ list: SidebarListView, favoriteDragStarted path: String)
    func sidebarList(
        _ list: SidebarListView, favoriteDragOver target: (path: String, position: Favorites.DropPosition)?)
    func sidebarList(_ list: SidebarListView, favoriteDropped path: String)
    func sidebarListFavoriteDragEnded(_ list: SidebarListView)
    /// The pointer came over the list, or left it; a drag counts as the pointer.
    func sidebarList(_ list: SidebarListView, pointerInside: Bool)
}

final class SidebarListItem: NSObject {
    var row: SidebarListRow
    /// The row's height, worked out whenever its row is set: the outline asks for it by item, for every row.
    var height: Double
    init(_ row: SidebarListRow, height: Double) {
        self.row = row
        self.height = height
    }
}

/// The rows of a list in one column, drawn by hand: a flat outline, with the depth of a row in its own padding.
final class SidebarOutlineView: NSOutlineView {
    weak var list: SidebarListView?
    private var pressedRow: Int?
    private var dragStart: NSPoint?
    /// Scrolls under a drag held at an edge: the drops here don't go through the outline's own drag handling.
    var edgeScroll = DragEdgeScroll()

    override var acceptsFirstResponder: Bool { true }
    override var isFlipped: Bool { true }

    override func becomeFirstResponder() -> Bool {
        let result = super.becomeFirstResponder()
        if result, let list { list.delegate?.sidebarList(list, focusChanged: true) }
        return result
    }

    override func resignFirstResponder() -> Bool {
        let result = super.resignFirstResponder()
        if result, let list { list.delegate?.sidebarList(list, focusChanged: false) }
        return result
    }

    override func frameOfOutlineCell(atRow row: Int) -> NSRect { .zero }
    override func drawGrid(inClipRect clipRect: NSRect) {}
    override func drawBackground(inClipRect clipRect: NSRect) {}
    override func highlightSelection(inClipRect clipRect: NSRect) {}

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// The list takes every press on a row itself; only a row's own buttons take theirs.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        if hit is SidebarChevronView || hit is SidebarEjectView || hit is SidebarTrailView {
            return hit
        }
        return self
    }

    // MARK: Keys

    override func keyDown(with event: NSEvent) {
        guard let list else { return }
        if list.delegate?.sidebarList(list, keyDown: event) == true { return }
        // Keys the sidebar does not take go on up the responder chain, not to a table's own search.
        nextResponder?.keyDown(with: event)
    }

    // MARK: Mouse

    override func mouseDown(with event: NSEvent) {
        guard let list else { return }
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)
        let index = row(at: point)
        // Control-click opens the context menu and changes nothing else.
        if event.modifierFlags.contains(.control) {
            rightMouseDown(with: event)
            return
        }
        pressedRow = nil
        guard index >= 0, let listRow = list.row(at: index) else {
            if !list.isInScrollbar(event) { list.delegate?.sidebarList(list, pressEmptySpaceIn: list.subview) }
            return
        }
        switch listRow {
        case .spacer:
            if !list.isInScrollbar(event) { list.delegate?.sidebarList(list, pressEmptySpaceIn: list.subview) }
        case .item(let state):
            pressedRow = index
            dragStart = point
            list.delegate?.sidebarList(list, pointerDown: state, event: event)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let list, let index = pressedRow, let start = dragStart, case .item(let state)? = list.row(at: index)
        else { return }
        let point = convert(event.locationInWindow, from: nil)
        guard hypot(point.x - start.x, point.y - start.y) > 4, let path = state.item.path,
            state.item.kind == .favorite, list.reordersFavorites
        else { return }
        pressedRow = nil
        list.beginFavoriteDrag(path: path, state: state, event: event, in: self)
    }

    override func mouseUp(with event: NSEvent) {
        guard let list, let index = pressedRow else { return }
        pressedRow = nil
        let point = convert(event.locationInWindow, from: nil)
        guard row(at: point) == index, case .item(let state)? = list.row(at: index) else {
            list.delegate?.sidebarListPressCancelled(list)
            return
        }
        let count = max(1, event.clickCount)
        list.delegate?.sidebarList(list, click: state, event: event, clickCount: count)
        if count >= 2 { list.delegate?.sidebarList(list, doubleClick: state) }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let list else { return nil }
        let point = convert(event.locationInWindow, from: nil)
        let index = row(at: point)
        guard index >= 0, case .item(let state)? = list.row(at: index) else { return nil }
        window?.makeFirstResponder(self)
        return list.delegate?.sidebarList(list, menuFor: state, event: event)
    }

    // MARK: Drops

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        edgeScroll.follow(sender, in: enclosingScrollView)
        if let list { list.delegate?.sidebarList(list, pointerInside: true) }
        return list?.draggingUpdated(sender, in: self) ?? []
    }

    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        edgeScroll.follow(sender, in: enclosingScrollView)
        return list?.draggingUpdated(sender, in: self) ?? []
    }

    override func draggingExited(_ sender: (any NSDraggingInfo)?) {
        edgeScroll.reset()
        guard let list else { return }
        list.delegate?.sidebarList(list, favoriteDragOver: nil)
        list.delegate?.sidebarList(list, pointerInside: false)
    }

    override func concludeDragOperation(_ sender: (any NSDraggingInfo)?) {
        super.concludeDragOperation(sender)
        guard let list else { return }
        list.delegate?.sidebarList(list, pointerInside: list.isPointerInside)
    }

    override func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool { true }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        edgeScroll.reset()
        return list?.performDrop(sender, in: self) ?? false
    }
}

/// A scroll view whose vertical scroller sits in a gutter of its own, 8 pt wide, kept whether or not it shows.
final class SidebarScrollView: NSScrollView {
    var gutter = 8.0

    override func tile() {
        super.tile()
        var frame = contentView.frame
        frame.size.width = max(0, bounds.width - gutter)
        contentView.frame = frame
    }
}

/// One list of the sidebar: the folder tree, or the separate Favorites and Locations.
@MainActor
final class SidebarListView: NSView, NSOutlineViewDataSource, NSOutlineViewDelegate {
    let scroll = SidebarScrollView()
    let outline = SidebarOutlineView()
    weak var delegate: SidebarListDelegate?
    let subview: SidebarSubview
    /// Favorites are dragged to a new place in this list.
    var reordersFavorites = true
    private var items: [SidebarListItem] = []
    /// Where each item's row is, kept with `items`: the overlays ask on every scroll.
    private var indexByItem: [TreeItemID: Int] = [:]
    private var width: Double { Double(outline.bounds.width) }
    private let fade = CAGradientLayer()
    /// Where a dragged favorite will land. It sits on the gap between two rows, so it belongs to the list: a row clips
    /// what it holds to its own bounds.
    private let dropLine = SidebarPlainView()
    /// Where the list's content is scrolled to, from its top.
    var scrollTop: Double {
        get { Double(scroll.contentView.bounds.origin.y) }
        set {
            let maximum = max(0, Double(outline.frame.height - scroll.contentView.bounds.height))
            scroll.contentView.scroll(to: NSPoint(x: 0, y: min(max(0, newValue), maximum)))
            scroll.reflectScrolledClipView(scroll.contentView)
        }
    }

    init(subview: SidebarSubview) {
        self.subview = subview
        super.init(frame: .zero)
        outline.list = self
        let column = NSTableColumn(identifier: .init("sidebar"))
        column.resizingMask = .autoresizingMask
        column.minWidth = 0
        column.maxWidth = 10_000
        outline.addTableColumn(column)
        outline.outlineTableColumn = column
        outline.headerView = nil
        outline.indentationPerLevel = 0
        outline.indentationMarkerFollowsCell = false
        outline.intercellSpacing = .zero
        outline.rowSizeStyle = .custom
        outline.selectionHighlightStyle = .none
        outline.allowsEmptySelection = true
        outline.backgroundColor = .clear
        outline.focusRingType = .none
        outline.style = .plain
        outline.floatsGroupRows = false
        outline.usesAutomaticRowHeights = false
        outline.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        outline.dataSource = self
        outline.delegate = self
        outline.registerForDraggedTypes([.fileURL, SidebarPasteboard.favoriteType])
        outline.setDraggingSourceOperationMask(.move, forLocal: true)

        dropLine.setAccessibilityIdentifier("sidebar.favorite.dropLine")
        dropLine.wantsLayer = true
        // Above the rows, which the outline adds after this.
        dropLine.layer?.zPosition = 1
        dropLine.isHidden = true
        outline.addSubview(dropLine)

        scroll.documentView = outline
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.automaticallyAdjustsContentInsets = false
        scroll.borderType = .noBorder
        scroll.contentView.drawsBackground = false
        addSubview(scroll)
        wantsLayer = true
    }

    // MARK: The pointer

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self { removeTrackingArea(area) }
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { delegate?.sidebarList(self, pointerInside: true) }

    override func mouseExited(with event: NSEvent) { delegate?.sidebarList(self, pointerInside: false) }

    /// Whether the pointer is over the list now. A window not on screen (a test's) has no pointer over it, wherever the
    /// pointer of whoever is at the Mac happens to be.
    var isPointerInside: Bool {
        guard let window, window.isVisible else { return false }
        return bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil))
    }

    /// Where a row is on screen: how far below the top of the visible list its top is.
    func offsetInView(ofItem id: TreeItemID) -> Double? {
        guard let index = index(ofItem: id) else { return nil }
        return Double(outline.rect(ofRow: index).minY) - scrollTop
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        scroll.frame = bounds
        outline.tableColumns.first?.width = max(0, bounds.width - scroll.gutter)
        fade.frame = bounds
        applyStartingScroll()
    }

    /// Where the list goes the first time it has a size, and the row to bring into view from there.
    private var startingScroll: (top: Double, row: TreeItemID?)?

    /// A new tab's list starts here: laid out before the tab first draws, so it doesn't show the top and then move.
    func start(at top: Double, revealing row: TreeItemID? = nil) {
        startingScroll = (top, row)
        needsLayout = true
    }

    private func applyStartingScroll() {
        guard let startingScroll, bounds.height > 0 else { return }
        self.startingScroll = nil
        scroll.layoutSubtreeIfNeeded()
        scrollTop = startingScroll.top
        if let row = startingScroll.row, let index = index(ofItem: row) { reveal(index) }
    }

    /// The top 6 pt of the folders tree fade out (`mask-image`), so rows scrolling under the "Folders" label do not
    /// end mid-letter.
    var fadesTop: Bool = false {
        didSet {
            guard fadesTop != oldValue else { return }
            if fadesTop {
                fade.colors = [NSColor.clear.cgColor, NSColor.black.cgColor]
                // This view is flipped, and so is its mask: y = 0 is its top.
                fade.startPoint = CGPoint(x: 0.5, y: 0)
                fade.endPoint = CGPoint(x: 0.5, y: 1)
                updateFade()
                layer?.mask = fade
            } else {
                layer?.mask = nil
            }
        }
    }

    func updateFade(height: Double = DesignTokens.sidebar.treeFadeHeight) {
        guard bounds.height > 0 else { return }
        fade.locations = [0, NSNumber(value: min(1, height / bounds.height))]
        fade.frame = bounds
    }

    // MARK: Rows

    func row(at index: Int) -> SidebarListRow? {
        items.indices.contains(index) ? items[index].row : nil
    }

    func item(at index: Int) -> SidebarListItem? {
        items.indices.contains(index) ? items[index] : nil
    }

    func index(of item: SidebarListItem) -> Int? {
        items.firstIndex { $0 === item }
    }

    func index(ofItem id: TreeItemID) -> Int? { indexByItem[id] }

    var rowCount: Int { items.count }

    /// The rows now in the list: one whose state is the same is not drawn again. `keepingRowsInPlace`: a row in view
    /// stays where it is on screen, when rows come or go above it, `kept` if it is in view, else the first row in view
    /// that stays. `heightsAtOnce`: a row whose height changes (a note under it) takes its new height at once rather than
    /// growing or shrinking into it, for a caller that scrolls to keep a row in place as it does.
    func apply(
        _ rows: [SidebarListRow], keepingRowsInPlace: Bool = false, kept: TreeItemID? = nil,
        heightsAtOnce: Bool = false
    ) {
        defer { placeDropLine() }
        update(rows, keepingRowsInPlace: keepingRowsInPlace, kept: kept, heightsAtOnce: heightsAtOnce)
    }

    private func update(
        _ rows: [SidebarListRow], keepingRowsInPlace: Bool, kept: TreeItemID?, heightsAtOnce: Bool
    ) {
        let ids = rows.map(\.id)
        let known = Dictionary(items.map { ($0.row.id, $0) }, uniquingKeysWith: { first, _ in first })
        noteChevronTurns(rows, known: known)
        let shownIDs = items.map { $0.row.id }
        if ids != shownIDs {
            let anchor =
                keepingRowsInPlace ? keptInView(kept, among: ids) ?? rowInView(among: ids, shownIDs: shownIDs) : nil
            items = rows.map { row in
                if let item = known[row.id] {
                    item.row = row
                    item.height = rowHeight(row)
                    return item
                }
                return SidebarListItem(row, height: rowHeight(row))
            }
            indexByItem = [:]
            for (index, item) in items.enumerated() {
                if let id = item.row.itemID, indexByItem[id] == nil { indexByItem[id] = index }
            }
            outline.reloadData()
            if let anchor, let index = ids.firstIndex(of: anchor.id) {
                outline.layoutSubtreeIfNeeded()
                scrollTop = Double(outline.rect(ofRow: index).minY) - anchor.offset
            }
            return
        }
        var changedHeights = IndexSet()
        for (index, row) in rows.enumerated() where row != items[index].row {
            items[index].row = row
            let height = rowHeight(row)
            if height != items[index].height {
                items[index].height = height
                changedHeights.insert(index)
            }
            outline.reloadItem(items[index])
        }
        guard !changedHeights.isEmpty else { return }
        guard heightsAtOnce else {
            outline.noteHeightOfRows(withIndexesChanged: changedHeights)
            return
        }
        // The outline animates a change of height unless told it takes no time.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0
            outline.noteHeightOfRows(withIndexesChanged: changedHeights)
        }
    }

    /// Where each row in view is: how far below the top of the list's superview its top is, so the list itself may
    /// move between this and `settle`.
    func rowsOnScreen() -> [NameKeys.Exact: Double] {
        let range = outline.rows(in: scroll.contentView.bounds)
        var drawn: [NameKeys.Exact: Double] = [:]
        for index in range.lowerBound..<range.upperBound where index < items.count {
            drawn[items[index].row.id] = Double(frame.minY + outline.rect(ofRow: index).minY) - scrollTop
        }
        return drawn
    }

    /// The rows in view, laid out where they now are, are drawn going there: each that was in view (`drawn`, as
    /// `rowsOnScreen` gave it) slides from there, each new to the view fades in. Only the drawing moves: the rows are
    /// where they are from the start, for the pointer and for whatever reads them.
    func settle(from drawn: [NameKeys.Exact: Double]) {
        outline.layoutSubtreeIfNeeded()
        let range = outline.rows(in: scroll.contentView.bounds)
        for index in range.lowerBound..<range.upperBound where index < items.count {
            guard let row = outline.rowView(atRow: index, makeIfNecessary: true), let layer = row.layer else {
                continue
            }
            layer.removeAnimation(forKey: Self.settleKey)
            let now = Double(frame.minY + outline.rect(ofRow: index).minY) - scrollTop
            let animation: CABasicAnimation
            if let was = drawn[items[index].row.id] {
                guard abs(was - now) > 0.5 else { continue }
                animation = CABasicAnimation(keyPath: "transform.translation.y")
                animation.fromValue = (was - now) * Self.downward(row, layer)
                animation.toValue = 0
                animation.isAdditive = true
            } else {
                animation = CABasicAnimation(keyPath: "opacity")
                animation.fromValue = 0
                animation.toValue = 1
            }
            animation.duration = Self.settleDuration
            animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(animation, forKey: Self.settleKey)
        }
    }

    /// Which way a row's layer moves for a translation down its y-axis: 1 when that is down the list, as the row's
    /// view coordinates run, -1 when up. Its y-axis is its parent layer's, which runs either way: where the layer sits
    /// in its parent, against where the row is laid out, says which.
    private static func downward(_ row: NSView, _ layer: CALayer) -> Double {
        guard let parent = layer.superlayer else { return 1 }
        let fromTop = abs(layer.frame.minY - row.frame.minY)
        let fromFoot = abs(layer.frame.minY - (parent.bounds.height - row.frame.maxY))
        return fromTop <= fromFoot ? 1 : -1
    }

    private static let settleKey = "settle"
    private static let settleDuration = 0.22

    /// `kept`, when its row is in view and stays, and how far below the top of the view it is.
    private func keptInView(_ kept: TreeItemID?, among ids: [NameKeys.Exact]) -> (id: NameKeys.Exact, offset: Double)? {
        guard let kept, let index = index(ofItem: kept), index < items.count else { return nil }
        let id = items[index].row.id
        guard ids.contains(id) else { return nil }
        let rect = outline.rect(ofRow: index)
        let view = scroll.contentView.bounds
        guard rect.maxY > view.minY, rect.minY < view.maxY else { return nil }
        return (id, Double(rect.minY) - scrollTop)
    }

    /// The first row in view that will still be there, and how far below the top of the view it is. None at the very
    /// top of the list, where what comes first should be seen.
    private func rowInView(
        among ids: [NameKeys.Exact], shownIDs: [NameKeys.Exact]
    ) -> (id: NameKeys.Exact, offset: Double)? {
        guard scrollTop > 0 else { return nil }
        let staying = Set(ids)
        let inView = outline.rows(in: scroll.contentView.bounds)
        guard
            let index = (inView.lowerBound..<inView.upperBound).first(where: {
                $0 < shownIDs.count && staying.contains(shownIDs[$0])
            })
        else { return nil }
        return (shownIDs[index], Double(outline.rect(ofRow: index).minY) - scrollTop)
    }

    /// The rows that just opened or closed, and when: their chevrons turn as their cells are made, in whichever cell the
    /// list reuses for them. Noted a moment ago, or the row has scrolled away and comes back as it is.
    private var chevronTurns: [TreeItemID: TimeInterval] = [:]
    private static let chevronTurnWait = 0.25

    private func noteChevronTurns(_ rows: [SidebarListRow], known: [NameKeys.Exact: SidebarListItem]) {
        for row in rows {
            guard case .item(let next) = row, case .item(let shown)? = known[row.id]?.row,
                next.item.expanded != shown.item.expanded
            else { continue }
            chevronTurns[next.item.id] = ProcessInfo.processInfo.systemUptime
        }
    }

    private func takeChevronTurn(_ id: TreeItemID) -> Bool {
        guard let noted = chevronTurns.removeValue(forKey: id) else { return false }
        return ProcessInfo.processInfo.systemUptime - noted < Self.chevronTurnWait
    }

    func reloadAll() {
        for item in items { item.height = rowHeight(item.row) }
        outline.reloadData()
    }

    private func rowHeight(_ row: SidebarListRow) -> Double {
        switch row {
        case .spacer(_, let height):
            return height
        case .item(let state):
            let layout = DesignTokens.sidebar
            return layout.rowHeight
                + SidebarItemCell.noteHeight(state, width: max(1, Double(bounds.width - scroll.gutter)))
        }
    }

    /// The total height of the rows.
    var contentHeight: Double { items.reduce(0) { $0 + $1.height } }

    // MARK: Scrolling

    /// The frame of a row in the list's own coordinates (the scrolled content).
    func frame(ofRow index: Int) -> NSRect { outline.rect(ofRow: index) }

    /// The row at `y` in the list's content, if any.
    func index(at y: Double) -> Int? {
        let index = outline.row(at: NSPoint(x: 1, y: y))
        return index >= 0 ? index : nil
    }

    /// The height of a folder's row, without notes under it.
    var itemRowHeight: Double? {
        items.contains { if case .item = $0.row { true } else { false } } ? DesignTokens.sidebar.rowHeight : nil
    }

    /// Scrolls to `top`, in the list's bounds, smoothly when asked.
    func scrollTop(to top: Double, animated: Bool) {
        let maximum = max(0, Double(outline.frame.height - scroll.contentView.bounds.height))
        let target = NSPoint(x: 0, y: min(max(0, top), maximum))
        guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            scrollTop = target.y
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            context.allowsImplicitAnimation = true
            scroll.contentView.animator().setBoundsOrigin(target)
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.scroll.reflectScrolledClipView(self.scroll.contentView)
            }
        }
    }

    /// How much of the top of the view is covered over a row, by what is drawn over the rows there (the parents
    /// pinned while scrolling): a row brought into view is brought below it.
    var coveredTop: (_ index: Int) -> Double = { _ in 0 }

    /// "nearest" alignment: scrolls only if the row is not fully inside, below what covers the top.
    func reveal(_ index: Int) {
        let rect = outline.rect(ofRow: index)
        let visible = scroll.contentView.bounds
        let covered = coveredTop(index)
        if rect.minY < visible.minY + covered {
            scrollTop = Double(rect.minY) - covered
        } else if rect.maxY > visible.maxY {
            scroll.contentView.scrollToVisible(rect)
            scroll.reflectScrolledClipView(scroll.contentView)
        }
    }

    /// How much of the list is in view.
    var visibleHeight: Double { Double(scroll.contentView.bounds.height) }

    /// The list's height can be a fraction of a point, which the clip view rounds, so a row revealed at the foot can
    /// end less than a pixel past the visible area.
    func isFullyVisible(_ index: Int) -> Bool {
        let rect = outline.rect(ofRow: index)
        let visible = scroll.contentView.bounds.insetBy(dx: 0, dy: -0.5)
        return rect.minY >= visible.minY + coveredTop(index) && rect.maxY <= visible.maxY
    }

    /// A press in the scrollbar's gutter clears nothing.
    func isInScrollbar(_ event: NSEvent) -> Bool {
        let point = scroll.convert(event.locationInWindow, from: nil)
        return point.x >= scroll.bounds.width - scroll.gutter
    }

    // MARK: Data source

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        item == nil ? items.count : 0
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any { items[index] }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool { false }

    func outlineView(_ outlineView: NSOutlineView, heightOfRowByItem item: Any) -> CGFloat {
        guard let item = item as? SidebarListItem else { return 0 }
        return CGFloat(item.height)
    }

    func outlineView(_ outlineView: NSOutlineView, shouldSelectItem item: Any) -> Bool { false }

    func outlineView(_ outlineView: NSOutlineView, rowViewForItem item: Any) -> NSTableRowView? {
        let id = NSUserInterfaceItemIdentifier("SidebarRow")
        return outlineView.makeView(withIdentifier: id, owner: nil) as? SidebarRowShell
            ?? {
                let made = SidebarRowShell()
                made.identifier = id
                return made
            }()
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let item = item as? SidebarListItem else { return nil }
        switch item.row {
        case .spacer:
            let id = NSUserInterfaceItemIdentifier("SidebarSpacer")
            return outlineView.makeView(withIdentifier: id, owner: nil)
                ?? {
                    let made = SidebarPlainView()
                    made.identifier = id
                    return made
                }()
        case .item(let state):
            let cell =
                outlineView.makeView(withIdentifier: SidebarItemCell.identifier, owner: nil) as? SidebarItemCell
                ?? SidebarItemCell()
            cell.onToggle = { [weak self, weak cell] in
                guard let self, let state = cell?.state else { return }
                self.delegate?.sidebarList(self, toggle: state)
            }
            cell.onEject = { [weak self, weak cell] in
                guard let self, let state = cell?.state else { return }
                self.delegate?.sidebarList(self, eject: state)
            }
            cell.onTrail = { [weak self, weak cell] in
                guard let self, let state = cell?.state else { return }
                self.delegate?.sidebarList(self, openTrail: state)
            }
            cell.onMore = { [weak self, weak cell] in
                guard let self, let state = cell?.state else { return }
                self.delegate?.sidebarList(self, showMore: state)
            }
            cell.onMenu = { [weak self, weak cell] event in
                guard let self, let state = cell?.state,
                    let menu = self.delegate?.sidebarList(self, menuFor: state, event: event)
                else { return }
                NSMenu.popUpContextMenu(menu, with: event, for: self.outline)
            }
            cell.configure(state, width: max(1, Double(outlineView.bounds.width)))
            if takeChevronTurn(state.item.id) { cell.turnChevron() }
            return cell
        }
    }

    // MARK: Dragging favorites

    func beginFavoriteDrag(path: String, state: SidebarRowState, event: NSEvent, in view: NSView) {
        let dragging = NSDraggingItem(pasteboardWriter: SidebarPasteboard.item(favorite: path))
        let index = index(ofItem: state.item.id) ?? 0
        let frame = outline.rect(ofRow: index)
        dragging.setDraggingFrame(frame, contents: Self.snapshot(of: outline, rect: frame))
        delegate?.sidebarList(self, favoriteDragStarted: path)
        let session = outline.beginDraggingSession(with: [dragging], event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = false
    }

    private static func snapshot(of view: NSView, rect: NSRect) -> NSImage? {
        guard let rep = view.bitmapImageRepForCachingDisplay(in: rect) else { return nil }
        view.cacheDisplay(in: rect, to: rep)
        let image = NSImage(size: rect.size)
        image.addRepresentation(rep)
        return image
    }

    /// Where a dragged favorite lands over this point: upper half before the row, lower half after.
    func favoriteDropTarget(at point: NSPoint) -> (path: String, position: Favorites.DropPosition)? {
        let index = outline.row(at: point)
        guard index >= 0, case .item(let state)? = row(at: index), state.item.kind == .favorite,
            let path = state.item.path
        else { return nil }
        let rect = outline.rect(ofRow: index)
        return (path, point.y < rect.minY + DesignTokens.sidebar.rowHeight / 2 ? .before : .after)
    }

    /// Centered on the gap the row's state names, and kept inside the list at its first and last rows.
    private func placeDropLine() {
        let target = items.indices.lazy.compactMap { index -> (index: Int, state: SidebarRowState)? in
            guard case .item(let state) = self.items[index].row, state.dropLine != nil else { return nil }
            return (index, state)
        }.first
        guard let target, let position = target.state.dropLine else {
            dropLine.isHidden = true
            return
        }
        let layout = DesignTokens.sidebar
        let rect = outline.rect(ofRow: target.index)
        let height = layout.dropLineHeight
        let gap = position == .before ? rect.minY : rect.minY + layout.rowHeight
        let inset = layout.rowMarginX + layout.dropLineInset
        dropLine.frame = NSRect(
            x: inset, y: min(max(0, gap - height / 2), outline.bounds.height - height),
            width: max(0, outline.bounds.width - 2 * inset), height: height)
        dropLine.layer?.backgroundColor = ChromeColors.color(SidebarColors.theme(for: self).accent.solid).cgColor
        dropLine.layer?.cornerRadius = height / 2
        dropLine.isHidden = false
    }

    fileprivate func draggingUpdated(_ info: any NSDraggingInfo, in view: NSView) -> NSDragOperation {
        let point = view.convert(info.draggingLocation, from: nil)
        if info.draggingPasteboard.types?.contains(SidebarPasteboard.favoriteType) == true {
            guard reordersFavorites else { return [] }
            let target = favoriteDropTarget(at: point)
            let dragged = info.draggingPasteboard.string(forType: SidebarPasteboard.favoriteType)
            let onItself = target.flatMap { target in dragged.map { samePath(target.path, $0) } } == true
            delegate?.sidebarList(self, favoriteDragOver: onItself ? nil : target)
            return .move
        }
        return fileDropOperation?(self, info, point) ?? []
    }

    fileprivate func performDrop(_ info: any NSDraggingInfo, in view: NSView) -> Bool {
        let point = view.convert(info.draggingLocation, from: nil)
        if let dragged = info.draggingPasteboard.string(forType: SidebarPasteboard.favoriteType) {
            delegate?.sidebarList(self, favoriteDropped: dragged)
            return true
        }
        return fileDrop?(self, info, point) ?? false
    }

    /// What is drawn over the rows somewhere (the pinned parents, the button back), and the row it stands for.
    struct Cover {
        var row: SidebarRowState?
    }

    /// What lies over the rows at a point in the list, if anything.
    var cover: ((NSPoint) -> Cover?)?

    /// The row files dropped at `point`, in the outline, go into: the one drawn over the rows there, else the row there.
    func dropRow(at point: NSPoint) -> SidebarRowState? {
        if let cover = cover?(convert(point, from: outline)) { return cover.row }
        let index = outline.row(at: point)
        guard index >= 0, case .item(let state)? = row(at: index) else { return nil }
        return state
    }

    /// Files dragged over a row.
    var fileDropOperation: ((SidebarListView, any NSDraggingInfo, NSPoint) -> NSDragOperation)?
    var fileDrop: ((SidebarListView, any NSDraggingInfo, NSPoint) -> Bool)?
}

extension SidebarListView: NSDraggingSource {
    nonisolated func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext)
        -> NSDragOperation
    {
        .move
    }

    nonisolated func draggingSession(
        _ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation
    ) {
        MainActor.assumeIsolated { delegate?.sidebarListFavoriteDragEnded(self) }
    }
}

enum SidebarPasteboard {
    /// A favorite dragged to a new place carries this type alone, no files, so the file drops of the sidebar and the
    /// window take no notice of it. The name has to be a valid UTI: under anything else (a MIME type, say) AppKit logs
    /// an error and writes nothing, and the drag reaches no destination.
    static let favoriteType = NSPasteboard.PasteboardType("com.filetrail.native.favorite")

    /// What a favorite's drag carries.
    static func item(favorite path: String) -> NSPasteboardItem {
        let item = NSPasteboardItem()
        item.setString(path, forType: favoriteType)
        return item
    }
}

/// The row shell of the outline: draws nothing; the cell draws the row.
final class SidebarRowShell: NSTableRowView {
    override var isFlipped: Bool { true }

    /// A layer of its own from the start, so a row can be drawn sliding into place as soon as the tree is laid out
    /// (`SidebarListView.settle`).
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func drawBackground(in dirtyRect: NSRect) {}
    override func drawSelection(in dirtyRect: NSRect) {}
    override func drawSeparator(in dirtyRect: NSRect) {}
    override var isEmphasized: Bool {
        get { false }
        set {}
    }
}
