// Where the viewer shows a picture: the picture with what is drawn over it, a second one in Compare, the filmstrip
import AppKit
import FTFoundation

/// A picture and what is drawn over it: the histogram at its top right, what it says of how it was taken over its
/// foot, and in Compare its caption at its top left.
final class PicturePanel: NSView {
    let imageView = ViewerImageView()
    let histogram = PictureHistogramView()
    let info = PictureInfoView()
    let caption = PictureCaption()

    override init(frame: NSRect) {
        super.init(frame: frame)
        for view in [imageView, info, histogram, caption] as [NSView] { addSubview(view) }
        histogram.isHidden = true
        info.isHidden = true
        caption.isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        imageView.frame = bounds
        info.frame = bounds
        let size = PictureHistogramView.size
        histogram.frame = NSRect(x: bounds.width - size.width - 12, y: 12, width: size.width, height: size.height)
        caption.frame = NSRect(x: 12, y: 12, width: min(caption.fittingWidth, bounds.width - 24), height: 27)
    }
}

/// What the body of the viewer shows for a picture: the picture, or in Compare two side by side, and the filmstrip
/// under them; on the background behind pictures chosen for the app.
final class PictureStageView: NSView {
    let main = PicturePanel()
    let candidate = PicturePanel()
    let filmstrip = FilmstripView()
    private let divider = NSBox()

    /// Two pictures side by side.
    var comparing = false {
        didSet { if comparing != oldValue { shownChanged() } }
    }
    var showsFilmstrip = false {
        didSet { if showsFilmstrip != oldValue { shownChanged() } }
    }
    /// The bars around the picture are hidden in full screen until the pointer nears them: the filmstrip too.
    var hidesBars = false {
        didSet { if hidesBars != oldValue { shownChanged() } }
    }

    private func shownChanged() {
        filmstrip.isHidden = !showsFilmstrip || hidesBars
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
        for view in [main, candidate, divider, filmstrip] as [NSView] { addSubview(view) }
        candidate.isHidden = true
        divider.isHidden = true
        filmstrip.isHidden = true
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

    /// The pictures' room: all but the filmstrip.
    var picturesRect: NSRect {
        let strip = showsFilmstrip && !hidesBars ? FilmstripView.height : 0
        return NSRect(x: 0, y: 0, width: bounds.width, height: max(0, bounds.height - strip))
    }

    override func layout() {
        super.layout()
        let room = picturesRect
        filmstrip.frame = NSRect(x: 0, y: room.maxY, width: bounds.width, height: FilmstripView.height)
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
