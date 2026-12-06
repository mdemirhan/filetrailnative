// Where the viewer shows a picture: the picture with what is drawn over it, and a second one in Compare
import AppKit
import FTFoundation

/// A picture and what is drawn over it: the marks on it (the focus point), the histogram at its top right, what it
/// says of how it was taken over its foot, the navigator at its top left while it is zoomed past the pane, and in
/// Compare its caption at its top left, the navigator under it.
final class PicturePanel: NSView {
    let imageView = ViewerImageView()
    let marks = PictureMarksView()
    /// Live Text's text found in the picture, over it and its marks, under the panels drawn over its corners.
    let text = PictureTextView()
    /// Select Area's area on the picture, over its text and marks, under the panels drawn over its corners.
    let area = PictureAreaView()
    let scores = PictureScoresView()
    let histogram = PictureHistogramView()
    let info = PictureInfoView()
    let navigator = PictureNavigatorView()
    let caption = PictureCaption()
    /// The caption, stars, ring and ✕ of a picture shown with other items, shown only then.
    let overlay = PlaceOverlay()
    /// Shown with other items, the room a caption below takes under the picture.
    var captionBelow: CGFloat = 0 {
        didSet { if captionBelow != oldValue { needsLayout = true } }
    }
    /// The room between the overlays and the panel's edges.
    static let margin: CGFloat = 12
    static let captionHeight: CGFloat = 27
    /// The picture's size on screen the navigator was last shown for, turned as it is.
    private var navigatorShown: CGSize?
    /// Shown with other pictures, the longest side every one's overview takes, 0 for none
    /// (`PictureNavigatorGeometry.sharedLongest`); nil alone or in Compare, where the panel's own room decides.
    var navigatorLongest: CGFloat? {
        didSet { if navigatorLongest != oldValue { needsLayout = true } }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        for view in [imageView, marks, text, area, info, histogram, scores, navigator, caption, overlay] as [NSView] {
            addSubview(view)
        }
        marks.picture = imageView
        text.picture = imageView
        area.picture = imageView
        scores.isHidden = true
        overlay.isHidden = true
        histogram.isHidden = true
        info.isHidden = true
        navigator.isHidden = true
        caption.isHidden = true
        navigator.picture = imageView
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    /// The panel, or a view it is in, was hidden and shows again (several shown give way to the picture alone, a
    /// pane's cell laid out at last): its slot runs the tools a hidden picture had nothing worked out for.
    var onShownAgain: () -> Void = {}

    override func viewDidUnhide() {
        super.viewDidUnhide()
        onShownAgain()
    }

    override func layout() {
        super.layout()
        imageView.frame =
            overlay.isHidden
            ? bounds
            : NSRect(x: 0, y: 0, width: bounds.width, height: max(0, bounds.height - captionBelow))
        marks.frame = imageView.frame
        text.frame = imageView.frame
        area.frame = imageView.frame
        info.frame = bounds
        overlay.frame = bounds
        placeOverlay()
        let margin = Self.margin
        caption.frame = NSRect(
            x: margin, y: margin, width: min(caption.fittingWidth, bounds.width - 2 * margin),
            height: Self.captionHeight)
        // Under the caption Compare shows, or where it would be, at the panel's size now.
        if let shown = navigatorShown, !navigator.isHidden, !placeNavigator(shown: shown) { navigator.clear() }
        placeHistogram()
    }

    /// The picture moved, zoomed, turned or was laid out: its marks follow it, and the line of scores at its foot.
    func pictureMoved() {
        marks.pictureMoved()
        text.pictureMoved()
        area.pictureMoved()
        if scores.isLine { placeScores() }
    }

    /// The scores: as a panel at the top right, under the histogram where it shows, under Compare's caption and the
    /// navigator where the panel is too narrow beside them; as one line at the right of the picture's foot as it is
    /// drawn, among several shown.
    func placeScores() {
        guard !scores.isHidden else { return }
        let size = scores.wantedSize
        let margin = Self.margin
        let frame: NSRect
        if scores.isLine {
            let drawn = convert(imageView.pictureFrame, from: imageView)
            guard !drawn.isEmpty else {
                scores.frame = .zero
                return
            }
            // Over the caption's band where captions are On Top, and clear of the stars at the bottom left: the overlay
            // laid out first, so its stars are as wide as they are drawn for this place.
            overlay.layoutSubtreeIfNeeded()
            let width = min(size.width, max(0, drawn.width - 16 - overlay.footStarsWidth))
            frame = NSRect(
                x: drawn.maxX - width - 8, y: drawn.maxY - overlay.footBand - size.height - 8, width: width,
                height: size.height)
        } else {
            let left = bounds.width - size.width - margin
            var top = histogram.isHidden ? margin : histogram.frame.maxY + 8
            for view in [caption, navigator] as [NSView] where !view.isHidden && view.frame.maxX + margin > left {
                top = max(top, view.frame.maxY + 8)
            }
            frame = NSRect(x: left, y: top, width: size.width, height: size.height)
        }
        if scores.frame != frame { scores.frame = frame }
    }

    /// Shown with other items, where the picture is drawn, for its ring, stars, ✕ and caption: as the image view draws it, fitted
    /// or zoomed; nothing before it is drawn. One that can't be drawn has the room it would have, which says so.
    func placeOverlay() {
        guard !overlay.isHidden else { return }
        if overlay.look.cannotShow {
            let room = imageView.frame.insetBy(dx: Self.margin, dy: Self.margin)
            overlay.picture = room.isEmpty ? .zero : overlay.convert(room, from: self).integral
            return
        }
        let drawn = imageView.pictureFrame
        overlay.picture = drawn.isEmpty ? .zero : overlay.convert(drawn, from: imageView).integral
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
        placeScores()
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
        let sized =
            navigatorLongest.map { PictureNavigatorView.panelSize(shown: shown, longest: $0) }
            ?? PictureNavigatorView.panelSize(shown: shown, room: room)
        guard let size = sized else { return false }
        let frame = NSRect(x: Self.margin, y: top, width: size.width, height: size.height)
        if navigator.frame != frame { navigator.frame = frame }
        return true
    }
}

/// A place of several items shown together: a picture's panel, another item's tile, or "and N more…".
enum SeveralPlace {
    case picture(PicturePanel)
    case tile(ItemTileView)
    case more(MoreTileView)

