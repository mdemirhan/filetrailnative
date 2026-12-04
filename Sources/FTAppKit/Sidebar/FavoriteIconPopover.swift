// Change Icon…: the system's symbols a favorite can have, in a grid under a filter, in a popover beside the favorite
import AppKit
import FTFoundation

/// The icon picker of a favorite: its title, a filter, the symbols (`FavoriteSymbols.all`) in a grid with the
/// favorite's own marked, and the name of the one highlighted. A click, or Return on the one highlighted, gives the
/// favorite that icon and closes it; the arrows move the highlight while the filter keeps the keyboard. Esc clears
/// the filter, then closes it; so does a click outside.
@MainActor
final class FavoriteIconPopover: NSObject, NSPopoverDelegate {
    /// The one shown: opening another closes it.
    private(set) static var shown: FavoriteIconPopover?

    private let popover = NSPopover()
    /// The window it hangs from, which has the keyboard back when it closes by Escape.
    private weak var parent: NSWindow?
    /// The favorite's icon as it opened.
    let current: FavoriteIconID
    private let choose: (FavoriteIconID) -> Void
    /// Whether the running macOS has a symbol: one it hasn't would be a blank cell, so it isn't offered.
    private let symbolExists: @MainActor (String) -> Bool
    /// The symbols the filter leaves, in the grid's order.
    private(set) var symbols: [FavoriteSymbols.Symbol]
    let view: FavoriteIconPickerView

    /// `name`: the favorite's, for the title. `choose`: what a symbol chosen does. `symbolExists`: whether macOS has
    /// a symbol (tests give their own).
    init(
        name: String, current: FavoriteIconID, symbolExists: @escaping @MainActor (String) -> Bool = SymbolGlyph.exists,
        choose: @escaping (FavoriteIconID) -> Void
    ) {
        self.current = current
        self.choose = choose
        self.symbolExists = symbolExists
        symbols = FavoriteSymbols.all.filter { symbolExists($0.icon.symbolName) }
        view = FavoriteIconPickerView(title: "Icon for \u{201C}\(name)\u{201D}")
        super.init()
        view.owner = self
        let controller = NSViewController()
        controller.view = view
        popover.contentViewController = controller
        popover.contentSize = FavoriteIconPickerView.size
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self
        view.show(symbols, current: current, highlighted: symbols.firstIndex { $0.icon == current })
    }

    /// Shows it at `rect` of `anchor`, closing the one shown before, with the favorite's icon in view.
    func show(relativeTo rect: NSRect, of anchor: NSView) {
        Self.shown?.close()
        parent = anchor.window
        guard anchor.window?.isVisible == true else { return }
        Self.shown = self
        popover.show(relativeTo: rect, of: anchor, preferredEdge: .maxX)
        view.window?.makeFirstResponder(view.filter)
        view.revealHighlighted()
    }

    /// It has closed, by a choice, Esc or a click outside: what the tests see where nothing comes on screen.
    private(set) var closed = false

    func close() {
        closed = true
        popover.close()
        if Self.shown === self { Self.shown = nil }
    }

    /// Closed by Escape: the keyboard goes back to where it was in the window it hung from.
    func closeByKey() {
        close()
        MainWindowController.keyboardBackFromPopover(in: parent)
    }

    var isShown: Bool { popover.isShown }

    nonisolated func popoverDidClose(_ notification: Notification) {
        MainActor.assumeIsolated {
            closed = true
            if Self.shown === self { Self.shown = nil }
        }
    }

    /// The symbols the filter's text finds; the first is highlighted, or with no text the favorite's own.
    func filterChanged() {
        let text = view.filter.stringValue
        symbols = FavoriteSymbols.matching(text).filter { symbolExists($0.icon.symbolName) }
        let highlighted = text.isEmpty ? symbols.firstIndex { $0.icon == current } : (symbols.isEmpty ? nil : 0)
        view.show(symbols, current: current, highlighted: highlighted)
        view.revealHighlighted()
    }

    /// A symbol was clicked, or Return pressed on it: the favorite takes it, and the picker closes.
    func pick(_ icon: FavoriteIconID) {
        close()
        MainWindowController.keyboardBackFromPopover(in: parent)
        if icon != current { choose(icon) }
    }
}

/// The picker's content: its title, the filter, the grid in a scroll view, and the foot with the highlighted symbol's
/// name.
@MainActor
final class FavoriteIconPickerView: NSView, NSSearchFieldDelegate {
    weak var owner: FavoriteIconPopover?
    let title: NSTextField
    let filter = NSSearchField()
    let grid = FavoriteIconGridView()
    private let scroll = NSScrollView()
    let name = NSTextField(labelWithString: "")
    private let hint = NSTextField(labelWithString: "Arrows to move, ↩ to choose")

