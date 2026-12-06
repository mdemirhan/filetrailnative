// What each place of several items shown together draws with its item: the caption, the stars, the lead's ring and
// tags, the ✕
import AppKit
import FTFileSystem
import FTFoundation

/// What an item shown with others besides itself, as the pane's Previews view shows its pictures: the caption it takes
/// from the pane's Previews captions (None, Name or Details, below the item or on its foot), the stars at its bottom
/// left, or "★4" before the name on the line of a caption on its foot, as Preview Grid has them; on the lead alone the
/// accent's ring and its tag dots to the ✕'s left; and on the lead and the item under the pointer a ✕ at its top right
/// that takes it out of the selection. Nothing else is dimmed. A picture that can't be drawn has its room say so, in
/// the viewer's words, with its caption and ✕ as any other.
///
/// For VoiceOver each is an image named by its file, the lead selected.
final class PlaceOverlay: NSView {
    struct Look: Equatable {
        var captions: PreviewCaption = .name
        var captionPlace: PreviewCaptionPlace = .under
        var name = ""
        var details: String?
        var rating: XMPRating?
        var tags: [FinderTagColor] = []
        /// The selection's lead: ringed, its ✕ showing.
        var isLead = false
        /// Nothing of the file can be drawn (`PictureSlot.cannotDraw`).
        var cannotShow = false
        var accent = NSColor.controlAccentColor
        /// The background behind the pictures asks for light text below them (Neutral Grey, Black).
        var lightText = false
    }

    var look = Look() {
        didSet {
            guard look != oldValue else { return }
            lookChanged()
            // What the panel places at the picture's foot (Scores' line) keeps clear of the caption and the stars.
            superview?.needsLayout = true
        }
    }
    /// Where the picture is drawn in the panel, fitted or zoomed: what the ring goes round and the parts sit on; empty
    /// before it is drawn, when none of them shows. For a picture that can't be drawn, the room it would have.
    var picture = NSRect.zero {
        didSet {
            guard picture != oldValue else { return }
            needsLayout = true
            pointerMoved()
        }
    }
    /// The ✕ was pressed.
    var onTakeOut: () -> Void = {}

    /// How high the caption's band over the picture's foot is, where captions are On Top: what is placed at the foot
    /// (Scores' line) sits above it. 0 with the caption below, or none, or the overlay hidden.
    var footBand: CGFloat {
        guard !isHidden, look.captions != .none, look.captionPlace == .over else { return 0 }
        let lines: CGFloat = look.captions == .details && !(look.details ?? "").isEmpty ? 2 : 1
        return lines * 17 + 8
    }

    /// How wide the stars at the picture's bottom left are, with their room to the edge, where they sit on the
    /// picture's foot (not on a caption's line): what is placed at the foot's right (Scores' line) keeps clear of them.
    var footStarsWidth: CGFloat {
        guard !isHidden, look.rating != nil, !(look.captions != .none && look.captionPlace == .over) else { return 0 }
        return stars.badgeSize.width + 16
    }
    /// Where the pointer is, in the window; nil with none over it (a window not on screen).
    var pointer: () -> NSPoint? = { nil }
    /// The pointer is over the item: its ✕ shows, lead or not (the owner, 2026-12-04, as Lightroom's Survey view has it).
    private(set) var isPointedAt = false {
        didSet { if isPointedAt != oldValue { lookChanged() } }
    }

