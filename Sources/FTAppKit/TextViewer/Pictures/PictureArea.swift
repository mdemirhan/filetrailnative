// Select Area: an area drawn on the picture shown, copied at the picture's own pixels
import AppKit
import FTFileSystem
import FTFoundation
import ImageIO
import UniformTypeIdentifiers

/// Select Area's area over the picture shown alone (the owner, 2026-12-06): while the tool is on, a drag anywhere over
/// the picture's room draws an area on it, a drag inside the area moves it and one on a handle resizes it; a click
/// outside it clears it; a double-click inside it zooms to it (Zoom to Area), anywhere else zooms as on the picture. The area is kept in the pixels of the
/// picture as it shows, so it follows the zoom and the place; its size in those pixels shows beside it, by the corner
/// being dragged. The picture outside it is dimmed a little.
///
/// Drawn by layers, so a drag changes paths the GPU draws rather than drawing the panel again at every step.
final class PictureAreaView: NSView {
    /// The picture the area is drawn on, whose place it follows.
    weak var picture: ViewerImageView?
    /// An area came or went: the menus follow (Copy copies it), not at every step of a drag.
    var onPresenceChange: () -> Void = {}

    /// Whether Select Area is on for the picture: presses over it draw an area. Turned off, the area goes.
    var isActive = false {
        didSet {
            guard isActive != oldValue else { return }
            isHidden = !isActive
            if !isActive {
                endDrag()
                clear()
            }
            window?.invalidateCursorRects(for: self)
        }
    }

    /// The area, in the pixels of the picture as it shows (turned as it is), from its top left; nil with none.
    private(set) var area: CGRect? {
        didSet {
            guard area != oldValue else { return }
            place()
            // During a drag the pointer is the drag's own (`dragCursor`); its places are set again once it ends.
            if drag == nil { window?.invalidateCursorRects(for: self) }
            if (area == nil) != (oldValue == nil) { onPresenceChange() }
        }
    }

    /// The area goes, and a drag under way with it (Esc, another file, a turn); true if there was one.
    @discardableResult
    func clear() -> Bool {
        if drag != nil { cancelDrag() }
        guard area != nil else { return false }
        area = nil
        return true
    }

    /// A drag under way ends where it is, as its mouse-up won't come: the window lost the keyboard, or the view left
    /// its window.
    func cancelDrag() {
        guard drag != nil else { return }
        endDrag()
        place()
        window?.invalidateCursorRects(for: self)
    }

    /// Select All: the area is the whole picture, a drag under way ended first; false with no picture drawn.
    @discardableResult
    func selectWhole() -> Bool {
        guard isActive, let size = pictureSize else { return false }
        if drag != nil { cancelDrag() }
        area = PictureAreaGeometry.drawn(from: .zero, to: CGPoint(x: size.width, y: size.height), in: size)
        return area != nil
    }

    /// Sets the area, in the pixels of the picture as it shows: a test seam, as a drag would draw it.
    func select(_ rect: CGRect) {
        guard let size = pictureSize else { return }
        area = PictureAreaGeometry.drawn(from: rect.origin, to: CGPoint(x: rect.maxX, y: rect.maxY), in: size)
    }

    // MARK: Drawing

    private let dim = CAShapeLayer()
    private let outerEdge = CAShapeLayer()
    private let innerEdge = CAShapeLayer()
    private let grips = CAShapeLayer()
    private let label = PictureAreaLabel()

