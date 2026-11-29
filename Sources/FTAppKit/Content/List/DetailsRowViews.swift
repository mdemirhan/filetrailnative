import AppKit
import FTFileSystem
import FTFoundation

/// The row of the table: it draws nothing itself. The bar inside the cell is the row as drawn (inset from the pane's
/// edges, with rounded corners), and it takes the selection.
final class DetailsRowView: NSTableRowView {
    /// The whole row takes the pointer: AppKit's own separator view inside it would otherwise.
    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
    }

    var cellView: DetailsCellView? { subviews.compactMap { $0 as? DetailsCellView }.first }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        // The cell fills its row, which is as wide as the pane.
        if let cell = cellView, cell.frame != bounds { cell.frame = bounds }
    }

    override var isSelected: Bool {
        didSet {
            if isSelected != oldValue { cellView?.bar.setSelected(isSelected) }
        }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func drawBackground(in dirtyRect: NSRect) {}
    override func drawSelection(in dirtyRect: NSRect) {}
    override func drawSeparator(in dirtyRect: NSRect) {}
    override func drawDraggingDestinationFeedback(in dirtyRect: NSRect) {}
}

/// The table's one cell: a full-width view that holds the inset bar.
final class DetailsCellView: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("name")
    let bar = DetailsBarView()

    init() {
        super.init(frame: .zero)
        identifier = Self.identifier
        addSubview(bar)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let inset = bar.layoutMetrics.rowInset
        bar.frame = NSRect(x: inset, y: 0, width: max(0, bounds.width - 2 * inset), height: bounds.height)
    }
}

/// The Name cell: the icon, then the name.
final class NameCellView: NSView, TextStyleSource {
    let iconView = IconPictureView()
    let label = NameLabel()
    /// The copy or cut glyph after the name of an item on the clipboard.
    let markGlyph = ClipboardMarkGlyph(identifier: "list.row.clipboardMark")
    let tagDots = TagDotsView()

    /// No text field: the name is drawn as a picture, and automation reads it from the label (`ElementFinder`).
    var styleTextField: NSTextField? { nil }

    init() {
        super.init(frame: .zero)
        addSubview(iconView)
        addSubview(label)
        addSubview(markGlyph)
        addSubview(tagDots)
        setAccessibilityIdentifier("list.row.name")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func layout(metrics: DetailsLayout) {
        let icon = metrics.iconSize
        iconView.frame = NSRect(x: 0, y: (bounds.height - icon) / 2, width: icon, height: icon)
        let x = icon + metrics.nameIconGap
        let height = label.lineHeight
        var width = max(0, bounds.width - x)
        let dots = tagDots.isHidden ? 0 : tagDots.dotsWidth + TagDotsView.gap
        let glyph = markGlyph.isHidden ? 0 : ClipboardMarkGlyph.size + CGFloat(ClipboardLayout.Mark.gap)
        if dots + glyph > 0 {
            // The tags and the glyph follow the name; a name that does not fit is shortened, and they keep their size.
            width = max(0, min(ceil(label.textWidth), bounds.width - x - dots - glyph))
            // After the text itself: the label's frame is whole points wide, the text isn't.
            let textEnd = min(label.textWidth, width)
            if dots > 0 {
                tagDots.frame = NSRect(
                    x: x + textEnd + TagDotsView.gap, y: 0, width: tagDots.dotsWidth, height: bounds.height)
            }
            if glyph > 0 {
                let size = ClipboardMarkGlyph.size
                markGlyph.frame = NSRect(
                    x: x + textEnd + dots + CGFloat(ClipboardLayout.Mark.gap), y: (bounds.height - size) / 2,
                    width: size, height: size)
            }
        }
        label.frame = RowTextLabel.lineFrame(
            x: x, width: width, height: bounds.height, lineHeight: height, scale: PictureLabel.scale(of: self))
    }
}

/// A transparent view over a row that marks it for automation: an odd (striped) row, a selected one. It reports the
/// row's name as its text.
final class RowMarkerView: NSView, TextStyleSource {
    weak var source: NSView?
    var styleTextField: NSTextField? { source as? NSTextField }

    init(id: String) {
        super.init(frame: .zero)
        setAccessibilityIdentifier(id)
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// A size bar, drawn behind the size.
final class SizeBarView: NSView {
    var color: NSColor = .clear {
        didSet { needsDisplay = true }
    }
    var radius: CGFloat = 0

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        color.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
    }
}

/// The Size cell: the text at the right edge, and the bar behind it while sorted by size.
final class SizeCellView: NSView {
    let label = RowTextLabel()
    let bar = SizeBarView()

