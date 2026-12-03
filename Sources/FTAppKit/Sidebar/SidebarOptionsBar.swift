import AppKit
import FTFoundation

/// A small button of the options bar: a symbol, a title, or both, and a chevron for one that opens a menu. It lights
/// under the pointer and while pressed, as the sidebar's other buttons do; one that turns something on or off
/// (`isToggle`) stays lit, its symbol in the accent color, while on.
final class SidebarBarButton: SidebarPlainView {
    override func isAccessibilityElement() -> Bool { !isHidden }
    override func accessibilityRole() -> NSAccessibility.Role? {
        opensMenu ? .popUpButton : isToggle ? .checkBox : .button
    }
    override func accessibilityValue() -> Any? { isToggle ? (isOn ? 1 : 0) : nil }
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
    /// It turns something on or off, and `isOn` says which.
    var isToggle = false
    var isOn = false {
        didSet { if isOn != oldValue { needsDisplay = true } }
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
    var onColor = NSColor.controlAccentColor {
        didSet { needsDisplay = true }
    }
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

    /// The width it wants: its padding, symbol, title and chevron.
    func fittingWidth() -> Double {
        var width = 2 * Self.paddingX
        if let symbol, let image = image(symbol, size: Self.symbolPointSize, color: symbolColor) {
            width += image.size.width
        }
        if !title.isEmpty {
            if symbol != nil { width += Self.gap }
            width += SidebarText.width(title, font: font)
        }
        if opensMenu { width += Self.gap + 8 }
        return ceil(width)
    }

    override func draw(_ dirtyRect: NSRect) {
        // The label's own color, faint: dark on a light sidebar, light on a dark one, and the text over it stays as it is.
        let on = isToggle && isOn
        if isEnabled, isPressed || isHovered || isOpen || on {
            NSColor.labelColor.withAlphaComponent(isPressed || isOpen ? 0.14 : on && !isHovered ? 0.06 : 0.1).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
        }
        var x = Self.paddingX
        if let symbol, let image = image(symbol, size: Self.symbolPointSize, color: on ? onColor : symbolColor) {
            image.draw(
                in: NSRect(
                    x: x, y: (bounds.height - image.size.height) / 2, width: image.size.width,
                    height: image.size.height))
            x += image.size.width + Self.gap
        }
        let room = bounds.width - x - Self.paddingX - (opensMenu ? Self.gap + 8 : 0)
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
        let inside = trackPress { pressed in
            isPressed = pressed
            needsDisplay = true
        }
        if inside { onClick?(self) }
    }
}

/// The strip at the foot of the folder tree: where the tree starts (a pop-up of the places in Locations), the two
/// options turned on and off most, and the button of all the tree's options.
final class SidebarOptionsBar: SidebarPlainView {
    /// What the bar shows.
    struct State: Equatable {
        var rootTitle: String
        var rootSymbol: String
        var folds: Bool
        var shortens: Bool
        /// The bar names the Trash, the folder on screen being in it: the tree stays where it starts.
        var inTrash = false
    }

    let rootButton = SidebarBarButton()
    let foldButton = SidebarBarButton()
    let shortenButton = SidebarBarButton()
    let optionsButton = SidebarBarButton()
    var lineColor = NSColor.separatorColor {
        didSet { needsDisplay = true }
    }
    /// The status bar's height, so the two bars' top lines meet as one line across the window.
    static var height: Double { PathBarRowView.height }

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityIdentifier("sidebar.optionsBar")
        setAccessibilityElement(true)
        setAccessibilityRole(.toolbar)
        setAccessibilityLabel("Folder Tree")
        rootButton.opensMenu = true
        rootButton.setAccessibilityIdentifier("sidebar.optionsBar.root")
        for (button, option, symbol) in [
            (foldButton, FolderTreeOption.foldsLeftFolders, "rectangle.compress.vertical"),
            (shortenButton, FolderTreeOption.shortensLongFolders, "ellipsis.rectangle"),
        ] {
            button.symbol = symbol
            button.isToggle = true
            button.toolTip = "\(option.title): \(option.summary)"
            button.setAccessibilityLabel(option.title)
            button.setAccessibilityIdentifier("sidebar.optionsBar.\(option.rawValue)")
        }
        optionsButton.symbol = "slider.horizontal.3"
        optionsButton.toolTip = "Folder Tree Options"
        optionsButton.setAccessibilityLabel("Folder Tree Options")
        optionsButton.setAccessibilityIdentifier("sidebar.optionsBar.options")
        for view in [rootButton, foldButton, shortenButton, optionsButton] as [NSView] { addSubview(view) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func apply(_ state: State, theme: Theme) {
        let palette = theme.palette
        let secondary = ChromeColors.color(palette.textSecondary)
        rootButton.title = state.rootTitle
        rootButton.symbol = state.rootSymbol
        rootButton.toolTip =
            state.inTrash
            ? "In the Trash: the folder tree stays where it starts"
            : "The folder tree starts at \u{201C}\(state.rootTitle)\u{201D}"
        rootButton.setAccessibilityLabel("Tree Root: \(state.rootTitle)")
        rootButton.color = ChromeColors.color(palette.textPrimary)
        foldButton.isOn = state.folds
        shortenButton.isOn = state.shortens
        for button in [rootButton, foldButton, shortenButton, optionsButton] {
            button.symbolColor = secondary
            button.onColor = ChromeColors.color(theme.accent.solid)
        }
        lineColor = ChromeColors.color(palette.border)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let height = 22.0
        let y = (bounds.height - height) / 2
        let inset = 8.0
        // From the right edge: the options, then the two toggles; the root takes what is left.
        var right = bounds.width - inset
        for button in [optionsButton, shortenButton, foldButton] {
            let width = button.fittingWidth()
            button.frame = NSRect(x: right - width, y: y, width: width, height: height)
            right = button.frame.minX - 2
        }
        let rootWidth = min(rootButton.fittingWidth(), max(0, right - 4 - inset))
        rootButton.frame = NSRect(x: inset, y: y, width: rootWidth, height: height)
    }

    override func draw(_ dirtyRect: NSRect) {
        lineColor.setFill()
        // The status bar's line: one point, in the same color.
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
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
            heading.isSelectable = false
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
        // Plain text: none of it is selected by a click, which would also nudge it as it is edited in place.
        for text in [title, summary] {
            text.isSelectable = false
            text.isEditable = false
        }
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
    func update(_ options: FolderTreeOptions, singleClick: Bool, favoritesApart: Bool) {
        for (option, toggle) in switches {
            toggle.state =
                option.isOn(in: options, singleClick: singleClick, favoritesApart: favoritesApart) ? .on : .off
        }
    }

    /// The switch of an option, for the tests.
    func toggle(for option: FolderTreeOption) -> NSSwitch? { switches[option] }
}