    static let inset: CGFloat = 10
    /// The grid's own margin inside the inset, on each side: the overlay scroller shows over it while it scrolls.
    static let gridMargin: CGFloat = 6
    static let titleHeight: CGFloat = 18
    static let filterHeight: CGFloat = 24
    static let footHeight: CGFloat = 24
    /// Rows of the grid in view at a time: the popover is as tall whatever the filter leaves.
    static let rowsShown = 6
    static var size: NSSize {
        NSSize(
            width: 2 * (inset + gridMargin) + FavoriteIconGridView.width,
            height: inset + titleHeight + 8 + filterHeight + 8 + FavoriteIconGridView.height(rows: rowsShown) + 6
                + footHeight + 6)
    }

    init(title text: String) {
        title = NSTextField(labelWithString: text)
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        setAccessibilityIdentifier("favoriteIconPopover")
        title.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        title.alignment = .center
        title.lineBreakMode = .byTruncatingMiddle
        title.setAccessibilityIdentifier("favoriteIconPopover.title")
        filter.placeholderString = "Search Symbols"
        filter.delegate = self
        filter.sendsSearchStringImmediately = true
        filter.setAccessibilityIdentifier("favoriteIconPopover.filter")
        grid.onPick = { [weak self] icon in self?.owner?.pick(icon) }
        scroll.documentView = grid
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        name.lineBreakMode = .byTruncatingTail
        name.setAccessibilityIdentifier("favoriteIconPopover.name")
        hint.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        hint.textColor = .secondaryLabelColor
        hint.alignment = .right
        for subview in [title, filter, scroll, name, hint] { addSubview(subview) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        let inset = Self.inset
        let width = bounds.width - 2 * inset
        var y = inset
        title.frame = NSRect(x: inset, y: y, width: width, height: Self.titleHeight)
        y += Self.titleHeight + 8
        filter.frame = NSRect(x: inset, y: y, width: width, height: Self.filterHeight)
        y += Self.filterHeight + 8
        let gridHeight = FavoriteIconGridView.height(rows: Self.rowsShown)
        scroll.frame = NSRect(
            x: inset + Self.gridMargin, y: y, width: FavoriteIconGridView.width, height: gridHeight)
        grid.frame.size.width = FavoriteIconGridView.width
        y += gridHeight + 6
        let hintWidth = ceil(hint.intrinsicContentSize.width)
        name.frame = NSRect(x: inset, y: y + 3, width: max(0, width - hintWidth - 8), height: Self.footHeight - 6)
        hint.frame = NSRect(x: inset + width - hintWidth, y: y + 4, width: hintWidth, height: Self.footHeight - 8)
    }

    func show(_ symbols: [FavoriteSymbols.Symbol], current: FavoriteIconID, highlighted: Int?) {
        grid.show(symbols, current: current, highlighted: highlighted)
        showName()
    }

    func revealHighlighted() {
        guard let index = grid.highlighted else {
            grid.scroll(.zero)
            return
        }
        grid.scrollToVisible(grid.frame(of: index).insetBy(dx: 0, dy: -FavoriteIconGridView.gap))
    }

    /// The foot names the symbol highlighted, or says nothing matches.
    private func showName() {
        if let index = grid.highlighted, grid.symbols.indices.contains(index) {
            name.stringValue = grid.symbols[index].title
            name.textColor = .labelColor
        } else {
            name.stringValue = grid.symbols.isEmpty ? "No Matching Symbols" : ""
            name.textColor = .secondaryLabelColor
        }
    }

    private func move(_ step: FavoriteIconGridView.Step) {
        guard let next = grid.step(step) else { return }
        grid.highlighted = next
        showName()
        revealHighlighted()
    }

    // MARK: The filter

    func controlTextDidChange(_ notification: Notification) {
        owner?.filterChanged()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveDown(_:)): move(.down)
        case #selector(NSResponder.moveUp(_:)): move(.up)
        case #selector(NSResponder.moveLeft(_:)): move(.left)
        case #selector(NSResponder.moveRight(_:)): move(.right)
        case #selector(NSResponder.insertNewline(_:)):
            if let index = grid.highlighted, grid.symbols.indices.contains(index) {
                owner?.pick(grid.symbols[index].icon)
            }
        case #selector(NSResponder.cancelOperation(_:)):
            if filter.stringValue.isEmpty {
                owner?.closeByKey()
            } else {
                filter.stringValue = ""
                owner?.filterChanged()
            }
        default:
            return false
        }
        return true
    }
}

