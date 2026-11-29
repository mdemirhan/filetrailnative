// The Previews view's layout and captions in the status bar, beside its size slider
import AppKit
import FTFoundation

/// The status bar's controls of the Previews view, left of its size slider: Grid or Rows, as two segments with the
/// system's symbols, and the captions, a pull-down with what they show and where. Small, as the slider beside them.
final class PreviewLookControls: NSView {
    let layoutControl = NSSegmentedControl()
    let captionsButton = NSPopUpButton(frame: .zero, pullsDown: true)
    /// A layout or captions chosen.
    var onChange: (PreviewLook) -> Void = { _ in }

    var look = PreviewLook.defaults {
        didSet { if look != oldValue { show() } }
    }

    /// The symbols of the layouts, in `PreviewsLayout.allCases`' order.
    static let layoutSymbols: [PreviewsLayout: String] = [.grid: "square.grid.2x2", .rows: "rectangle.grid.1x2"]
    static let captionsSymbol = "text.below.photo"
    static let gap: CGFloat = 6

    override init(frame: NSRect) {
        super.init(frame: frame)
        layoutControl.segmentCount = PreviewsLayout.allCases.count
        layoutControl.controlSize = .small
        layoutControl.trackingMode = .selectOne
        layoutControl.segmentStyle = .automatic
        for (index, layout) in PreviewsLayout.allCases.enumerated() {
            let image = NSImage(
                systemSymbolName: Self.layoutSymbols[layout] ?? "", accessibilityDescription: layout.title)
            layoutControl.setImage(image, forSegment: index)
            layoutControl.setImageScaling(.scaleProportionallyDown, forSegment: index)
            layoutControl.setToolTip(layout == .grid ? "Grid" : "Rows", forSegment: index)
        }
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

    /// The width the two take side by side.
    var fittingWidth: CGFloat {
        ceil(layoutControl.intrinsicContentSize.width) + Self.gap + ceil(captionsButton.intrinsicContentSize.width)
    }

    override func layout() {
        super.layout()
        let segments = layoutControl.intrinsicContentSize
        layoutControl.frame = NSRect(
            x: 0, y: ((bounds.height - segments.height) / 2).rounded(), width: ceil(segments.width),
            height: segments.height)
        let button = captionsButton.intrinsicContentSize
        captionsButton.frame = NSRect(
            x: layoutControl.frame.maxX + Self.gap, y: ((bounds.height - button.height) / 2).rounded(),
            width: ceil(button.width), height: button.height)
    }

    private func show() {
        layoutControl.selectedSegment = PreviewsLayout.allCases.firstIndex(of: look.layout) ?? 0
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

    @objc private func layoutChosen(_ sender: NSSegmentedControl) {
        guard PreviewsLayout.allCases.indices.contains(sender.selectedSegment) else { return }
        var next = look
        next.layout = PreviewsLayout.allCases[sender.selectedSegment]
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
