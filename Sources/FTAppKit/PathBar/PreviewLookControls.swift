// The Previews view's layout and captions in the status bar, beside its size slider
import AppKit
import FTFoundation

/// The status bar's controls of the Previews view, left of its size slider: the layout, a pull-down with the symbol of
/// the layout shown, and the captions, a pull-down with what they show and where (the owner, 2026-11-30: menus, as
/// the captions were, where a button that turned the layout on a click was odd to use). Small, as the slider beside
/// them. Either gives way in a narrow pane, the captions first (`showsCaptions`, `showsLayout`): View ▸ Layout and
/// Captions, and the toolbar's view menu, have them too.
final class PreviewLookControls: NSView {
    let layoutButton = NSPopUpButton(frame: .zero, pullsDown: true)
    let captionsButton = NSPopUpButton(frame: .zero, pullsDown: true)
    /// A layout or captions chosen.
    var onChange: (PreviewLook) -> Void = { _ in }

    var look = PreviewLook.defaults {
        didSet { if look != oldValue { show() } }
    }
    /// Whether each shows: the status bar takes them away in a narrow pane.
    var showsLayout = true {
        didSet {
            guard showsLayout != oldValue else { return }
            layoutButton.isHidden = !showsLayout
            needsLayout = true
        }
    }
    var showsCaptions = true {
        didSet {
            guard showsCaptions != oldValue else { return }
            captionsButton.isHidden = !showsCaptions
            needsLayout = true
        }
    }

    static let layoutSymbols: [PreviewsLayout: String] = [.grid: "square.grid.2x2", .rows: "rectangle.grid.1x2"]
    static let captionsSymbol = "text.below.photo"
    static let gap: CGFloat = 6

    override init(frame: NSRect) {
        super.init(frame: frame)
        layoutButton.controlSize = .small
        layoutButton.isBordered = false
        layoutButton.toolTip = "Layout"
        layoutButton.setAccessibilityIdentifier("statusBar.previewLayout")
        captionsButton.controlSize = .small
        captionsButton.isBordered = false
        captionsButton.toolTip = "Captions"
        captionsButton.setAccessibilityIdentifier("statusBar.previewCaptions")
        addSubview(layoutButton)
        addSubview(captionsButton)
        show()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    /// The layout button's width, and the captions'.
    var layoutWidth: CGFloat { ceil(layoutButton.intrinsicContentSize.width) }
    var captionsWidth: CGFloat { ceil(captionsButton.intrinsicContentSize.width) }

    /// The width those shown take side by side.
    var fittingWidth: CGFloat {
        let widths = [showsLayout ? layoutWidth : nil, showsCaptions ? captionsWidth : nil].compactMap { $0 }
        return widths.reduce(0, +) + CGFloat(max(0, widths.count - 1)) * Self.gap
    }

    override func layout() {
        super.layout()
        var x: CGFloat = 0
        if showsLayout {
            let button = layoutButton.intrinsicContentSize
            layoutButton.frame = NSRect(
                x: x, y: ((bounds.height - button.height) / 2).rounded(), width: layoutWidth, height: button.height)
            x = layoutButton.frame.maxX + Self.gap
        }
        if showsCaptions {
            let button = captionsButton.intrinsicContentSize
            captionsButton.frame = NSRect(
                x: x, y: ((bounds.height - button.height) / 2).rounded(), width: captionsWidth, height: button.height)
        }
    }

    /// A pull-down's menu: its title, the symbol it shows (a pull-down shows its first item as its title), then a
    /// heading, as the toolbar's view menu has.
    static func pullDownMenu(symbol: String, description: String, heading: String) -> NSMenu {
        let menu = NSMenu()
        let title = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        title.image = NSImage(systemSymbolName: symbol, accessibilityDescription: description)
        menu.addItem(title)
        menu.addItem(.sectionHeader(title: heading))
        menu.autoenablesItems = false
        return menu
    }

    private func show() {
        let layouts = Self.pullDownMenu(
            symbol: Self.layoutSymbols[look.layout] ?? "", description: look.layout.title, heading: "Layout")
        for layout in PreviewsLayout.allCases {
            let item = NSMenuItem(title: layout.title, action: #selector(layoutChosen(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = layout.rawValue
            item.state = look.layout == layout ? .on : .off
            layouts.addItem(item)
        }
        layoutButton.menu = layouts
        layoutButton.setAccessibilityValue(look.layout.title)
        let menu = Self.pullDownMenu(symbol: Self.captionsSymbol, description: "Captions", heading: "Captions")
        for caption in PreviewCaption.allCases {
            let item = NSMenuItem(title: caption.title, action: #selector(captionChosen(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = caption.rawValue
            item.state = look.caption == caption ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())
        for place in PreviewCaptionPlace.allCases {
            let item = NSMenuItem(title: place.title, action: #selector(placeChosen(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = place.rawValue
            item.state = look.captionPlace == place ? .on : .off
            // Where nothing shows, there is no place to choose.
            item.isEnabled = look.caption != .none
            menu.addItem(item)
        }
        captionsButton.menu = menu
        needsLayout = true
    }

    @objc private func layoutChosen(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let layout = PreviewsLayout(rawValue: raw) else { return }
        var next = look
        next.layout = layout
        onChange(next)
    }

    @objc private func captionChosen(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let caption = PreviewCaption(rawValue: raw) else { return }
        var next = look
        next.caption = caption
        onChange(next)
    }

    @objc private func placeChosen(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let place = PreviewCaptionPlace(rawValue: raw) else {
            return
        }
        var next = look
        next.captionPlace = place
        onChange(next)
    }
}