    /// How dark the picture outside the area is made, and the handles' size, in points.
    static let dimming: CGFloat = 0.35
    static let gripSide: CGFloat = 8

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        isHidden = true
        setAccessibilityElement(false)
        dim.fillRule = .evenOdd
        dim.fillColor = NSColor.black.withAlphaComponent(Self.dimming).cgColor
        for edge in [outerEdge, innerEdge] {
            edge.fillColor = nil
            edge.lineWidth = 1
        }
        outerEdge.strokeColor = NSColor.black.withAlphaComponent(0.55).cgColor
        innerEdge.strokeColor = NSColor.white.cgColor
        grips.fillColor = NSColor.white.cgColor
        grips.strokeColor = NSColor.black.withAlphaComponent(0.6).cgColor
        grips.lineWidth = 0.5
        grips.shadowColor = NSColor.black.cgColor
        grips.shadowOpacity = 0.25
        grips.shadowRadius = 1
        grips.shadowOffset = .zero
        for each in [dim, outerEdge, innerEdge, grips] { layer?.addSublayer(each) }
        label.isHidden = true
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        let scale = window?.backingScaleFactor ?? 2
        for each in [dim, outerEdge, innerEdge, grips] { each.contentsScale = scale }
        place()
    }

    override func layout() {
        super.layout()
        place()
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil { cancelDrag() }
    }

    /// The picture moved, zoomed or was laid out: the area follows it.
    func pictureMoved() {
        guard area != nil else { return }
        place()
        if drag == nil { window?.invalidateCursorRects(for: self) }
    }

    /// The pixels of the picture as it shows, turned as it is; nil with no picture drawn.
    private var pictureSize: CGSize? {
        guard let picture, picture.image != nil else { return nil }
        let size = picture.shownSize
        return size.width >= 1 && size.height >= 1 ? size : nil
    }

    /// The area where it is drawn in this view now, on the screen's pixels, a point each way at least so an area of a
    /// few pixels on a picture fitted small still shows; nil with none.
    var areaFrame: NSRect? {
        guard let area, let picture else { return nil }
        var rect = picture.rect(ofShownPixels: area, in: self)
        guard !rect.isNull, rect.width > 0 || rect.height > 0 else { return nil }
        rect = rect.insetBy(dx: min(0, (rect.width - 1) / 2), dy: min(0, (rect.height - 1) / 2))
        return backingAlignedRect(rect, options: .alignAllEdgesNearest)
    }

    /// Where the picture's room is in this view: its clip view's, so a press on a scroll bar beside it, kept by a mouse
    /// or "Show scroll bars: Always", is the scroll bar's. An overlay scroll bar, over the picture, is left in it: it
    /// says nothing of whether it shows (its alpha stays 1 while it is faded out, as checked in the app), and a strip
    /// along two edges that never drew an area would be worse than a press on a scroll bar as it shows drawing one.
    private var room: NSRect {
        guard let picture else { return .zero }
        return convert(picture.contentView.frame, from: picture).intersection(bounds)
    }

    /// The paths and the label for the area where it is drawn now; nothing with none.
    private func place() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard let frame = areaFrame, let picture else {
            for each in [dim, outerEdge, innerEdge, grips] { each.path = nil }
            label.isHidden = true
            return
        }
        // The picture outside the area dimmed, within what of it shows: none where none of it shows, and all of it
        // where the area is off the part shown.
        let drawn = convert(picture.pictureFrame, from: picture).intersection(bounds)
        if drawn.isNull || drawn.isEmpty {
            dim.path = nil
        } else {
            let dimmed = CGMutablePath()
            dimmed.addRect(drawn)
            let hole = frame.intersection(drawn)
            if !hole.isNull, !hole.isEmpty { dimmed.addRect(hole) }
            dim.path = dimmed
        }
        // A light line just inside the edge and a dark one just outside it, so it shows on any picture; one too small
        // for a line inside has the dark one alone.
        outerEdge.path = CGPath(rect: frame.insetBy(dx: -0.5, dy: -0.5), transform: nil)
        innerEdge.path =
            frame.width >= 2 && frame.height >= 2 ? CGPath(rect: frame.insetBy(dx: 0.5, dy: 0.5), transform: nil) : nil
        let side = Self.gripSide
        let handles = CGMutablePath()
        for handle in PictureAreaGeometry.handles(on: frame) {
            let point = handle.point(on: frame)
            handles.addEllipse(in: CGRect(x: point.x - side / 2, y: point.y - side / 2, width: side, height: side))
        }
        grips.path = handles
        if let area {
            label.text = PictureAreaGeometry.sizeText(area.size)
            let size = label.fittingSize
            let origin = PictureAreaGeometry.labelOrigin(
                label: size, area: frame, corner: drag?.corner, in: bounds, gap: Self.gripSide)
            label.frame = backingAlignedRect(NSRect(origin: origin, size: size), options: .alignAllEdgesNearest)
            label.isHidden = false
        }
    }

    #if DEBUG
        /// What is drawn, for a hand check's report: the dimmed part's box and the label's frame, in this view.
        var drawnReport: String {
            func box(_ rect: CGRect?) -> String {
                rect.map { "\(Int($0.minX)),\(Int($0.minY)) \(Int($0.width))×\(Int($0.height))" } ?? "none"
            }
            return
                "dim \(box(dim.path?.boundingBox)) area \(box(areaFrame)) label \(label.isHidden ? "hidden" : box(label.frame))"
                + " view \(box(bounds)) hidden \(isHidden)"
        }
    #endif

    /// Zoom to Area: the area fills the pane; shown so already, the picture fits again.
    func zoomToArea() {
        guard let area, let picture else { return }
        picture.zoomToShown(area)
    }

    // MARK: Presses

    /// What a drag does: draws an area from where it began, moves the area, or resizes it by a handle; with the corner
    /// the size's label stays beside, the one at the pointer.
    private enum DragKind {
        case drawing(from: CGPoint)
        case moving(last: CGPoint)
        case resizing(PictureAreaHandle)
    }

    private struct Drag {
        var kind: DragKind
        /// Where the press began, in the window, and whether the pointer has moved far enough to be a drag.
        var pressedAt: NSPoint
        var moved = false
        /// The pointer, in the window, for the picture moved under it as the drag goes past the pane's edge.
        var pointer: NSPoint
        var count: Int
        var inverts: Bool
        var shift: Bool
        /// The corner the size's label is beside.
        var corner: PictureAreaHandle?
    }

    private var drag: Drag?
    /// Moves the picture while a drag is past the pane's edge, a step a frame.
    private var scrollLink: CADisplayLink?

    /// Only while the tool is on, over the picture's room: presses anywhere there are the area's. A click that only
    /// brings the window forward is the window's, as on the picture without the tool.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard isActive, !isHidden, picture != nil else { return nil }
        return room.contains(convert(point, from: superview)) ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        guard let picture, let size = pictureSize else { return }
        window?.makeFirstResponder(picture.keyboardView)
        let local = convert(event.locationInWindow, from: nil)
        let kind: DragKind
        if let frame = areaFrame, let handle = PictureAreaGeometry.handle(at: local, on: frame) {
            kind = .resizing(handle)
        } else if let frame = areaFrame, frame.contains(local) {
            kind = .moving(last: picture.shownPixel(at: local, of: self))
        } else {
            let start = picture.shownPixel(at: local, of: self)
            kind = .drawing(from: CGPoint(x: min(max(start.x, 0), size.width), y: min(max(start.y, 0), size.height)))
        }
        drag = Drag(
            kind: kind, pressedAt: event.locationInWindow, pointer: event.locationInWindow, count: event.clickCount,
            inverts: event.modifierFlags.contains(.option), shift: event.modifierFlags.contains(.shift))
    }

    override func mouseDragged(with event: NSEvent) {
        guard var current = drag else { return }
        current.pointer = event.locationInWindow
        if !current.moved {
            let distance = hypot(
                event.locationInWindow.x - current.pressedAt.x, event.locationInWindow.y - current.pressedAt.y)
            guard distance >= 3 else {
                drag = current
                return
            }
            current.moved = true
        }
        drag = current
        follow()
        dragCursor.set()
        scrollWhilePastEdge()
    }

    override func mouseUp(with event: NSEvent) {
        guard let ended = drag else { return }
        endDrag()
        guard !ended.moved else {
            place()
            window?.invalidateCursorRects(for: self)
            return
        }
        // A click: the second of a double-click inside the area zooms to it (with ⇧ to 100%, as anywhere), elsewhere
        // zooms there as on the picture; a click outside the area clears it.
        // On a handle too: an area a few points wide is all handles, and a handle has no double-click of its own.
        let inside = areaFrame?.contains(convert(event.locationInWindow, from: nil)) == true
        let insideKind: Bool =
            switch ended.kind {
            case .moving: true
            case .resizing: inside
            case .drawing: false
            }
        if ended.count > 0, ended.count % 2 == 0, !ended.shift, insideKind {
            zoomToArea()
        } else if ended.count > 0, ended.count % 2 == 0 {
            picture?.areaClicked(
                at: convert(event.locationInWindow, from: nil), of: self, count: ended.count, inverts: ended.inverts,
                shift: ended.shift)
        } else if case .drawing = ended.kind {
            clear()
        }
    }

    /// The drag ends: the picture stops moving past the edge, and the label goes back to the area's lower right.
    private func endDrag() {
        scrollLink?.invalidate()
        scrollLink = nil
        drag = nil
    }

    /// The area as the drag has it now, the pointer where it last was over the picture as it is now.
    private func follow() {
        guard var current = drag, current.moved, let picture, let size = pictureSize else { return }
        let at = picture.shownPixel(at: convert(current.pointer, from: nil), of: self)
        switch current.kind {
        case .drawing(let start):
            let next = PictureAreaGeometry.drawn(from: start, to: at, in: size)
            current.corner = Self.corner(from: start, to: at)
            drag = current
            area = next
        case .moving(let last):
            guard let rect = area else { return }
            let moved = PictureAreaGeometry.moved(
                rect, by: CGSize(width: at.x - last.x, height: at.y - last.y), in: size)
            // What the move took up, so the area keeps its place under the pointer held at an edge.
            current.kind = .moving(
                last: CGPoint(x: last.x + moved.minX - rect.minX, y: last.y + moved.minY - rect.minY))
            current.corner = nil
            drag = current
            area = moved
        case .resizing(let handle):
            guard let rect = area else { return }
            let resized = PictureAreaGeometry.resized(rect, by: handle, to: at, in: size)
            current.kind = .resizing(resized.handle)
            current.corner = resized.handle.isCorner ? resized.handle : nil
            drag = current
            area = resized.rect
        }
        place()
    }

    /// The pointer while a drag goes on: the crosshair drawing, the closed hand moving, and the resize pointer of the
    /// handle being dragged, as it turns over.
    private var dragCursor: NSCursor {
        switch drag?.kind {
        case .moving: .closedHand
        case .resizing(let handle): .frameResize(position: handle.cursorPosition, directions: .all)
        default: .crosshair
        }
    }

    /// The corner at the pointer of a drag from `start` to `end`.
    private static func corner(from start: CGPoint, to end: CGPoint) -> PictureAreaHandle {
        switch (end.x < start.x, end.y < start.y) {
        case (true, true): .topLeft
        case (false, true): .topRight
        case (true, false): .bottomLeft
        case (false, false): .bottomRight
        }
    }

    /// How far past the pane's edge the pointer is, in points from each side, as a step to move the picture by.
    private var pastEdge: CGPoint {
        guard let drag else { return .zero }
        let room = self.room
        let point = convert(drag.pointer, from: nil)
        func step(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
            let over = value < low ? value - low : value > high ? value - high : 0
            // A quarter of the distance a frame, up to 40 points: slow near the edge, quick far past it.
            return over == 0 ? 0 : max(-40, min(40, over / 4))
        }
        return CGPoint(x: step(point.x, room.minX, room.maxX), y: step(point.y, room.minY, room.maxY))
    }

    /// The picture moves while the drag is past the pane's edge, each frame the display draws, and the area with the
    /// pointer; it stops once the pointer is back or the picture can move no further.
    private func scrollWhilePastEdge() {
        guard pastEdge != .zero, picture?.isLargerThanPane == true else {
            scrollLink?.invalidate()
            scrollLink = nil
            return
        }
        guard scrollLink == nil else { return }
        let link = displayLink(target: self, selector: #selector(scrollStep))
        link.add(to: .main, forMode: .common)
        scrollLink = link
    }

    @objc private func scrollStep() {
        let step = pastEdge
        guard drag?.moved == true, step != .zero, picture?.autoscroll(byScreen: step) == true else {
            scrollLink?.invalidate()
            scrollLink = nil
            return
        }
        follow()
    }

    // A scroll or a pinch over the area is the picture's, as over the picture.
    override func scrollWheel(with event: NSEvent) {
        guard let picture else { return super.scrollWheel(with: event) }
        picture.scrollWheel(with: event)
    }

    override func magnify(with event: NSEvent) {
        guard let picture else { return super.magnify(with: event) }
        picture.magnify(with: event)
    }

    override func smartMagnify(with event: NSEvent) {
        guard let picture else { return super.smartMagnify(with: event) }
        picture.smartMagnify(with: event)
    }

    // MARK: The pointer

    override func resetCursorRects() {
        guard isActive, picture != nil else { return }
        // Only what shows: an area panned out of the part shown has no place for its pointers.
        func add(_ rect: NSRect, _ cursor: NSCursor) {
            if !rect.isNull, !rect.isEmpty { addCursorRect(rect, cursor: cursor) }
        }
        add(room, .crosshair)
        guard let frame = areaFrame else { return }
        add(frame.intersection(room), .openHand)
        let side = Self.gripSide + 4
        for handle in PictureAreaGeometry.handles(on: frame) {
            let point = handle.point(on: frame)
            let grip = NSRect(x: point.x - side / 2, y: point.y - side / 2, width: side, height: side)
            add(grip.intersection(room), .frameResize(position: handle.cursorPosition, directions: .all))
        }
    }
}

