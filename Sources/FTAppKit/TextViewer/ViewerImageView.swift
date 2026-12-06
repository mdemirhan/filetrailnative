import AppKit
import FTFoundation

/// A picture the viewer shows, in the middle of the pane: shrunk to fit as it opens and never enlarged, then zoomed in
/// and out, at its actual size (its pixels as points, as a browser shows it) or fitted to the pane, enlarged if small.
/// The arrows glide a picture larger than the pane; a double-click zooms to the zoom last chosen at the point clicked and back
/// (a single click with the Zoom tool), ⇧ to 100% and back, and a drag moves a picture larger than the pane. It is drawn by layers from pictures made off the main thread: the picture
/// at the screen's size, a part at its own pixels over it once zoomed past that, and the exposure warnings over both,
/// all turned together as the picture is rotated for viewing.
final class ViewerImageView: NSScrollView {
    /// The scale changed: the menus and the pane's bottom bar say so.
    var onChange: () -> Void = {}
    /// The scale or the place shown changed, by anything: the navigator and the part at its own pixels follow.
    var onViewChange: () -> Void = {}
    /// The person changed the scale or the place shown (a double-click, a drag, a scroll, a pinch, a hold, a key, the
    /// navigator), not a layout or another picture following: what it was just before, what it was as the gesture
    /// began (a zoom comes as several changes, the scale and then the place), and whether ⌥ was held as the gesture
    /// began, which does the other way from Sync Pictures for that gesture. A key never takes ⌥.
    var onUserMove: (_ before: View, _ began: View, _ invertsSync: Bool) -> Void = { _, _, _ in }
    /// The scale and the place have rested a moment: the part shown may be made at its own pixels.
    var onSettled: () -> Void = {}
    /// The view was laid out, at a new size maybe: the navigator follows.
    var onLayout: () -> Void = {}
    private let canvas = PictureCanvas()
    private lazy var keyScroller = ViewerKeyScroller { [weak self] in self }
    /// How the picture is sized: to fit as it opens (never enlarged), to fit (enlarged too), or a scale chosen.
    private(set) var fit = Fit.opening
    /// The picture's size in pixels, upright: drawn as so many points at 100%.
    private(set) var pixelSize = NSSize.zero
    /// How the picture is turned on screen; nothing is written to the file.
    var rotation = PictureRotation() {
        didSet {
            guard rotation != oldValue else { return }
            layOutCanvas()
            if fit != .none { refit() }
            onChange()
            viewChanged()
        }
    }
    private var settleWork: DispatchWorkItem?

    enum Fit: Equatable { case opening, fit, none }

    /// How the picture is shown at a moment: its fit, scale, and the top left of what shows in its own points.
    struct View: Equatable {
        var fit: Fit
        var scale: CGFloat
        var origin: CGPoint
    }

    /// How the picture is shown now.
    var view: View { View(fit: fit, scale: magnification, origin: contentView.bounds.origin) }
    /// How it was shown as the last change was told, so the next one is told with what it was just before.
    private var lastView: View?
    /// How many changes the person makes are under way now: a change of view while any is, is theirs.
    private var userChanges = 0
    /// ⌥ was held as the change under way began.
    private var userChangeInverts = false
    /// How the picture showed as the change under way began; nil with none, or for a key's glide, which only moves.
    private var userChangeBegan: View?
    /// A pinch is under way, between its start and its end, each step of which is the person's.
    private var pinching = false
    /// A scroll is under way (a trackpad's, with its glide after the fingers lift): ⌥ as it began.
    private var scrollInverts = false

    /// Runs `change`, a change of view the person makes, `inverts` when ⌥ was held as it began.
    private func byUser(inverts: Bool = false, _ change: () -> Void) {
        // The outermost change is the gesture: one made inside it (a zoom fitting the picture) is of it.
        let outermost = userChanges == 0
        userChanges += 1
        let before = userChangeInverts
        if outermost {
            userChangeInverts = inverts
            userChangeBegan = view
        }
        defer {
            userChanges -= 1
            if outermost {
                userChangeInverts = before
                userChangeBegan = nil
            }
        }
        change()
    }

    /// The room left around a fitted picture alone, or in Compare's half.
    static let margin: CGFloat = 16
    /// The room left around this one fitted: none for a picture among several, whose places have their gaps already
    /// and whose previews and icons fill theirs, so every item of a row stands on the same line.
    var fitMargin = ViewerImageView.margin {
        didSet { if fitMargin != oldValue, fit != .none { refit() } }
    }
    static let scales: ClosedRange<CGFloat> = 0.02...16
    static let step: CGFloat = 1.25
    /// How long the scale and the place rest before the part shown is made at its own pixels.
    static let settleDelay: TimeInterval = 0.15

