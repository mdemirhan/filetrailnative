import AppKit
import FTFoundation

/// A small button of the options bar: a symbol, a title, or both, and a chevron for one that opens a menu. It lights
/// under the pointer and while pressed, as the sidebar's other buttons do.
final class SidebarBarButton: SidebarPlainView {
    override func isAccessibilityElement() -> Bool { !isHidden }
    override func accessibilityRole() -> NSAccessibility.Role? { opensMenu ? .popUpButton : .button }
    override func isAccessibilityEnabled() -> Bool { isEnabled }
    override func accessibilityPerformPress() -> Bool {
        guard isEnabled else { return false }
        onClick?(self)
        return true
    }

    var symbol: String? {
        didSet { if symbol != oldValue { needsDisplay = true } }
    }
    var title = "" {
        didSet { if title != oldValue { needsDisplay = true } }
    }
    /// A pin after the title: the tree's top is fixed.
    var showsPin = false {
        didSet { if showsPin != oldValue { needsDisplay = true } }
    }
    /// A chevron after the title: the button opens a menu.
    var opensMenu = false
    var font = NSFont.systemFont(ofSize: 12, weight: .medium)
    var color = NSColor.secondaryLabelColor {
        didSet { needsDisplay = true }
    }
    var symbolColor = NSColor.secondaryLabelColor {
        didSet { needsDisplay = true }
    }
    var pinColor = NSColor.controlAccentColor
    var isEnabled = true {
        didSet {
            alphaValue = isEnabled ? 1 : DesignTokens.disabledOpacity
            needsDisplay = true
        }
    }
    /// Kept lit while what it opens is shown.
    var isOpen = false {
        didSet { if isOpen != oldValue { needsDisplay = true } }
    }
    var onClick: ((SidebarBarButton) -> Void)?
    private var isHovered = false
    private var isPressed = false

    static let symbolPointSize = 12.0
    static let paddingX = 6.0
    static let gap = 4.0

    private func image(_ name: String, size: Double, color: NSColor) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: size, weight: .medium)
            .applying(.init(paletteColors: [color]))
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(configuration)
    }

    /// The width it wants: its padding, symbol, title, pin and chevron.
    func fittingWidth() -> Double {
        var width = 2 * Self.paddingX
        if let symbol, let image = image(symbol, size: Self.symbolPointSize, color: symbolColor) {
            width += image.size.width
        }
        if !title.isEmpty {
            if symbol != nil { width += Self.gap }
            width += SidebarText.width(title, font: font)
        }
        if showsPin { width += Self.gap + 9 }
        if opensMenu { width += Self.gap + 8 }
        return ceil(width)
    }

    override func draw(_ dirtyRect: NSRect) {
        // The label's own color, faint: dark on a light sidebar, light on a dark one, and the text over it stays as it is.
        if isEnabled, isPressed || isHovered || isOpen {
            NSColor.labelColor.withAlphaComponent(isPressed || isOpen ? 0.14 : 0.08).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
        }
        var x = Self.paddingX
        if let symbol, let image = image(symbol, size: Self.symbolPointSize, color: symbolColor) {
            image.draw(
                in: NSRect(
                    x: x, y: (bounds.height - image.size.height) / 2, width: image.size.width,
                    height: image.size.height))
            x += image.size.width + Self.gap
        }
        let room = bounds.width - x - Self.paddingX - (showsPin ? Self.gap + 9 : 0) - (opensMenu ? Self.gap + 8 : 0)
        if !title.isEmpty {
            let line = SidebarText.lineHeight(font)
            let style = NSMutableParagraphStyle()
            style.lineBreakMode = .byTruncatingTail
            let width = min(SidebarText.width(title, font: font), max(0, room))
            (title as NSString).draw(
                with: NSRect(x: x, y: (bounds.height - line) / 2, width: width, height: line),
                options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
            x += width + Self.gap
        }
        if showsPin, let pin = image("pin.fill", size: 8.5, color: pinColor) {
            pin.draw(
                in: NSRect(
                    x: x, y: (bounds.height - pin.size.height) / 2, width: pin.size.width, height: pin.size.height))
            x += 9 + Self.gap
        }
        if opensMenu, let chevron = image("chevron.up.chevron.down", size: 8, color: symbolColor) {
            chevron.draw(
                in: NSRect(
                    x: x, y: (bounds.height - chevron.size.height) / 2, width: chevron.size.width,
                    height: chevron.size.height))
        }
    }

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

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        // A menu opens as the button goes down, as a pop-up button's does.
        if opensMenu {
            onClick?(self)
            return
        }
        isPressed = true
        needsDisplay = true
        var inside = true
        while let next = window?.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
            inside = bounds.contains(convert(next.locationInWindow, from: nil))
            if isPressed != inside {
                isPressed = inside
                needsDisplay = true
            }
            if next.type == .leftMouseUp { break }
        }
        isPressed = false
        needsDisplay = true
        if inside { onClick?(self) }
    }
}

/// The strip at the foot of the folder tree: where the tree starts (a pop-up), ↑ to look one folder higher, and the
/// button of the tree's options.
final class SidebarOptionsBar: SidebarPlainView {
    /// What the bar shows.
    struct State: Equatable {
        var rootTitle: String
        var rootSymbol: String
        var rootToolTip: String
        var fixed: Bool
        var canGoHigher: Bool
    }