extension PictureAreaHandle {
    /// Where on a frame the system's resize pointer for it says it is.
    fileprivate var cursorPosition: NSCursor.FrameResizePosition {
        switch self {
        case .topLeft: .topLeft
        case .top: .top
        case .topRight: .topRight
        case .right: .right
        case .bottomRight: .bottomRight
        case .bottom: .bottom
        case .bottomLeft: .bottomLeft
        case .left: .left
        }
    }
}

/// The size of the area beside it: its width and height in the picture's pixels, white on a dark capsule, its digits
/// of one width so it doesn't shift as it changes.
final class PictureAreaLabel: NSView {
    private let field = NSTextField(labelWithString: "")
    private static let padding = NSSize(width: 7, height: 3)

    var text: String {
        get { field.stringValue }
        set {
            guard newValue != field.stringValue else { return }
            field.stringValue = newValue
            invalidateIntrinsicContentSize()
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.65).cgColor
        field.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .medium)
        field.textColor = .white
        field.alignment = .center
        addSubview(field)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    override var fittingSize: NSSize {
        let text = field.fittingSize
        return NSSize(
            width: ceil(text.width) + 2 * Self.padding.width, height: ceil(text.height) + 2 * Self.padding.height)
    }

    override func layout() {
        super.layout()
        layer?.cornerRadius = bounds.height / 2
        let text = field.fittingSize
        field.frame = NSRect(
            x: (bounds.width - text.width) / 2, y: (bounds.height - text.height) / 2, width: text.width,
            height: text.height)
    }

