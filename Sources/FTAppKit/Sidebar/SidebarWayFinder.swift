import AppKit
import FTFoundation

/// Show Where You Are: what the folder tree draws over its rows so the folder on screen is never lost in a long tree.
/// The parents of the rows at the top stay pinned there as it scrolls, a button points back to the folder on screen
/// when its row is out of sight, and marks beside the scroll bar show where it and the other pane's folder are. Each
/// is one of the tree's options; none changes the rows.
@MainActor
final class SidebarWayFinder {
    private weak var list: SidebarListView?
    let parents = SidebarPinnedParentsView()
    let back = SidebarBackButton()
    let marks = SidebarScrollMarksView()
    var options = FolderTreeOptions.defaults
    /// The row of the folder on screen, and of the other pane's folder.
    var currentRow: TreeItemID?
    var otherRow: TreeItemID?
    /// A pinned parent was clicked.
    var onOpen: (SidebarRowState) -> Void = { _ in }
    static let maximumParents = 5
    /// What of the list's top the "Folders" label lies over (the separate layout's, in a short sidebar): the pinned
    /// parents start below it.
    var topInset = 0.0

    init(list: SidebarListView) {
        self.list = list
        for view in [parents, back, marks] as [NSView] {
            view.isHidden = true
            list.addSubview(view, positioned: .above, relativeTo: list.scroll)
        }
        parents.onOpen = { [weak self] state in self?.onOpen(state) }
        back.onClick = { [weak self] in self?.bringBack() }
        marks.onClick = { [weak self] id in self?.scrollToMiddle(id) }
        list.cover = { [weak self] point in self?.cover(at: point) }
        list.scroll.contentView.postsBoundsChangedNotifications = true
        scrolled = NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification, object: list.scroll.contentView, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.update() } }
    }

    private var scrolled: (any NSObjectProtocol)?

    isolated deinit {
        if let scrolled { NotificationCenter.default.removeObserver(scrolled) }
    }

    /// Everything placed again from the rows and where the list is scrolled.
    func update() {
        guard let list else { return }
        let parentsHeight = updateParents(list)
        updateBack(list, below: parentsHeight)
        updateMarks(list)
    }

    /// What lies over the rows at `point`, in the list: a pinned parent's row stands for that folder, the button back
    /// for none.
    private func cover(at point: NSPoint) -> SidebarListView.Cover? {
        if !back.isHidden, back.frame.contains(point) { return .init(row: nil) }
        guard !parents.isHidden, parents.frame.contains(point) else { return nil }
        return .init(row: parents.row(atY: point.y - parents.frame.minY))
    }

    // MARK: Pinned parents

    /// The folders holding the rows at the top, each at its own depth, up to five: found row by row down from the top,
    /// as each pinned row covers the next one.
    private func updateParents(_ list: SidebarListView) -> Double {
        guard options.pinsParents, list.rowCount > 0 else {
            parents.isHidden = true
            return 0
        }
        let top = list.scrollTop + topInset
        var chain: [SidebarRowState] = []
        var y = top
        for depth in 0...Self.maximumParents {
            guard let index = list.index(at: y + 1), case .item(let state)? = list.row(at: index) else { break }
            var ancestors: [SidebarRowState] = []
            var parent = state.item.parentID
            while let id = parent, let found = list.index(ofItem: id), case .item(let row)? = list.row(at: found) {
                if row.item.kind == .filesystem, Double(list.frame(ofRow: found).minY) < y {
                    ancestors.insert(row, at: 0)
                }
                parent = row.item.parentID
            }
            chain = Array(ancestors.prefix(Self.maximumParents))
            if chain.count <= depth { break }
            y = top + Double(chain.count) * (list.itemRowHeight ?? 0)
        }
        parents.isHidden = chain.isEmpty
        guard !chain.isEmpty else { return 0 }
        let rowHeight = list.itemRowHeight ?? 28
        let height = Double(chain.count) * rowHeight
        parents.frame = NSRect(
            x: 0, y: topInset, width: max(0, list.bounds.width - list.scroll.gutter), height: height + 1)
        parents.show(chain, rowHeight: rowHeight)
        return topInset + height
    }

    // MARK: The button back

    private func updateBack(_ list: SidebarListView, below parentsHeight: Double) {
        guard options.showsBackButton, let currentRow, let index = list.index(ofItem: currentRow) else {
            back.isHidden = true
            return
        }
        let rect = list.frame(ofRow: index)
        let top = list.scrollTop
        let visible = list.visibleHeight
        let rowMid = Double(rect.midY)
        let above = rowMid < top + parentsHeight
        let below = rowMid > top + visible
        guard above || below else {
            back.isHidden = true
            return
        }
        if case .item(let state)? = list.row(at: index) { back.title = state.item.label }
        back.pointsUp = above
        // At the right edge, past where most names end, and never wider than half the tree: it covers as little of
        // the rows under it as it can.
        let right = list.bounds.width - list.scroll.gutter - 8
        let size = back.fittingSize(maximumWidth: (list.bounds.width - list.scroll.gutter) / 2)
        let y = above ? parentsHeight + 6 : list.bounds.height - size.height - 8
        back.frame = NSRect(x: max(8, right - size.width), y: y, width: size.width, height: size.height)
        back.isHidden = false
    }

    private func bringBack() {
        guard let currentRow else { return }
        scrollToMiddle(currentRow)
    }

    private func scrollToMiddle(_ id: TreeItemID) {
        guard let list, let index = list.index(ofItem: id) else { return }
        let rect = list.frame(ofRow: index)
        list.scrollTop(to: Double(rect.midY) - list.visibleHeight / 2, animated: true)
    }

    // MARK: Marks beside the scroll bar

    private func updateMarks(_ list: SidebarListView) {
        guard options.marksScrollBar else {
            marks.isHidden = true
            return
        }
        let content = list.contentHeight
        guard content > list.visibleHeight + 1 else {
            marks.isHidden = true
            return
        }
        let inset = 4.0
        let reach = SidebarScrollMarksView.reachLeft
        marks.frame = NSRect(
            x: list.bounds.width - list.scroll.gutter - reach, y: inset, width: list.scroll.gutter + reach,
            height: max(0, list.bounds.height - 2 * inset))
        func place(_ id: TreeItemID?) -> SidebarScrollMarksView.Mark? {
            guard let id, let index = list.index(ofItem: id) else { return nil }
            return .init(id: id, fraction: Double(list.frame(ofRow: index).midY) / content)
        }
        marks.current = place(currentRow)
        marks.other = place(otherRow)
        marks.isHidden = marks.current == nil && marks.other == nil
    }
}

