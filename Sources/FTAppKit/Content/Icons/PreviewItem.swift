// An item of the Previews view: the picture in its place over its average color, its caption, its format and tags
import AppKit
import FTFileSystem
import FTFoundation
import UniformTypeIdentifiers

/// What the Previews view gives an item to draw, besides its entry: where its parts go in it, and what they show.
struct PreviewItemLook: Equatable {
    /// The picture's room and the caption, in the item's own coordinates (from its top left corner).
    var picture: NSRect
    /// The whole room the picture is placed in: Preview Grid's square, behind which its selection is drawn.
    var place: NSRect = .zero
    var captionFrame: NSRect?
    var captionPlace: PreviewCaptionPlace
    var captions: PreviewCaption
    /// The picture fills its room (Rows), or sits whole inside it (Grid, and a shape Rows can't lay out).
    var fills: Bool
    /// The details line, for captions that show it.
    var details: String?
    /// The format's badge, where the folder has more than one format.
    var badge: String?
    /// The picture's rating, as its XMP says; nil for none, and for anything not a picture.
    var rating: XMPRating?
    /// What is behind the item: over grey or black the caption is written light, over grey without dimming its
    /// details (`PictureBackground.lightTextAlpha`).
    var background: PictureBackground
}

/// The picture: a layer showing the preview, in its own shape, with rounded corners. It fades in over the
/// placeholder when it comes after the item was shown, unless motion is reduced; a sharper picture of the same file
/// takes its place without a fade, and lets one under way end.
final class PreviewPictureView: PassThroughView {
    private let imageLayer = CALayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.cornerRadius = PreviewItem.radius
        imageLayer.contentsGravity = .resizeAspectFill
        layer?.addSublayer(imageLayer)
        setAccessibilityIdentifier("previews.item.picture")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// The picture shown. The layer is given the image itself: given its bitmap, Core Animation prepared it on the main
    /// thread at each item's commit, which held a scroll up.
    private(set) var image: NSImage?

    /// How long the picture takes to fade in.
    static let fadeDuration: CFTimeInterval = 0.1
    /// Whether the picture comes without fading in: Reduce Motion, replaceable by a test.
    static var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// Shows `image`, fading it in or at once; `keepsFade` lets a fade under way go on, for another picture of the
    /// file that is fading in.
    func show(_ image: NSImage?, fills: Bool, fadesIn: Bool, keepsFade: Bool = false) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.image = image
        imageLayer.contents = image
        imageLayer.contentsGravity = fills ? .resizeAspectFill : .resizeAspect
        if !keepsFade || image == nil { imageLayer.removeAnimation(forKey: "fade") }
        CATransaction.commit()
        guard fadesIn, image != nil, !Self.reducesMotion() else { return }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        fade.duration = Self.fadeDuration
        imageLayer.add(fade, forKey: "fade")
        fades += 1
    }

    /// The picture fills its room or sits whole in it: nothing else changes, a fade under way included.
    func setFills(_ fills: Bool) {
        let gravity: CALayerContentsGravity = fills ? .resizeAspectFill : .resizeAspect
        guard imageLayer.contentsGravity != gravity else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.contentsGravity = gravity
        CATransaction.commit()
    }

    /// Whether the picture is fading in now, and how many times it began to, for a test.
    var isFadingIn: Bool { imageLayer.animation(forKey: "fade") != nil }
    private(set) var fades = 0

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.frame = bounds
        CATransaction.commit()
    }
}

/// A view that is only its layer's color, corners and border: the placeholder, the selection's ring, the dark fade
/// under a caption over the picture.
final class PreviewLayerView: PassThroughView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// A fade from clear at its top to dark at its foot, eased: it darkens slowly at first and most under the caption's
    /// lines, so white text stays clear over a bright picture without a hard edge above it.
    static func fade() -> PreviewLayerView {
        let view = PreviewLayerView()
        let gradient = CAGradientLayer()
        gradient.colors = [0, 0.3, 0.72].map { NSColor.black.withAlphaComponent($0).cgColor }
        gradient.locations = [0, 0.45, 1]
        // Which end is the foot is set as it is laid out (`PreviewItem.layoutParts`).
        view.layer = gradient
        view.wantsLayer = true
        return view
    }
}

/// The caption: the name on one line, the stem cut short with an ellipsis where it doesn't fit and the extension
/// always whole, what a search matched marked; and the details line under it, smaller. Drawn whole into its layer's
/// picture, as the other views' names are. The name's line keeps room for the marks the item draws beside the name:
/// the stars before it on a picture's foot, the sidecars' badge after it.
final class PreviewCaptionLabel: PictureLabel {
    var fileExtension = ""
    var details: String? {
        didSet { if details != oldValue { needsDisplay = true } }
    }
    var marks: [HighlightRange] = [] {
        didSet { if marks != oldValue { needsDisplay = true } }
    }
    var centred = false {
        didSet { if centred != oldValue { needsDisplay = true } }
    }
    var detailsColor: NSColor = .secondaryLabelColor {
        didSet { if detailsColor != oldValue { needsDisplay = true } }
    }
    /// The selection's pill behind the name, as the Icons view has it; nil while the item isn't selected.
    var pillColor: NSColor? {
        didSet { if pillColor != oldValue { needsDisplay = true } }
    }
    /// The room kept on the name's line before the name and after it, for the marks drawn there.
    var leadingRoom: CGFloat = 0 {
        didSet { if leadingRoom != oldValue { needsDisplay = true } }
    }
    var trailingRoom: CGFloat = 0 {
        didSet { if trailingRoom != oldValue { needsDisplay = true } }
    }
    /// How far the pill reaches past the name on each side, and its corners.
    static let pillPadding: CGFloat = 5
    static let pillRadius: CGFloat = 4

    /// How wide the name may be: a centred name, which a pill may go behind, leaves the pill's padding on each side,
    /// selected or not, so a name cut to fit never touches the pill's ends and isn't cut again as it's selected; and
    /// the room kept for the marks beside it.
    var nameRoom: CGFloat {
        max(0, bounds.width - (centred ? 2 * Self.pillPadding : 0) - leadingRoom - trailingRoom)
    }

    /// The name's width whole, whatever room there is.
    var nameWidth: CGFloat { SplitName.width(stringValue, extension: fileExtension, marks: marks, font: Self.nameFont) }