    override func accessibilityLabel() -> String? { "Area, \(field.stringValue) pixels" }

    // The label is the area's to show, never in the way of a press.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// What Select Area copies: the part of the file at its own pixels, turned as the picture shows, as a PNG for the
/// clipboard.
enum PictureAreaCopy {
    /// The part `upright` of the picture at `url` (in its upright pixels, from the top left) at its own pixels, turned
    /// `rotation` as the Viewer shows it. A picture ImageIO reads is decoded as the file holds it and cut, its colour
    /// space kept, so the copy is the file's own pixels; a RAW is rendered from its data with what `develop` applies,
    /// as the pane renders it (`PictureReader.part`), and one macOS can't render is cut from its embedded JPEG, which
    /// is then the picture's own pixels (`PictureReader.unsupportedRaw`). Without the light above white, which pasted
    /// pictures don't keep. Nil where it can't be made.
    nonisolated static func image(
        _ url: URL, header: PictureHeader, upright: CGRect, rotation: PictureRotation, develop: RawDevelop
    ) -> CGImage? {
        let part: CGImage?
        if header.isRaw {
            part =
                PictureReader.part(url, header: header, rect: upright, hdr: false, develop: develop)?.image
                ?? embeddedPart(url, header: header, rect: upright)
        } else {
            part =
                storedPart(url, rect: upright)
                ?? PictureReader.part(url, header: header, rect: upright, hdr: false, develop: .plain)?.image
        }
        guard let part else { return nil }
        guard rotation.quarters != 0 else { return part }
        // A space with no 8-bit context (extended range, an input-only profile) is drawn into RGB first.
        let turn = orientation(rotation)
        return PictureTurn.turned(part, orientation: turn)
            ?? rgb(part).flatMap { PictureTurn.turned($0, orientation: turn) }
    }