    private let ring = NSView()
    private let name = NSTextField(labelWithString: "")
    private let details = NSTextField(labelWithString: "")
    /// Behind a caption on the picture's foot, so it reads on any picture.
    private let foot = NSView()
    private let stars = PreviewRatingLabel()
    private let tags = TagDotsView()
    /// The tags' colors its dots show.
    var tagColorsShown: [FinderTagColor] { tags.colors }
    let takeOut = NSButton()
    /// In the room of a picture that can't be drawn: why nothing shows there.
    private let blank = NSView()
    private let blankIcon = NSImageView()
    let blankText = NSTextField(labelWithString: "Can\u{2019}t Show This File")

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
        setAccessibilityIdentifier("several.place")
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        ring.wantsLayer = true
        // Thin: it says where the keyboard is, not what commands act on, which is every item selected.
        ring.layer?.borderWidth = 2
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
        name.setAccessibilityIdentifier("several.caption")
        stars.setAccessibilityIdentifier("several.rating")
        takeOut.image = NSImage(
            systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Take Out of Selection")
        takeOut.symbolConfiguration = .init(pointSize: 16, weight: .regular).applying(
            .init(paletteColors: [.white, NSColor.black.withAlphaComponent(0.55)]))
        takeOut.isBordered = false
        takeOut.imagePosition = .imageOnly
        takeOut.setAccessibilityIdentifier("several.takeOut")
        takeOut.target = self
        takeOut.action = #selector(tookOut(_:))
        blank.wantsLayer = true
        blank.layer?.cornerRadius = 4
        blankIcon.image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
        blankIcon.symbolConfiguration = .init(pointSize: 22, weight: .regular)
        blankText.font = ThemeFonts.sans(DesignTokens.typeScale.callout, .medium)
        blankText.alignment = .center
        blankText.lineBreakMode = .byTruncatingTail
        blankText.setAccessibilityIdentifier("several.cannotShow")
        for view in [blank, blankIcon, blankText, ring, foot, name, details, stars, tags, takeOut] as [NSView] {
            addSubview(view)
        }
        lookChanged()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    /// Only the ✕ takes a click: the rest goes through to the picture.
    override func hitTest(_ point: NSPoint) -> NSView? {
        takesClick(at: convert(point, from: superview), inWindow: false) ? takeOut : nil
    }

    /// Where the ✕ is while it shows, in this view; nil while it doesn't.
    var takeOutFrame: NSRect? { takeOut.isHidden || isHiddenOrHasHiddenAncestor ? nil : takeOut.frame }
    /// The ✕ came, went or moved: the picture's pointer leaves it out (`ViewerImageView.pointerHole`).
    var onTakeOutPlaceChange: () -> Void = {}
    private var takeOutPlace: NSRect?

    /// Tells of the ✕'s place where it changed.
    private func takeOutPlaceMayHaveChanged() {
        let place = takeOutFrame
        guard place != takeOutPlace else { return }
        takeOutPlace = place
        onTakeOutPlaceChange()
    }

    /// Whether a click at `point` (in the window, or with `inWindow` false in this view) is the ✕'s, shown there.
    func takesClick(at point: NSPoint, inWindow: Bool = true) -> Bool {
        guard !takeOut.isHidden, !isHiddenOrHasHiddenAncestor else { return false }
        return takeOut.frame.contains(inWindow ? convert(point, from: nil) : point)
    }

    @objc private func tookOut(_ sender: Any?) { onTakeOut() }

    /// The pointer moved, or the picture did: whether it is over the picture now, as shown.
    func pointerMoved() {
        let over =
            !isHiddenOrHasHiddenAncestor
            && pointer().map { pointer in
                let point = convert(pointer, from: nil)
                return bounds.contains(point) && picture.contains(point)
            } ?? false
        isPointedAt = over
    }

    private func lookChanged() {
        let look = self.look
        ring.isHidden = !look.isLead
        ring.layer?.borderColor = look.accent.cgColor
        takeOut.isHidden = !look.isLead && !isPointedAt
        takeOutPlaceMayHaveChanged()
        // ⌫ takes out the lead only.
        takeOut.toolTip = look.isLead ? "Take Out of Selection (⌫)" : "Take Out of Selection"
        // Every place shows its tags: a tag key tags every item selected.
        tags.colors = look.tags
        stars.rating = look.rating
        stars.isHidden = look.rating == nil
        name.stringValue = look.name
        details.stringValue = look.details ?? ""
        let onFoot = look.captionPlace == .over
        // On the picture's foot the caption starts at the line's left, "★4" just before the name, as Previews has
        // it; below the picture it is centred.
        for label in [name, details] { label.alignment = onFoot ? .left : .center }
        let color: NSColor =
            onFoot || look.lightText ? NSColor.white.withAlphaComponent(0.96) : NSColor.labelColor
        name.textColor = color
        details.textColor = onFoot || look.lightText ? NSColor.white.withAlphaComponent(0.78) : .secondaryLabelColor
        name.isHidden = look.captions == .none
        details.isHidden = look.captions != .details || (look.details ?? "").isEmpty
        foot.isHidden = !onFoot || look.captions == .none
        for view in [blank, blankIcon, blankText] as [NSView] { view.isHidden = !look.cannotShow }
        blank.layer?.backgroundColor =
            (look.lightText ? NSColor.white.withAlphaComponent(0.08) : NSColor.quaternaryLabelColor).cgColor
        let quiet = look.lightText ? NSColor.white.withAlphaComponent(0.78) : NSColor.secondaryLabelColor
        blankText.textColor = quiet
        blankIcon.contentTintColor = quiet
        setAccessibilityLabel(look.name)
        setAccessibilitySelected(look.isLead)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let shown = picture
        guard shown.width > 0, shown.height > 0 else {
            for view in [blank, blankIcon, blankText, ring, foot, name, details, stars, tags, takeOut] as [NSView] {
                view.frame = .zero
            }
            return
        }
        ring.frame = shown.insetBy(dx: -3, dy: -3)
        if look.cannotShow {
            blank.frame = shown
            let text = NSSize(width: max(0, shown.width - 16), height: 17)
            let icon = NSSize(width: 28, height: 26)
            let top = shown.midY - (icon.height + 6 + text.height) / 2
            blankIcon.frame = NSRect(x: shown.midX - icon.width / 2, y: top, width: icon.width, height: icon.height)
            blankText.frame = NSRect(
                x: shown.midX - text.width / 2, y: top + icon.height + 6, width: text.width, height: text.height)
        }
        let inset: CGFloat = shown.width < 120 ? 4 : 8
        // The caption: below the picture, or on its foot.
        let lines: CGFloat = details.isHidden ? 1 : 2
        let captionHeight = lines * 17
        let footTop = shown.maxY - inset
        let starsOnLine = look.captions != .none && look.captionPlace == .over
        stars.onLine = starsOnLine
        stars.narrow = starsOnLine || shown.width < PreviewRatingLabel.narrowWidth
        let starsSize = stars.badgeSize
        if look.captions != .none {
            if look.captionPlace == .over {
                let height = captionHeight + 8
                foot.frame = NSRect(x: shown.minX, y: shown.maxY - height, width: shown.width, height: height)
                let line = NSRect(x: shown.minX + 6, y: shown.maxY - height + 4, width: shown.width - 12, height: 17)
                let lead = stars.isHidden ? 0 : starsSize.width + PreviewItem.markGap
                name.frame = NSRect(x: line.minX + lead, y: line.minY, width: max(0, line.width - lead), height: 17)
                details.frame = line.offsetBy(dx: 0, dy: 17)
                if !stars.isHidden {
                    stars.frame = NSRect(
                        x: line.minX, y: line.midY - starsSize.height / 2, width: starsSize.width,
                        height: starsSize.height)
                }
            } else {
                // Just under the picture, in the room kept below the pictures for it.
                let room = Self.captionHeight(look.captions, place: .under)
                let below = min(shown.maxY + 4, bounds.height - room)
                name.frame = NSRect(x: 0, y: below, width: bounds.width, height: 17)
                details.frame = NSRect(x: 0, y: below + 17, width: bounds.width, height: 16)
            }
        }
        if !stars.isHidden, !starsOnLine {
            stars.frame = NSRect(
                x: shown.minX + inset, y: footTop - starsSize.height, width: starsSize.width,
                height: starsSize.height)
        }
        let button: CGFloat = 22
        takeOut.frame = NSRect(
            x: shown.maxX - inset - button + 2, y: shown.minY + inset - 2, width: button, height: button)
        takeOutPlaceMayHaveChanged()
        let width = tags.colors.isEmpty ? 0 : tags.dotsWidth
        tags.frame = NSRect(
            x: takeOut.frame.minX - 6 - width, y: takeOut.frame.midY - TagDotsView.diameter / 2, width: width,
            height: TagDotsView.diameter)
    }
}
