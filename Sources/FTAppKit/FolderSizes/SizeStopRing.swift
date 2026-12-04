// A folder size being measured: a turning ring with a stop mark in it
import AppKit
import FTFoundation

/// A folder's size being measured, and the way to stop it: a thin ring turning around a small ✕ that stands still, in
/// the faint grey of the refresh button it takes the place of and as large, so the line it ends doesn't move (the
/// owner, 2026-12-03: "easy to understand this is cancel"). Under the pointer both take the accent, as the refresh
/// button does; a click stops. Waiting for another folder, it is dimmed. With Reduce Motion on, the ring stands still.
final class SizeStopRing: NSView {
    var onClick: (() -> Void)?
    /// Waiting for another measurement to end first: dimmed, and its tooltip says so.
    var isWaiting = false {
        didSet {
            guard isWaiting != oldValue else { return }
            syncWaiting()
        }
    }
    /// The ring's width and height, inside the view's bounds.
    var diameter: Double { didSet { needsLayout = true } }
    /// Whether macOS asks for less motion (tests put their own), asked again each time it says the setting changed.
    var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion } {
        didSet { syncSpin() }
    }
    private var displayOptions: NSObjectProtocol?

    private let ring = CALayer()
    private let track = CAShapeLayer()
    private let head = CAShapeLayer()
    private let mark = CAShapeLayer()
    private var isHovered = false { didSet { applyColors() } }
    private var pressed = false
    static let lineWidth = 1.1
    /// As large as the refresh button's arrow, which it takes the place of.
    static let arrowDiameter = 11.5

    init(diameter: Double, identifier: String) {
        self.diameter = diameter
        super.init(frame: NSRect(x: 0, y: 0, width: diameter, height: diameter))
        wantsLayer = true
        for shape in [track, head] {
            shape.fillColor = nil
            shape.lineWidth = Self.lineWidth
            ring.addSublayer(shape)
        }
        head.lineCap = .round
        mark.fillColor = nil
        mark.lineWidth = Self.lineWidth
        mark.lineCap = .round
        layer?.addSublayer(ring)
        layer?.addSublayer(mark)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityIdentifier(identifier)
        syncWaiting()
        applyColors()
        // Reduce Motion turned on or off while it shows: the ring stops or turns.
        displayOptions = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.syncSpin() }
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    isolated deinit {
        if let displayOptions { NSWorkspace.shared.notificationCenter.removeObserver(displayOptions) }
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { false }

    /// Whether the ring turns, and whether it shows the pointer over it: test seams.
    var isTurning: Bool { ring.animation(forKey: "spin") != nil }
    var showsHover: Bool { isHovered }

    /// Dimmed while it waits: a test seam.
    var looksWaiting: Bool { ring.opacity < 1 }

    /// The waiting look is the ring's and the ✕'s own, not the view's: the status bar fades the view in and out with
    /// its text, which would undo it.
    private func syncWaiting() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ring.opacity = isWaiting ? 0.45 : 1
        mark.opacity = ring.opacity
        CATransaction.commit()
        toolTip = isWaiting ? "Stop Waiting" : "Stop Calculating"
        setAccessibilityLabel(isWaiting ? "Stop waiting to calculate folder size" : "Cancel folder size calculation")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let box = CGRect(
            x: (bounds.width - diameter) / 2, y: (bounds.height - diameter) / 2, width: diameter, height: diameter)
        // What turns is a layer of its own, centered: the view's own layer is AppKit's, which moves its anchor.
        ring.bounds = CGRect(origin: .zero, size: box.size)
        ring.position = CGPoint(x: box.midX, y: box.midY)
        track.frame = ring.bounds
        head.frame = ring.bounds
        let circle = ring.bounds.insetBy(dx: Self.lineWidth / 2, dy: Self.lineWidth / 2)
        track.path = CGPath(ellipseIn: circle, transform: nil)
        // A third of the ring, the part that is seen to turn.
        let arc = CGMutablePath()
        arc.addArc(
            center: CGPoint(x: circle.midX, y: circle.midY), radius: circle.width / 2, startAngle: .pi,
            endAngle: .pi * 1.66, clockwise: false)
        head.path = arc
        // The ✕: about a third of the ring across, standing still in its middle.
        mark.frame = bounds
        let half = diameter * 0.17
        let center = CGPoint(x: box.midX, y: box.midY)
        let cross = CGMutablePath()
        cross.move(to: CGPoint(x: center.x - half, y: center.y - half))
        cross.addLine(to: CGPoint(x: center.x + half, y: center.y + half))
        cross.move(to: CGPoint(x: center.x + half, y: center.y - half))
        cross.addLine(to: CGPoint(x: center.x - half, y: center.y + half))
        mark.path = cross
        CATransaction.commit()
        applyColors()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsLayout = true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { letGoOfThePointer() }
        syncSpin()
    }

    /// Hidden, or its pane or row hidden: it stops turning, and forgets the pointer, which can leave it unseen.
    override func viewDidHide() {
        super.viewDidHide()
        letGoOfThePointer()
        syncSpin()
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        syncSpin()
    }

    private func letGoOfThePointer() {
        isHovered = false
        pressed = false
    }

    /// The ring turns only while it shows in a window and Reduce Motion is off: a hidden one costs nothing.
    private func syncSpin() {
        let turns = window != nil && !isHiddenOrHasHiddenAncestor && !reducesMotion()
        guard turns != isTurning else { return }
        guard turns else { return ring.removeAnimation(forKey: "spin") }
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0
        spin.toValue = -2 * Double.pi
        spin.duration = DesignTokens.motion.spin / 1000
        spin.repeatCount = .infinity
        ring.add(spin, forKey: "spin")
    }

    // The colors are read again whenever the view is drawn again, as on a new accent or appearance.
    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        applyColors()
    }

    private func applyColors() {
        let theme = infoTheme
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let ink = NSColor(isHovered ? theme.accent.solid : theme.palette.textDim)
            track.strokeColor = ink.withAlphaComponent(0.3).cgColor
            head.strokeColor = ink.cgColor
            mark.strokeColor = ink.cgColor
        }
        CATransaction.commit()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self { removeTrackingArea(area) }
        addTrackingArea(
            NSTrackingArea(
                rect: bounds, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { pressed = true }

    override func mouseUp(with event: NSEvent) {
        guard pressed else { return }
        pressed = false
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick?() }
    }

    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }
}