    var view: NSView {
        switch self {
        case .picture(let panel): panel
        case .tile(let tile): tile
        case .more(let more): more
        }
    }
}

/// What the body of the viewer shows for a picture: the picture, or in Compare two side by side, or several selected
/// items together (`SeveralLayout`), on the background behind pictures chosen for the app.
final class PictureStageView: NSView {
    let main = PicturePanel()
    let candidate = PicturePanel()
    private let divider = NSBox()
    /// The places of the items shown together, in their order, while several are selected; empty otherwise. Each item
    /// keeps its own view as others come and go, so it slides from where it was.
    private(set) var places: [SeveralPlace] = []
    /// Several items show together.
    var showsSeveral: Bool { !places.isEmpty }
    /// What the layout needs of each place, in their order: a picture's shape (nil while not read), a preview's, or an
    /// icon's side.
    var placeItems: () -> [SeveralLayout.Item] = { [] }
    /// The room a caption below takes under each item.
    var captionBelow: CGFloat = 0 {
        didSet { if captionBelow != oldValue { needsLayout = true } }
    }
    /// How many places each row has, as laid out last: where ↑ and ↓ go.
    private(set) var rows: [Int] = []
    /// The places were laid out: a picture's may have grown past what it was made for.
    var onLaidOut: () -> Void = {}
    /// The next layout slides each place to its new place (one taken out or put in), unless motion is reduced.
    var slidesNextLayout = false
    static let gap: CGFloat = 8

    /// Shows `next` together, in their order: views not shown before are added, placed at once where they go; those
    /// left out are taken away, but for pictures' panels, which the pictures keep for the next time (hidden).
    func showSeveral(_ next: [SeveralPlace]) {
        let kept = Set(next.map { ObjectIdentifier($0.view) })
        for place in places where !kept.contains(ObjectIdentifier(place.view)) {
            if case .picture(let panel) = place {
                panel.isHidden = true
            } else {
                place.view.removeFromSuperview()
            }
        }
        for place in next {
            let view = place.view
            if view.superview !== self {
                view.frame = .zero
                addSubview(view)
            } else if view.isHidden {
                // A panel kept hidden comes in placed at once, as a new view does, not sliding from where it last was.
                view.frame = .zero
            }
            view.isHidden = false
            if case .picture(let panel) = place { panel.overlay.isHidden = false }
        }
        places = next
        shownChanged()
    }

    /// The places laid out now, where the stage has a size, rather than at the next layout: before the pictures
    /// coming in are asked for, so each is made for its own place.
    func placeNow() {
        guard showsSeveral, !bounds.isEmpty else { return }
        layOutSeveral(in: bounds)
    }

    /// Two pictures side by side.
    var comparing = false {
        didSet { if comparing != oldValue { shownChanged() } }
    }

    private func shownChanged() {
        let several = showsSeveral
        main.isHidden = several
        candidate.isHidden = !comparing || several
        divider.isHidden = !comparing || several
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
        if showsSeveral {
            layOutSeveral(in: room)
        } else if comparing {
            let half = ((room.width - 1) / 2).rounded(.down)
            main.frame = NSRect(x: 0, y: 0, width: half, height: room.height)
            divider.frame = NSRect(x: half, y: 0, width: 1, height: room.height)
            candidate.frame = NSRect(x: half + 1, y: 0, width: room.width - half - 1, height: room.height)
        } else {
            main.frame = room
        }
    }

    /// The places in balanced rows, a little in from the stage's edges; each sliding there in 0.2 s when one was taken
    /// out or put in (none with Reduce Motion), so the eye follows it.
    private func layOutSeveral(in room: NSRect) {
        let gap = Self.gap
        let inside = room.insetBy(dx: gap, dy: gap)
        var items = placeItems()
        if items.count < places.count {
            items += Array(repeating: .picture(aspect: nil), count: places.count - items.count)
        }
        let endsWithMore = if case .more = places.last { true } else { false }
        let laid = SeveralLayout.places(
            items: Array(items.prefix(places.count)), in: inside.size, gap: gap, captionBelow: captionBelow,
            lastJoinsARow: endsWithMore)
        rows = laid.rows
        let slides = slidesNextLayout && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        slidesNextLayout = false
        for (place, laidOut) in zip(places, laid.places) {
            let frame = laidOut.cell.offsetBy(dx: inside.minX, dy: inside.minY).integral
            switch place {
            case .picture(let panel): panel.captionBelow = captionBelow
            case .tile(let tile):
                tile.pictureRect = laidOut.picture.offsetBy(dx: -laidOut.cell.minX, dy: -laidOut.cell.minY).integral
            case .more: break
            }
            let view = place.view
            if slides, view.frame != frame, !view.frame.isEmpty {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.2
                    context.allowsImplicitAnimation = true
                    view.animator().frame = frame
                }
            } else if view.frame != frame {
                view.frame = frame
            }
        }
        onLaidOut()
    }
}