    /// Where the name is drawn on its line, in the label's own coordinates: centred with the room kept beside it, or
    /// after the room kept before it.
    var nameFrame: NSRect {
        let width = min(nameRoom, nameWidth)
        let lineHeight = CGFloat(PreviewPlaces.nameLineHeight)
        guard centred else { return NSRect(x: leadingRoom, y: 0, width: width, height: lineHeight) }
        let line = leadingRoom + width + trailingRoom
        return NSRect(
            x: ((bounds.width - line) / 2).rounded() + leadingRoom, y: 0, width: width, height: lineHeight)
    }

    /// The name and the room kept beside it: what the pill goes behind.
    var lineFrame: NSRect {
        let name = nameFrame
        return NSRect(
            x: name.minX - leadingRoom, y: name.minY, width: leadingRoom + name.width + trailingRoom,
            height: name.height)
    }

    static let nameFont = ThemeFonts.sans(12)
    static let detailsFont = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular)

    override func draw(_ dirtyRect: NSRect) {
        let color = textColor ?? .labelColor
        let font = Self.nameFont
        let lineHeight = CGFloat(PreviewPlaces.nameLineHeight)
        let name = nameFrame
        if let pillColor {
            pillColor.setFill()
            let pill = lineFrame.insetBy(dx: -Self.pillPadding, dy: 0).intersection(bounds)
            NSBezierPath(roundedRect: pill, xRadius: Self.pillRadius, yRadius: Self.pillRadius).fill()
        }
        let parts = DisplayName.split(stringValue, extension: fileExtension)
        MarkedName.drawSplitName(
            stem: parts.stem, suffix: parts.extensionSuffix, ranges: marks,
            in: name, of: self,
            lineHeight: font.ascender
                - font.descender, font: font, color: color, suffixColor: color, underlined: false)
        guard let details else { return }
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = centred ? .center : .left
        paragraph.lineBreakMode = .byTruncatingTail
        let detailsHeight = CGFloat(PreviewPlaces.detailLineHeight)
        let glyphs = Self.detailsFont.ascender - Self.detailsFont.descender
        (Self.fitted(details, width: bounds.width) as NSString).draw(
            with: NSRect(
                x: 0, y: lineHeight + (detailsHeight - glyphs) / 2, width: bounds.width, height: glyphs),
            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
            attributes: [.font: Self.detailsFont, .foregroundColor: detailsColor, .paragraphStyle: paragraph])
    }
}

extension PreviewCaptionLabel {
    /// Where its text is drawn, in its own coordinates: as wide as the longer of the name's line as it shows, with
    /// the marks beside the name, and the details, not the whole strip, so a click beside a short name is on nothing.
    var textBounds: NSRect {
        let line = lineFrame.width
        let detailsWidth =
            details.map {
                ceil(
                    (Self.fitted($0, width: bounds.width) as NSString).size(withAttributes: [.font: Self.detailsFont])
                        .width)
            } ?? 0
        let width = min(bounds.width, max(line, detailsWidth))
        return NSRect(
            x: centred ? ((bounds.width - width) / 2).rounded() : 0, y: 0, width: width, height: bounds.height)
    }

    /// The details line as it fits `width`: whole, or with its last facts left off ("1/125 s · f/10 · ISO 1600" becomes
    /// "1/125 s · f/10"), so no fact is cut short; only a first fact that doesn't fit alone is cut with an ellipsis.
    static func fitted(_ details: String, width: CGFloat) -> String {
        let separator = " · "
        var parts = details.components(separatedBy: separator)
        let attributes: [NSAttributedString.Key: Any] = [.font: detailsFont]
        while parts.count > 1,
            ceil((parts.joined(separator: separator) as NSString).size(withAttributes: attributes).width) > width
        {
            parts.removeLast()
        }
        return parts.joined(separator: separator)
    }
}

/// The format at the picture's top left: "RAW", "HEIC", in white on a dark rounded box; and the sidecars' "XMP", the
/// same on a picture, or smaller on a caption's line in the caption's colors.
final class PreviewBadgeLabel: PictureLabel {
    static let badgeFont = NSFont.monospacedSystemFont(ofSize: 9, weight: .semibold)
    static let padding = NSSize(width: 5, height: 3)
    /// On a caption's line, where it is no taller than the name.
    static let linePadding = NSSize(width: 4, height: 1)

    /// The box's and the text's colors on a caption's line; nil on a picture, white on dark.
    var lineColors: (fill: NSColor, text: NSColor)? {
        didSet {
            if lineColors?.fill != oldValue?.fill || lineColors?.text != oldValue?.text { needsDisplay = true }
        }
    }

    /// The size the badge takes for its text.
    var badgeSize: NSSize {
        let onLine = lineColors != nil
        let key = onLine ? "line:" + stringValue : stringValue
        if let known = Self.sizes[key] { return known }
        let text = (stringValue as NSString).size(withAttributes: [.font: Self.badgeFont])
        let padding = onLine ? Self.linePadding : Self.padding
        let size = NSSize(width: ceil(text.width) + padding.width * 2, height: ceil(text.height) + padding.height * 2)
        if Self.sizes.count < 64 { Self.sizes[key] = size }
        return size
    }
    /// The badges' sizes by their texts, measured once: a handful of formats, asked for at every layout of every item.
    private static var sizes: [String: NSSize] = [:]

    override func draw(_ dirtyRect: NSRect) {
        (lineColors?.fill ?? NSColor.black.withAlphaComponent(0.6)).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 4, yRadius: 4).fill()
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let font = Self.badgeFont
        (stringValue as NSString).draw(
            with: NSRect(
                x: 0, y: (bounds.height - (font.ascender - font.descender)) / 2, width: bounds.width,
                height: font.ascender - font.descender),
            options: [.usesLineFragmentOrigin],
            attributes: [.font: font, .foregroundColor: lineColors?.text ?? NSColor.white, .paragraphStyle: paragraph])
    }
}

/// A picture's rating at its bottom left, as Lightroom, Capture One or Bridge wrote it in its XMP: the stars it has,
/// white, in the format badge's dark box ("★★★★"), or "★4" where the picture is drawn too narrow for them beside the
/// sidecars' badge; a white ✕ on red for a picture rejected (the owner, 2026-12-03, look A of the ratings mock). On the
/// line of a caption on the picture's foot it is "★4" in white with no box, before the name (2026-12-04).
final class PreviewRatingLabel: PictureLabel {
    static let starsFont = NSFont.systemFont(ofSize: 10, weight: .bold)
    static let padding = NSSize(width: 5, height: 3)
    /// On a caption's line: no box, so no room beside the stars; a rejection's red box a little narrower.
    static let linePadding = NSSize(width: 0, height: 1)
    static let lineRejectedPadding = NSSize(width: 4, height: 1)
    /// Under this width the stars are counted ("★4"): a portrait at 96 points, everything at 64.
    static let narrowWidth: CGFloat = 100

