// An item of the Previews view: the picture in its place over its average color, its caption, its format and tags
import AppKit
import FTFileSystem
import FTFoundation

/// What the Previews view gives an item to draw, besides its entry: where its parts go in it, and what they show.
struct PreviewItemLook: Equatable {
    /// The picture's room and the caption, in the item's own coordinates (from its top left corner).
    var picture: NSRect
    var captionFrame: NSRect?
    var captionPlace: PreviewCaptionPlace
    var captions: PreviewCaption
    /// The picture fills its room (Rows), or sits whole inside it (Grid, and a shape Rows can't lay out).
    var fills: Bool
    /// Grid centres its captions under the pictures; Rows starts them at the picture's left edge.
    var centred: Bool
    /// The details line, for captions that show it.
    var details: String?
    /// The format's badge, where the folder has more than one format.
    var badge: String?
    /// The caption and the badge are written light: over a grey or black background, or over the picture.
    var lightText: Bool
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

    var image: NSImage? { imageLayer.contents as? NSImage }

    /// How long the picture takes to fade in.
    static let fadeDuration: CFTimeInterval = 0.1
    /// Whether the picture comes without fading in: Reduce Motion, replaceable by a test.
    static var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// Shows `image`, fading it in or at once; `keepsFade` lets a fade under way go on, for another picture of the
    /// file that is fading in.
    func show(_ image: NSImage?, fills: Bool, fadesIn: Bool, keepsFade: Bool = false) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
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

    /// A fade from clear at its top to dark at its foot.
    static func fade() -> PreviewLayerView {
        let view = PreviewLayerView()
        let gradient = CAGradientLayer()
        gradient.colors = [NSColor.black.withAlphaComponent(0).cgColor, NSColor.black.withAlphaComponent(0.62).cgColor]
        // Flipped or not, the dark end is at the foot of what is shown.
        gradient.startPoint = CGPoint(x: 0.5, y: 1)
        gradient.endPoint = CGPoint(x: 0.5, y: 0)
        view.layer = gradient
        view.wantsLayer = true
        return view
    }
}

/// The caption: the name on one line, the stem cut short with an ellipsis where it doesn't fit and the extension
/// always whole, what a search matched marked; and the details line under it, smaller. Drawn whole into its layer's
/// picture, as the other views' names are.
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

    static let nameFont = ThemeFonts.sans(12)
    static let detailsFont = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular)

    override func draw(_ dirtyRect: NSRect) {
        let color = textColor ?? .labelColor
        let font = Self.nameFont
        let lineHeight = CGFloat(PreviewPlaces.nameLineHeight)
        let width = min(bounds.width, SplitName.width(stringValue, extension: fileExtension, marks: marks, font: font))
        let left = centred ? ((bounds.width - width) / 2).rounded() : 0
        let parts = DisplayName.split(stringValue, extension: fileExtension)
        MarkedName.drawSplitName(
            stem: parts.stem, suffix: parts.extensionSuffix, ranges: marks,
            in: NSRect(x: left, y: 0, width: width, height: lineHeight), of: self,
            lineHeight: font.ascender
                - font.descender, font: font, color: color, suffixColor: color, underlined: false)
        guard let details else { return }
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = centred ? .center : .left
        paragraph.lineBreakMode = .byTruncatingTail
        let detailsHeight = CGFloat(PreviewPlaces.detailLineHeight)
        let glyphs = Self.detailsFont.ascender - Self.detailsFont.descender
        (details as NSString).draw(
            with: NSRect(
                x: 0, y: lineHeight + (detailsHeight - glyphs) / 2, width: bounds.width, height: glyphs),
            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
            attributes: [.font: Self.detailsFont, .foregroundColor: detailsColor, .paragraphStyle: paragraph])
    }
}

/// The format at the picture's top left: "RAW", "HEIC", in white on a dark rounded box.
final class PreviewBadgeLabel: PictureLabel {
    static let badgeFont = NSFont.monospacedSystemFont(ofSize: 9, weight: .semibold)
    static let padding = NSSize(width: 5, height: 3)