    override init(frame: NSRect) {
        super.init(frame: frame)
        contentView = CenteringClipView()
        documentView = canvas
        drawsBackground = false
        contentView.drawsBackground = false
        contentView.postsBoundsChangedNotifications = true
        hasVerticalScroller = true
        hasHorizontalScroller = true
        autohidesScrollers = true
        borderType = .noBorder
        automaticallyAdjustsContentInsets = false
        allowsMagnification = true
        minMagnification = Self.scales.lowerBound
        maxMagnification = Self.scales.upperBound
        canvas.focusRingType = .none
        canvas.setAccessibilityIdentifier("textViewer.image")
        canvas.onKey = { [weak self] event in self?.key(event) ?? false }
        canvas.onPress = { [weak self] in self?.onPress() }
        canvas.selectedText = { [weak self] in self?.selectedText() }
        canvas.copiesArea = { [weak self] in self?.copiesArea() ?? false }
        canvas.pasteboard = { [weak self] in self?.pasteboard ?? .general }
        canvas.onClick = { [weak self] point, press in self?.clicked(at: point, press) }
        canvas.cursor = { [weak self] in self?.cursor }
        canvas.cursorHole = { [weak self] in
            guard let self, let hole = self.pointerHole() else { return nil }
            return self.canvas.convert(hole, from: self)
        }
        canvas.onDrag = { [weak self] delta, inverts in
            guard let self else { return }
            self.byUser(inverts: inverts) { self.drag(by: delta) }
        }
        canvas.canDrag = { [weak self] in self?.isLargerThanPane ?? false }
        canvas.canHold = { [weak self] in
            self.map { $0.image != nil && $0.fit != .none && $0.zoomTarget > $0.scale + 0.001 } ?? false
        }
        canvas.onHold = { [weak self] phase, inverts in
            guard let self else { return }
            self.byUser(inverts: inverts) { self.hold(phase) }
        }
        let center = NotificationCenter.default
        center.addObserver(
            self, selector: #selector(pinchBegan), name: NSScrollView.willStartLiveMagnifyNotification, object: self)
        center.addObserver(
            self, selector: #selector(pinched), name: NSScrollView.didEndLiveMagnifyNotification, object: self)
        center.addObserver(
            self, selector: #selector(boundsChanged), name: NSView.boundsDidChangeNotification, object: contentView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// What takes the keyboard.
    var keyboardView: NSView { canvas }

    /// The picture was pressed, away from any text Live Text found in it: a selection of that text is cleared.
    var onPress: () -> Void = {}
    /// The text selected in the picture (Live Text), which Copy takes in place of the picture; nil with none.
    var selectedText: () -> String? = { nil }
    /// Copy with an area drawn on the picture (Select Area): true where it copies the area.
    var copiesArea: () -> Bool = { false }
    /// Where Copy puts the picture or its text selected: the clipboard; a test gives its own.
    var pasteboard = NSPasteboard.general

    /// The picture drawn now, at the screen's size; nil with none.
    var image: CGImage? { canvas.picture?.image }

    /// The picture's pixels on screen, upright and turned as it is.
    var shownSize: NSSize { rotation.turned(pixelSize) }

    /// Where the picture is drawn in this view now, at its zoom and place, the part outside the view left out; empty
    /// with none drawn.
    var pictureFrame: NSRect {
        guard image != nil, !canvas.frame.isEmpty else { return .zero }
        return convert(canvas.bounds, from: canvas).intersection(bounds)
    }

    /// Where the picture is drawn in this view now, at its zoom and place, the parts outside the view included; empty
    /// with none drawn.
    var pictureRect: NSRect {
        guard image != nil, !canvas.frame.isEmpty else { return .zero }
        return convert(canvas.bounds, from: canvas)
    }

    /// `share`, a box of the picture upright as shares of its width and height from its top left, where it is drawn in
    /// this view now, turned and zoomed as the picture is: outside the view where that part of the picture isn't
    /// shown.
    func rect(ofUprightShare share: CGRect) -> NSRect {
        let one = rotation.shown(CGPoint(x: share.minX, y: share.minY))
        let other = rotation.shown(CGPoint(x: share.maxX, y: share.maxY))
        let size = canvas.bounds.size
        let turned = NSRect(
            x: min(one.x, other.x) * size.width, y: min(one.y, other.y) * size.height,
            width: abs(one.x - other.x) * size.width, height: abs(one.y - other.y) * size.height)
        return convert(turned, from: canvas)
    }

    // MARK: Select Area's pixels

    /// The point of the picture under `point` of `view`, in the pixels of the picture as it shows (turned as it is),
    /// from its top left: outside the picture where `point` is.
    func shownPixel(at point: NSPoint, of view: NSView) -> CGPoint {
        canvas.convert(point, from: view)
    }

    /// `rect`, in the pixels of the picture as it shows, where it is drawn in `view` now.
    func rect(ofShownPixels rect: CGRect, in view: NSView) -> NSRect {
        view.convert(rect, from: canvas)
    }

    /// `rect`, in the pixels of the picture as it shows, in its upright pixels: where it is in the file's own picture.
    func uprightPixels(ofShown rect: CGRect) -> CGRect {
        canvas.uprightRect(of: rect, pixelSize: pixelSize, rotation: rotation)
    }

    /// The scale at which `rect`, in the pixels of the picture as it shows, fills the pane, its margin around it: the
    /// side that fits first touches the margin, the picture keeping its shape. Within the scales the viewer has.
    func scale(fillingShown rect: CGRect) -> CGFloat {
        let room = NSSize(width: bounds.width - 2 * Self.margin, height: bounds.height - 2 * Self.margin)
        guard rect.width > 0, rect.height > 0, room.width > 0, room.height > 0 else { return scale }
        return min(
            max(min(room.width / rect.width, room.height / rect.height), Self.scales.lowerBound),
            Self.scales.upperBound)
    }

    /// Zoom to Area (the owner, 2026-12-06): `rect`, in the pixels of the picture as it shows, fills the pane, at its
    /// middle; shown so already, the picture fits again, as every zoom here goes back. A zoom chosen by hand, as ⌘+ and a
    /// pinch are: Z, a double-click, the holds and the faces go to it once the area is gone (the owner, 2026-12-06).
    func zoomToShown(_ rect: CGRect) {
        guard image != nil, rect.width > 0, rect.height > 0 else { return }
        let target = scale(fillingShown: rect)
        // An area that fills the pane already with the picture fitted (one as wide as the picture where its width
        // decides the fit): the zoom Z and a double-click make, at the area's middle, as zooming to it would change
        // nothing on screen.
        guard target > fitScale + 0.001 else { return zoomToggle(at: NSPoint(x: rect.midX, y: rect.midY)) }
        let size = shownSize
        let middle = CGPoint(x: rect.midX / size.width, y: rect.midY / size.height)
        let before = view
        byUser {
            fit = .none
            magnification = target
            center(on: middle)
            // Shown so already, the zoom changing nothing on screen (the area at the picture's edge, which the place
            // stops at, as much as one in its middle): the picture fits again.
            let moved = hypot(view.origin.x - before.origin.x, view.origin.y - before.origin.y) * target
            if before.fit == .none, abs(before.scale - target) < 0.001, moved < 0.5 {
                fitToPane()
                return
            }
            zoomChosen()
            onChange()
        }
    }

    /// A click Select Area's area passes on, at `point` of `view`: a double-click zooms there as on the picture.
    func areaClicked(at point: NSPoint, of view: NSView, count: Int, inverts: Bool, shift: Bool) {
        clicked(
            at: canvas.convert(point, from: view), PictureCanvas.Press(count: count, inverts: inverts, shift: shift))
    }

    /// Moves the picture by `delta` points on screen, as a drag past the pane's edge does while an area is drawn: the
    /// person's move, as near as the picture's edges allow; false when it moved not at all.
    @discardableResult
    func autoscroll(byScreen delta: CGPoint) -> Bool {
        let before = contentView.bounds.origin
        byUser { move(byScreen: delta) }
        return contentView.bounds.origin != before
    }

    /// Shows `picture`, `pixelSize` pixels upright, as it opens, or at `kept`, the zoom the picture before it had; the
    /// rotation goes back upright.
    func show(_ picture: DecodedPicture?, pixelSize: NSSize, kept: Fit, scale: CGFloat) {
        // Another picture: a hold on the one before lets go.
        canvas.endHold()
        keyScroller.stop()
        canvas.stopAnimating()
        canvas.picture = picture
        canvas.setDetail(nil, rect: .zero)
        canvas.marks = nil
        // Another picture's focus peaking isn't drawn over this one, nor kept by a slot showing none.
        canvas.peaking = nil
        self.pixelSize = picture == nil ? .zero : pixelSize
        rotation = PictureRotation()
        layOutCanvas()
        fit = kept
        if kept == .none {
            set(scale)
        } else {
            refit()
        }
        // How it shows now is what the person's first change starts from, whether or not the fit moved the view (one
        // as large as the last picture's moves nothing, and tells nothing).
        lastView = view
        // The pointer for this picture: the hand once there is one, the Zoom tool's the way this one zooms.
        pointerPlaceChanged()
        onChange()
    }

    /// The same picture made better (a RAW rendered after its embedded JPEG): drawn in place, its zoom and place kept.
    func replace(_ picture: DecodedPicture) {
        canvas.picture = picture
    }

    /// Plays an animation (a GIF) in place of the still picture, frame after frame, until another picture shows.
    func animate(_ url: URL) {
        canvas.animate(url)
    }

    /// The part `rect` of the picture (in its upright pixels) made at its own pixels, drawn over the picture; nil
    /// takes it away.
    func setDetail(_ picture: DecodedPicture?, rect: CGRect) {
        canvas.setDetail(picture, rect: rect)
    }

    /// The part made at its own pixels, if any.
    var detailRect: CGRect? { canvas.detailRect }
    /// The part's picture drawn over the picture, for a test.
    var detailImage: CGImage? { canvas.detailImage }

    /// The exposure warnings over the picture, the picture's shape; nil takes them away.
    var marks: CGImage? {
        get { canvas.marks }
        set { canvas.marks = newValue }
    }

    /// Focus peaking's marks over the picture, and over the part at its own pixels; nil takes them away.
    var peaking: CGImage? {
        get { canvas.peaking }
        set { canvas.peaking = newValue }
    }
    var detailPeaking: CGImage? { canvas.detailPeaking }
    var detailPeakingRect: CGRect? { canvas.detailPeakingRect }
    /// Focus peaking's marks of the part at its own pixels, of `rect` of the picture; a `rect` with no marks is a part
    /// with nothing sharp in it, and nil none made.
    func setDetailPeaking(_ marks: CGImage?, rect: CGRect?) { canvas.setDetailPeaking(marks, rect: rect) }
    /// Whether the marks of the picture drawn show: not over a part whose own were made.
    var showsPeakingOfPictureDrawn: Bool { !canvas.picturePeakingHidden }

    private func layOutCanvas() {
        canvas.frame = NSRect(origin: .zero, size: shownSize)
        canvas.layOut(pixelSize: pixelSize, rotation: rotation)
    }

    // MARK: Zoom

    var scale: CGFloat { magnification }
    var canZoomIn: Bool { image != nil && scale < Self.scales.upperBound - 0.001 }
    var canZoomOut: Bool { image != nil && scale > Self.scales.lowerBound + 0.001 }
    var isActualSize: Bool { abs(scale - 1) < 0.001 }
    var fits: Bool { fit == .fit && abs(scale - fitScale) < 0.001 }

    /// Whether the picture is larger than the pane at its scale, so it moves.
    var isLargerThanPane: Bool {
        let room = contentView.bounds.size
        return shownSize.width > room.width + 0.5 || shownSize.height > room.height + 0.5
    }

    /// The scale at which the whole picture is in the pane, its margin around it.
    private var fitScale: CGFloat {
        let size = shownSize
        guard size.width > 0, size.height > 0 else { return 1 }
        let room = NSSize(width: bounds.width - 2 * fitMargin, height: bounds.height - 2 * fitMargin)
        guard room.width > 0, room.height > 0 else { return 1 }
        return min(
            max(min(room.width / size.width, room.height / size.height), Self.scales.lowerBound),
            Self.scales.upperBound)
    }

    /// The zoom last chosen in the pane (the owner, 2026-12-04): what Z, a double-click, the holds and the faces zoom to.
    /// Nil: none chosen yet, 100%.
    var lastZoom: () -> CGFloat? = { nil }
    /// A zoom chosen by hand, above the picture fitted: ⌘+ and ⌘−, a pinch, Zoom to 50%, 200% or 100%, Zoom to Area.
    var onZoomChosen: (CGFloat) -> Void = { _ in }
    /// The place last zoomed to in the pane, the middle of what showed as a share of the picture (the owner,
    /// 2026-12-04): where Z zooms with the pointer off the picture. Nil: none yet, the middle.
    var lastPlace: () -> CGPoint? = { nil }
    /// The picture came to rest zoomed in, at this middle (a Z, a double-click, a drag, a face), not held.
    var onPlaceRested: (CGPoint) -> Void = { _ in }

    /// Zooms to `scale` at `point` of the picture (in its points), or with none at the place last zoomed to in the
    /// pane, else the middle of what shows.
    private func zoom(to scale: CGFloat, at point: NSPoint?) {
        fit = .none
        if let point {
            setMagnification(scale, centeredAt: point)
        } else if let middle = lastPlace() {
            magnification = min(max(scale, Self.scales.lowerBound), Self.scales.upperBound)
            center(on: middle)
        } else {
            let visible = contentView.bounds
            setMagnification(scale, centeredAt: NSPoint(x: visible.midX, y: visible.midY))
        }
    }

    /// What Z zooms this picture to: the zoom last chosen, or 100% where none was or it isn't above this picture
    /// fitted (25% chosen on a large picture, then a small one).
    var zoomTarget: CGFloat {
        let last = lastZoom() ?? 1
        return last > fitScale + 0.001 ? last : 1
    }

    /// The zoom now told as chosen, where it is above the picture fitted: one at or under it is a zoom out, not the
    /// zoom to come back to.
    private func zoomChosen() {
        guard magnification > fitScale + 0.001 else { return }
        onZoomChosen(magnification)
    }

    func zoomInStep() { byUser { setChosen(scale * Self.step) } }
    func zoomOutStep() { byUser { setChosen(scale / Self.step) } }
    func actualSize() { byUser { setChosen(1) } }
    /// Zoom to 50% or 200%: `scale` of 100%, from the middle of what shows.
    func zoom(to scale: CGFloat) { byUser { setChosen(scale) } }

    func fitToPane() {
        byUser {
            fit = .fit
            refit()
            onChange()
        }
    }

    /// What a press on the picture does (the owner, 2026-12-06): with no tool, Live Text's (away from its text) and
    /// Select Area's (whose area takes the presses before they reach here), a double-click zooms; with Zoom, a single
    /// click does, a double-click counting once. Several shown and Compare have Zoom or none.
    var pointerTool = PointerTool.none {
        didSet {
            guard pointerTool != oldValue else { return }
            pointerPlaceChanged()
        }
    }

    /// A click at `point` of the picture, in its points: a double-click zooms (Zoom to Fit or Last Zoom, as Z), with ⇧
    /// to 100% or fit (as ⌃Z); with the Zoom tool a click does, the second click of a double-click doing nothing more,
    /// so a double-click zooms once with every tool. The first click of a double-click has done what a click does (the
    /// keyboard, the lead among several), so nothing waits to see whether a second comes.
    private func clicked(at point: NSPoint, _ press: PictureCanvas.Press) {
        guard image != nil, press.count > 0 else { return }
        let zooms = pointerTool == .zoom ? press.count % 2 == 1 : press.count % 2 == 0
        guard zooms else { return }
        byUser(inverts: press.inverts) {
            if press.shift {
                actualSizeToggle(at: point)
            } else {
                zoomToggle(at: point)
            }
        }
    }

    /// The scale a click with the Zoom tool goes to, as `toggleZoom` decides it: fitted, or at the zoom last chosen,
    /// the pane's fit; a small picture shown as it opens, enlarged to fit; else the zoom last chosen.
    private var clickScale: CGFloat {
        let target = zoomTarget
        if fit == .none || abs(scale - target) < 0.001 { return fitScale }
        if abs(target - min(1, fitScale)) < 0.001 { return min(1, fitScale) }
        return target
    }

    /// Whether a click with the Zoom tool makes the picture smaller: its pointer is zoom out then.
    var clickZoomsOut: Bool { clickScale < scale - 0.001 }

    /// The pointer over the picture, the picture itself only, never the room around it: with the Zoom tool the
    /// system's zoom in, or zoom out where a click makes it smaller; with Select Area none of its own, the area's
    /// crosshair over it; with Live Text none either, so VisionKit's I-beam over its text has no hand under it to
    /// contend with (the owner, 2026-12-06: with the hand under it the I-beam showed only now and then); else the open
    /// hand, fitted or zoomed (the owner, 2026-12-06, as Capture One shows it): the picture is what a press acts on (a
    /// double-click zooms, a press held shows the loupe, a drag moves it zoomed), which the arrow said nothing of. Nil,
    /// the arrow, with no picture drawn.
    var cursor: NSCursor? {
        guard image != nil else { return nil }
        switch pointerTool {
        case .zoom: return clickZoomsOut ? .zoomOut : .zoomIn
        case .selectArea, .liveText: return nil
        case .none: return .openHand
        }
    }

    /// A part of this view where a control drawn over the picture takes the press (the ✕ of a picture among several):
    /// the picture's pointer leaves it out, so the control's own shows there; nil with none.
    var pointerHole: () -> NSRect? = { nil }

    /// The control over the picture came, went or moved: the picture's pointer is placed again around it.
    func pointerHoleChanged() { pointerPlaceChanged() }

    /// Where the picture's pointer goes in this view, for a test: as AppKit is given it when it sets them again.
    var pointerPlaces: [NSRect] { canvas.pointerRects.map { convert($0, from: canvas) } }

    /// The picture's pointer is placed again, as the picture shows now: where it is on screen (a zoom, a move, a
    /// resized pane, another picture), and which it is (another tool, the Zoom tool's way). AppKit keeps a view's
    /// pointer places as they were set until told: a zoom or a move of the picture changes none of its own frame, so
    /// without this the hand of a picture zoomed in stayed over the room around it once it was fitted again. Asked
    /// for, not worked out: AppKit sets them again at the next pointer event, once however many changes came first.
    private func pointerPlaceChanged() {
        canvas.window?.invalidateCursorRects(for: canvas)
    }

    /// Z with no area drawn, and a double-click outside one: fitted, the zoom last chosen (`zoomTarget`), at the point clicked (in the picture's points) or,
    /// with none, at the place last zoomed to; zoomed, the picture fits the pane again. A picture smaller than the
    /// pane, which opens at 100%, the zoom it would go to, is enlarged to fit it instead, as Z did before the zoom
    /// last chosen: Z always changes what shows. Z again takes it back as it opens, not to a zoom chosen, so the next
    /// picture opens as pictures open rather than at 100%.
    func zoomToggle(at point: NSPoint? = nil) {
        guard image != nil else { return }
        byUser { toggleZoom(at: point) }
    }

    private func toggleZoom(at point: NSPoint?) {
        let target = zoomTarget
        if fit == .none || abs(scale - target) < 0.001 {
            fitToPane()
            return
        }
        if abs(target - min(1, fitScale)) < 0.001 {
            fit = .opening
            refit()
            onChange()
            return
        }
        zoom(to: target, at: point)
        onChange()
    }

    /// Zoom to 100% or to Fit: 100% at `point` (in the picture's points) or, with none, at the place last zoomed to,
    /// chosen as the zoom to come back to; at 100% already, the picture fits the pane again.
    func actualSizeToggle(at point: NSPoint? = nil) {
        guard image != nil else { return }
        byUser { toggleActualSize(at: point) }
    }

    private func toggleActualSize(at point: NSPoint?) {
        if isActualSize {
            fitToPane()
            return
        }
        zoom(to: 1, at: point)
        zoomChosen()
        onChange()
    }

    // MARK: Held

    /// The mouse held on a picture shown fitted (the owner, 2026-12-03, Lightroom's loupe): the zoom last chosen (100%
    /// at first) at the point pressed, following the pointer while held, and fitted again as it was when let go. A
    /// click zooms as it always has; Z, a key, has no hold (the owner, 2026-12-04).
    private struct Loupe {
        /// How the picture was sized before, given back when the mouse is let go.
        var fit: Fit
        /// The picture fitted, in the window: where the pointer is on it, as a share, is the point shown zoomed.
        var fitted: NSRect
    }

    private var loupe: Loupe?

    private func hold(_ phase: PictureCanvas.HoldPhase) {
        switch phase {
        case .began(let window):
            guard loupe == nil, image != nil, fit != .none else { return }
            loupe = Loupe(fit: fit, fitted: canvas.convert(canvas.bounds, to: nil))
            fit = .none
            setMagnification(zoomTarget, centeredAt: loupePoint(window))
            onChange()
        case .moved(let window):
            guard loupe != nil else { return }
            follow(window)
        case .ended:
            guard let held = loupe else { return }
            loupe = nil
            fit = held.fit
            refit()
            onChange()
        }
    }

    /// Zoomed already: the part shown moves to the pointer at `window`, the scale staying.
    private func follow(_ window: NSPoint) {
        let point = loupePoint(window)
        let visible = contentView.bounds
        let origin = NSPoint(x: point.x - visible.width / 2, y: point.y - visible.height / 2)
        let next = contentView.constrainBoundsRect(NSRect(origin: origin, size: visible.size)).origin
        guard next != visible.origin else { return }
        contentView.scroll(to: next)
        reflectScrolledClipView(contentView)
    }

    /// Whether the picture is shown zoomed while the mouse is held on it.
    var isHeld: Bool { loupe != nil }

    /// A mouse held on the picture lets go: it fits again as before (the window lost the keyboard).
    func letGoOfHold() { canvas.endHold() }

    /// The point of the picture shown zoomed for the pointer at `window`: where it is on the picture as it was fitted,
    /// as a share of it, kept within the picture.
    private func loupePoint(_ window: NSPoint) -> NSPoint {
        guard let held = loupe, held.fitted.width > 0, held.fitted.height > 0 else {
            return NSPoint(x: canvas.bounds.midX, y: canvas.bounds.midY)
        }
        let x = min(max((window.x - held.fitted.minX) / held.fitted.width, 0), 1)
        let fromBottom = min(max((window.y - held.fitted.minY) / held.fitted.height, 0), 1)
        let size = canvas.bounds.size
        return NSPoint(x: x * size.width, y: (canvas.isFlipped ? 1 - fromBottom : fromBottom) * size.height)
    }

    private func setChosen(_ scale: CGFloat) {
        fit = .none
        set(scale)
        zoomChosen()
        onChange()
    }

    private func set(_ scale: CGFloat) {
        let visible = contentView.bounds
        setMagnification(
            min(max(scale, Self.scales.lowerBound), Self.scales.upperBound),
            centeredAt: NSPoint(x: visible.midX, y: visible.midY))
    }

    private func refit() {
        switch fit {
        case .opening: set(min(1, fitScale))
        case .fit: set(fitScale)
        case .none: break
        }
    }

    override func layout() {
        super.layout()
        // A fitted picture stays fitted as the pane is resized, and the bar's zoom follows it (Compare's half become the
        // whole, a window resized).
        if fit != .none {
            let before = magnification
            refit()
            if abs(magnification - before) > 0.0001 { onChange() }
        }
        pointerPlaceChanged()
        onLayout()
    }

    /// A pinch begins: the picture is zoomed by hand from its first step, so the pictures Sync Pictures moves with it
    /// (Compare's, several shown) follow its scale as it changes, not its fit.
    @objc private func pinchBegan() {
        pinching = true
        userChangeInverts = NSEvent.modifierFlags.contains(.option)
        userChangeBegan = view
        fit = .none
    }

    /// A pinch ended: its zoom is the one chosen, and the pictures moving with it are told where it rests.
    @objc private func pinched() {
        fit = .none
        zoomChosen()
        onChange()
        viewChanged()
        pinching = false
        if userChanges == 0 {
            userChangeInverts = false
            userChangeBegan = nil
        }
    }

    @objc private func boundsChanged() { viewChanged() }

    private func viewChanged() {
        onViewChange()
        settleSoon()
        // Not while the mouse is down (a drag moving the picture, the loupe following the pointer): set again then, the
        // place would put the open hand back over the closed one at every step; the mouse let go sets it again.
        if !canvas.isPressed { pointerPlaceChanged() }
        let now = view
        defer { lastView = now }
        // The person's change: told with how it was just before, so what follows it can tell a move from a zoom. A key's
        // glide takes no ⌥; a scroll takes it as it began.
        let inverts: Bool
        var began: View?
        if userChanges > 0 || pinching {
            inverts = userChangeInverts
            began = userChangeBegan
        } else if scrolling {
            inverts = scrollInverts
        } else if keyScroller.isMoving {
            inverts = false
        } else {
            return
        }
        guard let before = lastView ?? began, before != now else { return }
        // A scroll or a key's glide moves, at the scale it began at: each change is of it alone.
        onUserMove(before, began ?? before, inverts)
    }

    /// A scroll of the trackpad or the mouse's wheel, with its glide after: the person's change, ⌥ read as it begins.
    private var scrolling = false

    override func scrollWheel(with event: NSEvent) {
        // ⌥ as the gesture began holds for its glide; a mouse's wheel, with no phases, takes each turn as it comes.
        if event.phase == .began || event.phase == .mayBegin || (event.phase == [] && event.momentumPhase == []) {
            scrollInverts = event.modifierFlags.contains(.option)
        }
        scrolling = true
        defer { scrolling = false }
        super.scrollWheel(with: event)
    }

    /// Tells of the view at rest (`onSettled`) once it has been still for `settleDelay`, as after a change: a picture
    /// shown again where it was (behind several shown) does what a view coming to rest does.
    func settleSoon() {
        settleWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.onSettled()
            // At rest zoomed in past the picture fitted, and not held: the place to come back to with the pointer off
            // the picture. A zoom out below the picture fitted shows all of it, and chooses no place.
            if self.fit == .none, self.loupe == nil, self.image != nil, self.magnification > self.fitScale + 0.001 {
                self.onPlaceRested(self.place.middle)
            }
        }
        settleWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settleDelay, execute: work)
    }

    // MARK: Where it is

    /// The part of the picture shown, in its upright pixels from the top left, whatever its turn.
    var visiblePixelRect: CGRect {
        let visible = contentView.bounds.intersection(canvas.bounds)
        guard !visible.isEmpty else { return .zero }
        return canvas.uprightRect(of: visible, pixelSize: pixelSize, rotation: rotation)
    }

    /// The part of the picture shown, as a share of the picture as it shows (turned as it is), from its top left.
    var visibleShare: CGRect {
        PictureNavigatorGeometry.share(visible: contentView.bounds, canvas: canvas.bounds.size)
    }

    /// Moves the picture, at its scale, so the middle of what shows is at `middle`, a share of the picture as it shows,
    /// as near as its edges allow: the navigator's drag and click.
    func move(middle: CGPoint) {
        byUser { moveMiddle(to: middle) }
    }

    private func moveMiddle(to middle: CGPoint) {
        keyScroller.stop()
        let visible = contentView.bounds
        let origin = PictureNavigatorGeometry.origin(
            middle: middle, canvas: canvas.bounds.size, visible: visible.size)
        let next = contentView.constrainBoundsRect(NSRect(origin: origin, size: visible.size)).origin
        guard next != visible.origin else { return }
        contentView.scroll(to: next)
        reflectScrolledClipView(contentView)
    }

    /// The scale and the middle of what shows, as a share of the picture's width and height: where a picture of
    /// another size is shown the same way.
    var place: (scale: CGFloat, middle: CGPoint) {
        let visible = contentView.bounds
        let size = canvas.bounds.size
        guard size.width > 0, size.height > 0 else { return (scale, CGPoint(x: 0.5, y: 0.5)) }
        return (scale, CGPoint(x: visible.midX / size.width, y: visible.midY / size.height))
    }

    /// Shows the picture at `place`'s scale with its middle where `place` says.
    func show(place: (scale: CGFloat, middle: CGPoint)) {
        fit = .none
        magnification = min(max(place.scale, Self.scales.lowerBound), Self.scales.upperBound)
        center(on: place.middle)
        onChange()
    }

    /// Scrolls so that `middle`, a share of the picture's width and height, is at the middle of what shows.
    private func center(on middle: CGPoint) {
        let size = canvas.bounds.size
        let visible = contentView.bounds
        let origin = NSPoint(
            x: middle.x * size.width - visible.width / 2, y: middle.y * size.height - visible.height / 2)
        let next = contentView.constrainBoundsRect(NSRect(origin: origin, size: visible.size)).origin
        contentView.scroll(to: next)
        reflectScrolledClipView(contentView)
    }

    /// A zoomed picture keeps the part it shows at its middle as its view changes size (the places of several shown as one is taken
    /// out), rather than its top left; off, as a scroll view keeps it, elsewhere.
    var keepsMiddleWhenResized = false

    override func setFrameSize(_ newSize: NSSize) {
        guard keepsMiddleWhenResized, fit == .none, image != nil, newSize != frame.size else {
            return super.setFrameSize(newSize)
        }
        let middle = place.middle
        super.setFrameSize(newSize)
        center(on: middle)
    }

    /// Fits the picture as `other` is fitted, or not; the bars hear of a scale changed, as for a fit by hand.
    func fit(like other: ViewerImageView) {
        let before = (fit, magnification)
        fit = other.fit
        refit()
        if fit != before.0 || abs(magnification - before.1) > 0.0001 { onChange() }
    }

    // MARK: Moving

    /// Moves the picture by `pages` of the pane's height, down or up (negative); false when it is all in the pane.
    func scroll(pages: CGFloat) -> Bool {
        var moved = false
        byUser { moved = scroll(by: NSPoint(x: 0, y: contentView.bounds.height * pages)) }
        return moved
    }

    /// Moves the picture by `delta`, in points on screen, as near as its edges allow: another picture moved that far
    /// with Sync Pictures on.
    func move(byScreen delta: CGPoint) {
        let scale = max(magnification, 0.0001)
        let clip = contentView
        var bounds = clip.bounds
        bounds.origin.x += delta.x / scale
        bounds.origin.y += delta.y / scale
        let next = clip.constrainBoundsRect(bounds).origin
        guard next != clip.bounds.origin else { return }
        clip.scroll(to: next)
        reflectScrolledClipView(clip)
    }

    @discardableResult
    private func scroll(by delta: NSPoint) -> Bool {
        let clip = contentView
        var bounds = clip.bounds
        bounds.origin.x += delta.x
        bounds.origin.y += (canvas.isFlipped ? 1 : -1) * delta.y
        let next = clip.constrainBoundsRect(bounds).origin
        guard next != clip.bounds.origin else { return false }
        clip.scroll(to: next)
        reflectScrolledClipView(clip)
        return true
    }

    /// A drag moves the picture with the pointer: `delta` is in the window's points.
    private func drag(by delta: NSSize) {
        let scale = max(magnification, 0.0001)
        _ = scroll(by: NSPoint(x: -delta.width / scale, y: delta.height / scale))
    }

    /// A plain arrow key: true when it glides the picture, as a web view's arrows do. `horizontal`: ← and → too.
    func arrowKeyDown(_ event: NSEvent, horizontal: Bool = true) -> Bool {
        image != nil && keyScroller.keyDown(event, horizontal: horizontal)
    }

    func arrowKeyUp(_ event: NSEvent) { keyScroller.keyUp(event) }

    /// An arrow held or let go moves the picture now.
    var isGliding: Bool { keyScroller.isMoving }

    /// The picture stops where it is.
    func stopGliding() { keyScroller.stop() }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil {
            keyScroller.stop()
            canvas.stopAnimating()
        }
        super.viewWillMove(toWindow: newWindow)
    }

    /// ↑ and ↓ glide a picture larger than the pane, Space and Shift-Space move it a page; Space is the picture's even
    /// with nothing to move, never Quick Look's. ← and → are the viewer's, to step through the files.
    private func key(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if event.charactersIgnoringModifiers == " ", flags.isEmpty || flags == .shift {
            _ = scroll(pages: flags.isEmpty ? 1 : -1)
            return true
        }
        return arrowKeyDown(event, horizontal: false)
    }
}

/// The picture itself, drawn by its layers, which takes the keyboard so the arrows reach it; a click and a drag go to
/// the view around it.
private final class PictureCanvas: NSView {
    var onKey: (NSEvent) -> Bool = { _ in false }
    /// The mouse went down on the picture.
    var onPress: () -> Void = {}
    /// The text selected in the picture, copied in its place.
    var selectedText: () -> String? = { nil }
    /// Copies Select Area's area where there is one: true where it did.
    var copiesArea: () -> Bool = { false }
    /// Where Copy puts what it copies.
    var pasteboard: () -> NSPasteboard = { .general }
    /// A click: how many in a row (2 for a double-click), and whether ⌥ and ⇧ were held as it was pressed.
    struct Press {
        var count: Int
        /// ⌥: the other way from Sync Pictures, for what the click does.
        var inverts: Bool
        /// ⇧: 100% or fit, in place of the zoom last chosen.
        var shift: Bool
    }