    var rating: XMPRating? {
        didSet {
            guard rating != oldValue else { return }
            textNow()
            setAccessibilityLabel(rating?.spoken)
        }
    }
    /// The picture is drawn under `narrowWidth`.
    var narrow = false {
        didSet { if narrow != oldValue { textNow() } }
    }
    /// On a caption's line: the stars with no box behind them.
    var onLine = false {
        didSet {
            if onLine != oldValue { needsDisplay = true }
        }
    }

    private var padding: NSSize {
        guard onLine else { return Self.padding }
        return rating == .rejected ? Self.lineRejectedPadding : Self.linePadding
    }

    private func textNow() {
        stringValue = rating.map { narrow ? $0.short : $0.stars } ?? ""
    }

    private var attributes: [NSAttributedString.Key: Any] {
        [.font: Self.starsFont, .foregroundColor: NSColor.white, .kern: rating == .rejected ? 0 : 0.5]
    }

    /// The size the box takes for its stars.
    var badgeSize: NSSize {
        let key = onLine ? "line:" + stringValue : stringValue
        if let known = Self.sizes[key] { return known }
        let text = (stringValue as NSString).size(withAttributes: attributes)
        let padding = self.padding
        let size = NSSize(width: ceil(text.width) + padding.width * 2, height: ceil(text.height) + padding.height * 2)
        Self.sizes[key] = size
        return size
    }
    /// The badge's sizes by what it says, measured once: eleven texts in all (one to five stars, "★1" to "★5", ✕),
    /// asked for at every layout of every item, which measuring them each time made the cost of a scroll.
    private static var sizes: [String: NSSize] = [:]

    /// The pictures of the stars drawn, by what they say and the screen's scale: a handful in all (one to five stars,
    /// "★1" to "★5", ✕), drawn once and reused as items scroll in with other ratings, so a fast scroll draws no text.
    private struct Drawn: Hashable {
        var text: String
        var onLine: Bool
        var scale: CGFloat
        var size: NSSize

        func hash(into hasher: inout Hasher) {
            hasher.combine(text)
            hasher.combine(onLine)
            hasher.combine(scale)
            hasher.combine(size.width)
            hasher.combine(size.height)
        }
    }
    private static var drawn: [Drawn: CGImage] = [:]

    override func updateLayer() {
        guard let layer else { return }
        let scale = Self.scale(of: self)
        let key = Drawn(text: stringValue, onLine: onLine, scale: scale, size: bounds.size)
        let picture: CGImage?
        if let kept = Self.drawn[key] {
            picture = kept
        } else {
            picture = self.picture(scale: scale)
            // A few dozen at most: the texts are a handful, the scales one or two.
            if let picture, Self.drawn.count < 64 { Self.drawn[key] = picture }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.contentsScale = scale
        layer.contentsGravity = .resize
        layer.contents = picture
        CATransaction.commit()
    }

    override func draw(_ dirtyRect: NSRect) {
        let fill: NSColor? =
            rating == .rejected
            ? NSColor(srgbRed: 160 / 255, green: 20 / 255, blue: 20 / 255, alpha: 0.78)
            : onLine ? nil : NSColor.black.withAlphaComponent(0.6)
        if let fill {
            fill.setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 4, yRadius: 4).fill()
        }
        let font = Self.starsFont
        let size = (stringValue as NSString).size(withAttributes: attributes)
        (stringValue as NSString).draw(
            at: NSPoint(
                x: ((bounds.width - size.width) / 2).rounded(.down),
                y: (bounds.height - (font.ascender - font.descender)) / 2),
            withAttributes: attributes)
    }
}

/// What an item of the views that draw previews takes from its pane when the preview is to be asked for again.
@MainActor
protocol ThumbnailItem: AnyObject {
    func loadThumbnail(_ entry: DirectoryEntry, key: DiskPath, pane: IconViewController)
}

extension IconItem: ThumbnailItem {}

/// An item of the Previews view. Its place shows the picture's average color at once, kept from the last time its
/// preview was made, and the picture fades in over it when it comes late; a file with no preview shows its icon. The
/// selection never tints the picture (the owner, 2026-11-30: a tint put the picture in the wrong colors): in Preview
/// Grid it is the Icons view's backdrop behind the whole square place, in Preview Rows a ring in the accent on the edge
/// of the picture with a thin gap of the background inside it, each picture having its own shape there; a caption below
/// is on the Icons view's pill. The caption goes below what is drawn, in its middle, or on top of a
/// picture's foot, as the pane says: a folder, a document or an icon keeps its caption below. The format, the tags and
/// the clipboard's badge sit on the top corners of what is drawn.
final class PreviewItem: NSCollectionViewItem, GridItemView, GridItemDragging, QuickLookPictureItem, ThumbnailItem {
    static let identifier = NSUserInterfaceItemIdentifier("previews.item")
    /// The pictures' corners.
    static let radius: CGFloat = 4
    /// The selection's ring, and the gap between it and what it is around, in the background's color as Photos has it.
    static let ringWidth: CGFloat = 3
    static let ringGap: CGFloat = 2
    /// How far Preview Grid's selected backdrop reaches past the place on each side: half the gap between places.
    static let backdropPadding: CGFloat = 3

    let root = IconItemRootView()
    /// The average color, or a faint fill while none is known.
    let placeholder = PreviewLayerView()
    let picture = PreviewPictureView()
    let iconView = IconPictureView()
    let fade = PreviewLayerView.fade()
    let caption = PreviewCaptionLabel()
    let badge = PreviewBadgeLabel()
    /// The sidecars folded into the picture, at its bottom right: "XMP", drawn as the format is.
    let sidecarMark = PreviewBadgeLabel()
    let ratingMark = PreviewRatingLabel()
    let tagDots = TagDotsView()
    /// The dots' backdrop, so they read over any picture.
    let tagBackdrop = PreviewLayerView()
    let ring = PreviewLayerView()
    /// The gap between the ring and what it is around, in the background's color.
    /// The gap inside Preview Rows' ring, and Preview Grid's backdrop behind the place: made the first time the
    /// item is selected, as most items never are and every view costs as a folder scrolls.
    private var selectionParts: (gap: PreviewLayerView, backdrop: PreviewLayerView)?
    var ringGapView: PreviewLayerView? { selectionParts?.gap }
    var selectedBackdrop: PreviewLayerView? { selectionParts?.backdrop }