    /// The size the badge takes for its text.
    var badgeSize: NSSize {
        let text = (stringValue as NSString).size(withAttributes: [.font: Self.badgeFont])
        return NSSize(
            width: ceil(text.width) + Self.padding.width * 2, height: ceil(text.height) + Self.padding.height * 2)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.6).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 4, yRadius: 4).fill()
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let font = Self.badgeFont
        (stringValue as NSString).draw(
            with: NSRect(
                x: 0, y: (bounds.height - (font.ascender - font.descender)) / 2, width: bounds.width,
                height: font.ascender - font.descender),
            options: [.usesLineFragmentOrigin],
            attributes: [.font: font, .foregroundColor: NSColor.white, .paragraphStyle: paragraph])
    }
}

/// What an item of the views that draw previews takes from its pane when the preview is to be asked for again.
@MainActor
protocol ThumbnailItem: AnyObject {
    func loadThumbnail(_ entry: DirectoryEntry, key: DiskPath, pane: IconViewController)
}

extension IconItem: ThumbnailItem {}

/// An item of the Previews view. Its place shows the picture's average color at once, kept from the last time its
/// preview was made, and the picture fades in over it; a file with no preview shows its icon. The selection is a ring
/// in the accent around the picture. The caption goes under the picture or over its foot, as the pane says, and the
/// format and the tags sit on the picture's top corners.
final class PreviewItem: NSCollectionViewItem, GridItemView, GridItemDragging, QuickLookPictureItem, ThumbnailItem {
    static let identifier = NSUserInterfaceItemIdentifier("previews.item")
    /// The pictures' corners.
    static let radius: CGFloat = 4
    /// The selection's ring.
    static let ringWidth: CGFloat = 3

    let root = IconItemRootView()
    /// The average color, or a faint fill while none is known.
    let placeholder = PreviewLayerView()
    let picture = PreviewPictureView()
    let iconView = IconPictureView()
    let fade = PreviewLayerView.fade()
    let caption = PreviewCaptionLabel()
    let badge = PreviewBadgeLabel()
    let tagDots = TagDotsView()
    /// The dots' backdrop, so they read over any picture.
    let tagBackdrop = PreviewLayerView()
    let ring = PreviewLayerView()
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

