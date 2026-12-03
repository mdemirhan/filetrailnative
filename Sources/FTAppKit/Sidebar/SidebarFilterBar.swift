import AppKit
import FTFoundation

/// What the folder tree's filter bar shows: the text typed, how many rows match of those the tree has to show, and how
/// the text matches.
struct TreeFilterBarState: Equatable {
    var query = ""
    var mode = NameMatchMode.fuzzy
    var shown = 0
    var total = 0
}

/// The folder tree's filter bar, across the top of the tree while a text typed in it filters it: the list's filter bar
/// with the name typed alone (`ListFilterBarView`). From the left: the filter symbol, the text (no caret, as typing
/// goes on in the tree), its count and how it matches, a menu of Fuzzy and Contains; at the right end a ✕ that ends
/// the filter, as Esc does. Where the sidebar is narrow the count gives way first, then how it matches. It is opaque
/// and tinted with the accent, red while the text matches nothing, as the list's is.
final class SidebarFilterBar: NSView {
    private let backdrop = ContentBackdrop()
    /// The accent's wash over the backdrop, red while nothing matches.
    private let tint = NSView()
    private let symbol = NSImageView()
    private let value = ListLabel()
    private let count = ListLabel()
    /// How the text matches, Fuzzy or Contains: a menu of the two.
    let modes = ListFilterBarView.button("treeFilter.mode")
    /// Ends the filter, as Esc does.
    let close = NSButton()
    private var theme = AppearanceModel.shared.theme
    private(set) var state = TreeFilterBarState()
    /// The text matches no row of the tree.
    private(set) var nothingMatches = false

    /// A press anywhere on the bar, its controls too: the tree takes the keyboard.
    var onFocusTree: () -> Void = {}
    /// The pointer left the bar: the sidebar tidies the tree, as for the pointer leaving the tree, if it is off both.
    var onPointerLeft: () -> Void = {}
    /// The pointer is over the bar.
    private(set) var isPointerInside = false
    private var trackingArea: NSTrackingArea?
    var onChooseMode: (NameMatchMode) -> Void = { _ in }
    var onClose: () -> Void = {}

    override var isFlipped: Bool { true }

    /// The bar's height, its bottom edge included: the list's.
    static var height: Double { SelectionLayout.FilterBar.height }

    override init(frame: NSRect) {
        super.init(frame: frame)
        isHidden = true
        addSubview(backdrop)
        tint.wantsLayer = true
        addSubview(tint)
        symbol.image = ListFilterBarView.symbol("magnifyingglass", "Filter folders")
        symbol.imageScaling = .scaleProportionallyDown
        value.font = ThemeFonts.sans(DesignTokens.typeScale.body, .semibold)
        value.lineBreakMode = .byTruncatingTail
        value.setAccessibilityIdentifier("treeFilter.value")
        count.font = NSFont.monospacedDigitSystemFont(ofSize: CGFloat(DesignTokens.typeScale.callout), weight: .regular)
        count.setAccessibilityIdentifier("treeFilter.count")
        modes.toolTip = "How a name typed matches"
        modes.setAccessibilityLabel("Match names by")
        modes.target = self
        modes.action = #selector(openedModes(_:))
        close.image = ListFilterBarView.symbol("xmark", "End Filter")
        close.imagePosition = .imageOnly
        close.isBordered = false
        close.title = ""
        close.refusesFirstResponder = true
        close.toolTip = "End the filter (Esc)"
        close.setAccessibilityIdentifier("treeFilter.close")
        close.target = self
        close.action = #selector(closed(_:))
        for view in [symbol, value, count, modes, close] as [NSView] { addSubview(view) }
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityIdentifier("treeFilter")
        setAccessibilityLabel("Folder Tree Filter")
        applyColors()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Shows the bar with `state`, or takes it away (`shown` false).
    func show(_ shown: Bool, state: TreeFilterBarState, theme: Theme) {
        self.theme = theme
        guard shown else {
            isHidden = true
            nothingMatches = false
            // A hidden view may not hear the pointer leave: it is off the bar.
            isPointerInside = false
            self.state = state
            return
        }
        let changed = state != self.state || isHidden
        self.state = state
        isHidden = false
        nothingMatches = state.shown == 0
        value.stringValue = state.query
        count.stringValue = "\(FormatLocale.count(state.shown)) of \(FormatLocale.count(state.total))"
        modes.title = state.mode.label
        applyColors()
        // The edge is drawn in the theme's colors, which may have changed with nothing else.
        needsDisplay = true
        if changed { needsLayout = true }
    }

    private func applyColors() {
        let palette = theme.palette
        symbol.contentTintColor = NSColor(nothingMatches ? palette.dangerText : palette.textSecondary)
        value.textColor = NSColor(palette.textPrimary)
        count.textColor = NSColor(nothingMatches ? palette.dangerText : palette.textSecondary)
        close.contentTintColor = NSColor(palette.textSecondary)
        let wash =
            nothingMatches ? palette.danger.withAlpha(SelectionLayout.FilterBar.dangerWashAlpha) : theme.accent.softBg
        tint.layer?.backgroundColor = NSColor(wash).cgColor
    }

    /// The edge under the bar: the accent's, red while nothing matches.
    var edgeColor: RGBA { nothingMatches ? theme.palette.danger : theme.accent.border }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(edgeColor).setFill()
        let edge = CGFloat(SelectionLayout.FilterBar.edgeWidth)
        NSRect(x: 0, y: bounds.height - edge, width: bounds.width, height: edge).fill()
    }