    /// Preview Grid's selection behind a picture, as it reads over what is behind the pictures: on the window's own
    /// background the Icons view's, the text's color faint (dark in the light theme, light in the dark one); over
    /// neutral grey and black, which are the same in both themes, a light veil, as the text's dark tint would all but
    /// vanish into them.
    static func backdropColor(theme: Theme, background: PictureBackground, alpha: Double) -> NSColor {
        switch background {
        case .window: NSColor(theme.palette.textPrimary.withAlpha(alpha))
        case .neutralGrey: NSColor.white.withAlphaComponent(0.24)
        case .black: NSColor.white.withAlphaComponent(0.2)
        }
    }
    /// The pill's colors behind a caption below the picture while the item is selected.
    private var captionSelection: GridSelectionColors?
    let clipboardBadge = ClipboardBadgeView()
    /// Marks the selected item, and the one a drag would drop into, for automation.
    let selectedMarker = GridMarkerView(id: "previews.item.selected")
    let dropMarker = GridMarkerView(id: "previews.item.dropTarget")
    /// The whole name, for what reads the item's text field (a scenario's `select` step).
    private let nameField = NSTextField(labelWithString: "")

    private(set) var key: DiskPath?
    var path: String? { key?.string }
    private weak var pane: PreviewsViewController?
    private var look: PreviewItemLook?
    private var iconRequest: LoadHandle?
    private var thumbnailRequest: LoadHandle?
    /// The file whose picture is drawn, and whose icon.
    private var picturePath: DiskPath?
    private var iconPath: DiskPath?
    /// Shows the icon of a file that isn't a picture once its preview has been waited for long enough.
    private var iconWait: DispatchWorkItem?
    private var pictureSize = NSSize.zero
    /// Whether the picture drawn is opaque (a photo, a movie's frame), which a caption may go on top of; a page or a
    /// cut-out has its caption below.
    private var pictureIsOpaque = false
    /// Whether the file is a picture or a movie, whose caption may go on top while its preview is still to come.
    private var showsPictureKind = false
    /// The caption's colors below what is drawn, from the theme and the background.
    private var belowColors: (name: NSColor, details: NSColor) = (.labelColor, .secondaryLabelColor)
    /// When the place began to wait for its picture, by `ProcessInfo.systemUptime`: one that comes soon after shows
    /// without a fade.
    private var waitingSince: TimeInterval?