    override func loadView() {
        root.setAccessibilityIdentifier("previews.item")
        root.setAccessibilityRole(.cell)
        caption.setAccessibilityIdentifier("previews.item.caption")
        badge.setAccessibilityIdentifier("previews.item.format")
        tagDots.setAccessibilityIdentifier("previews.item.tags")
        clipboardBadge.setAccessibilityIdentifier("previews.item.badge")
        placeholder.layer?.cornerRadius = Self.radius
        ring.layer?.cornerRadius = Self.radius + 1
        ring.layer?.borderWidth = Self.ringWidth
        tagBackdrop.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.35).cgColor
        selectedMarker.source = caption
        dropMarker.source = caption
        // What comes as a folder scrolls (the picture, the caption, the tags) is in every item, hidden while there is
        // none; what shows only when someone acts (the ring, the markers, the clipboard's badge) only while it shows.
        for part in [placeholder, picture, iconView, fade, caption, badge, tagBackdrop] as [NSView] {
            root.addSubview(part)
        }
        tagBackdrop.addSubview(tagDots)
        fade.isHidden = true
        badge.isHidden = true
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
        let unknown = !store.isKept(path: entry.path)
        let keepsPicture = unknown && picturePath == key
        let keepsIcon = unknown && iconPath == key
        let isPicture = PreviewFacts.kind(ofExtension: entry.fileExtension) == .picture
        let color = store.averageColor(forPath: entry.path)
        // Taken now: the answer is kept by the item's request, and the pane holds the item.
        let iconWait = isPicture ? nil : pane.iconWait
        let atOnce = Flag(true)
        thumbnailRequest = store.load(
            path: entry.path, kind: entry.iconEntry.kind, size: pane.thumbnailPixelSize, listing: pane.listing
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

    /// Shows the file's picture, fading it in when it comes after the place was shown without one of this file: another
    /// answer for the file it shows (its folder read again, a sharper size, another screen) takes its place at once.
    private func showPicture(_ shown: ThumbnailPicture, of path: DiskPath, fadesIn: Bool) {
        iconWait?.cancel()
        iconWait = nil
        let sameFile = picturePath == path
        picturePath = path
        iconPath = nil
        pictureSize = shown.image.size
        picture.show(shown.image, fills: look?.fills ?? true, fadesIn: fadesIn && !sameFile, keepsFade: sameFile)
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
        let colors = GridSelectionColors.make(
            theme: theme, selected: selected, paneFocused: pane.paneFocused && !renaming,
            windowActive: pane.windowActive)
        ring.layer?.borderColor = colors.background.map { NSColor($0).cgColor }
        ring.isHidden = colors.background == nil
        ring.keep(in: root)
        selectedMarker.isHidden = !selected
        selectedMarker.keep(in: root)
        let over = look.captionPlace == .over
        let light = over || look.lightText
        caption.textColor = light ? NSColor.white.withAlphaComponent(0.96) : NSColor(theme.palette.textPrimary)
        caption.detailsColor = light ? NSColor.white.withAlphaComponent(0.78) : NSColor(theme.palette.textSecondary)
        caption.centred = look.centred && !over
        caption.details = look.captions == .details ? look.details ?? "" : nil
        caption.marks = NameHighlight.mapToLabel(name: entry.name, label: entry.name, marks: host.nameMarks(entry.name))
        caption.isHidden = look.captionFrame == nil || renaming
        fade.isHidden = !over || look.captionFrame == nil
        badge.stringValue = look.badge ?? ""
        badge.isHidden = look.badge == nil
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

    // MARK: Layout

    private func layoutParts() {
        guard let look else { return }
        let scale = PictureLabel.scale(of: root)
        root.placedScale = scale
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let room = look.picture
        // A picture whose shape is known sits whole in its room unless it fills it; an icon is two thirds of the
        // room's shorter side, in its middle.
        var shown = room
        if !look.fills, picturePath != nil, pictureSize.width > 0, pictureSize.height > 0 {
            let fitted = PreviewPlaces.fitted(
                aspect: Double(pictureSize.width / pictureSize.height), in: GridRect(room))
            shown = NSRect(fitted)
        }
        picture.frame = shown
        placeholder.frame = shown
        let side = min(room.width, room.height) * 2 / 3
        iconView.frame = NSRect(x: room.midX - side / 2, y: room.midY - side / 2, width: side, height: side)
        ring.frame = shown.insetBy(dx: -1, dy: -1)
        let inset: CGFloat = 5
        if !badge.isHidden {
            let size = badge.badgeSize
            badge.frame = PictureLabel.onWholePixels(
                NSRect(x: shown.minX + inset, y: shown.minY + inset, width: size.width, height: size.height),
                scale: scale)
        }
        var right = shown.maxX - inset
        if !clipboardBadge.isHidden {
            let size = CGFloat(DesignTokens.iconGrid(density: .standard).clipboardBadgeSize)
            clipboardBadge.frame = NSRect(x: right - size, y: shown.minY + inset, width: size, height: size)
            right -= size + 4
        }
        if !tagBackdrop.isHidden {
            let padding: CGFloat = 3
            let width = tagDots.dotsWidth + padding * 2
            let height = TagDotsView.diameter + padding * 2
            tagBackdrop.frame = NSRect(x: right - width, y: shown.minY + inset, width: width, height: height)
            tagBackdrop.layer?.cornerRadius = height / 2
            tagDots.frame = NSRect(x: padding, y: padding, width: tagDots.dotsWidth, height: TagDotsView.diameter)
        }
        if var frame = look.captionFrame {
            if look.captionPlace == .over {
                // Over the foot of what is drawn, the picture or the icon, on a fade that reaches up from it over the
                // caption's lines and a little above them.
                let drawn = iconView.isHidden ? shown : iconView.frame
                let inset = CGFloat(PreviewPlaces.overInset)
                frame = NSRect(
                    x: drawn.minX + inset, y: drawn.maxY - inset - frame.height,
                    width: max(0, drawn.width - inset * 2), height: frame.height)
                let height = min(drawn.height, drawn.maxY - frame.minY + CGFloat(PreviewPlaces.overFadeRise))
                fade.frame = NSRect(x: drawn.minX, y: drawn.maxY - height, width: drawn.width, height: height)
                fade.layer?.cornerRadius = iconView.isHidden ? Self.radius : 0
                fade.layer?.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
            }
            caption.frame = PictureLabel.onWholePixels(frame, scale: scale)
        }
        selectedMarker.frame = shown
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
    func takesClick(at point: NSPoint) -> Bool {
        guard let look else { return false }
        if look.picture.contains(point) { return true }
        if let frame = look.captionFrame, look.captionPlace == .under, !caption.isHidden {
            return frame.contains(point)
        }
        return false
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