    /// The part `rect` of a picture ImageIO reads, upright: cut from the picture as the file stores it, then turned as
    /// its orientation says, so only the part is drawn anew. Nil where ImageIO reads no picture there.
    private nonisolated static func storedPart(_ url: URL, rect: CGRect) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let stored = CGImageSourceCreateImageAtIndex(source, 0, nil),
            // A CMYK or Lab picture, which a PNG can't hold, is rendered to RGB by Core Image instead; RGB, grey and a
            // palette's are cut as they are.
            let model = stored.colorSpace?.model, [.rgb, .monochrome, .indexed].contains(model)
        else { return nil }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let orientation = (properties?[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        let size = CGSize(width: stored.width, height: stored.height)
        let cut = PictureAreaGeometry.storedRect(ofUpright: rect, stored: size, orientation: orientation)
            .integral.intersection(CGRect(origin: .zero, size: size))
        guard !cut.isEmpty, let part = stored.cropping(to: cut) else { return nil }
        return (1...8).contains(orientation) ? PictureTurn.turned(part, orientation: UInt8(orientation)) : part
    }

    /// The part of a RAW's embedded JPEG, for one macOS can't render: its rect taken in proportion, as the JPEG may be
    /// smaller than the sensor's pixels the header counts.
    private nonisolated static func embeddedPart(_ url: URL, header: PictureHeader, rect: CGRect) -> CGImage? {
        guard header.isRaw,
            let whole = PictureReader.embedded(
                url, header: header, longestSide: Int(max(header.pixelSize.width, header.pixelSize.height)) * 2)?
                .image,
            header.pixelSize.width > 0, header.pixelSize.height > 0
        else { return nil }
        let sx = CGFloat(whole.width) / header.pixelSize.width
        let sy = CGFloat(whole.height) / header.pixelSize.height
        let scaled = CGRect(x: rect.minX * sx, y: rect.minY * sy, width: rect.width * sx, height: rect.height * sy)
            .integral.intersection(CGRect(x: 0, y: 0, width: whole.width, height: whole.height))
        return scaled.isEmpty ? nil : whole.cropping(to: scaled)
    }

    /// The EXIF orientation that turns a picture upright `rotation` quarter turns right.
    nonisolated static func orientation(_ rotation: PictureRotation) -> UInt8 {
        switch rotation.quarters {
        case 1: 6
        case 2: 3
        case 3: 8
        default: 1
        }
    }

    /// `image` as a PNG, its colour profile kept; a float picture drawn into RGB first, as ImageIO writes one as it is
    /// without a word but black (checked: an extended-range float picture came back black), and one ImageIO won't
    /// write so. Nil where neither can be written.
    nonisolated static func clipboardPNG(_ image: CGImage) -> Data? {
        if image.bitmapInfo.contains(.floatComponents) || image.bitsPerComponent > 16 {
            return rgb(image).flatMap(png)
        }
        return png(image) ?? rgb(image).flatMap(png)
    }

    /// `image` drawn into 8-bit RGB, in its own colour space where that is RGB, else in sRGB.
    nonisolated static func rgb(_ image: CGImage) -> CGImage? {
        // Its own space only where it is RGB and can be drawn into: an input-only profile can't.
        let space =
            image.colorSpace.flatMap {
                $0.model == .rgb && $0.supportsOutput && !CGColorSpaceUsesExtendedRange($0) ? $0 : nil
            }
            ?? CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        // An extended-range space (OpenEXR, Radiance) has no 8-bit context: drawn in sRGB then.
        func context(in space: CGColorSpace) -> CGContext? {
            CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        }
        guard let context = context(in: space) ?? CGColorSpace(name: CGColorSpace.sRGB).flatMap(context(in:))
        else { return nil }
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.makeImage()
    }

    /// `image` as a PNG, its colour profile kept; nil where it can't be written.
    nonisolated static func png(_ image: CGImage) -> Data? {
        let out = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return out as Data
    }
}

/// What Copy Area and Zoom to Area in the right-click menu call: a menu's item needs an object to send its action to.
final class AreaMenuTarget: NSObject {
    private let copy: () -> Void
    private let zoom: () -> Void

    init(copy: @escaping () -> Void, zoom: @escaping () -> Void) {
        self.copy = copy
        self.zoom = zoom
    }

    @objc func copyArea() { copy() }
    @objc func zoomToArea() { zoom() }
}
