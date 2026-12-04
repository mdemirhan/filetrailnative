import AppKit
import FTFoundation

/// Text that acts as a link: the accent color, underlined under the pointer.
final class TextLinkView: NSView, TextStyleSource {
    var styleTextField: NSTextField? { label }
    let label = FlushTextField(labelWithString: "")
    var onClick: (() -> Void)?
    var color: (Theme) -> RGBA = { $0.accent.solid } {
        didSet { applyStyle() }
    }
    private var isHovered = false { didSet { applyStyle() } }

    init(identifier: String) {
        super.init(frame: .zero)
        label.isSelectable = false
        label.lineBreakMode = .byTruncatingTail
        addSubview(label)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityIdentifier(identifier)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }
    var font: NSFont = ThemeFonts.sans(DesignTokens.typeScale.callout) { didSet { applyStyle() } }

    var text: String {
        get { label.stringValue }
        set {
            label.stringValue = newValue
            setAccessibilityLabel(newValue)
            applyStyle()
        }
    }

    var naturalWidth: Double { (text as NSString).size(withAttributes: [.font: font]).width }
    var naturalHeight: Double { lineBox(font) }

    func applyStyle() {
        let theme = infoTheme
        let ink = NSColor(color(theme))
        label.font = font
        label.textColor = ink
        if isHovered {
            label.attributedStringValue = NSAttributedString(
                string: label.stringValue,
                attributes: [
                    .font: font, .foregroundColor: ink, .underlineStyle: NSUnderlineStyle.single.rawValue,
                ])
        } else {
            label.attributedStringValue = NSAttributedString(
                string: label.stringValue, attributes: [.font: font, .foregroundColor: ink])
        }
    }

    override func layout() {
        super.layout()
        label.frame = bounds
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self { removeTrackingArea(area) }
        addTrackingArea(
            NSTrackingArea(
                rect: bounds, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick?() }
    }

    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyStyle()
    }
}

/// A folder's size in the Info panel: Calculate, then the turning stop ring (dimmed while it waits for another folder),
/// then the size over the counts with a refresh button; a size that couldn't be calculated says so, with why as its
/// tooltip, and offers to try again.
final class FolderSizeCellView: NSView {
    private(set) var entry = FolderSizeEntry.idle
    var onCalculate: () -> Void = {}
    var onRecalculate: () -> Void = {}
    var onCancel: () -> Void = {}

    private let calculate: TextLinkView
    private let failedLine = FlushTextField(labelWithString: "")
    private let sizeLine = FlushTextField(labelWithString: "")
    private let itemsLine = FlushTextField(labelWithString: "")
    private let refresh: InfoIconButton
    private let stop: SizeStopRing
    private let delay = DelayedFlag()

    /// The gap between the size and the button after it: 6 pt.
    static let gap = 6.0
    static let refreshSize = 11.0
    /// The stop ring's box: the refresh button's arrow with a little room, as the status bar has it.
    static let stopSide = 14.0

    init(identifier: String) {
        calculate = TextLinkView(identifier: identifier + ".calculate")
        refresh = InfoIconButton(
            glyph: .refresh, iconSize: Self.refreshSize, cornerRadius: 0,
            identifier: identifier + ".refresh", label: "Recalculate folder size")
        stop = SizeStopRing(diameter: SizeStopRing.arrowDiameter, identifier: identifier + ".stop")
        super.init(frame: .zero)
        setAccessibilityIdentifier(identifier)
        calculate.text = "Calculate"
        calculate.font = tabularFont(DesignTokens.typeScale.callout, weight: 600)
        failedLine.stringValue = "Couldn\u{2019}t Calculate"
        failedLine.font = ThemeFonts.sans(DesignTokens.typeScale.callout)
        failedLine.lineBreakMode = .byTruncatingTail
        failedLine.setAccessibilityIdentifier(identifier + ".failed")
        for field in [sizeLine, itemsLine] {
            field.lineBreakMode = .byTruncatingTail
            field.alignment = .right
        }
        sizeLine.font = ThemeFonts.sans(DesignTokens.typeScale.callout)
        itemsLine.font = ThemeFonts.sans(DesignTokens.typeScale.small)
        sizeLine.setAccessibilityIdentifier(identifier + ".size")
        itemsLine.setAccessibilityIdentifier(identifier + ".items")
        refresh.tooltip = "Calculate Size Again"
        refresh.normalColor = { $0.palette.textDim }
        refresh.hoverColor = { $0.accent.solid }
        refresh.onClick = { [weak self] in self?.onRecalculate() }
        calculate.onClick = { [weak self] in self?.onCalculate() }
        stop.onClick = { [weak self] in self?.onCancel() }
        for view in [calculate, failedLine, sizeLine, itemsLine, refresh, stop] as [NSView] {
            addSubview(view)
        }
        delay.onChange = { [weak self] in
            self?.relayout()
            self?.onSizeChange?()
        }
        apply()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }
    /// Told when the cell's natural size changes, so its owner lays it out again.
    var onSizeChange: (() -> Void)?

    /// The item's last state that wasn't a measurement: Calculate, or a failure and Try Again, stays through a
    /// measurement's first moment, so a click doesn't empty the value and fill it again (the owner, 2026-12-03). Nil for
    /// an item shown first while it is measured, which has no such state.
    private var settled: FolderSizeEntry? = .idle