    init() {
        super.init(frame: .zero)
        label.alignment = .right
        addSubview(bar)
        addSubview(label)
        // The bar's overhang and its right-hand rounding are cut at the cell's edge.
        clipsToBounds = true
        setAccessibilityIdentifier("list.row.sizeCell")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// The row as drawn: a bar inset from the pane's edges, rounded, striped or selected, with a cell for each column.
/// Cells are laid out by hand.
final class DetailsBarView: NSView {
    let nameCell = NameCellView()
    let sizeCell = SizeCellView()
    private var labels: [DetailColumn: RowTextLabel] = [:]

    private(set) var layoutMetrics = DesignTokens.details(density: .standard)
    private var columnSet = DetailsColumnSet(columns: [.name], widths: [:])
    private var colors = RowColors.make(
        theme: AppearanceModel.shared.theme, layout: DesignTokens.details(density: .standard), selected: false,
        odd: false, paneFocused: false, windowActive: true)
    private weak var host: (any ContentPaneHost)?
    private(set) var entry: DirectoryEntry?
    /// The entry's path as its row spells it: what tells the row from that of a name that differs only in how an
    /// accent is encoded.
    private var key: DiskPath?
    /// The row it is striped as.
    private(set) var row = 0
    private var selected = false
    private var iconRequest: LoadHandle?
    private var sizeBarFraction: Double?
    private let oddMarker = RowMarkerView(id: "list.row.odd")
    private let selectedMarker = RowMarkerView(id: "list.row.selected")
    /// Marks a cut row for automation.
    private let cutMarker = RowMarkerView(id: "list.row.cut")
    /// Marks the row a drag would drop into.
    private let dropMarker = RowMarkerView(id: "list.row.dropTarget")
    private var dropState: DropTargetState?

    var nameLabel: NameLabel { nameCell.label }

    init() {
        super.init(frame: .zero)
        addSubview(oddMarker)
        addSubview(selectedMarker)
        addSubview(cutMarker)
        addSubview(dropMarker)
        addSubview(nameCell)
        addSubview(sizeCell)
        setAccessibilityIdentifier("list.row")
        oddMarker.source = nameCell.label
        selectedMarker.source = nameCell.label
        cutMarker.source = nameCell.label
        dropMarker.source = nameCell.label
        sizeCell.label.setAccessibilityIdentifier("list.row.size")
        sizeCell.bar.setAccessibilityIdentifier("list.row.sizeBar")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    // MARK: Content

    func configure(
        entry: DirectoryEntry, key: DiskPath, row: Int, selected: Bool, host: any ContentPaneHost,
        columnSet: DetailsColumnSet, layout: DetailsLayout
    ) {
        self.host = host
        self.entry = entry
        self.key = key
        self.row = row
        self.selected = selected
        self.columnSet = columnSet
        layoutMetrics = layout
        nameLabel.stringValue = entry.name
        nameLabel.fileExtension = entry.fileExtension
        nameLabel.marks = host.nameMarks(entry.name)
        toolTip = entry.path
        showIcon(for: entry, key: key, host: host)
        refreshCells()
        needsLayout = true
        needsDisplay = true
    }

    /// Reads the row's details again (they arrived, a folder size came in, the clock moved on).
    func refreshCells() {
        guard let entry, let key, let host else { return }
        let layout = layoutMetrics
        let metadata = host.metadata(for: entry.path)
        let now = RelativeClock.shared.relativeNow
        colors = RowColors.make(
            theme: host.theme, layout: layout, selected: selected, odd: row % 2 == 1,
            paneFocused: host.paneHasKeyboard, windowActive: host.windowIsActive)
        let font = ListFonts.row(layout)
        nameLabel.font = font
        nameLabel.textColor = NSColor(colors.name)
        nameLabel.marksUnderlined = selected && host.paneHasKeyboard && host.windowIsActive
        // The rename field stands in for the name it edits.
        nameLabel.isHidden = host.inlineRename?.key == key
        // An item on the clipboard: its glyph after the name, and a cut one dimmed.
        let mark = host.clipboardMarks?.mark(for: entry.path)
        nameCell.markGlyph.mark = mark
        nameCell.markGlyph.color = ClipboardMarkGlyph.color(theme: host.theme, onSelection: marksOnSelection)
        nameLabel.alphaValue = mark == .cut ? CGFloat(ClipboardLayout.Mark.cutLabelAlpha) : 1
        nameCell.iconView.alphaValue = entry.isHidden ? CGFloat(HiddenItemLook.iconAlpha) : 1
        nameCell.tagDots.colors = host.tagColors(for: entry)
        nameCell.tagDots.toolTip = ListCellText.tags(host.tags(for: entry)).tooltip
        cutMarker.isHidden = mark != .cut
        dropState = host.dropState(for: entry.path)
        showDrop(dropState.map { ($0, host.theme) })
        dropMarker.isHidden = dropState == nil || dropState == .invalid
        DropHighlight.setWiggle(nameCell.iconView, on: dropState == .springing)
        sizeBarFraction = nil
        for column in columnSet.columns where column != .name {
            let content = ListCellText.content(
                column: column, entry: entry, metadata: metadata, folderSize: host.folderSizeEntry(entry.path),
                now: now, tags: column == .tags ? host.tags(for: entry) : nil,
                dateTaken: column == .dateTaken ? host.dateTaken(of: entry) : nil)
            switch column {
            case .size:
                sizeCell.label.font = font
                sizeCell.label.stringValue = content.text
                sizeCell.label.textColor = NSColor(content.isPlaceholder ? colors.placeholder : colors.cell)
                if let scale = host.sizeBarScale {
                    sizeBarFraction = SizeBars.fraction(bytes: host.sizeBytes(of: entry), maxBytes: scale)
                }
                sizeCell.bar.color = NSColor(colors.sizeBar.withAlpha(colors.sizeBarAlpha))
                sizeCell.bar.radius = CGFloat(DesignTokens.radii.xs)
            case .folder:
                // Right to left, so a long folder loses its start ("…src › lib").
                let label = label(for: column)
                label.font = font
                label.stringValue = host.search?.folderLabel(key) ?? ""
                label.textColor = NSColor(colors.cell)
                label.toolTip = NodePath.dirname(entry.path)
            case .tags:
                let label = label(for: column)
                label.font = font
                label.textColor = NSColor(colors.cell)
                (label as? TagsLabel)?.tags = host.tags(for: entry) ?? []
                label.stringValue = content.text
                label.toolTip = content.tooltip
            default:
                let label = label(for: column)
                label.font = column == .permissions ? ListFonts.permissions(layout) : font
                label.stringValue = content.text
                label.textColor = NSColor(colors.cell)
                label.toolTip = content.tooltip
            }
        }
        oddMarker.isHidden = row % 2 != 1
        selectedMarker.isHidden = !selected
        needsLayout = true
        needsDisplay = true
    }

    private func label(for column: DetailColumn) -> RowTextLabel {
        if let existing = labels[column] { return existing }
        let label: RowTextLabel =
            switch column {
            case .folder: FolderColumnLabel()
            case .tags: TagsLabel()
            default: RowTextLabel()
            }
        label.setAccessibilityIdentifier("list.row.cell.\(column.rawValue)")
        addSubview(label)
        labels[column] = label
        return label
    }

    private func showIcon(for entry: DirectoryEntry, key: DiskPath, host: any ContentPaneHost) {
        iconRequest?.cancel()
        iconRequest = nil
        nameCell.iconView.image = nil
        guard let store = host.iconStore else { return }
        let request = IconRequest(entry: entry.iconEntry)
        switch store.lookup(request) {
        case .image(let image): nameCell.iconView.image = image
        case .none: break
        case .missing:
            iconRequest = store.load(request) { [weak self] image in
                guard let self, self.key == key else { return }
                self.nameCell.iconView.image = image
            }
        }
    }

    // MARK: Selection and look

    func setSelected(_ value: Bool) {
        guard value != selected else { return }
        selected = value
        refreshCells()
    }

    /// Whether the dates in this row read in minutes (they need the minute clock).
    var readsInMinutes: Bool {
        guard let entry, let host else { return false }
        let metadata = host.metadata(for: entry.path)
        let now = RelativeClock.shared.relativeNow
        return columnSet.columns.contains { column in
            switch column {
            case .modified: ListCellText.readsInMinutes(ListCellText.modifiedAt(entry, metadata), now: now)
            case .created: ListCellText.readsInMinutes(ListCellText.createdAt(entry, metadata), now: now)
            case .added: ListCellText.readsInMinutes(ListCellText.addedAt(entry, metadata), now: now)
            case .lastOpened: ListCellText.readsInMinutes(metadata?.lastOpenedAt, now: now)
            case .dateTaken: ListCellText.readsInMinutes(host.dateTaken(of: entry), now: now)
            default: false
            }
        }
    }

    // MARK: Drawing and layout

    /// The stripe or the selection is the layer's color and corners, which Core Animation draws: drawn by the bar,
    /// AppKit drew it a strip at a time as the row came into view, and again as each row scrolled in.
    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        guard let layer else { return }
        layer.backgroundColor = colors.background.map { NSColor($0).cgColor }
        layer.cornerRadius = CGFloat(layoutMetrics.rowRadius)
    }

    /// What a drop on the row would do, while a drag is over it: drawn over the stripe by a view that is there only as
    /// long as the drag is.
    private func showDrop(_ drop: (state: DropTargetState, theme: Theme)?) {
        guard let drop else {
            dropView?.removeFromSuperview()
            dropView = nil
            return
        }
        let view = dropView ?? DropHighlightView(frame: bounds)
        if dropView == nil {
            view.autoresizingMask = [.width, .height]
            addSubview(view, positioned: .below, relativeTo: nil)
            dropView = view
        }
        view.radius = CGFloat(layoutMetrics.rowRadius)
        view.drop = drop
    }
    private var dropView: DropHighlightView?

    /// A selected row in the focused list of the window in front: the glyph and the flash take the text's color.
    private var marksOnSelection: Bool {
        selected && (host?.paneHasKeyboard ?? false) && (host?.windowIsActive ?? false)
    }

    /// The row's item was just copied or cut: its mark flashes.
    func flashClipboardMark() {
        guard let entry, let host, host.clipboardMarks?.flashes(entry.path) == true else { return }
        ClipboardFlash.flash(
            self, color: ClipboardMarkGlyph.color(theme: host.theme, onSelection: marksOnSelection),
            radius: CGFloat(layoutMetrics.rowRadius))
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsLayout = true
    }

    /// On a screen of another scale the text is placed again, on that screen's whole pixels.
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsLayout = true
    }

    /// The scale the text was last placed for; a view put in a window of another scale places it again.
    private var placedScale: CGFloat = 0

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil, PictureLabel.scale(of: self) != placedScale { needsLayout = true }
    }

