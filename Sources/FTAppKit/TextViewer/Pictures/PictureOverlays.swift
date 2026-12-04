// What the viewer draws over a picture: its histogram, what it says of how it was taken, and Compare's captions
import AppKit
import FTFileSystem
import FTFoundation

/// A dark panel over the picture, the system's HUD material, as Quick Look's and Preview's panels over a picture are:
/// it reads the same over a light picture and a dark one.
class PictureHUD: NSVisualEffectView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        material = .hudWindow
        blendingMode = .withinWindow
        state = .active
        appearance = NSAppearance(named: .vibrantDark)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.masksToBounds = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    /// The pointer goes through to the picture: a click there zooms it.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func label(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> FlushTextField {
        let label = FlushTextField(labelWithString: "")
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = .labelColor
        label.lineBreakMode = .byTruncatingTail
        addSubview(label)
        return label
    }
}

/// The picture's histogram, at its top right: red, green and blue over one another, and how much of it is clipped
/// in the shadows and the highlights. Drawn from what is shown, the embedded JPEG or the RAW rendered.
final class PictureHistogramView: PictureHUD {
    static let size = NSSize(width: 268, height: 124)
    private let graph = HistogramGraph()
    private lazy var caption = label(11)

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityIdentifier("textViewer.histogram")
        caption.textColor = .secondaryLabelColor
        caption.alignment = .center
        addSubview(graph)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    var histogram: PictureHistogram? {
        didSet {
            graph.histogram = histogram
            caption.stringValue = histogram?.clippedText ?? ""
            caption.toolTip = "Shadows blocked and highlights blown"
        }
    }

    /// The caption under the graph, for a test.
    var captionText: String { caption.stringValue }

    override func layout() {
        super.layout()
        graph.frame = NSRect(x: 10, y: 10, width: bounds.width - 20, height: bounds.height - 38)
        caption.frame = NSRect(x: 8, y: bounds.height - 24, width: bounds.width - 16, height: 16)
    }
}

/// The bars of a histogram: each channel's counts as a filled curve in its color, added together where they meet.
private final class HistogramGraph: NSView {
    var histogram: PictureHistogram? {
        didSet { needsDisplay = true }
    }

    override var isFlipped: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let histogram, histogram.pixels > 0, let context = NSGraphicsContext.current?.cgContext else { return }
        let peak = Double(histogram.drawnPeak)
        let step = bounds.width / CGFloat(PictureHistogram.levels - 1)
        context.setBlendMode(.plusLighter)
        for (counts, color) in [
            (histogram.red, NSColor.systemRed), (histogram.green, .systemGreen), (histogram.blue, .systemBlue),
        ] {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0, y: 0))
            for (level, count) in counts.enumerated() {
                let height = CGFloat(min(1, Double(count) / peak)) * bounds.height
                path.addLine(to: CGPoint(x: CGFloat(level) * step, y: height))
            }
            path.addLine(to: CGPoint(x: bounds.width, y: 0))
            path.closeSubpath()
            context.addPath(path)
            context.setFillColor(color.withAlphaComponent(0.7).cgColor)
            context.fillPath()
        }
    }
}

/// What the picture says of how it was taken, over its foot: the name, the camera, the lens, the exposure, the focal
/// length and the time at the left; its tags at the right.
final class PictureInfoView: NSView {
    private let facts = PictureHUD()
    private let tagsPanel = PictureHUD()
    private lazy var lines: [FlushTextField] = (0..<4).map { facts.label(12, $0 == 0 ? .semibold : .regular) }
    private let dots = TagDotsView()
    private lazy var tagNames = tagsPanel.label(12)

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityIdentifier("textViewer.pictureInfo")
        addSubview(facts)
        addSubview(tagsPanel)
        tagsPanel.addSubview(dots)
        for line in lines.dropFirst() { line.textColor = .secondaryLabelColor }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// The lines shown at the left, for a test.
    var shownLines: [String] { lines.filter { !$0.isHidden }.map(\.stringValue) }