    /// A click at a point of the picture.
    var onClick: (NSPoint, Press) -> Void = { _, _ in }
    /// The pointer over the picture; nil for the arrow.
    var cursor: () -> NSCursor? = { nil }
    /// A part of the picture, in its points, where the pointer is a control's over it, not the picture's.
    var cursorHole: () -> NSRect? = { nil }
    /// A drag moved the picture by a distance; true with ⌥ held as it was pressed.
    var onDrag: (NSSize, Bool) -> Void = { _, _ in }
    var canDrag: () -> Bool = { false }
    /// Whether the mouse held shows the picture zoomed while held: on a picture shown fitted.
    var canHold: () -> Bool = { false }
    /// The hold's phase; true with ⌥ held as the mouse was pressed.
    var onHold: (HoldPhase, Bool) -> Void = { _, _ in }
    /// ⌥ was held as the mouse was pressed: what the click, the drag or the hold it begins does with Sync Pictures.
    private var pressInverts = false
    /// ⇧ was held as the mouse was pressed: a zoom it makes goes to 100% or fit.
    private var pressShift = false

    /// The mouse held without moving, the pointer moving while held, and let go; points in the window.
    enum HoldPhase {
        case began(NSPoint)
        case moved(NSPoint)
        case ended
    }

    /// How long the mouse is held, without moving, before the picture shows zoomed: past a click's length.
    static let holdDelay: TimeInterval = 0.3
    private var holdWork: DispatchWorkItem?
    private var holding = false
    /// The picture upright, turned as the picture is; its contents are the picture at the screen's size.
    private let pictureLayer = CALayer()
    /// The part at its own pixels, over the picture.
    private let detailLayer = CALayer()
    /// The exposure warnings, over both.
    private let marksLayer = CALayer()
    /// Focus peaking's marks of the picture drawn, and of the part at its own pixels over the part, over the rest.
    private let peakingLayer = CALayer()
    private let detailPeakingLayer = CALayer()
    private(set) var detailRect: CGRect?
    var detailImage: CGImage? { detailLayer.contents.map { $0 as! CGImage } }
    private var pressedAt: NSPoint?
    private var dragged = false
    /// Whether the mouse is down on the picture now.
    var isPressed: Bool { pressedAt != nil }
    /// The animation playing, which stops once told.
    private var animation: AnimationFlag?