/// The grid of symbols: `columns` across, each in a square cell; the favorite's own on a tinted square, the one
/// highlighted in the accent.
@MainActor
final class FavoriteIconGridView: NSView {
    static let columns = 8
    static let cell: CGFloat = 32
    static let gap: CGFloat = 2
    static let symbolSize: CGFloat = 18
    static var width: CGFloat { CGFloat(columns) * cell + CGFloat(columns - 1) * gap }
    static func height(rows: Int) -> CGFloat { CGFloat(rows) * cell + CGFloat(max(0, rows - 1)) * gap }

    private(set) var symbols: [FavoriteSymbols.Symbol] = []
    private(set) var cells: [FavoriteIconCell] = []
    private var current: FavoriteIconID?
    var highlighted: Int? {
        didSet { for (index, cell) in cells.enumerated() { cell.isHighlighted = index == highlighted } }
    }
    var onPick: (FavoriteIconID) -> Void = { _ in }

    override var isFlipped: Bool { true }

    init() {
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Symbols")
        setAccessibilityIdentifier("favoriteIconPopover.grid")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(_ symbols: [FavoriteSymbols.Symbol], current: FavoriteIconID, highlighted: Int?) {
        self.symbols = symbols
        self.current = current
        for cell in cells { cell.removeFromSuperview() }
        cells = symbols.enumerated().map { index, symbol in
            let cell = FavoriteIconCell(symbol: symbol, isCurrent: symbol.icon == current)
            cell.frame = frame(of: index)
            cell.onPress = { [weak self] in self?.onPick(symbol.icon) }
            addSubview(cell)
            return cell
        }
        let rows = (symbols.count + Self.columns - 1) / Self.columns
        setFrameSize(NSSize(width: Self.width, height: Self.height(rows: rows)))
        self.highlighted = highlighted
    }

    /// Where the symbol at `index` is drawn.
    func frame(of index: Int) -> NSRect {
        let step = Self.cell + Self.gap
        return NSRect(
            x: CGFloat(index % Self.columns) * step, y: CGFloat(index / Self.columns) * step, width: Self.cell,
            height: Self.cell)
    }

    enum Step { case up, down, left, right }

    /// The symbol an arrow highlights from the one highlighted: from none, the first; it stays at the grid's edges,
    /// and ↓ from a row above a short last row goes to the last symbol. Nil when there are none.
    func step(_ step: Step) -> Int? {
        guard !symbols.isEmpty else { return nil }
        guard let from = highlighted, symbols.indices.contains(from) else { return 0 }
        let last = symbols.count - 1
        switch step {
        case .left: return max(0, from - 1)
        case .right: return min(last, from + 1)
        case .up: return from >= Self.columns ? from - Self.columns : from
        case .down:
            let below = from + Self.columns
            if below <= last { return below }
            // In the last row already, or over the gap a short last row leaves.
            return from / Self.columns == last / Self.columns ? from : last
        }
    }
}

/// A symbol of the grid, which a click chooses; its name is its tooltip.
@MainActor
final class FavoriteIconCell: NSView {
    let symbol: FavoriteSymbols.Symbol
    let isCurrent: Bool
    var isHighlighted = false {
        didSet { if isHighlighted != oldValue { needsDisplay = true } }
    }
    var onPress: () -> Void = {}

    init(symbol: FavoriteSymbols.Symbol, isCurrent: Bool) {
        self.symbol = symbol
        self.isCurrent = isCurrent
        super.init(frame: .zero)
        toolTip = symbol.title
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(symbol.title)
        setAccessibilityIdentifier("favoriteIconPopover.symbol")
        if isCurrent { setAccessibilityValue("Current") }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onPress() }
    }

    override func accessibilityPerformPress() -> Bool {
        onPress()
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        let box = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6)
        if isHighlighted {
            NSColor.selectedContentBackgroundColor.setFill()
            box.fill()
        } else if isCurrent {
            NSColor.quaternaryLabelColor.setFill()
            box.fill()
        }
        let size = FavoriteIconGridView.symbolSize
        let rect = NSRect(x: (bounds.width - size) / 2, y: (bounds.height - size) / 2, width: size, height: size)
        SymbolGlyph.draw(
            symbol.icon.symbolName, in: rect,
            color: isHighlighted ? .alternateSelectedControlTextColor : .labelColor)
    }
}
