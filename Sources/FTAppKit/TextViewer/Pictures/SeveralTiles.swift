// The places of several items shown together that aren't pictures: a document's preview or an item's icon, and
// "and N more…"
import AppKit
import FTFileSystem
import FTFoundation

/// The place of a selected item that isn't a picture, while several show together (the owner, 2026-12-05,
/// `docs/plans/viewer-shows-the-selection.md`): its preview where its content can be drawn (a PDF's first page, a
/// document's, a slide, a movie's frame), as large as a picture's place would be, or its icon, at most
/// `SeveralLayout.iconSide` points, on its row's line. Its caption, ring and ✕ are a picture's (`PlaceOverlay`).
/// Neither zooms nor moves: a click makes it the lead.
final class ItemTileView: NSView {
    /// What the tile draws.
    enum Shown: Equatable {
        /// The file's preview, of this shape.
        case preview(aspect: Double)
        /// Its icon: no preview can be made of it (a folder, an app, an archive), or none yet.
        case icon
    }

    /// The item's path, followed where File Trail renames or moves it.
    private(set) var path: String
    private let image = NSImageView()
    let overlay = PlaceOverlay()
    /// Where the item is drawn in the tile, from the layout: the overlay's ring and ✕ go round it.
    var pictureRect = NSRect.zero {
        didSet { if pictureRect != oldValue { needsLayout = true } }
    }
    private(set) var shown = Shown.icon
    /// The preview came, or none can be made: the layout takes its shape.
    var onShownChange: () -> Void = {}
    private var load: LoadHandle?