    /// Shows `name` with its stars and what `facts` says, and the tags.
    func show(
        name: String, rating: XMPRating? = nil, facts info: PictureFacts, tags: [FinderTagColor],
        tagNames names: [String]
    ) {
        let exposure = [info.exposure, info.focal].compactMap { $0 }.joined(separator: " · ")
        let texts = [
            name, info.camera.map { [$0, info.lens].compactMap { $0 }.joined(separator: " · ") }, exposure,
            info.takenText(),
        ]
        for (line, text) in zip(lines, texts) {
            line.stringValue = text ?? ""
            line.isHidden = (text ?? "").isEmpty
        }
        // The stars after the name, on the first line.
        if let rating, let first = lines.first {
            let font = first.font ?? NSFont.systemFont(ofSize: 12, weight: .semibold)
            let line = NSMutableAttributedString(
                string: name, attributes: [.font: font, .foregroundColor: first.textColor ?? NSColor.labelColor])
            line.append(NSAttributedString(string: "  ", attributes: [.font: font]))
            line.append(RatingText.attributed(rating, font: font))
            first.attributedStringValue = line
        }
        dots.colors = tags
        tagNames.stringValue = names.joined(separator: ", ")
        tagsPanel.isHidden = tags.isEmpty && names.isEmpty
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let shown = lines.filter { !$0.isHidden }
        let lineHeight: CGFloat = 17
        let width = min(bounds.width * 0.6, max(160, shown.map { ceil($0.intrinsicContentSize.width) }.max() ?? 0) + 24)
        let height = CGFloat(shown.count) * lineHeight + 16
        facts.frame = NSRect(x: 12, y: bounds.height - height - 12, width: width, height: height)
        for (index, line) in shown.enumerated() {
            line.frame = NSRect(x: 12, y: 8 + CGFloat(index) * lineHeight, width: width - 24, height: lineHeight)
        }
        let namesWidth = min(220, ceil(tagNames.intrinsicContentSize.width))
        let dotsWidth = dots.colors.isEmpty ? 0 : dots.dotsWidth
        let tagsWidth = dotsWidth + (namesWidth > 0 && dotsWidth > 0 ? 6 : 0) + namesWidth + 24
        tagsPanel.frame = NSRect(x: bounds.width - tagsWidth - 12, y: bounds.height - 41, width: tagsWidth, height: 29)
        dots.frame = NSRect(x: 12, y: 9, width: dotsWidth, height: TagDotsView.diameter)
        tagNames.frame = NSRect(x: 12 + dotsWidth + (dotsWidth > 0 ? 6 : 0), y: 6, width: namesWidth, height: 17)
    }
}

/// Compare's name over each picture: Select over the one kept, Candidate over the one stepped through, each with its
/// stars, so the two are told apart by them too.
final class PictureCaption: PictureHUD {
    private lazy var text = label(12, .medium)
    private var name = ""

    var stringValue: String {
        get { text.stringValue }
        set {
            name = newValue
            textNow()
        }
    }

    /// The picture's rating, after its name; nil for none.
    var rating: XMPRating? {
        didSet { if rating != oldValue { textNow() } }
    }

    private func textNow() {
        let font = text.font ?? NSFont.systemFont(ofSize: 12, weight: .medium)
        let line = NSMutableAttributedString(
            string: name, attributes: [.font: font, .foregroundColor: text.textColor ?? NSColor.labelColor])
        if let rating {
            line.append(NSAttributedString(string: "  ", attributes: [.font: font]))
            line.append(RatingText.attributed(rating, font: font))
        }
        text.attributedStringValue = line
        needsLayout = true
    }

    override func layout() {
        super.layout()
        text.frame = NSRect(x: 10, y: 5, width: bounds.width - 20, height: 17)
    }

    var fittingWidth: CGFloat { ceil(text.intrinsicContentSize.width) + 20 }
}
