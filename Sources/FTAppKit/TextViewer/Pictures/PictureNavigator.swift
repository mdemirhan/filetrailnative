// The navigator over a picture zoomed past the pane: the whole picture small, the part on screen marked, a drag or a
// click there moving the picture
import AppKit
import FTFoundation

/// Where the navigator's overview and its mark go: the overview the shape of the picture as it shows (turned as it
/// is), the mark the part on screen, and a place in the overview back to the part of the picture to show. Shares are
/// of the picture as it shows, from its top left, so a turn needs nothing of its own: the picture's view is turned
/// already.
enum PictureNavigatorGeometry {
    /// The overview's longest side at most, in points.
    static let longestSide: CGFloat = 176
    /// Its longest side at least: in a pane too small for that, there is none.
    static let shortestLongSide: CGFloat = 80
    /// The share of the pane's smaller side the overview takes at most, so a small pane keeps most of its picture.
    static let roomShare: CGFloat = 0.3

    /// The overview's size for a picture `shown` on screen in a pane of `room`, or nil when the pane is too small.
    static func overviewSize(shown: CGSize, room: CGSize) -> CGSize? {
        let longest = min(longestSide, min(room.width, room.height) * roomShare)
        guard longest >= shortestLongSide else { return nil }
        return overviewSize(shown: shown, longest: longest)
    }

    /// The overview's size for a picture `shown` on screen, its longest side `longest`: the picture's shape, wide for a
    /// landscape, tall for a portrait.
    static func overviewSize(shown: CGSize, longest: CGFloat) -> CGSize? {
        guard shown.width > 0, shown.height > 0, longest > 0 else { return nil }
        let scale = longest / max(shown.width, shown.height)
        return CGSize(
            width: max(1, (shown.width * scale).rounded()), height: max(1, (shown.height * scale).rounded()))
    }

    /// Pictures shown together have overviews of one longest side (the owner, 2026-12-05): `roomShare` of the
    /// smallest place's shorter side, kept between these, so every picture zoomed shows its navigator, all alike, the
    /// small places not swamped; a picture alone, or in Compare, takes its own share of its pane.
    static let togetherShortest: CGFloat = 56
    static let togetherLongest: CGFloat = 120
    /// The most of a place's shorter side the overview may take: a smallest place too small for `togetherShortest`
    /// by it has none on any picture.
    static let togetherMostShare: CGFloat = 0.45

    /// The longest side of the overviews of pictures shown together, `side` the smallest place's shorter side; nil
    /// where that place can't hold the shortest, and none shows.
    static func sharedLongest(smallestSide side: CGFloat) -> CGFloat? {
        guard side > 0, togetherShortest <= side * togetherMostShare else { return nil }
        return min(togetherLongest, max(togetherShortest, side * roomShare))
    }

    /// The part on screen, `visible` in the picture's points (as the picture's view has them, from its top left), as a
    /// share of the picture, `canvas` points: within it, where the pane is larger than the picture one way.
    static func share(visible: CGRect, canvas: CGSize) -> CGRect {
        guard canvas.width > 0, canvas.height > 0 else { return .zero }
        let part = visible.intersection(CGRect(origin: .zero, size: canvas))
        guard !part.isNull, !part.isEmpty else { return .zero }
        return CGRect(
            x: part.minX / canvas.width, y: part.minY / canvas.height, width: part.width / canvas.width,
            height: part.height / canvas.height)
    }

    /// The mark of `share` over an overview of `size`.
    static func mark(share: CGRect, in size: CGSize) -> CGRect {
        CGRect(
            x: share.minX * size.width, y: share.minY * size.height, width: share.width * size.width,
            height: share.height * size.height)
    }

    /// Where the picture's view shows from, in its points, for the middle of what shows to be at `middle`, a share of
    /// the picture: as near as the picture's edges allow, so the part shown never runs past them, and in the middle
    /// where the pane is larger than the picture one way.
    static func origin(middle: CGPoint, canvas: CGSize, visible: CGSize) -> CGPoint {
        func along(_ share: CGFloat, _ length: CGFloat, _ shown: CGFloat) -> CGFloat {
            guard length > shown else { return (length - shown) / 2 }
            return min(max(share * length - shown / 2, 0), length - shown)
        }
        return CGPoint(
            x: along(middle.x, canvas.width, visible.width), y: along(middle.y, canvas.height, visible.height))
    }