    // MARK: Buttons

    @objc private func openedModes(_ sender: NSButton) {
        onFocusTree()
        popUp(modeMenu(), under: sender)
    }

    /// Fuzzy and Contains, the one in use checked.
    func modeMenu() -> NSMenu {
        ListFilterBarView.modeMenu(current: state.mode, target: self, action: #selector(choseMode(_:)))
    }

    @objc private func choseMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let mode = NameMatchMode(rawValue: raw),
            mode != state.mode
        else { return }
        onChooseMode(mode)
    }

    /// Chooses `mode` as picking it in the menu does.
    func chooseMode(_ mode: NameMatchMode) {
        guard mode != state.mode else { return }
        onChooseMode(mode)
    }

    @objc private func closed(_ sender: Any?) {
        onFocusTree()
        onClose()
    }

    private func popUp(_ menu: NSMenu, under button: NSButton) {
        button.state = .off
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.isFlipped ? button.bounds.height + 4 : -4), in: button)
    }

    // MARK: Layout

    /// Whether the count and how the text matches are shown: they give way, the count first, where the sidebar is
    /// narrow.
    private(set) var showsCount = true
    private(set) var showsModes = true

    override func layout() {
        super.layout()
        let layout = SelectionLayout.FilterBar.self
        let edge = CGFloat(layout.edgeWidth)
        let gap = CGFloat(layout.gap)
        backdrop.frame = NSRect(x: 0, y: 0, width: bounds.width, height: max(0, bounds.height - edge))
        tint.frame = backdrop.frame
        let middle = (bounds.height - edge) / 2
        func place(_ view: NSView, x: CGFloat, width: CGFloat, height: CGFloat) {
            view.frame = NSRect(x: x, y: (middle - height / 2).rounded(), width: max(0, width), height: height)
        }
        let controlHeight = CGFloat(SystemButton.height)
        let iconSide: CGFloat = 22
        let symbolSide: CGFloat = 16
        let leftStart = CGFloat(layout.paddingLeft)
        let right = bounds.width - CGFloat(layout.paddingRight) - iconSide
        place(close, x: right, width: iconSide, height: iconSide)
        let modesWidth = ListFilterBarView.width(ListFilterBarView.Look(title: state.mode.label, image: ""))
        let textStart = leftStart + symbolSide + 6
        let least = min(value.textWidth, 40)
        let room = right - gap - textStart
        // The count gives way first, then how the text matches, so the text keeps a few letters at least.
        showsModes = room - least >= modesWidth + gap
        showsCount = showsModes && room - least >= modesWidth + gap + count.textWidth + gap
        count.isHidden = !showsCount
        modes.isHidden = !showsModes
        place(symbol, x: leftStart, width: symbolSide, height: symbolSide)
        var tail: CGFloat = 0
        if showsCount { tail += gap + count.textWidth }
        if showsModes { tail += gap + modesWidth }
        let valueWidth = max(0, min(value.textWidth, room - tail))
        place(value, x: textStart, width: valueWidth, height: value.lineHeight)
        var x = textStart + valueWidth
        if showsCount {
            place(count, x: x + gap, width: count.textWidth, height: count.lineHeight)
            x += gap + count.textWidth
        }
        if showsModes { place(modes, x: x + gap, width: modesWidth, height: controlHeight) }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) { isPointerInside = true }

    override func mouseExited(with event: NSEvent) {
        isPointerInside = false
        onPointerLeft()
    }

    /// The pointer is on the bar, or has left it, as a scenario moves it.
    func pointer(inside: Bool) {
        isPointerInside = inside
        if !inside { onPointerLeft() }
    }

    /// The controls take the pointer and the bar never has the keyboard: a press on it gives the keyboard to the tree.
    override var acceptsFirstResponder: Bool { false }

    override func mouseDown(with event: NSEvent) { onFocusTree() }
}