    override func loadView() {
        root.setAccessibilityIdentifier("previews.item")
        root.setAccessibilityRole(.cell)
        caption.setAccessibilityIdentifier("previews.item.caption")
        badge.setAccessibilityIdentifier("previews.item.format")
        sidecarMark.setAccessibilityIdentifier("previews.item.sidecars")
        ratingMark.setAccessibilityIdentifier("previews.item.rating")
        tagDots.setAccessibilityIdentifier("previews.item.tags")
        clipboardBadge.setAccessibilityIdentifier("previews.item.badge")
        placeholder.layer?.cornerRadius = Self.radius
        ring.layer?.cornerRadius = Self.radius
        ring.layer?.borderWidth = Self.ringWidth
        tagBackdrop.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.35).cgColor
        selectedMarker.source = caption
        dropMarker.source = caption
        // What comes as a folder scrolls (the picture, the caption, the tags) is in every item, hidden while there is
        // none; what shows only when someone acts (the ring, the markers, the clipboard's badge) only while it shows.
        for part in [placeholder, picture, iconView, fade, caption, badge, ratingMark, sidecarMark, tagBackdrop]
            as [NSView]
        {
            root.addSubview(part)
        }
        tagBackdrop.addSubview(tagDots)
        fade.isHidden = true
        badge.isHidden = true
        sidecarMark.isHidden = true
        ratingMark.isHidden = true
        tagBackdrop.isHidden = true
        iconView.isHidden = true
        ring.isHidden = true
        clipboardBadge.isHidden = true
        view = root
        textField = nameField
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        iconRequest?.cancel()
        iconRequest = nil
        thumbnailRequest?.cancel()
        thumbnailRequest = nil
        iconWait?.cancel()
        iconWait = nil
        key = nil
    }

    // MARK: Showing an entry

    func configure(entry: DirectoryEntry, key: DiskPath, pane: PreviewsViewController) {
        guard let host = pane.host else { return }
        let changed = self.key != key
        self.key = key
        self.pane = pane
        nameField.stringValue = entry.name
        root.setAccessibilityLabel(entry.name)
        root.toolTip = pane.toolTip(for: entry)
        caption.stringValue = entry.name
        caption.fileExtension = entry.fileExtension
        showsPictureKind = !entry.isDirectoryLike && Self.isPictureOrMovie(extension: entry.fileExtension)
        if changed || iconView.image == nil {
            iconRequest?.cancel()
            iconRequest = GridIcons.show(entry, in: iconView, host: host) { [weak self] in self?.key == key }
        }
        look = pane.itemLook(for: entry, key: key)
        loadThumbnail(entry, key: key, pane: pane)
        applyLook(pane: pane, entry: entry, key: key)
    }

    /// The pane's layout, captions or background changed: the parts are placed and drawn again, the picture kept as
    /// it is but for whether it fills its room.
    func relook(pane: PreviewsViewController, entry: DirectoryEntry, key: DiskPath) {
        look = pane.itemLook(for: entry, key: key)
        if picturePath == key { picture.setFills(look?.fills ?? true) }
        applyLook(pane: pane, entry: entry, key: key)
    }

    /// Asks for the file's preview. A preview the store has is shown at once; until one comes the place shows the
    /// picture's average color where it is known, and a file that isn't a picture shows its icon after the pane's
    /// `iconWait`.
    func loadThumbnail(_ entry: DirectoryEntry, key: DiskPath, pane: IconViewController) {
        guard let pane = pane as? PreviewsViewController else { return }
        // The request before goes once the new one is made: for the same file, the load under way answers both.
        let before = thumbnailRequest
        defer { before?.cancel() }
        thumbnailRequest = nil
        guard pane.showsPreview(of: entry) else {
            showIcon()
            return
        }
        let store = pane.thumbnailStore
        // A RAW a sidecar may turn waits for its facts, which say the turn: its place shows its color meanwhile.
        if pane.previewWaitsForTurn(entry, key: key) {
            if picturePath != key {
                waitForPicture(of: key, color: store.averageColor(forPath: entry.path), showsIconAfter: nil)
            }
            return
        }
        // The size first: working it out may let go of the previews kept (a screen of another colour space), and what
        // is kept is looked at after, so the picture drawn of the file stays until the new one comes.
        let size = pane.thumbnailPixelSize
        let unknown = !store.isKept(path: entry.path)
        let keepsPicture = unknown && picturePath == key
        let keepsIcon = unknown && iconPath == key
        let isPicture = PreviewFacts.kind(ofExtension: entry.fileExtension) == .picture
        let color = store.averageColor(forPath: entry.path)
        // Taken now: the answer is kept by the item's request, and the pane holds the item.
        let iconWait = isPicture ? nil : pane.iconWait
        let atOnce = Flag(true)
        thumbnailRequest = store.load(
            path: entry.path, kind: entry.iconEntry.kind, size: size, listing: pane.listing
        ) { [weak self] picture in
            guard let self, self.key == key else { return }
            if let picture {
                self.showPicture(picture, of: key, fadesIn: !atOnce.value)
            } else if atOnce.value, unknown {
                // Still to come: what this item drew of the same file stays; otherwise the place shows its color.
                guard !keepsPicture, !keepsIcon else { return }
                self.waitForPicture(of: key, color: color, showsIconAfter: iconWait)
            } else {
                self.showIcon()
            }
        }
        atOnce.value = false
    }

    /// How long a place waits for its picture before the picture fades in when it comes: one that comes sooner, as
    /// those read ahead of the scroll do, shows at once, so a scroll shows pictures and not a sweep of colors.
    static var fadeAfter: TimeInterval = 0.15

    /// Shows the file's picture, fading it in when it comes late to a place shown without one of this file: another
    /// answer for the file it shows (its folder read again, a sharper size, another screen) takes its place at once.
    private func showPicture(_ shown: ThumbnailPicture, of path: DiskPath, fadesIn: Bool) {
        iconWait?.cancel()
        iconWait = nil
        let sameFile = picturePath == path
        let late = waitingSince.map { ProcessInfo.processInfo.systemUptime - $0 >= Self.fadeAfter } ?? false
        waitingSince = nil
        picturePath = path
        iconPath = nil
        pictureSize = shown.image.size
        pictureIsOpaque = shown.isOpaque
        picture.show(
            shown.image, fills: look?.fills ?? true, fadesIn: fadesIn && late && !sameFile, keepsFade: sameFile)
        picture.isHidden = false
        iconView.isHidden = true
        placeholder.layer?.backgroundColor = shown.averageColor.map { Self.color($0).cgColor } ?? nil
        // Opaque pictures sit on their color; a page or a cut-out has none behind it.
        placeholder.isHidden = !shown.isOpaque
        if let pane, let key = self.key { pane.pictureShapeKnown(of: key, size: shown.image.size) }
        layoutParts()
    }

    private func showIcon() {
        iconWait?.cancel()
        iconWait = nil
        picturePath = nil
        iconPath = key
        pictureIsOpaque = false
        picture.show(nil, fills: true, fadesIn: false)
        picture.isHidden = true
        placeholder.isHidden = true
        iconView.isHidden = false
        layoutParts()
    }

    /// The place shows `color` (a faint fill without one) until the picture comes; after `showsIconAfter`, if it
    /// hasn't, the icon.
    private func waitForPicture(of path: DiskPath, color: PictureColor?, showsIconAfter delay: TimeInterval?) {
        picturePath = nil
        iconPath = nil
        pictureIsOpaque = false
        waitingSince = ProcessInfo.processInfo.systemUptime
        picture.show(nil, fills: true, fadesIn: false)
        picture.isHidden = true
        iconView.isHidden = true
        placeholder.isHidden = false
        placeholder.layer?.backgroundColor = (color.map(Self.color) ?? Self.emptyPlace).cgColor
        layoutParts()
        iconWait?.cancel()
        iconWait = nil
        guard let delay else { return }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.iconWait = nil
                guard self.key == path, self.picturePath == nil else { return }
                self.showIcon()
            }
        }
        iconWait = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// Whether files of the extension are pictures or movies, whose previews are what they show: found once for each.
    private static func isPictureOrMovie(extension fileExtension: String) -> Bool {
        if let known = picturesOrMovies[fileExtension] { return known }
        let type = UTType(filenameExtension: fileExtension.lowercased())
        let found = type.map { $0.conforms(to: .image) || $0.conforms(to: .audiovisualContent) } ?? false
        picturesOrMovies[fileExtension] = found
        return found
    }

    private static var picturesOrMovies: [String: Bool] = [:]

    /// A place whose picture's color isn't known yet.
    static let emptyPlace = NSColor.gray.withAlphaComponent(0.12)

    static func color(_ color: PictureColor) -> NSColor {
        NSColor(
            srgbRed: CGFloat(color.red) / 255, green: CGFloat(color.green) / 255, blue: CGFloat(color.blue) / 255,
            alpha: 1)
    }

    /// Whether the item waits for its picture with its place's color showing, for a test.
    var isWaitingForPicture: Bool { picturePath == nil && iconPath == nil && !placeholder.isHidden }

    /// The color the place shows under the picture, for a test.
    var placeholderColor: NSColor? { placeholder.layer?.backgroundColor.flatMap(NSColor.init(cgColor:)) }

    /// Draws the selection, the caption's colors, the tags, the format and the clipboard's badge.
    func applyLook(pane: IconViewController, entry: DirectoryEntry, key: DiskPath) {
        guard let pane = pane as? PreviewsViewController, let host = pane.host, let look else { return }
        let theme = host.theme
        let renaming = pane.renamingPath == key
        let selected = pane.isSelected(key) || renaming
        // Preview Grid: the Icons view's backdrop behind the whole place. Preview Rows: the accent where the pane has
        // the keyboard in the window in front, grey otherwise, a ring that reads on any picture. Neither over it.
        let grid = pane.metrics.layout == .grid
        let focused = pane.paneFocused && !renaming && pane.windowActive
        let color = focused ? NSColor(theme.accent.solid) : NSColor.systemGray
        ring.layer?.borderColor = color.cgColor
        ring.isHidden = !selected || grid
        ring.keep(in: root)
        if selected, selectionParts == nil {
            let gap = PreviewLayerView()
            gap.layer?.cornerRadius = max(0, Self.radius - Self.ringWidth)
            gap.layer?.borderWidth = Self.ringGap
            let backdrop = PreviewLayerView()
            backdrop.layer?.cornerRadius = CGFloat(pane.style.tileRadius)
            selectionParts = (gap, backdrop)
        }
        if let (gap, backdrop) = selectionParts {
            gap.layer?.borderColor = (pane.backgroundColor ?? NSColor(theme.palette.bgBase)).cgColor
            gap.isHidden = !selected || grid
            gap.keep(in: root)
            backdrop.layer?.backgroundColor =
                Self.backdropColor(theme: theme, background: pane.background, alpha: pane.style.selectedTileAlpha)
                .cgColor
            backdrop.isHidden = !selected || !grid
            if backdrop.isHidden {
                backdrop.removeFromSuperview()
            } else if backdrop.superview !== root {
                root.addSubview(backdrop, positioned: .below, relativeTo: placeholder)
            }
        }
        captionSelection =
            selected && !renaming
            ? GridSelectionColors.make(
                theme: theme, selected: true, paneFocused: pane.paneFocused, windowActive: pane.windowActive) : nil
        selectedMarker.isHidden = !selected
        selectedMarker.keep(in: root)
        belowColors =
            look.background.wantsLightText
            ? (look.background.lightText(alpha: 0.96), look.background.lightText(alpha: 0.78))
            : (NSColor(theme.palette.textPrimary), NSColor(theme.palette.textSecondary))
        caption.details = look.captions == .details ? look.details ?? "" : nil
        caption.marks = NameHighlight.mapToLabel(name: entry.name, label: entry.name, marks: host.nameMarks(entry.name))
        captionOff = look.captionFrame == nil || renaming
        caption.isHidden = captionOff || captionCrowded
        badge.stringValue = look.badge ?? ""
        showsBadge = look.badge != nil
        showRating(look.rating, entry: entry)
        let sidecars = host.sidecarMark(for: key)
        sidecarMark.stringValue = sidecars ?? ""
        showsSidecars = sidecars != nil
        sidecarMark.toolTip = sidecars.map {
            "Sidecar: \($0). It goes with the picture when it is copied, moved or renamed"
        }
        let tags = host.tagColors(for: entry)
        tagDots.colors = tags
        tagDots.toolTip = ListCellText.tags(host.tags(for: entry)).tooltip
        tagBackdrop.isHidden = tags.isEmpty
        if let mark = host.clipboardMark(for: entry.path) {
            clipboardBadge.mark = mark
            clipboardBadge.theme = theme
            clipboardBadge.style = pane.style
            clipboardBadge.isHidden = false
        } else {
            clipboardBadge.isHidden = true
        }
        clipboardBadge.keep(in: root)
        // Cut items look taken out already; hidden ones are dimmed, as in the other views.
        let cut = host.clipboardMark(for: entry.path) == .cut
        let dimmed =
            cut ? CGFloat(ClipboardLayout.Mark.cutIconAlpha) : entry.isHidden ? CGFloat(HiddenItemLook.iconAlpha) : 1
        for part in [picture, placeholder, iconView] as [NSView] { part.alphaValue = dimmed }
        caption.alphaValue = cut ? CGFloat(ClipboardLayout.Mark.cutLabelAlpha) : 1
        let dropState = host.dropState(for: entry.path)
        root.radius = Self.radius + 2
        root.theme = theme
        root.drop = dropState
        dropMarker.isHidden = dropState == nil || dropState == .invalid
        dropMarker.keep(in: root)
        DropHighlight.setWiggle(picture, on: dropState == .springing)
        layoutParts()
    }

    /// The stars, or the ✕ of a picture rejected. Stars that come after the item was shown, as a header read late,
    /// fade in over a tenth of a second (none when motion is reduced); the picture, its place and its caption are
    /// never touched for them.
    private func showRating(_ rating: XMPRating?, entry: DirectoryEntry) {
        let appears = ratingMark.isHidden && rating != nil
        let sameFile = ratingFor == entry.path
        ratingMark.rating = rating
        ratingMark.isHidden = rating == nil
        ratingFor = entry.path
        guard appears, sameFile, root.window != nil, !PreviewPictureView.reducesMotion(),
            let layer = ratingMark.layer
        else { return }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        fade.duration = 0.1
        layer.add(fade, forKey: "ratingFade")
    }

    /// Whether the format's badge and the sidecars' are shown, room allowing: the smallest pictures can't carry them
    /// beside the stars (`layoutParts`).
    private var showsBadge = false
    private var showsSidecars = false

    /// The file whose rating the item shows: a rating that comes for it fades in, one shown with a file the item now
    /// shows (as it is reused in a scroll) doesn't.
    private var ratingFor: String?

    // MARK: Layout

    /// Whether the caption goes on top of the picture's foot: asked for, and over a picture (a photo, a movie's frame),
    /// not over a folder, a document's page or an icon, whose light shapes the dark fade spoils.
    /// No caption: none chosen, or the name being edited.
    private var captionOff = false
    /// A caption on top of a picture too narrow to carry it, left off as Photos leaves it off small pictures.
    private var captionCrowded = false
    /// What is drawn, the picture or the icon, in the item's view: what takes a click.
    private(set) var drawnFrame = NSRect.zero

    /// Whether a caption on top fits a picture drawn `width` wide: its name's start and its details' first fact.
    static func carriesCaptionOnTop(width: CGFloat) -> Bool { width >= onTopLeastWidth }
    static let onTopLeastWidth: CGFloat = 64
    /// The room between the name and a mark beside it on its line.
    static let markGap: CGFloat = 4
    /// How narrow a name gets before the sidecars' badge beside it gives way.
    static let leastNameWidth: CGFloat = 40

    /// The sidecars' badge on a caption's line, in the caption's colors: white on the fade, the pill's text color on
    /// a selected name, the details' color below; its box the text's color, faint.
    private func lineColors(onTop: Bool, pill: GridSelectionColors?) -> (fill: NSColor, text: NSColor) {
        if onTop { return (NSColor.white.withAlphaComponent(0.24), .white) }
        if let pill {
            let text = NSColor(pill.text)
            return (text.withAlphaComponent(0.25), text)
        }
        return (belowColors.name.withAlphaComponent(0.1), belowColors.details)
    }

    private var captionOnTop: Bool {
        guard let look, look.captionPlace == .over, look.captionFrame != nil, iconView.isHidden else { return false }
        return picturePath != nil ? pictureIsOpaque : showsPictureKind
    }

    private func layoutParts() {
        guard let look else { return }
        let scale = PictureLabel.scale(of: root)
        root.placedScale = scale
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let room = look.picture
        let onTop = captionOnTop
        let captionHeight = look.captionFrame?.height ?? 0
        let gap = CGFloat(PreviewPlaces.captionGap)
        // A caption that would be on top of what isn't a picture goes below it, inside the place.
        let belowInside = look.captionPlace == .over && look.captionFrame != nil && !onTop
        var pictureRoom = room
        if belowInside { pictureRoom.size.height = max(0, room.height - gap - captionHeight) }
        // A picture whose shape is known sits whole in its room unless it fills it.
        var shown = pictureRoom
        // It stands on its room's foot, as the places put pictures, so the captions of a row are on one line.
        if picturePath != nil, pictureSize.width > 0, pictureSize.height > 0, !look.fills || belowInside {
            let fitted = PreviewPlaces.fitted(
                aspect: Double(pictureSize.width / pictureSize.height), in: GridRect(pictureRoom), onFoot: true)
            shown = NSRect(fitted)
        }
        picture.frame = shown
        placeholder.frame = shown
        // An icon is two thirds of its room's shorter side, standing on the room's foot in its middle, as Finder sets
        // icons on a line: its caption is on the line of its row's.
        var icon: NSRect
        if look.captionFrame != nil, !onTop {
            let side = min(room.width, room.height) * 2 / 3
            let fit = min(side, pictureRoom.height)
            icon = NSRect(
                x: (room.midX - fit / 2).rounded(), y: (pictureRoom.maxY - fit).rounded(), width: fit, height: fit)
        } else {
            let side = min(room.width, room.height) * 2 / 3
            icon = NSRect(x: room.midX - side / 2, y: room.midY - side / 2, width: side, height: side)
        }
        iconView.frame = icon
        // What is drawn: the selection, the format, the tags and the clipboard's badge go on it.
        let drawn = iconView.isHidden ? shown : icon
        drawnFrame = drawn
        // The ring on the edge of what is drawn, and the gap inside it, so neither reaches past the place; Preview
        // Grid's backdrop behind the whole square room, a little past it.
        ring.frame = drawn
        selectionParts?.gap.frame = drawn.insetBy(dx: Self.ringWidth, dy: Self.ringWidth)
        selectionParts?.backdrop.frame = look.place.insetBy(dx: -Self.backdropPadding, dy: -Self.backdropPadding)
        let inset: CGFloat = drawn.width < 80 ? 3 : 5
        if showsBadge {
            let size = badge.badgeSize
            badge.frame = PictureLabel.onWholePixels(
                NSRect(x: drawn.minX + inset, y: drawn.minY + inset, width: size.width, height: size.height),
                scale: scale)
        }
        var right = drawn.maxX - inset
        if !clipboardBadge.isHidden {
            let size = CGFloat(DesignTokens.iconGrid.clipboardBadgeSize)
            clipboardBadge.frame = NSRect(x: right - size, y: drawn.minY + inset, width: size, height: size)
            right -= size + 4
        }
        if !tagBackdrop.isHidden {
            let padding: CGFloat = 3
            let width = tagDots.dotsWidth + padding * 2
            let height = TagDotsView.diameter + padding * 2
            tagBackdrop.frame = NSRect(x: right - width, y: drawn.minY + inset, width: width, height: height)
            tagBackdrop.layer?.cornerRadius = height / 2
            tagDots.frame = NSRect(x: padding, y: padding, width: tagDots.dotsWidth, height: TagDotsView.diameter)
        }
        captionCrowded = onTop && !Self.carriesCaptionOnTop(width: shown.width)
        caption.isHidden = captionOff || captionCrowded
        fade.isHidden = !onTop || captionCrowded
        // Light on the fade; below, as the background wants.
        let onFade = (NSColor.white, NSColor.white.withAlphaComponent(0.85))
        let colors = onTop ? onFade : belowColors
        // Below, a selected item's name is on the Icons view's pill, in its text color.
        let pill = onTop ? nil : captionSelection
        caption.pillColor = pill?.background.map { NSColor($0) }
        caption.textColor = pill.map { NSColor($0.text) } ?? colors.0
        caption.detailsColor = colors.1
        caption.centred = !onTop
        if var frame = look.captionFrame {
            if onTop {
                // On top of the picture's foot, on a fade that reaches up from it over the caption's lines and a little
                // above them.
                let inset = CGFloat(PreviewPlaces.overInset)
                frame = NSRect(
                    x: shown.minX + inset, y: shown.maxY - inset - frame.height,
                    width: max(0, shown.width - inset * 2), height: frame.height)
                let height = min(shown.height, shown.maxY - frame.minY + CGFloat(PreviewPlaces.overFadeRise))
                fade.frame = NSRect(x: shown.minX, y: shown.maxY - height, width: shown.width, height: height)
                fade.layer?.cornerRadius = Self.radius
                // Clear at its top and dark at its foot, with the picture's corners at its foot, whichever way up the
                // layer draws.
                if let gradient = fade.layer as? CAGradientLayer {
                    let flipped = gradient.contentsAreFlipped()
                    gradient.startPoint = CGPoint(x: 0.5, y: flipped ? 0 : 1)
                    gradient.endPoint = CGPoint(x: 0.5, y: flipped ? 1 : 0)
                    gradient.maskedCorners =
                        flipped
                        ? [.layerMinXMaxYCorner, .layerMaxXMaxYCorner] : [.layerMinXMinYCorner, .layerMaxXMinYCorner]
                }
            } else {
                // Under the room, on the line of its row's captions, as wide as the place, the name in its middle: in
                // Grid a portrait picture is narrower than its square, and its caption still has the square's width.
                frame = NSRect(
                    x: look.place.minX, y: pictureRoom.maxY + gap, width: look.place.width, height: frame.height)
            }
            caption.frame = PictureLabel.onWholePixels(frame, scale: scale)
        }
        // Where there is a caption, its name's line carries the marks (the owner, 2026-12-04, look B and F of the
        // badges mock): under the picture the sidecars' badge after the name, the stars kept at the picture's bottom
        // left; on its foot "★4" before the name and the sidecars' badge at the line's right end. Without one, the
        // stars at the bottom left and the sidecars' badge at the bottom right of what is drawn.
        let onLine = look.captionFrame != nil && !captionCrowded
        let starsOnLine = onLine && onTop
        ratingMark.onLine = starsOnLine
        ratingMark.narrow = starsOnLine || drawn.width < PreviewRatingLabel.narrowWidth
        // The rename field covers the line, and the marks on it.
        ratingMark.isHidden = ratingMark.rating == nil || (starsOnLine && captionOff)
        sidecarMark.lineColors = onLine ? lineColors(onTop: onTop, pill: pill) : nil
        var sidecarsOnLine = onLine && showsSidecars && !captionOff
        caption.leadingRoom = starsOnLine && !ratingMark.isHidden ? ratingMark.badgeSize.width + Self.markGap : 0
        caption.trailingRoom = sidecarsOnLine ? sidecarMark.badgeSize.width + Self.markGap : 0
        // The sidecars' badge gives way before the name is down to a few letters.
        if sidecarsOnLine, caption.nameRoom < min(caption.nameWidth, Self.leastNameWidth) {
            sidecarsOnLine = false
            caption.trailingRoom = 0
        }
        let line = caption.lineFrame.offsetBy(dx: caption.frame.minX, dy: caption.frame.minY)
        let footBottom = drawn.maxY - inset
        if !ratingMark.isHidden {
            let size = ratingMark.badgeSize
            let frame =
                starsOnLine
                ? NSRect(x: line.minX, y: line.midY - size.height / 2, width: size.width, height: size.height)
                : NSRect(x: drawn.minX + inset, y: footBottom - size.height, width: size.width, height: size.height)
            ratingMark.frame = PictureLabel.onWholePixels(frame, scale: scale)
        }
        if sidecarsOnLine {
            // After the name below the picture; at the line's right end on its foot.
            let size = sidecarMark.badgeSize
            let right = onTop ? caption.frame.maxX : line.maxX
            sidecarMark.frame = PictureLabel.onWholePixels(
                NSRect(x: right - size.width, y: line.midY - size.height / 2, width: size.width, height: size.height),
                scale: scale)
        } else if showsSidecars, !onLine {
            let size = sidecarMark.badgeSize
            sidecarMark.frame = PictureLabel.onWholePixels(
                NSRect(
                    x: drawn.maxX - inset - size.width, y: footBottom - size.height, width: size.width,
                    height: size.height),
                scale: scale)
        }
        // The smallest pictures can't carry every badge: the stars stay, what they cull by; the format's badge goes
        // where it would meet them above, and the sidecars' where it would meet them beside, until there is room.
        let stars = ratingMark.isHidden || starsOnLine ? nil : ratingMark.frame
        let between: CGFloat = 2
        badge.isHidden = !showsBadge || stars.map { badge.frame.maxY + between > $0.minY } ?? false
        sidecarMark.isHidden =
            !showsSidecars
            || (onLine ? !sidecarsOnLine : stars.map { $0.maxX + between > sidecarMark.frame.minX } ?? false)
        selectedMarker.frame = drawn
        dropMarker.frame = root.bounds
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        if let pane, let key, let index = pane.indexByPath[key] {
            let entry = pane.entries[index]
            let next = pane.itemLook(for: entry, key: key)
            if next != look { look = next }
        }
        layoutParts()
    }

    /// The picture's shape as drawn, in its pixels; nil while the item shows an icon or waits.
    var pictureShape: NSSize? { picturePath != nil && pictureSize.width > 0 ? pictureSize : nil }

    /// Where the caption is in the item, for the rename field over it.
    var captionFrame: NSRect? { look?.captionFrame }
    /// Where the picture is in the item.
    var pictureFrame: NSRect { picture.frame }

    // MARK: Clipboard and drags

    func flashClipboardMark(in pane: ItemGridPane) {
        guard let path, let host = pane.host, host.clipboardMarks?.flashes(path) == true else { return }
        ClipboardFlash.flash(
            root, color: ClipboardMarkGlyph.color(theme: host.theme, onSelection: false), radius: Self.radius + 2)
    }

    func dragPlacement(in view: NSView, visible: NSRect) -> FileDragPlacement {
        let shown = picture.isHidden ? iconView : picture
        let icon = shown.convert(shown.bounds, to: view)
        return FileDragPlacement(
            iconRect: icon, nameRect: caption.isHidden ? .zero : caption.convert(caption.bounds, to: view),
            nameFontSize: Double(PreviewCaptionLabel.nameFont.pointSize), nameCentered: caption.centred,
            thumbnail: !picture.isHidden && picture.image != nil,
            inSight: FileDragImages.isInSight(icon, within: [visible]))
    }

    // MARK: Quick Look

    var quickLookPicture: (view: NSView, image: NSImage?) {
        if !picture.isHidden, let image = picture.image { return (picture, image) }
        return (iconView, iconView.isHidden ? nil : iconView.image)
    }

    // MARK: GridItemView

    /// A press is on the item on its picture's room, or on its caption under it.
    /// The parts that take a click, in the item's view: what is drawn (the picture, or the icon, a few points around
    /// it so a small one is easy to hit) and the caption's text under it, as Finder's icons take clicks; the room
    /// around them is the view's empty space.
    var clickAreas: [NSRect] {
        guard look != nil else { return [] }
        var areas = [drawnFrame.insetBy(dx: -Self.clickSlack, dy: -Self.clickSlack)]
        if !caption.isHidden, !captionOnTop {
            let text = caption.textBounds
            areas.append(caption.convert(text, to: view))
        }
        return areas
    }

    /// How far around what is drawn a click still takes it.
    static let clickSlack: CGFloat = 4

    func takesClick(at point: NSPoint) -> Bool {
        clickAreas.contains { $0.contains(point) }
    }

    var measuredSize: DragSelectionSize? {
        DragSelectionSize(width: Double(caption.frame.width), height: Double(caption.frame.height))
    }
}

extension GridRect {
    init(_ rect: NSRect) {
        self.init(x: Double(rect.minX), y: Double(rect.minY), width: Double(rect.width), height: Double(rect.height))
    }
}

extension NSRect {
    init(_ rect: GridRect) {
        self.init(x: rect.x, y: rect.y, width: rect.width, height: rect.height)
    }
}

/// Whether a store's answer came while it was asked.
@MainActor
private final class Flag {
    var value: Bool
    init(_ value: Bool) { self.value = value }
}