    override func layout() {
        super.layout()
        let layout = layoutMetrics
        oddMarker.frame = bounds
        selectedMarker.frame = bounds
        cutMarker.frame = bounds
        dropMarker.frame = bounds
        for label in labels.values { label.isHidden = true }
        sizeCell.isHidden = true
        let scale = PictureLabel.scale(of: self)
        placedScale = scale
        var x = layout.rowPaddingInline
        for column in columnSet.columns {
            let width = columnSet.width(column)
            switch column {
            case .name:
                let icon = layout.iconSize
                nameCell.frame = NSRect(x: x, y: (bounds.height - icon) / 2, width: width, height: icon)
                nameCell.layout(metrics: layout)
            case .size:
                sizeCell.isHidden = false
                sizeCell.frame = NSRect(x: x, y: 0, width: width, height: bounds.height)
                // Right-aligned from a right edge on a whole pixel, so the sizes of every row end in one line.
                let right = (width * scale).rounded(.down) / scale
                let textWidth = min(right, (sizeCell.label.textWidth * scale).rounded(.up) / scale)
                sizeCell.label.frame = RowTextLabel.lineFrame(
                    x: right - textWidth, width: textWidth, height: bounds.height,
                    lineHeight: sizeCell.label.lineHeight, scale: scale)
                if let span = SizeBars.span(fraction: sizeBarFraction, cellWidth: width, layout: layout) {
                    sizeCell.bar.isHidden = false
                    sizeCell.bar.frame = NSRect(
                        x: span.x, y: layout.sizeBarInsetVertical, width: span.width,
                        height: max(0, bounds.height - 2 * layout.sizeBarInsetVertical))
                } else {
                    sizeCell.bar.isHidden = true
                }
            default:
                let label = label(for: column)
                label.isHidden = false
                label.frame = RowTextLabel.lineFrame(
                    x: x, width: width, height: bounds.height, lineHeight: label.lineHeight, scale: scale)
            }
            x += width + layout.columnGap
        }
    }

    isolated deinit {
        iconRequest?.cancel()
    }
}
