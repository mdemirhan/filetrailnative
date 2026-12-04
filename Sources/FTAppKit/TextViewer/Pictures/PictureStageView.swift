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
    /// Survey's caption, stars, ring and ✕, shown only in Survey.
    let survey = SurveyOverlay()
    /// In Survey, the room a caption below takes under the picture.
    var surveyCaptionBelow: CGFloat = 0 {
        didSet { if surveyCaptionBelow != oldValue { needsLayout = true } }
    }
    /// The room between the overlays and the panel's edges.
    static let margin: CGFloat = 12
    static let captionHeight: CGFloat = 27
    /// The picture's size on screen the navigator was last shown for, turned as it is.
    private var navigatorShown: CGSize?

    override init(frame: NSRect) {
        super.init(frame: frame)
        for view in [imageView, info, histogram, navigator, caption, survey] as [NSView] { addSubview(view) }
        survey.isHidden = true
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
        imageView.frame =
            survey.isHidden
            ? bounds
            : NSRect(x: 0, y: 0, width: bounds.width, height: max(0, bounds.height - surveyCaptionBelow))
        info.frame = bounds
        survey.frame = bounds
        placeSurveyPicture()
        let margin = Self.margin
        caption.frame = NSRect(
            x: margin, y: margin, width: min(caption.fittingWidth, bounds.width - 2 * margin),
            height: Self.captionHeight)
        // Under the caption Compare shows, or where it would be, at the panel's size now.
        if let shown = navigatorShown, !navigator.isHidden, !placeNavigator(shown: shown) { navigator.clear() }
        placeHistogram()
    }

    /// In Survey, where the picture is drawn, for its ring, stars, ✕ and caption: as the image view draws it, fitted
    /// or zoomed; nothing before it is drawn. One that can't be drawn has the room it would have, which says so.
    func placeSurveyPicture() {
        guard !survey.isHidden else { return }
        if survey.look.cannotShow {
            let room = imageView.frame.insetBy(dx: Self.margin, dy: Self.margin)
            survey.picture = room.isEmpty ? .zero : survey.convert(room, from: self).integral
            return
        }
        let drawn = imageView.pictureFrame
        survey.picture = drawn.isEmpty ? .zero : survey.convert(drawn, from: imageView).integral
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

/// What the body of the viewer shows for a picture: the picture, or in Compare two side by side, or in Survey two to
/// six together (`SurveyLayout`), on the background behind pictures chosen for the app.
final class PictureStageView: NSView {
    let main = PicturePanel()
    let candidate = PicturePanel()
    private let divider = NSBox()
    /// Survey's pictures, made the first time it begins; as many show as it has.
    private(set) var surveyPanels: [PicturePanel] = []
    /// How many of `surveyPanels` show; 0 outside Survey.
    var surveyCount = 0 {
        didSet { if surveyCount != oldValue { shownChanged() } }
    }
    /// The shapes of Survey's pictures, as their headers say (nil while not read).
    var surveyAspects: () -> [Double?] = { [] }
    /// The room a caption below takes under each picture in Survey.
    var surveyCaptionBelow: CGFloat = 0 {
        didSet { if surveyCaptionBelow != oldValue { needsLayout = true } }
    }
    /// How many of Survey's pictures each row has, as laid out last: where ↑ and ↓ go.
    private(set) var surveyRows: [Int] = []
    /// The next layout slides each picture to its new place (one taken out), unless motion is reduced.
    var slidesNextLayout = false
    static let surveyGap: CGFloat = 8

    /// The panels for Survey, `count` of them, made once.
    func surveyPanels(_ count: Int) -> [PicturePanel] {
        while surveyPanels.count < count {
            let panel = PicturePanel()
            panel.isHidden = true
            panel.survey.isHidden = false
            surveyPanels.append(panel)
            addSubview(panel)
        }
        return Array(surveyPanels.prefix(count))
    }

    /// Survey's panels in `order` (the same panels), the first `surveyCount` shown in their places: each picture
    /// keeps its own panel as others come and go.
    func orderSurveyPanels(_ order: [PicturePanel]) {
        surveyPanels = order
        shownChanged()
    }

    /// Two pictures side by side.
    var comparing = false {
        didSet { if comparing != oldValue { shownChanged() } }
    }

    private func shownChanged() {
        let surveying = surveyCount > 0
        main.isHidden = surveying
        candidate.isHidden = !comparing || surveying
        divider.isHidden = !comparing || surveying
        for (index, panel) in surveyPanels.enumerated() { panel.isHidden = index >= surveyCount }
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
        if surveyCount > 0 {
            layOutSurvey(in: room)
        } else if comparing {
            let half = ((room.width - 1) / 2).rounded(.down)
            main.frame = NSRect(x: 0, y: 0, width: half, height: room.height)
            divider.frame = NSRect(x: half, y: 0, width: 1, height: room.height)
            candidate.frame = NSRect(x: half + 1, y: 0, width: room.width - half - 1, height: room.height)
        } else {
            main.frame = room
        }
    }

    /// Survey's pictures in their places, a little in from the stage's edges; each sliding there in 0.2 s when one was
    /// taken out (none with Reduce Motion), so the eye follows it.
    private func layOutSurvey(in room: NSRect) {
        let margin = Self.surveyGap
        let inside = room.insetBy(dx: margin, dy: margin)
        var aspects = surveyAspects()
        if aspects.count < surveyCount { aspects += Array(repeating: nil, count: surveyCount - aspects.count) }
        let laid = SurveyLayout.places(
            aspects: Array(aspects.prefix(surveyCount)), in: inside.size, gap: Self.surveyGap,
            captionBelow: surveyCaptionBelow)
        surveyRows = laid.rows
        let slides = slidesNextLayout && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        slidesNextLayout = false
        for (panel, place) in zip(surveyPanels, laid.places) {
            panel.surveyCaptionBelow = surveyCaptionBelow
            let frame = place.cell.offsetBy(dx: inside.minX, dy: inside.minY).integral
            if slides, panel.frame != frame, !panel.frame.isEmpty {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.2
                    context.allowsImplicitAnimation = true
                    panel.animator().frame = frame
                }
            } else if panel.frame != frame {
                panel.frame = frame
            }
        }
    }
}
