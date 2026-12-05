// What the viewer marks on a picture where it is drawn: the areas the camera focused on, the faces Scores found, and
// the subject ⇧Z zoomed to
import AppKit
import FTFoundation

/// The marks drawn over a picture, at their places on it as it is zoomed, moved and turned, at the same weight on
/// screen at any zoom: yellow corner brackets around each area the camera focused on, as a camera draws its AF frame
/// (Focus Point, A), and a thin box around each face Scores found (Q), orange where an eye is closed, with its quality
/// under it where the box is large enough to carry it. Drawn over the picture's view and under the panels over it;
/// the pointer goes through to the picture.
final class PictureMarksView: NSView {
    /// The picture the marks are placed on.
    weak var picture: ViewerImageView?

    /// The areas the camera focused on, as shares of the picture upright; none drawn when empty.
    var focus: [CGRect] = [] {
        didSet { if focus != oldValue { marksChanged() } }
    }

    /// The faces Scores found, as shares of the picture upright; none drawn when empty.
    var faces: [ScoredFace] = [] {
        didSet { if faces != oldValue { marksChanged() } }
    }

    /// The subject ⇧Z zoomed to on a picture with no face, as a share of the picture upright: a dashed outline.
    var subject: CGRect? {
        didSet { if subject != oldValue { marksChanged() } }
    }

    /// Whether anything is marked, so a move of the picture redraws only a view that has marks.
    var hasMarks: Bool { !focus.isEmpty || !faces.isEmpty || subject != nil }

    /// The orange of a face with an eye closed, as the Scores panel says it.
    static let closedColor = NSColor.systemOrange
    /// The narrowest a face's box is on screen for its quality to be written under it.
    static let labelledFace: CGFloat = 40

    /// The yellow of a camera's AF frame, which reads over a light picture and a dark one with its dark edge.
    static let focusColor = NSColor.systemYellow
    /// The smallest a focus area is drawn on screen, in points: a camera's small AF point stays visible fitted.
    static let smallestFocus: CGFloat = 18

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(false)
        // Hidden while it has nothing to draw, so a picture with every tool off has no backing store for it.
        isHidden = true
    }

    /// Shown, and drawn again, while it has marks; hidden with none.
    private func marksChanged() {
        isHidden = !hasMarks
        needsDisplay = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    /// The pointer goes through to the picture: a click there zooms it.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// The picture moved, zoomed, turned or was laid out: the marks follow it.
    func pictureMoved() {
        if hasMarks { needsDisplay = true }
    }

    /// Where `share`, a box of the picture upright, is drawn in this view now.
    func rect(ofShare share: CGRect) -> NSRect? {
        guard let picture, picture.image != nil else { return nil }
        return convert(picture.rect(ofUprightShare: share), from: picture)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let picture, picture.image != nil, hasMarks else { return }
        // Only over the part of the picture that shows.
        let shown = convert(picture.pictureFrame, from: picture)
        guard !shown.isEmpty else { return }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSBezierPath(rect: shown).addClip()
        if let subject, let rect = rect(ofShare: subject) { Self.outline(rect) }
        for face in faces {
            guard let rect = rect(ofShare: face.box) else { continue }
            Self.face(rect, face)
        }
        for share in focus {
            guard let rect = rect(ofShare: share) else { continue }
            Self.brackets(
                around: rect.insetBy(
                    dx: min(0, (rect.width - Self.smallestFocus) / 2),
                    dy: min(0, (rect.height - Self.smallestFocus) / 2)))
        }
    }

    /// A face's box at `rect`: thin, white over a dark edge, orange where an eye is closed; its quality, and "Eyes
    /// closed", on a dark label under it where the box is wide enough.
    static func face(_ rect: NSRect, _ face: ScoredFace) {
        let color = face.eyesClosed ? closedColor : NSColor.white.withAlphaComponent(0.9)
        let box = NSBezierPath(roundedRect: rect, xRadius: 3, yRadius: 3)
        NSColor.black.withAlphaComponent(0.4).setStroke()
        box.lineWidth = 3
        box.stroke()
        color.setStroke()
        box.lineWidth = 1.5
        box.stroke()
        guard rect.width >= labelledFace else { return }
        let words = [face.quality.map(String.init), face.eyesClosed ? "Eyes closed" : nil].compactMap { $0 }
        guard !words.isEmpty else { return }
        let text = NSAttributedString(
            string: words.joined(separator: " · "),
            attributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
                .foregroundColor: face.eyesClosed ? NSColor.black : NSColor.white,
            ])
        let size = text.size()
        let label = NSRect(x: rect.minX, y: rect.maxY + 4, width: ceil(size.width) + 10, height: ceil(size.height) + 4)
        (face.eyesClosed ? closedColor : NSColor.black.withAlphaComponent(0.65)).setFill()
        NSBezierPath(roundedRect: label, xRadius: 4, yRadius: 4).fill()
        text.draw(at: NSPoint(x: label.minX + 5, y: label.minY + 2))
    }

    /// The subject's dashed outline at `rect`, white over a dark edge, its corners rounded.
    static func outline(_ rect: NSRect) {
        let path = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: 10, yRadius: 10)
        NSColor.black.withAlphaComponent(0.35).setStroke()
        path.lineWidth = 3.5
        path.stroke()
        path.setLineDash([8, 6], count: 2, phase: 0)
        NSColor.white.withAlphaComponent(0.9).setStroke()
        path.lineWidth = 2
        path.stroke()
    }

    /// Corner brackets around `rect`: each arm a third of the shorter side, between 6 and 14 points, 2 points thick,
    /// over a dark edge.
    static func brackets(around rect: NSRect) {
        let arm = min(14, max(6, min(rect.width, rect.height) / 3))
        let path = NSBezierPath()
        let corners: [(NSPoint, CGFloat, CGFloat)] = [
            (NSPoint(x: rect.minX, y: rect.minY), 1, 1), (NSPoint(x: rect.maxX, y: rect.minY), -1, 1),
            (NSPoint(x: rect.minX, y: rect.maxY), 1, -1), (NSPoint(x: rect.maxX, y: rect.maxY), -1, -1),
        ]
        for (corner, across, down) in corners {
            path.move(to: NSPoint(x: corner.x + across * arm, y: corner.y))
            path.line(to: corner)
            path.line(to: NSPoint(x: corner.x, y: corner.y + down * arm))
        }
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        NSColor.black.withAlphaComponent(0.45).setStroke()
        path.lineWidth = 4
        path.stroke()
        focusColor.setStroke()
        path.lineWidth = 2
        path.stroke()
    }
}