    /// Told when an animation is to stop; ImageIO's block reads it on the main queue before each frame.
    private final class AnimationFlag: @unchecked Sendable {
        var stopped = false
    }

    override var acceptsFirstResponder: Bool { true }
    override var isFlipped: Bool { true }
    override var wantsUpdateLayer: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        for layer in [pictureLayer, detailLayer, marksLayer, peakingLayer, detailPeakingLayer] {
            layer.contentsGravity = .resize
            layer.minificationFilter = .trilinear
            layer.actions = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull(), "transform": NSNull()]
        }
        // The marks stay sharp, a block of color for each pixel marked, however far the picture is zoomed.
        marksLayer.magnificationFilter = .nearest
        peakingLayer.magnificationFilter = .nearest
        detailPeakingLayer.magnificationFilter = .nearest
        pictureLayer.addSublayer(detailLayer)
        pictureLayer.addSublayer(marksLayer)
        pictureLayer.addSublayer(peakingLayer)
        pictureLayer.addSublayer(detailPeakingLayer)
        layer?.addSublayer(pictureLayer)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    isolated deinit {
        animation?.stopped = true
    }

    var picture: DecodedPicture? {
        didSet {
            pictureLayer.contents = picture?.image
            pictureLayer.preferredDynamicRange = picture?.isHDR == true ? .high : .standard
        }
    }

