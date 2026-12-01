import AppKit
import FTFoundation

/// The trail after a folded row's name: where it was last opened inside, "› infra › k8s", in a faint pill that marks
/// the row as folded. A click opens that folder.
final class SidebarTrailView: SidebarPlainView {
    override func isAccessibilityElement() -> Bool { !isHidden }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }

    /// The names from the folded folder down to the one last opened inside it.
    var names: [String] = [] {
        didSet {
            guard names != oldValue else { return }
            text = Self.text(names)
            let last = names.last ?? ""
            toolTip = "Open \u{201C}\(last)\u{201D}, where you were last in this folder"
            setAccessibilityLabel("Open \(last)")
            needsDisplay = true
        }
    }
    var font = NSFont.systemFont(ofSize: 11.5) {
        didSet { needsDisplay = true }
    }
    var color = NSColor.secondaryLabelColor {
        didSet { needsDisplay = true }
    }
    var hoverColor = NSColor.controlAccentColor
    var onClick: (() -> Void)?
    private(set) var text = ""
    private var isHovered = false
    private var isPressed = false

    /// Two names at most, the deeper ones after "…": "› … › FTAppKit › Sidebar".
    static func text(_ names: [String]) -> String { text(names, deepest: 2) }

    /// The last `deepest` names, after "…" if any are left out.
    static func text(_ names: [String], deepest: Int) -> String {
        let shown = names.count > deepest ? ["\u{2026}"] + names.suffix(deepest) : names
        return shown.map { "\u{203A} \($0)" }.joined(separator: " ")
    }

    /// What fits in `width`: the trail, or with only its last name after "…" before that name is cut short, as the
    /// folder it opens is the one that matters.
    func shownText(in width: Double) -> String {
        guard names.count > 1, SidebarText.width(text, font: font) > width else { return text }
        return Self.text(names, deepest: 1)
    }

    static let paddingX = 5.0

    /// The width the text takes, with its padding.
    func fittingWidth() -> Double {
        SidebarText.width(text, font: font) + 2 * Self.paddingX
    }

    override func draw(_ dirtyRect: NSRect) {
        let width = max(0, bounds.width - 2 * Self.paddingX)
        let shown = shownText(in: width)
        // Always in its pill, which is what sets a folded row apart from a closed one: the text's own color, faint,
        // so it reads on a selected row too; stronger under the pointer and while pressed.
        color.withAlphaComponent(isPressed ? 0.24 : isHovered ? 0.18 : 0.12).setFill()
        let pill = min(bounds.width, SidebarText.width(shown, font: font) + 2 * Self.paddingX)
        NSBezierPath(
            roundedRect: NSRect(x: 0, y: 0, width: pill, height: bounds.height), xRadius: 5, yRadius: 5
        ).fill()
        let line = SidebarText.lineHeight(font)
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        // The capitals centered in the pill: the baseline half their height below its middle.
        let top = bounds.midY + Double(font.capHeight) / 2 - Double(font.ascender)
        (shown as NSString).draw(
            with: NSRect(x: Self.paddingX, y: top, width: width, height: line),
            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
            attributes: [.font: font, .foregroundColor: isHovered ? hoverColor : color, .paragraphStyle: style])
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self { removeTrackingArea(area) }
        addTrackingArea(
            NSTrackingArea(
                rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow, .cursorUpdate], owner: self))
    }

    override func cursorUpdate(with event: NSEvent) { NSCursor.pointingHand.set() }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        let inside = trackPress { pressed in
            isPressed = pressed
            needsDisplay = true
        }
        if inside { onClick?() }
    }
}

/// A long folder's "N more": a dashed capsule standing for the folders left out. A click on its row shows them.
final class SidebarMoreView: SidebarPlainView {
    var text = "" {
        didSet { if text != oldValue { needsDisplay = true } }
    }
    var font = NSFont.systemFont(ofSize: 11.5)
    var color = NSColor.secondaryLabelColor {
        didSet { needsDisplay = true }
    }
    var isHighlighted = false {
        didSet { if isHighlighted != oldValue { needsDisplay = true } }
    }
    var highlightColor = NSColor.controlAccentColor

    static let paddingX = 8.0

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func fittingWidth() -> Double { SidebarText.width(text, font: font) + 2 * Self.paddingX }

    override func draw(_ dirtyRect: NSRect) {
        let tint = isHighlighted ? highlightColor : color
        let shape = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        shape.lineWidth = 1
        shape.setLineDash([3, 2], count: 2, phase: 0)
        tint.withAlphaComponent(isHighlighted ? 0.9 : 0.55).setStroke()
        shape.stroke()
        let line = SidebarText.lineHeight(font)
        (text as NSString).draw(
            at: NSPoint(x: Self.paddingX, y: (bounds.height - line) / 2),
            withAttributes: [.font: font, .foregroundColor: tint])
    }
}
