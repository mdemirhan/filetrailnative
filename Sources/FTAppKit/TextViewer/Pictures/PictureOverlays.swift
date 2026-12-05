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

/// What Scores says of the picture (Q): as a panel at its top right, under the histogram, with the picture shown
/// alone and in Compare (each half its own, "Sharper" on the sharper); as one line at its foot's right among several
/// shown, where a panel would cover a small place, as the histogram would. "Scoring…" until its scores come.
final class PictureScoresView: PictureHUD {
    /// The panel's width, and the height of its title and of each of its lines.
    static let width: CGFloat = 244
    private static let titleHeight: CGFloat = 26
    private static let lineHeight: CGFloat = 19

    private lazy var title = label(12, .semibold)
    private lazy var sharper = label(11, .semibold)
    private lazy var names = (0..<4).map { _ in label(12) }
    private lazy var values = (0..<4).map { _ in label(12) }
    private let bar = ScoreBar()
    /// The one line among several shown, and "Scoring…".
    private lazy var line = label(12)

    /// The scores shown; nil while they are worked out.
    private(set) var scores: PictureScores?
    /// One line, among several shown; else the panel.
    private(set) var isLine = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityIdentifier("textViewer.scores")
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        title.stringValue = "Scores"
        sharper.stringValue = "Sharper"
        sharper.textColor = .controlAccentColor
        sharper.alignment = .right
        sharper.isHidden = true
        for (name, text) in zip(names, ["Sharpness", "Quality", "Faces", "Eyes closed"]) {
            name.stringValue = text
            name.textColor = .secondaryLabelColor
        }
        addSubview(bar)
        line.textColor = .labelColor
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Shows `scores`, nil while they are worked out, on one line (`isLine`) or as the panel; `isSharper`: the
    /// sharper of Compare's two.
    func show(_ scores: PictureScores?, isLine: Bool, isSharper: Bool) {
        self.scores = scores
        self.isLine = isLine
        sharper.isHidden = !isSharper || isLine || scores == nil
        let panel = !isLine && scores != nil
        title.isHidden = isLine
        for view in names + values + [bar] as [NSView] { view.isHidden = !panel }
        line.isHidden = panel
        if let scores {
            values[0].stringValue = "\(scores.sharpness) \(scores.sharpnessWord)"
            bar.score = scores.sharpness
            values[1].stringValue = scores.quality.map(String.init) ?? "—"
            values[2].stringValue = scores.faces.isEmpty ? "None" : "\(scores.faces.count)"
            values[3].stringValue = scores.eyesClosed > 0 ? "\(scores.eyesClosed) of \(scores.faces.count)" : "None"
            values[3].textColor = scores.eyesClosed > 0 ? .systemOrange : .labelColor
            // No faces, no closed eyes to tell of.
            names[3].isHidden = !panel || scores.faces.isEmpty
            values[3].isHidden = names[3].isHidden
            line.stringValue = scores.line
        } else {
            line.stringValue = "Scoring…"
        }
        line.textColor = scores == nil ? .secondaryLabelColor : .labelColor
        setAccessibilityLabel(scores.map { Self.spoken($0, isSharper: isSharper && !isLine) } ?? "Scoring")
        needsLayout = true
    }

    /// What VoiceOver says of `scores`: every line of the panel, and "Sharper" where it says so.
    static func spoken(_ scores: PictureScores, isSharper: Bool) -> String {
        var parts = ["Scores", "Sharpness \(scores.sharpness), \(scores.sharpnessWord)"]
        if let quality = scores.quality { parts.append("Quality \(quality)") }
        let count = scores.faces.count
        parts.append(count == 0 ? "No faces" : count == 1 ? "1 face" : "\(count) faces")
        if !scores.faces.isEmpty {
            parts.append(scores.eyesClosed > 0 ? "\(scores.eyesClosed) with eyes closed" : "No eyes closed")
        }
        if isSharper { parts.append("Sharper") }
        return parts.joined(separator: ", ")
    }

    /// The size it takes: the panel's, or the line's.
    var wantedSize: NSSize {
        if isLine || scores == nil {
            let width = ceil(line.intrinsicContentSize.width) + 20
            return isLine ? NSSize(width: width, height: 25) : NSSize(width: Self.width, height: 25 + Self.titleHeight)
        }
        let lines = scores?.faces.isEmpty == false ? 4 : 3
        return NSSize(width: Self.width, height: Self.titleHeight + CGFloat(lines) * Self.lineHeight + 10)
    }

    override func layout() {
        super.layout()
        if isLine {
            line.frame = NSRect(x: 10, y: 4, width: max(0, bounds.width - 20), height: 17)
            return
        }
        let sharperWidth = ceil(sharper.intrinsicContentSize.width)
        sharper.frame = NSRect(x: bounds.width - 12 - sharperWidth, y: 8, width: sharperWidth, height: 17)
        title.frame = NSRect(x: 12, y: 8, width: max(0, sharper.frame.minX - 20), height: 17)
        if scores == nil {
            line.frame = NSRect(x: 12, y: Self.titleHeight + 2, width: bounds.width - 24, height: 17)
            return
        }
        // The names in a column, the values in the next; Sharpness's bar before its value.
        let valuesLeft: CGFloat = 96
        let barWidth: CGFloat = 56
        for index in 0..<4 {
            let top = Self.titleHeight + CGFloat(index) * Self.lineHeight
            names[index].frame = NSRect(x: 12, y: top, width: valuesLeft - 16, height: 17)
            let left = index == 0 ? valuesLeft + barWidth + 8 : valuesLeft
            values[index].frame = NSRect(x: left, y: top, width: bounds.width - left - 12, height: 17)
        }
        bar.frame = NSRect(x: valuesLeft, y: Self.titleHeight + 6, width: barWidth, height: 6)
    }
}

/// A score from 0 to 100 as a bar: green for Sharp, yellow for Soft, orange for Blurry, with the word beside it.
private final class ScoreBar: NSView {
    var score = 0 {
        didSet { if score != oldValue { needsDisplay = true } }
    }

    override func draw(_ dirtyRect: NSRect) {
        let track = NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        NSColor.white.withAlphaComponent(0.18).setFill()
        track.fill()
        let filled = NSRect(
            x: 0, y: 0, width: max(bounds.height, bounds.width * CGFloat(min(100, max(0, score))) / 100),
            height: bounds.height)
        let color: NSColor = score >= 60 ? .systemGreen : score >= 35 ? .systemYellow : .systemOrange
        color.setFill()
        NSBezierPath(roundedRect: filled, xRadius: bounds.height / 2, yRadius: bounds.height / 2).fill()
    }
}
