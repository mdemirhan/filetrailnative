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

/// A folder's size, in the Info panel (`panel`) or on one line (`row`): Calculate, then a spinner and Stop (dimmed while
/// it waits for another folder), then the size over the counts (one line in a row) with a refresh button; a size that
/// couldn't be calculated says so, with why as its tooltip, and offers to try again.
final class FolderSizeCellView: NSView {
    enum Style { case panel, row }

    let style: Style
    private(set) var entry = FolderSizeEntry.idle
    var onCalculate: () -> Void = {}
    var onRecalculate: () -> Void = {}
    var onCancel: () -> Void = {}

    private let calculate: TextLinkView
    private let failedLine = FlushTextField(labelWithString: "")
    private let sizeLine = FlushTextField(labelWithString: "")
    private let itemsLine = FlushTextField(labelWithString: "")
    private let refresh: InfoIconButton
    private let spinner = InfoSpinnerView()
    private let stop = ClearButton()
    private let delay = DelayedFlag()

    /// The gap between the size and the button after it: 6 pt.
    static let gap = 6.0
    static let refreshSize = 11.0

    init(style: Style, identifier: String) {
        self.style = style
        calculate = TextLinkView(identifier: identifier + ".calculate")
        refresh = InfoIconButton(
            glyph: .refresh, iconSize: Self.refreshSize, cornerRadius: 0,
            identifier: identifier + ".refresh", label: "Recalculate folder size")
        super.init(frame: .zero)
        setAccessibilityIdentifier(identifier)
        calculate.text = calculateText
        calculate.font = tabularFont(DesignTokens.typeScale.callout, weight: style == .panel ? 600 : 400)
        failedLine.stringValue = style == .panel ? "Couldn\u{2019}t Calculate" : "Couldn\u{2019}t calculate"
        failedLine.font = ThemeFonts.sans(DesignTokens.typeScale.callout)
        failedLine.lineBreakMode = .byTruncatingTail
        failedLine.setAccessibilityIdentifier(identifier + ".failed")
        for field in [sizeLine, itemsLine] {
            field.lineBreakMode = .byTruncatingTail
            field.alignment = style == .panel ? .right : .left
        }
        sizeLine.font =
            style == .row
            ? tabularFont(DesignTokens.typeScale.callout) : ThemeFonts.sans(DesignTokens.typeScale.callout)
        itemsLine.font = ThemeFonts.sans(DesignTokens.typeScale.small)
        sizeLine.setAccessibilityIdentifier(identifier + ".size")
        itemsLine.setAccessibilityIdentifier(identifier + ".items")
        refresh.tooltip = "Calculate Size Again"
        refresh.normalColor = { $0.palette.textDim }
        refresh.hoverColor = { $0.accent.solid }
        refresh.onClick = { [weak self] in self?.onRecalculate() }
        calculate.onClick = { [weak self] in self?.onCalculate() }
        stop.toolTip = "Stop Calculating"
        stop.setAccessibilityIdentifier(identifier + ".stop")
        stop.target = self
        stop.action = #selector(stopPressed)
        for view in [calculate, failedLine, sizeLine, itemsLine, refresh, spinner, stop] as [NSView] {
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

    @objc private func stopPressed() { onCancel() }

    func update(_ next: FolderSizeEntry) {
        guard next != entry else { return }
        entry = next
        apply()
        onSizeChange?()
    }

    private var calculateText: String { style == .panel ? "Calculate" : "Calculate size" }
    private var tryAgainText: String { style == .panel ? "Try Again" : "Try again" }

    private func apply() {
        var calculating = false
        var waiting = false
        if case .calculating(_, let isWaiting) = entry {
            calculating = true
            waiting = isWaiting
        }
        delay.update(active: calculating, delay: InfoMetrics.calculatingDelay)
        spinner.alphaValue = waiting ? 0.4 : 1
        spinner.toolTip = waiting ? "Waiting for another folder" : nil
        stop.toolTip = waiting ? "Stop Waiting" : "Stop Calculating"
        stop.setAccessibilityLabel(waiting ? "Stop waiting to calculate folder size" : "Cancel folder size calculation")
        if case .error(let message) = entry {
            calculate.text = tryAgainText
            failedLine.toolTip = message
        } else {
            calculate.text = calculateText
            failedLine.toolTip = nil
        }
        switch entry {
        case .ready(let size, let disk, let files, let folders):
            let lines = InfoPanelModel.folderSizeLines(
                sizeBytes: size, diskBytes: disk, fileCount: files, folderCount: folders)
            if style == .panel {
                sizeLine.stringValue = lines.top
                itemsLine.stringValue = lines.items
            } else {
                sizeLine.stringValue = "\(lines.top) · \(lines.items)"
            }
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
        switch entry {
        case .idle:
            return NSSize(width: calculate.naturalWidth, height: calculate.naturalHeight)
        case .error:
            return NSSize(
                width: width(failedLine) + Self.gap + calculate.naturalWidth,
                height: max(calculate.naturalHeight, lineHeight.size))
        case .calculating:
            guard delay.value else { return NSSize(width: 0, height: 0) }
            return NSSize(width: 12 + Self.gap + ClearButton.size, height: ClearButton.size)
        case .ready:
            let heights = lineHeight
            if style == .panel {
                let text = max(width(sizeLine), width(itemsLine))
                return NSSize(width: text + Self.gap + Self.refreshSize, height: heights.size + 1 + heights.items)
            }
            return NSSize(width: width(sizeLine) + Self.gap + Self.refreshSize, height: heights.size)
        }
    }

    private func relayout() {
        needsLayout = true
        applyColors()
    }

    private func applyColors() {
        let theme = infoTheme
        sizeLine.textColor = NSColor(style == .panel ? theme.palette.textPrimary : theme.palette.textSecondary)
        itemsLine.textColor = NSColor(theme.palette.textSecondary)
        failedLine.textColor = NSColor(theme.palette.textSecondary)
    }

    override func layout() {
        super.layout()
        let hideAll = [calculate, failedLine, sizeLine, itemsLine, refresh, spinner, stop] as [NSView]
        for view in hideAll { view.isHidden = true }
        switch entry {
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
            spinner.isHidden = false
            stop.isHidden = false
            spinner.frame = NSRect(x: 0, y: (bounds.height - 12) / 2, width: 12, height: 12)
            stop.frame = NSRect(
                x: 12 + Self.gap, y: (bounds.height - ClearButton.size) / 2, width: ClearButton.size,
                height: ClearButton.size)
        case .ready:
            sizeLine.isHidden = false
            refresh.isHidden = false
            refresh.frame = NSRect(
                x: bounds.width - Self.refreshSize, y: (bounds.height - Self.refreshSize) / 2, width: Self.refreshSize,
                height: Self.refreshSize)
            let textWidth = max(0, bounds.width - Self.refreshSize - Self.gap)
            let heights = lineHeight
            if style == .panel {
                itemsLine.isHidden = false
                // Right-aligned, each line as wide as its text.
                let top = min(textWidth, width(sizeLine))
                let below = min(textWidth, width(itemsLine))
                sizeLine.frame = NSRect(x: textWidth - top, y: 0, width: top, height: heights.size)
                itemsLine.frame = NSRect(x: textWidth - below, y: heights.size + 1, width: below, height: heights.items)
            } else {
                sizeLine.frame = NSRect(
                    x: 0, y: (bounds.height - heights.size) / 2, width: textWidth, height: heights.size)
            }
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