    let rootButton = SidebarBarButton()
    let upButton = SidebarBarButton()
    let optionsButton = SidebarBarButton()
    var lineColor = NSColor.separatorColor {
        didSet { needsDisplay = true }
    }
    static let height = 32.0

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityIdentifier("sidebar.optionsBar")
        setAccessibilityElement(true)
        setAccessibilityRole(.toolbar)
        setAccessibilityLabel("Folder Tree")
        rootButton.opensMenu = true
        rootButton.setAccessibilityIdentifier("sidebar.optionsBar.root")
        upButton.symbol = "arrow.up"
        upButton.toolTip = "Look One Folder Higher: the tree starts at the folder above its top for now"
        upButton.setAccessibilityLabel("Look One Folder Higher")
        upButton.setAccessibilityIdentifier("sidebar.optionsBar.up")
        optionsButton.symbol = "slider.horizontal.3"
        optionsButton.toolTip = "Folder Tree Options"
        optionsButton.setAccessibilityLabel("Folder Tree Options")
        optionsButton.setAccessibilityIdentifier("sidebar.optionsBar.options")
        for view in [rootButton, upButton, optionsButton] as [NSView] { addSubview(view) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func apply(_ state: State, theme: Theme) {
        let palette = theme.palette
        let secondary = ChromeColors.color(palette.textSecondary)
        rootButton.title = state.rootTitle
        rootButton.symbol = state.rootSymbol
        rootButton.showsPin = state.fixed
        rootButton.toolTip = state.rootToolTip
        rootButton.setAccessibilityLabel("Tree Root: \(state.rootTitle)")
        rootButton.color = ChromeColors.color(palette.textPrimary)
        rootButton.pinColor = ChromeColors.color(theme.accent.solid)
        upButton.isEnabled = state.canGoHigher
        for button in [rootButton, upButton, optionsButton] { button.symbolColor = secondary }
        lineColor = ChromeColors.color(palette.border)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let height = 24.0
        let y = (bounds.height - height) / 2
        let inset = 8.0
        let optionsWidth = optionsButton.fittingWidth()
        optionsButton.frame = NSRect(x: bounds.width - inset - optionsWidth, y: y, width: optionsWidth, height: height)
        let limit = optionsButton.frame.minX - 4
        let upWidth = upButton.fittingWidth()
        let rootWidth = min(rootButton.fittingWidth(), max(0, limit - inset - upWidth - 2))
        rootButton.frame = NSRect(x: inset, y: y, width: rootWidth, height: height)
        upButton.frame = NSRect(x: rootButton.frame.maxX + 2, y: y, width: upWidth, height: height)
    }

    override func draw(_ dirtyRect: NSRect) {
        lineColor.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1 / max(1, window?.backingScaleFactor ?? 2)).fill()
    }
}

/// The panel of the folder tree's options, under the options bar's button: each option with what it does, in its
/// group, and a switch.
final class FolderTreeOptionsPanel: NSView {
    private var switches: [FolderTreeOption: NSSwitch] = [:]
    var onToggle: ((FolderTreeOption) -> Void)?
    static let width = 340.0

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityIdentifier("sidebar.optionsPanel")
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 2
        stack.edgeInsets = NSEdgeInsets(top: 14, left: 16, bottom: 14, right: 16)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor), stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            widthAnchor.constraint(equalToConstant: Self.width),
        ])
        for (index, group) in FolderTreeOption.groups.enumerated() {
            let heading = NSTextField(labelWithString: group.title)
            heading.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
            heading.textColor = .secondaryLabelColor
            stack.addArrangedSubview(heading)
            stack.setCustomSpacing(6, after: heading)
            if index > 0, let previous = stack.arrangedSubviews.dropLast().last {
                stack.setCustomSpacing(14, after: previous)
            }
            for option in group.options {
                let row = optionRow(option)
                stack.addArrangedSubview(row)
                row.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -32).isActive = true
                stack.setCustomSpacing(8, after: row)
            }
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func optionRow(_ option: FolderTreeOption) -> NSView {
        let title = NSTextField(labelWithString: option.title)
        title.font = .systemFont(ofSize: NSFont.systemFontSize)
        let summary = NSTextField(wrappingLabelWithString: option.summary)
        summary.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        summary.textColor = .secondaryLabelColor
        let toggle = NSSwitch()
        toggle.controlSize = .small
        // The text wraps in what the row leaves it beside the switch.
        summary.preferredMaxLayoutWidth = Self.width - 32 - 12 - ceil(toggle.fittingSize.width)
        summary.maximumNumberOfLines = 0
        summary.setContentCompressionResistancePriority(.required, for: .vertical)
        toggle.target = self
        toggle.action = #selector(switched(_:))
        toggle.identifier = NSUserInterfaceItemIdentifier(option.rawValue)
        toggle.setAccessibilityLabel(option.title)
        toggle.toolTip = option.summary
        switches[option] = toggle
        let texts = NSStackView(views: [title, summary])
        texts.orientation = .vertical
        texts.alignment = .leading
        texts.spacing = 1
        let row = NSStackView(views: [texts, toggle])
        row.orientation = .horizontal
        row.alignment = .top
        row.distribution = .fill
        row.spacing = 12
        texts.setContentHuggingPriority(.defaultLow, for: .horizontal)
        toggle.setContentHuggingPriority(.required, for: .horizontal)
        row.toolTip = option.summary
        row.setAccessibilityIdentifier("sidebar.optionsPanel.\(option.rawValue)")
        return row
    }

    @objc private func switched(_ sender: NSSwitch) {
        guard let raw = sender.identifier?.rawValue, let option = FolderTreeOption(rawValue: raw) else { return }
        onToggle?(option)
    }

    /// The switches as the options are.
    func update(_ options: FolderTreeOptions, singleClick: Bool) {
        for (option, toggle) in switches {
            toggle.state = option.isOn(in: options, singleClick: singleClick) ? .on : .off
        }
    }

    /// The switch of an option, for the tests.
    func toggle(for option: FolderTreeOption) -> NSSwitch? { switches[option] }
}