    var marks: CGImage? {
        get { marksLayer.contents.map { $0 as! CGImage } }
        set { marksLayer.contents = newValue }
    }

    /// Focus peaking's marks of the picture drawn, the picture's shape.
    var peaking: CGImage? {
        get { peakingLayer.contents.map { $0 as! CGImage } }
        set { peakingLayer.contents = newValue }
    }

    /// Focus peaking's marks of the part at its own pixels, of `rect` of it, in the picture's upright pixels from its
    /// top left: those of the picture drawn, made at a smaller size, give way to them once they are made, also where
    /// they found nothing sharp, as the smaller picture's would mark a soft part sharp. Nil `rect`: none made.
    private(set) var detailPeakingRect: CGRect?
    var detailPeaking: CGImage? { detailPeakingLayer.contents.map { $0 as! CGImage } }
    var picturePeakingHidden: Bool { peakingLayer.isHidden }

    func setDetailPeaking(_ marks: CGImage?, rect: CGRect?) {
        detailPeakingLayer.contents = marks
        detailPeakingRect = rect
        detailPeakingLayer.frame =
            marks == nil ? .zero : rect.map { Self.layerRect(of: $0, height: pictureLayer.bounds.height) } ?? .zero
        peakingLayer.isHidden = rect != nil
    }