    /// What the cell shows: the measurement once it has run `InfoMetrics.calculatingDelay`, Calculate or Try Again
    /// until then where that was what stood there.
    private var shown: FolderSizeEntry {
        guard case .calculating = entry, !delay.value, let settled else { return entry }
        switch settled {
        case .idle, .error: return settled
        case .ready, .calculating: return entry
        }
    }

    /// `newItem`: the cell shows another item now, which starts from its own state: nothing of the last item's
    /// Calculate or Try Again, and a measurement's first moment counted from now, even when the entry is the same.
    func update(_ next: FolderSizeEntry, newItem: Bool = false) {
        guard next != entry || newItem else { return }
        if newItem {
            settled = nil
            delay.reset()
        }
        if case .calculating = next {} else { settled = next }
        entry = next
        apply()
        onSizeChange?()
    }

    private func apply() {
        var calculating = false
        var waiting = false
        if case .calculating(_, let isWaiting) = entry {
            calculating = true
            waiting = isWaiting
        }
        delay.update(active: calculating, delay: InfoMetrics.calculatingDelay)
        stop.isWaiting = waiting
        // Through a measurement's first moment, the text of what stood there.
        let standing: FolderSizeEntry? = calculating ? settled : entry
        if case .error(let message)? = standing {
            calculate.text = "Try Again"
            failedLine.toolTip = message
        } else {
            calculate.text = "Calculate"
            failedLine.toolTip = nil
        }
        switch entry {
        case .ready(let size, let disk, let files, let folders):
            let lines = InfoPanelModel.folderSizeLines(
                sizeBytes: size, diskBytes: disk, fileCount: files, folderCount: folders)
            sizeLine.stringValue = lines.top
            itemsLine.stringValue = lines.items
        default: break
        }
        relayout()
    }

    private var lineHeight: (size: Double, items: Double) {
        func height(_ font: NSFont?) -> Double { lineBox(font) }
        return (height(sizeLine.font), height(itemsLine.font))
    }

    private func width(_ field: NSTextField) -> Double {
        textExtent(field.stringValue, field.font)
    }

    /// The size the cell takes now.
    var naturalSize: NSSize {
        switch shown {
        case .idle:
            return NSSize(width: calculate.naturalWidth, height: calculate.naturalHeight)
        case .error:
            return NSSize(
                width: width(failedLine) + Self.gap + calculate.naturalWidth,
                height: max(calculate.naturalHeight, lineHeight.size))
        case .calculating:
            guard delay.value else { return NSSize(width: 0, height: 0) }
            return NSSize(width: Self.stopSide, height: Self.stopSide)
        case .ready:
            let heights = lineHeight
            let text = max(width(sizeLine), width(itemsLine))
            return NSSize(width: text + Self.gap + Self.refreshSize, height: heights.size + 1 + heights.items)
        }
    }

    private func relayout() {
        needsLayout = true
        applyColors()
    }

    private func applyColors() {
        let theme = infoTheme
        sizeLine.textColor = NSColor(theme.palette.textPrimary)
        itemsLine.textColor = NSColor(theme.palette.textSecondary)
        failedLine.textColor = NSColor(theme.palette.textSecondary)
    }

    override func layout() {
        super.layout()
        let hideAll = [calculate, failedLine, sizeLine, itemsLine, refresh, stop] as [NSView]
        for view in hideAll { view.isHidden = true }
        switch shown {
        case .idle:
            calculate.isHidden = false
            calculate.frame = NSRect(
                x: 0, y: (bounds.height - calculate.naturalHeight) / 2, width: bounds.width,
                height: calculate.naturalHeight)
        case .error:
            // "Couldn't Calculate", then Try Again, the link kept whole and the words cut short when room is short.
            calculate.isHidden = false
            failedLine.isHidden = false
            let link = min(bounds.width, calculate.naturalWidth)
            let words = max(0, min(width(failedLine), bounds.width - link - Self.gap))
            let height = lineHeight.size
            failedLine.frame = NSRect(x: 0, y: (bounds.height - height) / 2, width: words, height: height)
            calculate.frame = NSRect(
                x: bounds.width - link, y: (bounds.height - calculate.naturalHeight) / 2, width: link,
                height: calculate.naturalHeight)
        case .calculating:
            guard delay.value else { return }
            stop.isHidden = false
            stop.frame = NSRect(
                x: bounds.width - Self.stopSide, y: (bounds.height - Self.stopSide) / 2, width: Self.stopSide,
                height: Self.stopSide)
        case .ready:
            sizeLine.isHidden = false
            refresh.isHidden = false
            refresh.frame = NSRect(
                x: bounds.width - Self.refreshSize, y: (bounds.height - Self.refreshSize) / 2, width: Self.refreshSize,
                height: Self.refreshSize)
            let textWidth = max(0, bounds.width - Self.refreshSize - Self.gap)
            let heights = lineHeight
            itemsLine.isHidden = false
            // Right-aligned, each line as wide as its text.
            let top = min(textWidth, width(sizeLine))
            let below = min(textWidth, width(itemsLine))
            sizeLine.frame = NSRect(x: textWidth - top, y: 0, width: top, height: heights.size)
            itemsLine.frame = NSRect(x: textWidth - below, y: heights.size + 1, width: below, height: heights.items)
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        if case .calculating = entry, !delay.value { return nil }
        return super.hitTest(point)
    }
}
