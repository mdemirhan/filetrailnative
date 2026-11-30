// The Previews view's layout and captions in the status bar, beside its size slider
import AppKit
import FTFoundation

/// The status bar's controls of the Previews view, left of its size slider: the layout, one button with the symbol of
/// the layout shown that a click turns to the other (the owner, 2026-11-30: one button where two segments took twice
/// the room), and the captions, a pull-down with what they show and where. Small, as the slider beside them. Either
/// gives way in a narrow pane, the captions first (`showsCaptions`, `showsLayout`): View ▸ Layout and Captions, and
/// the toolbar's view menu, have them too.
final class PreviewLookControls: NSView {
    let layoutControl = NSSegmentedControl()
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
            layoutControl.isHidden = !showsLayout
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
        layoutControl.segmentCount = 1
        layoutControl.controlSize = .small
        layoutControl.trackingMode = .momentary
        layoutControl.segmentStyle = .automatic
        layoutControl.setImageScaling(.scaleProportionallyDown, forSegment: 0)
        layoutControl.target = self
        layoutControl.action = #selector(layoutChosen(_:))
        layoutControl.setAccessibilityIdentifier("statusBar.previewLayout")
        captionsButton.controlSize = .small
        captionsButton.isBordered = false
        captionsButton.toolTip = "Captions"
        captionsButton.setAccessibilityIdentifier("statusBar.previewCaptions")
        addSubview(layoutControl)
        addSubview(captionsButton)
        show()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    /// The layout button's width, and the captions'.
    var layoutWidth: CGFloat { ceil(layoutControl.intrinsicContentSize.width) }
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
            let segments = layoutControl.intrinsicContentSize
            layoutControl.frame = NSRect(
                x: x, y: ((bounds.height - segments.height) / 2).rounded(), width: layoutWidth, height: segments.height)
            x = layoutControl.frame.maxX + Self.gap
        }
        if showsCaptions {
            let button = captionsButton.intrinsicContentSize
            captionsButton.frame = NSRect(
                x: x, y: ((bounds.height - button.height) / 2).rounded(), width: captionsWidth, height: button.height)
        }
    }

    /// The layout a click turns to.
    var otherLayout: PreviewsLayout { look.layout == .grid ? .rows : .grid }

    private func show() {
        layoutControl.setImage(
            NSImage(
                systemSymbolName: Self.layoutSymbols[look.layout] ?? "", accessibilityDescription: look.layout.title),
            forSegment: 0)
        layoutControl.setToolTip("\(look.layout.title): click for \(otherLayout.title)", forSegment: 0)
        layoutControl.setAccessibilityValue(look.layout.title)
        let menu = NSMenu()
        // A pull-down shows its first item as its title: the captions' symbol.
        let title = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        title.image = NSImage(systemSymbolName: Self.captionsSymbol, accessibilityDescription: "Captions")
        menu.addItem(title)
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
        menu.autoenablesItems = false
        captionsButton.menu = menu
        needsLayout = true
    }

    @objc private func layoutChosen(_ sender: NSSegmentedControl) { toggleLayout() }

    /// A click on the layout: the other one.
    func toggleLayout() {
        var next = look
        next.layout = otherLayout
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