    /// The middle of the part to show for the pointer at `point` in an overview of `size`, held `grab` from the mark's
    /// middle: a press on the mark moves it from where it was held, one beside it brings its middle there.
    static func middle(pointer point: CGPoint, grab: CGPoint, in size: CGSize) -> CGPoint {
        guard size.width > 0, size.height > 0 else { return CGPoint(x: 0.5, y: 0.5) }
        return CGPoint(x: (point.x - grab.x) / size.width, y: (point.y - grab.y) / size.height)
    }
}

/// The navigator: the whole picture small on the HUD panel the viewer's other overlays have, at its top left, the part
/// on screen marked and the rest dimmed. It shows the picture the viewer drew already, scaled by the graphics card,
/// so it costs no decoding and no drawing of its own; following a pan or a zoom moves its mark and nothing else. A
/// drag of the mark, or a click beside it, moves the picture; a scroll or a pinch over it goes to the picture.
final class PictureNavigatorView: PictureHUD {
    /// The room between the panel's edge and the overview.
    static let inset: CGFloat = 6
    private let overview = NavigatorOverview()
    /// The picture's middle to show, a share of the picture as it shows, from the pointer in the overview.
    var onMove: (CGPoint) -> Void = { _ in }
    /// A press in the navigator: the picture takes the keyboard, as a press on it does.
    var onPress: () -> Void = {}
    /// What a scroll or a pinch over the navigator moves: the picture's view.
    weak var picture: NSView?
    /// Where the mark was held, from its middle, while it is dragged.
    private var grab: CGPoint?

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityIdentifier("textViewer.navigator")
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("Navigator")
        addSubview(overview)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// The picture the overview shows, the one the viewer drew; nil with none.
    var image: CGImage? { overview.image }
    /// The mark, in the overview's points, for a test.
    var markRect: CGRect { overview.markRect }
    /// The overview's size, for a test.
    var overviewSize: CGSize { overview.bounds.size }

    /// Shows `image`, turned by `rotation`, with `share` of it on screen marked. The same picture again only moves the
    /// mark.
    func show(_ image: CGImage, rotation: PictureRotation, share: CGRect) {
        overview.set(image, rotation: rotation)
        overview.share = share
        isHidden = false
    }

    /// Hidden, and holding no picture, so a picture stepped past isn't kept for it.
    func clear() {
        guard !isHidden || overview.image != nil else { return }
        isHidden = true
        overview.clear()
        grab = nil
    }

    /// The panel's size for a picture `shown` points on screen in a pane of `room`; nil when it has no room.
    static func panelSize(shown: CGSize, room: CGSize) -> CGSize? {
        guard let size = PictureNavigatorGeometry.overviewSize(shown: shown, room: room) else { return nil }
        return CGSize(width: size.width + 2 * inset, height: size.height + 2 * inset)
    }

    /// The panel's size for a picture `shown` points on screen, its overview's longest side `longest`.
    static func panelSize(shown: CGSize, longest: CGFloat) -> CGSize? {
        guard let size = PictureNavigatorGeometry.overviewSize(shown: shown, longest: longest) else { return nil }
        return CGSize(width: size.width + 2 * inset, height: size.height + 2 * inset)
    }

    override func layout() {
        super.layout()
        overview.frame = bounds.insetBy(dx: Self.inset, dy: Self.inset)
    }

    // MARK: The pointer

    override func hitTest(_ point: NSPoint) -> NSView? {
        !isHidden && frame.contains(point) ? self : nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        onPress()
        let point = overview.convert(event.locationInWindow, from: nil)
        let mark = overview.markRect
        if mark.contains(point) {
            grab = CGPoint(x: point.x - mark.midX, y: point.y - mark.midY)
        } else {
            grab = .zero
            move(to: point)
        }
        NSCursor.closedHand.set()
    }

    override func mouseDragged(with event: NSEvent) {
        guard grab != nil else { return }
        move(to: overview.convert(event.locationInWindow, from: nil))
    }

    override func mouseUp(with event: NSEvent) {
        grab = nil
        window?.invalidateCursorRects(for: self)
    }

    private func move(to point: CGPoint) {
        onMove(PictureNavigatorGeometry.middle(pointer: point, grab: grab ?? .zero, in: overview.bounds.size))
    }

    override func resetCursorRects() {
        addCursorRect(overview.frame, cursor: .openHand)
    }

    override func scrollWheel(with event: NSEvent) {
        guard let picture else { return super.scrollWheel(with: event) }
        picture.scrollWheel(with: event)
    }

