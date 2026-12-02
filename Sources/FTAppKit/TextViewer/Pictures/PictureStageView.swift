// Where the viewer shows a picture: the picture with what is drawn over it, and a second one in Compare
import AppKit
import FTFoundation

/// A picture and what is drawn over it: the histogram at its top right, what it says of how it was taken over its
/// foot, the navigator at its top left while it is zoomed past the pane, and in Compare its caption at its top left,
/// the navigator under it.
final class PicturePanel: NSView {
    let imageView = ViewerImageView()
    let histogram = PictureHistogramView()
    let info = PictureInfoView()
    let navigator = PictureNavigatorView()
    let caption = PictureCaption()
    /// The room between the overlays and the panel's edges.
    static let margin: CGFloat = 12
    static let captionHeight: CGFloat = 27
    /// The picture's size on screen the navigator was last shown for, turned as it is.
    private var navigatorShown: CGSize?

    override init(frame: NSRect) {
        super.init(frame: frame)
        for view in [imageView, info, histogram, navigator, caption] as [NSView] { addSubview(view) }
        histogram.isHidden = true
        info.isHidden = true
        navigator.isHidden = true
        caption.isHidden = true
        navigator.picture = imageView
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        imageView.frame = bounds
        info.frame = bounds
        let margin = Self.margin
        caption.frame = NSRect(
            x: margin, y: margin, width: min(caption.fittingWidth, bounds.width - 2 * margin),
            height: Self.captionHeight)
        // Under the caption Compare shows, or where it would be, at the panel's size now.
        if let shown = navigatorShown, !navigator.isHidden, !placeNavigator(shown: shown) { navigator.clear() }
        placeHistogram()
    }

    /// The histogram at the top right; where the panel is too narrow for it beside what has the top left, Compare's
    /// caption and the navigator, under them, so none is drawn over another.
    private func placeHistogram() {
        let size = PictureHistogramView.size
        let margin = Self.margin
        let left = bounds.width - size.width - margin
        var top = margin
        for view in [caption, navigator] as [NSView] where !view.isHidden && view.frame.maxX + margin > left {
            top = max(top, view.frame.maxY + 8)
        }
        let frame = NSRect(x: left, y: top, width: size.width, height: size.height)
        if histogram.frame != frame { histogram.frame = frame }
    }

    /// Hides the navigator, the picture fitting the pane again or the tool turned off, and gives the histogram its
    /// place back.
    func hideNavigator() {
        navigator.clear()
        placeHistogram()
    }

    /// Shows the navigator at the top left, under the caption in Compare, over `image`, `shown` points on screen
    /// turned by `rotation`, with `share` of it on screen marked; hidden in a pane too small for it.
    func showNavigator(_ image: CGImage, shown: CGSize, rotation: PictureRotation, share: CGRect) {
        navigatorShown = shown
        guard placeNavigator(shown: shown) else { return hideNavigator() }
        navigator.show(image, rotation: rotation, share: share)
        placeHistogram()
    }

    /// Sizes and places the navigator for a picture `shown` points on screen; false when the pane has no room for it.
    private func placeNavigator(shown: CGSize) -> Bool {
        let top = caption.isHidden ? Self.margin : Self.margin + Self.captionHeight + 8
        let room = NSSize(width: bounds.width, height: bounds.height - top)
        guard let size = PictureNavigatorView.panelSize(shown: shown, room: room) else { return false }
        let frame = NSRect(x: Self.margin, y: top, width: size.width, height: size.height)
        if navigator.frame != frame { navigator.frame = frame }
        return true
    }
}

/// What the body of the viewer shows for a picture: the picture, or in Compare two side by side, on the background
/// behind pictures chosen for the app.
final class PictureStageView: NSView {
    let main = PicturePanel()
    let candidate = PicturePanel()
    private let divider = NSBox()

    /// Two pictures side by side.
    var comparing = false {
        didSet { if comparing != oldValue { shownChanged() } }
    }

    private func shownChanged() {
        candidate.isHidden = !comparing
        divider.isHidden = !comparing
        needsLayout = true
    }
    /// What is drawn behind the pictures; nil for the viewer's own background.
    var background: NSColor? {
        didSet { updateBackground() }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        setAccessibilityIdentifier("textViewer.pictures")
        divider.boxType = .separator
        for view in [main, candidate, divider] as [NSView] { addSubview(view) }
        candidate.isHidden = true
        divider.isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    private func updateBackground() {
        layer?.backgroundColor = background?.cgColor
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBackground()
    }

    override func layout() {
        super.layout()
        let room = bounds
        if comparing {
            let half = ((room.width - 1) / 2).rounded(.down)
            main.frame = NSRect(x: 0, y: 0, width: half, height: room.height)
            divider.frame = NSRect(x: half, y: 0, width: 1, height: room.height)
            candidate.frame = NSRect(x: half + 1, y: 0, width: room.width - half - 1, height: room.height)
        } else {
            main.frame = room
        }
    }
}