    init(path: String) {
        self.path = path
        super.init(frame: .zero)
        image.imageScaling = .scaleProportionallyUpOrDown
        image.imageAlignment = .alignCenter
        image.setAccessibilityElement(false)
        addSubview(image)
        addSubview(overlay)
        // The overlay over it is the place's element, named as its caption names the item, as over a picture.
        setAccessibilityIdentifier("several.tile")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    isolated deinit {
        load?.cancel()
        trimming?.cancel()
    }

    override var isFlipped: Bool { true }

    /// The layout's item for it: its preview's shape, or an icon's side.
    var layoutItem: SeveralLayout.Item {
        switch shown {
        case .preview(let aspect): .picture(aspect: aspect)
        case .icon: .icon(side: SeveralLayout.iconSide)
        }
    }

    /// Shows `icon` at once, and asks `store` for a preview `pixelSize` across where `wantsPreview` says one may be
    /// made: once it comes, the tile draws it at its shape, the part of it that is drawn (a slide Quick Look centers on
    /// a clear square is the slide's shape, its ring round the slide).
    func start(icon: NSImage, wantsPreview: Bool, kind: IconEntryKind, store: ThumbnailStore, pixelSize: Int) {
        image.image = icon
        guard wantsPreview, source == nil else { return }
        source = (kind, store)
        previewSource = source
        ask(pixelSize)
    }

    /// Its file changed on disk (another app saved it): its preview is checked against it and asked for again, the
    /// one shown kept until the new one comes; one that had none may have one now.
    func fileChanged() {
        guard let made = previewSource, asked > 0 else { return }
        source = made
        made.store.markChanged([DiskPath(path)])
        ask(asked)
    }

    /// What it draws now, for a test.
    var picture: NSImage? { image.image }

    /// Its place was laid out to want a preview `pixelSize` across: one made smaller is asked for again at it, the one
    /// made before shown meanwhile, as a picture's place growing makes it again.
    func roomMayHaveGrown(to pixelSize: Int) {
        guard source != nil, pixelSize > asked else { return }
        ask(pixelSize)
    }

    /// Where its preview comes from; nil for an item with none.
    private var source: (kind: IconEntryKind, store: ThumbnailStore)?
    /// Where its preview was first asked of, kept where none could be made, for when its file changes.
    private var previewSource: (kind: IconEntryKind, store: ThumbnailStore)?
    /// The size the preview was last asked for at.
    private var asked = 0
    /// The preview's clear margin being found, off the main thread.
    private var trimming: Task<Void, Never>?
    /// The store is telling what it keeps, at once, as it is asked: no preview yet is not no preview.
    private var answeringAtOnce = false

    /// Asks for the preview `pixelSize` across, the ask before let go. The store tells at once what it keeps (a
    /// smaller one, as a stand-in, or nothing yet), and later what it made: nil told later is no preview at all.
    private func ask(_ pixelSize: Int) {
        guard let source else { return }
        asked = pixelSize
        load?.cancel()
        answeringAtOnce = true
        let handle = source.store.load(path: path, kind: source.kind, size: pixelSize, listing: self) {
            [weak self] picture in
            guard let self else { return }
            guard let picture else {
                // None can be made: the icon stays, and a larger place asks for nothing.
                if !self.answeringAtOnce, self.shown == .icon { self.source = nil }
                return
            }
            // The last told is the one shown: a stand-in still being cut gives way to the picture made.
            self.trimming?.cancel()
            self.trimming = nil
            // One with no clear margin to cut is shown at once: told at once, from what the store keeps, it is in its
            // shape before the places are first drawn, rather than an icon's place for a moment.
            guard !picture.isOpaque else { return self.showPreview(picture) }
            self.trimming = Task { [weak self] in
                let part = await Task.detached(priority: .userInitiated) { picture.drawnPart() }.value
                guard let self, !Task.isCancelled else { return }
                self.trimming = nil
                self.showPreview(part)
            }
        }
        answeringAtOnce = false
        load = handle
    }

    private func showPreview(_ picture: ThumbnailPicture) {
        let size = picture.image.size
        guard size.width > 0, size.height > 0 else { return }
        image.image = picture.image
        let next = Shown.preview(aspect: Double(size.width / size.height))
        guard next != shown else { return }
        shown = next
        onShownChange()
    }

    /// File Trail renamed or moved the item: the tile is its, at `path`, its preview kept.
    func moved(to path: String) {
        guard !samePath(path, self.path) else { return }
        self.path = path
        // A preview not come yet is asked for where the item is now: the ask for its old name would find none.
        if shown == .icon, source != nil, asked > 0 { ask(asked) }
    }

    /// The item's own icon, read after its kind's showed: drawn where no preview shows.
    func showIcon(_ icon: NSImage) {
        guard shown == .icon else { return }
        image.image = icon
    }

    override func layout() {
        super.layout()
        image.frame = pictureRect
        overlay.frame = bounds
        overlay.picture = pictureRect
    }
}

/// The twelfth place while more than twelve items are selected: "and N more…", which a click turns to the next page.
final class MoreTileView: NSView {
    private let label = NSTextField(labelWithString: "")
    /// A click on it.
    var onClick: () -> Void = {}
    var count = 0 {
        didSet { label.stringValue = "and \(FormatLocale.count(count)) more\u{2026}" }
    }
    /// The background behind the items asks for light text (Neutral Grey, Black).
    var lightText = false {
        didSet { label.textColor = lightText ? NSColor.white.withAlphaComponent(0.9) : .labelColor }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        label.font = ThemeFonts.sans(DesignTokens.typeScale.title3, .medium)
        label.alignment = .center
        // In a short row the place is narrow: the words go on a second line rather than being cut.
        label.maximumNumberOfLines = 2
        label.lineBreakMode = .byWordWrapping
        label.textColor = .labelColor
        addSubview(label)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityIdentifier("several.more")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        label.preferredMaxLayoutWidth = bounds.width
        let height = ceil(label.sizeThatFits(NSSize(width: bounds.width, height: .greatestFiniteMagnitude)).height)
        label.frame = NSRect(x: 0, y: (bounds.height - height) / 2, width: bounds.width, height: height)
        setAccessibilityLabel(label.stringValue)
    }

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick() }
    }

    override func accessibilityPerformPress() -> Bool {
        onClick()
        return true
    }
}
