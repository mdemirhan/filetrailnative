// What Survey draws with each of its pictures: the caption, the stars, the active picture's ring, ✕ and tags
import AppKit
import FTFileSystem
import FTFoundation

/// What a picture of Survey shows besides itself, as the pane's Previews view shows its pictures: the caption it takes
/// from the pane's Previews captions (None, Name or Details, below the picture or on its foot), the stars at its bottom
/// left, above a caption on its foot; and on the active picture alone the accent's ring, a ✕ at its top right that
/// takes it out of Survey, and its tag dots to the ✕'s left. Nothing else is dimmed.
final class SurveyOverlay: NSView {
    struct Look: Equatable {
        var captions: PreviewCaption = .name
        var captionPlace: PreviewCaptionPlace = .under
        var name = ""
        var details: String?
        var rating: XMPRating?
        var tags: [FinderTagColor] = []
        var isActive = false
        var accent = NSColor.controlAccentColor
        /// The background behind the pictures asks for light text below them (Neutral Grey, Black).
        var lightText = false
    }

    var look = Look() {
        didSet { if look != oldValue { lookChanged() } }
    }
    /// Where the picture is drawn in the panel, fitted or zoomed: what the ring goes round and the parts sit on; empty
    /// before it is drawn, when none of them shows.
    var picture = NSRect.zero {
        didSet { if picture != oldValue { needsLayout = true } }
    }
    /// The ✕ was pressed.
    var onTakeOut: () -> Void = {}

    private let ring = NSView()
    private let name = NSTextField(labelWithString: "")
    private let details = NSTextField(labelWithString: "")
    /// Behind a caption on the picture's foot, so it reads on any picture.
    private let foot = NSView()
    private let stars = PreviewRatingLabel()
    private let tags = TagDotsView()
    let takeOut = NSButton()

    /// The height a caption below takes for `captions`: a line for the name, two with the details.
    static func captionHeight(_ captions: PreviewCaption, place: PreviewCaptionPlace) -> CGFloat {
        guard place == .under else { return 0 }
        switch captions {
        case .none: return 0
        case .name: return 20
        case .details: return 36
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityIdentifier("survey.picture")
        ring.wantsLayer = true
        ring.layer?.borderWidth = 3
        ring.layer?.cornerRadius = 4
        foot.wantsLayer = true
        foot.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.45).cgColor
        foot.layer?.cornerRadius = 4
        for label in [name, details] {
            label.alignment = .center
            label.lineBreakMode = .byTruncatingMiddle
            label.maximumNumberOfLines = 1
        }
        name.font = ThemeFonts.sans(DesignTokens.typeScale.callout, .medium)
        details.font = ThemeFonts.sans(DesignTokens.typeScale.small)
        name.setAccessibilityIdentifier("survey.caption")
        stars.setAccessibilityIdentifier("survey.rating")
        takeOut.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Take Out of Survey")
        takeOut.symbolConfiguration = .init(pointSize: 16, weight: .regular).applying(
            .init(paletteColors: [.white, NSColor.black.withAlphaComponent(0.55)]))
        takeOut.isBordered = false
        takeOut.imagePosition = .imageOnly
        takeOut.toolTip = "Take Out of Survey (⌫)"
        takeOut.setAccessibilityIdentifier("survey.takeOut")
        takeOut.target = self
        takeOut.action = #selector(tookOut(_:))
        for view in [ring, foot, name, details, stars, tags, takeOut] as [NSView] { addSubview(view) }
        lookChanged()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    /// Only the ✕ takes a click: the rest goes through to the picture.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !takeOut.isHidden else { return nil }
        let inMine = convert(point, from: superview)
        return takeOut.frame.contains(inMine) ? takeOut : nil
    }

    @objc private func tookOut(_ sender: Any?) { onTakeOut() }

    private func lookChanged() {
        let look = self.look
        ring.isHidden = !look.isActive
        ring.layer?.borderColor = look.accent.cgColor
        takeOut.isHidden = !look.isActive
        tags.colors = look.isActive ? look.tags : []
        stars.rating = look.rating
        stars.isHidden = look.rating == nil
        name.stringValue = look.name
        details.stringValue = look.details ?? ""
        let onFoot = look.captionPlace == .over
        let color: NSColor =
            onFoot || look.lightText ? NSColor.white.withAlphaComponent(0.96) : NSColor.labelColor
        name.textColor = color
        details.textColor = onFoot || look.lightText ? NSColor.white.withAlphaComponent(0.78) : .secondaryLabelColor
        name.isHidden = look.captions == .none
        details.isHidden = look.captions != .details || (look.details ?? "").isEmpty
        foot.isHidden = !onFoot || look.captions == .none
        setAccessibilityLabel(look.name)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let shown = picture
        guard shown.width > 0, shown.height > 0 else {
            for view in [ring, foot, name, details, stars, tags, takeOut] as [NSView] { view.frame = .zero }
            return
        }
        ring.frame = shown.insetBy(dx: -4, dy: -4)
        let inset: CGFloat = shown.width < 120 ? 4 : 8
        // The caption: below the picture, or on its foot.
        let lines: CGFloat = details.isHidden ? 1 : 2
        let captionHeight = lines * 17
        var footTop = shown.maxY - inset
        if look.captions != .none {
            if look.captionPlace == .over {
                let height = captionHeight + 8
                foot.frame = NSRect(x: shown.minX, y: shown.maxY - height, width: shown.width, height: height)
                name.frame = NSRect(x: shown.minX + 6, y: shown.maxY - height + 4, width: shown.width - 12, height: 17)
                details.frame = name.frame.offsetBy(dx: 0, dy: 17)
                footTop = shown.maxY - height - 4
            } else {
                // Just under the picture, in the room kept below the pictures for it.
                let room = Self.captionHeight(look.captions, place: .under)
                let below = min(shown.maxY + 4, bounds.height - room)
                name.frame = NSRect(x: 0, y: below, width: bounds.width, height: 17)
                details.frame = NSRect(x: 0, y: below + 17, width: bounds.width, height: 16)
            }
        }
        if !stars.isHidden {
            stars.narrow = shown.width < PreviewRatingLabel.narrowWidth
            let size = stars.badgeSize
            stars.frame = NSRect(
                x: shown.minX + inset, y: footTop - size.height, width: size.width, height: size.height)
        }
        let button: CGFloat = 22
        takeOut.frame = NSRect(
            x: shown.maxX - inset - button + 2, y: shown.minY + inset - 2, width: button, height: button)
        let width = tags.colors.isEmpty ? 0 : tags.dotsWidth
        tags.frame = NSRect(
            x: takeOut.frame.minX - 6 - width, y: takeOut.frame.midY - TagDotsView.diameter / 2, width: width,
            height: TagDotsView.diameter)
    }
}