/// The parents pinned at the top of the tree: rows drawn as the tree draws them, over a bar of the sidebar's material.
final class SidebarPinnedParentsView: NSView {
    private let material = NSVisualEffectView()
    private var cells: [SidebarItemCell] = []
    private var states: [SidebarRowState] = []
    private var rowHeight = 28.0
    var onOpen: (SidebarRowState) -> Void = { _ in }

    override var isFlipped: Bool { true }

    // Copies of rows the tree has: assistive apps reach the real ones, whose buttons work, not these.
    override func isAccessibilityElement() -> Bool { false }
    override func accessibilityChildren() -> [Any]? { [] }

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityIdentifier("sidebar.pinnedParents")
        material.material = .sidebar
        material.blendingMode = .behindWindow
        material.state = .followsWindowActiveState
        addSubview(material)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Draws the rows again from their states (a new theme).
    func reloadAll() {
        let shown = states
        states = []
        show(shown, rowHeight: rowHeight)
    }

    func show(_ states: [SidebarRowState], rowHeight: Double) {
        self.rowHeight = rowHeight
        let changed = states != self.states
        self.states = states
        while cells.count < states.count {
            let cell = SidebarItemCell()
            addSubview(cell)
            cells.append(cell)
        }
        for (index, cell) in cells.enumerated() {
            cell.isHidden = index >= states.count
            guard index < states.count else { continue }
            if changed { cell.configure(states[index], width: Double(bounds.width)) }
        }
        needsLayout = true
        needsDisplay = true
    }

    override func layout() {
        super.layout()
        material.frame = bounds
        for (index, cell) in cells.enumerated() where !cell.isHidden {
            cell.frame = NSRect(x: 0, y: Double(index) * rowHeight, width: bounds.width, height: rowHeight)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let palette = SidebarColors.theme(for: self).palette
        ChromeColors.color(palette.border).setFill()
        NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()
    }

    /// A press on a pinned row opens its folder; its chevron, too, as the row's folder is what is wanted.
    override func hitTest(_ point: NSPoint) -> NSView? {
        isHidden || !frame.contains(point) ? nil : self
    }

    /// A wheel over it scrolls the tree under it.
    override func scrollWheel(with event: NSEvent) { (superview as? SidebarListView)?.scroll.scrollWheel(with: event) }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// The pinned row at `y` from the top.
    func row(atY y: Double) -> SidebarRowState? {
        let index = Int(y / rowHeight)
        return states.indices.contains(index) ? states[index] : nil
    }

    override func mouseDown(with event: NSEvent) {
        guard let row = row(atY: convert(event.locationInWindow, from: nil).y) else { return }
        onOpen(row)
    }
}

/// The button back to the folder on screen, floating at the right of the tree's edge its row is past.
final class SidebarBackButton: SidebarPlainView {
    override func isAccessibilityElement() -> Bool { !isHidden }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }

    var title = "" {
        didSet {
            guard title != oldValue else { return }
            toolTip = "Back to \u{201C}\(title)\u{201D}, the folder you\u{2019}re in"
            setAccessibilityLabel("Back to \(title)")
            needsDisplay = true
        }
    }
    var pointsUp = true {
        didSet { if pointsUp != oldValue { needsDisplay = true } }
    }
    var onClick: (() -> Void)?
    private var isHovered = false
    private let font = NSFont.systemFont(ofSize: 12, weight: .medium)

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityIdentifier("sidebar.backButton")
        wantsLayer = true
        shadow = {
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.18)
            shadow.shadowBlurRadius = 8
            shadow.shadowOffset = NSSize(width: 0, height: -2)
            return shadow
        }()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func fittingSize(maximumWidth: Double) -> NSSize {
        let width = 12 + 11 + 6 + SidebarText.width(title, font: font) + 14
        return NSSize(width: min(ceil(width), max(60, maximumWidth)), height: 24)
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = SidebarColors.theme(for: self)
        let shape = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        NSColor.windowBackgroundColor.setFill()
        shape.fill()
        (isHovered ? ChromeColors.color(theme.accent.solid) : ChromeColors.color(theme.palette.border)).setStroke()
        shape.lineWidth = 1
        shape.stroke()
        let accent = ChromeColors.color(theme.accent.solid)
        let configuration = NSImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
            .applying(.init(paletteColors: [accent]))
        var x = 12.0
        if let arrow = NSImage(
            systemSymbolName: pointsUp ? "arrow.up" : "arrow.down", accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        {
            arrow.draw(
                in: NSRect(
                    x: x, y: (bounds.height - arrow.size.height) / 2, width: arrow.size.width,
                    height: arrow.size.height))
            x += 11 + 6
        }
        let line = SidebarText.lineHeight(font)
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        (title as NSString).draw(
            with: NSRect(x: x, y: (bounds.height - line) / 2, width: max(0, bounds.width - x - 12), height: line),
            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
            attributes: [.font: font, .foregroundColor: NSColor.labelColor, .paragraphStyle: style])
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        isHidden || !frame.contains(point) ? nil : self
    }

    /// A wheel over it scrolls the tree under it.
    override func scrollWheel(with event: NSEvent) { (superview as? SidebarListView)?.scroll.scrollWheel(with: event) }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self { removeTrackingArea(area) }
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick?() }
    }

    override func mouseDown(with event: NSEvent) {}
}

/// Marks beside the tree's scroll bar: a filled one where the folder on screen is, an outlined one where the other
/// pane's folder is. A click on one scrolls to it; elsewhere the scroll bar takes the press.
final class SidebarScrollMarksView: SidebarPlainView {
    struct Mark: Equatable {
        var id: TreeItemID
        /// Where it is, from the top of the tree's content to its foot.
        var fraction: Double
    }

    var current: Mark? {
        didSet { if current != oldValue { needsDisplay = true } }
    }
    var other: Mark? {
        didSet { if other != oldValue { needsDisplay = true } }
    }
    var onClick: ((TreeItemID) -> Void)?
    static let markHeight = 5.0
    /// How far the marks reach left of the scroll bar's gutter, so they are wide enough to see and to click.
    static let reachLeft = 2.0

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityIdentifier("sidebar.scrollMarks")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func rect(_ mark: Mark, outlined: Bool) -> NSRect {
        let height = outlined ? Self.markHeight + 2 : Self.markHeight
        let y = min(max(0, mark.fraction * bounds.height - height / 2), bounds.height - height)
        return NSRect(x: 1.5, y: y, width: max(0, bounds.width - 3), height: height)
    }

    override func draw(_ dirtyRect: NSRect) {
        let accent = ChromeColors.color(SidebarColors.theme(for: self).accent.solid)
        if let other {
            let shape = NSBezierPath(
                roundedRect: rect(other, outlined: true).insetBy(dx: 0.6, dy: 0.6), xRadius: 2, yRadius: 2)
            shape.lineWidth = 1.2
            accent.setStroke()
            shape.stroke()
        }
        if let current {
            accent.setFill()
            NSBezierPath(roundedRect: rect(current, outlined: false), xRadius: 2, yRadius: 2).fill()
        }
    }

    /// Only a mark takes a press, so the scroll bar under the rest keeps its own.
    private func mark(at point: NSPoint) -> Mark? {
        let local = convert(point, from: superview)
        return [current, other].compactMap { $0 }.first {
            rect($0, outlined: true).insetBy(dx: -2, dy: -4).contains(local)
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, mark(at: point) != nil else { return nil }
        return self
    }

    /// A wheel over a mark scrolls the tree under it.
    override func scrollWheel(with event: NSEvent) { (superview as? SidebarListView)?.scroll.scrollWheel(with: event) }

    override func mouseDown(with event: NSEvent) {
        guard let superview, let mark = mark(at: superview.convert(event.locationInWindow, from: nil)) else { return }
        onClick?(mark.id)
    }
}