    override func magnify(with event: NSEvent) {
        guard let picture else { return super.magnify(with: event) }
        picture.magnify(with: event)
    }
}

/// The overview itself: the picture turned as it shows, the part outside the mark dimmed, and the mark.
private final class NavigatorOverview: NSView {
    private let pictureLayer = CALayer()
    /// The dimmed bands above, below, left and right of the mark.
    private let shades = (0..<4).map { _ in CALayer() }
    /// The mark: a light line, and a dark one around it so it shows over a light picture too.
    private let markLayer = CALayer()
    private let markOutline = CALayer()
    private var rotation = PictureRotation()

    /// The part on screen, a share of the picture as it shows.
    var share = CGRect.zero {
        didSet { if share != oldValue { placeMark() } }
    }

    override var isFlipped: Bool { true }
    override var wantsUpdateLayer: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        guard let layer else { return }
        layer.cornerRadius = 4
        layer.masksToBounds = true
        let still: [String: any CAAction] = [
            "contents": NSNull(), "bounds": NSNull(), "position": NSNull(), "transform": NSNull(),
            "hidden": NSNull(), "frame": NSNull(),
        ]
        pictureLayer.contentsGravity = .resize
        // Scaled down from the picture drawn by the graphics card, smoothly.
        pictureLayer.minificationFilter = .trilinear
        // Flipped against the overview, which AppKit flips already, so the picture shows upright, as the viewer's
        // own picture layer is.
        pictureLayer.isGeometryFlipped = true
        layer.addSublayer(pictureLayer)
        for shade in shades {
            shade.backgroundColor = NSColor.black.withAlphaComponent(0.4).cgColor
            layer.addSublayer(shade)
        }
        markOutline.borderColor = NSColor.black.withAlphaComponent(0.45).cgColor
        markOutline.borderWidth = 1
        markOutline.cornerRadius = 2.5
        markLayer.borderColor = NSColor.white.withAlphaComponent(0.95).cgColor
        markLayer.borderWidth = 1.5
        markLayer.cornerRadius = 1.5
        layer.addSublayer(markOutline)
        layer.addSublayer(markLayer)
        for each in [pictureLayer, markLayer, markOutline] + shades { each.actions = still }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    var image: CGImage? { pictureLayer.contents.map { $0 as! CGImage } }

    /// The picture shown, turned by `rotation`: set only when it is another picture or another turn.
    func set(_ image: CGImage, rotation: PictureRotation) {
        if pictureLayer.contents.map({ $0 as! CGImage }) !== image { pictureLayer.contents = image }
        if rotation != self.rotation {
            self.rotation = rotation
            placePicture()
        }
    }

    func clear() {
        pictureLayer.contents = nil
    }

    private(set) var markRect = CGRect.zero

    override func layout() {
        super.layout()
        placePicture()
        placeMark()
    }

    /// The picture upright at the overview's size, turned about its middle as the viewer's picture is.
    private func placePicture() {
        let size = rotation.turned(bounds.size)
        pictureLayer.bounds = CGRect(origin: .zero, size: size)
        pictureLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        pictureLayer.setAffineTransform(CGAffineTransform(rotationAngle: -rotation.radians))
    }

    private func placeMark() {
        let whole = bounds
        let mark = backingAlignedRect(
            PictureNavigatorGeometry.mark(share: share, in: whole.size).intersection(whole),
            options: .alignAllEdgesNearest)
        markRect = mark
        let bands = [
            CGRect(x: 0, y: 0, width: whole.width, height: mark.minY),
            CGRect(x: 0, y: mark.maxY, width: whole.width, height: whole.height - mark.maxY),
            CGRect(x: 0, y: mark.minY, width: mark.minX, height: mark.height),
            CGRect(x: mark.maxX, y: mark.minY, width: whole.width - mark.maxX, height: mark.height),
        ]
        for (shade, band) in zip(shades, bands) { shade.frame = band }
        // Its line drawn whole within the overview, and big enough to see however far the picture is zoomed.
        let least: CGFloat = 6
        var line = mark.insetBy(dx: min(0, (mark.width - least) / 2), dy: min(0, (mark.height - least) / 2))
        line = line.intersection(whole.insetBy(dx: 1, dy: 1))
        markLayer.frame = line
        markOutline.frame = line.insetBy(dx: -1, dy: -1)
    }
}