    /// The part `rect` of the picture, in its upright pixels from its top left, drawn over that place of it. Its
    /// focus peaking's marks are another part's no more.
    func setDetail(_ picture: DecodedPicture?, rect: CGRect) {
        detailLayer.contents = picture?.image
        detailLayer.preferredDynamicRange = picture?.isHDR == true ? .high : .standard
        detailLayer.frame = picture == nil ? .zero : Self.layerRect(of: rect, height: pictureLayer.bounds.height)
        setDetailPeaking(nil, rect: nil)
        detailRect = picture == nil ? nil : rect
    }

    /// `rect`, from the picture's top left, as the picture layer places its sublayers: from its foot. The layer is
    /// flipped against the canvas, which AppKit flips already, so its contents show upright; its sublayers' places
    /// then run up from its foot. Placed from the top, a part made of the top of the picture was drawn over its foot,
    /// and one made of a place scrolled to stayed over another, a band of the picture shown twice.
    static func layerRect(of rect: CGRect, height: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: height - rect.maxY, width: rect.width, height: rect.height)
    }

    /// The layers at the picture's size, turned about its middle.
    func layOut(pixelSize: CGSize, rotation: PictureRotation) {
        pictureLayer.bounds = CGRect(origin: .zero, size: pixelSize)
        pictureLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        // The canvas's layer runs down, as AppKit flips a flipped view's: there an angle turns the other way from the
        // counter-clockwise one the rotation gives, so Rotate Right turns the picture right on screen, as the part
        // shown is found for (`uprightRect`).
        pictureLayer.setAffineTransform(CGAffineTransform(rotationAngle: -rotation.radians))
        marksLayer.frame = pictureLayer.bounds
        peakingLayer.frame = pictureLayer.bounds
        // Flipped against the canvas, which AppKit flips already, so its contents show upright; the parts made of it
        // are placed for that (`layerRect`), at its size now.
        pictureLayer.isGeometryFlipped = true
        if let detailRect { detailLayer.frame = Self.layerRect(of: detailRect, height: pixelSize.height) }
        if let detailPeakingRect {
            detailPeakingLayer.frame = Self.layerRect(of: detailPeakingRect, height: pixelSize.height)
        }
    }

    /// `rect` of the canvas, in the picture's upright pixels from its top left.
    func uprightRect(of rect: CGRect, pixelSize: CGSize, rotation: PictureRotation) -> CGRect {
        let (w, h) = (pixelSize.width, pixelSize.height)
        switch rotation.quarters {
        case 1: return CGRect(x: rect.minY, y: h - rect.maxX, width: rect.height, height: rect.width)
        case 2: return CGRect(x: w - rect.maxX, y: h - rect.maxY, width: rect.width, height: rect.height)
        case 3: return CGRect(x: w - rect.maxY, y: rect.minX, width: rect.height, height: rect.width)
        default: return rect
        }
    }

    /// Plays the frames of `url`, an animation, in the picture's place.
    func animate(_ url: URL) {
        stopAnimating()
        let flag = AnimationFlag()
        animation = flag
        let layer = pictureLayer
        CGAnimateImageAtURLWithBlock(url as CFURL, nil) { _, image, finish in
            guard !flag.stopped else {
                finish.pointee = true
                return
            }
            layer.contents = image
        }
    }

    func stopAnimating() {
        animation?.stopped = true
        animation = nil
    }

    override func keyDown(with event: NSEvent) {
        if onKey(event) { return }
        super.keyDown(with: event)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        onPress()
        pressedAt = event.locationInWindow
        pressInverts = event.modifierFlags.contains(.option)
        pressShift = event.modifierFlags.contains(.shift)
        dragged = false
        endHold()
        // Held past a click's length without moving, on a picture fitted: zoomed there while held.
        guard canHold() else { return }
        let at = event.locationInWindow
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.pressedAt != nil, !self.dragged else { return }
            self.holding = true
            self.onHold(.began(at), self.pressInverts)
        }
        holdWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.holdDelay, execute: work)
    }

    override func mouseDragged(with event: NSEvent) {
        let now = event.locationInWindow
        if holding {
            onHold(.moved(now), pressInverts)
            return
        }
        guard let pressedAt else { return }
        let moved = hypot(now.x - pressedAt.x, now.y - pressedAt.y) >= 3
        // Moved before the hold began: no hold, as for a drag.
        if moved {
            holdWork?.cancel()
            holdWork = nil
        }
        guard canDrag() else { return }
        if !dragged, !moved { return }
        dragged = true
        NSCursor.closedHand.set()
        onDrag(NSSize(width: now.x - pressedAt.x, height: now.y - pressedAt.y), pressInverts)
        self.pressedAt = now
    }

    override func mouseUp(with event: NSEvent) {
        let wasHeld = holding
        let wasDragged = dragged
        defer {
            pressedAt = nil
            dragged = false
            endHold()
            window?.invalidateCursorRects(for: self)
            // A picture with no pointer of its own (Live Text's) has no place to put the drag's closed hand away: the
            // arrow, until VisionKit sets its own at the next move.
            if wasDragged, cursor() == nil { NSCursor.arrow.set() }
        }
        // Let go after a hold: fitted again, and no click.
        guard !wasHeld, pressedAt != nil, !dragged else { return }
        onClick(
            convert(event.locationInWindow, from: nil),
            Press(count: event.clickCount, inverts: pressInverts, shift: pressShift))
    }

    /// The hold waited for, or under way, ends: a picture shown zoomed while held fits again.
    func endHold() {
        holdWork?.cancel()
        holdWork = nil
        guard holding else { return }
        holding = false
        onHold(.ended, pressInverts)
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil { endHold() }
    }

    override func resetCursorRects() {
        guard let cursor = cursor() else { return }
        for rect in pointerRects { addCursorRect(rect, cursor: cursor) }
    }

    /// Where the picture's pointer goes, in its points: the part of the picture on screen, no more, but a control over
    /// it; nothing with no pointer of its own. The visible rect is cut to the picture's bounds: centred in a clip view
    /// whose bounds reach past it (a picture smaller than the pane, a portrait one fitted), AppKit gives the whole room
    /// shown as its visible rect, and the hand was over the room around the picture.
    var pointerRects: [NSRect] {
        guard cursor() != nil else { return [] }
        let shown = visibleRect.intersection(bounds)
        return shown.isNull || shown.isEmpty ? [] : PointerRects.rects(shown, without: cursorHole())
    }

    /// Copy: the area drawn on the picture where there is one, the text selected in it where there is some, else the
    /// picture as it shows.
    @objc func copy(_ sender: Any?) {
        if copiesArea() { return }
        let pasteboard = pasteboard()
        if let text = selectedText(), !text.isEmpty {
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            return
        }
        guard let image = picture?.image else { return NSSound.beep() }
        pasteboard.clearContents()
        pasteboard.writeObjects([NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))])
    }
}

/// Keeps a picture smaller than the pane in its middle.
private final class CenteringClipView: NSClipView {
    override func constrainBoundsRect(_ proposed: NSRect) -> NSRect {
        var rect = super.constrainBoundsRect(proposed)
        guard let document = documentView else { return rect }
        let size = document.frame.size
        if size.width < rect.width { rect.origin.x = (size.width - rect.width) / 2 }
        if size.height < rect.height { rect.origin.y = (size.height - rect.height) / 2 }
        return rect
    }
}
