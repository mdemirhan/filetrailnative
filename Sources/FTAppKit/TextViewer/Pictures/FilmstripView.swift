// The folder's files in a strip under the picture
import AppKit
import FTFileSystem
import FTFoundation
import UniformTypeIdentifiers

/// A file in the filmstrip.
struct FilmstripItem: Equatable {
    var path: String
    var kind: IconEntryKind
    var tagColors: [FinderTagColor]
}

/// The folder's files after the filter bar's choices, in a strip under the picture, as the list orders them: each a
/// small preview with its tags, the file shown ringed in the accent. A click shows that file. Only the places on
/// screen and a screen's width either side are drawn and asked for their previews, which come from the Icons view's
/// cache of Quick Look's previews, so a folder of thousands costs what a screen of it does.
final class FilmstripView: NSView {
    static let height: CGFloat = 84
    static let place: CGFloat = 64
    static let gap: CGFloat = 6
    static let inset: CGFloat = 10

    /// A file was clicked: its place in `items`.
    var onChoose: (Int) -> Void = { _ in }
    private let scroll = NSScrollView()
    private let strip = FilmstripStrip()

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityIdentifier("textViewer.filmstrip")
        scroll.documentView = strip
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.horizontalScrollElasticity = .allowed
        scroll.verticalScrollElasticity = .none
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentView.postsBoundsChangedNotifications = true
        addSubview(scroll)
        strip.onChoose = { [weak self] index in self?.onChoose(index) }
        NotificationCenter.default.addObserver(
            self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    var items: [FilmstripItem] { strip.items }
    var current: Int? { strip.current }

    /// Shows `items`, `current` ringed and brought on screen.
    func show(_ items: [FilmstripItem], current: Int?) {
        let changed = items != strip.items
        if changed {
            strip.items = items
            listsShown += 1
        }
        let moved = current != strip.current
        strip.current = current
        if changed { layoutStrip() }
        if changed || moved { bringCurrentOnScreen() }
        strip.askForShown()
    }

    /// Rings `current` among the files shown already, brought on screen: a step costs the same in a folder of
    /// thousands.
    func ring(_ current: Int?) {
        guard current != strip.current else { return }
        strip.current = current
        bringCurrentOnScreen()
        strip.askForShown()
    }

    private func layoutStrip() {
        let width = Self.inset * 2 + CGFloat(strip.items.count) * (Self.place + Self.gap) - Self.gap
        strip.frame = NSRect(x: 0, y: 0, width: max(width, scroll.bounds.width), height: Self.height)
        strip.needsDisplay = true
    }

    private func bringCurrentOnScreen() {
        guard let current = strip.current else { return }
        let place = strip.rect(of: current).insetBy(dx: -(Self.place + Self.gap), dy: 0)
        let visible = scroll.contentView.bounds
        guard place.minX < visible.minX || place.maxX > visible.maxX else { return }
        // The file shown in the middle, as far as the strip goes.
        let middle = strip.rect(of: current).midX - visible.width / 2
        let origin = NSPoint(x: max(0, min(middle, strip.frame.width - visible.width)), y: 0)
        scroll.contentView.scroll(to: origin)
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    @objc private func scrolled() { strip.askForShown() }

    override func layout() {
        super.layout()
        scroll.frame = NSRect(x: 0, y: 1, width: bounds.width, height: bounds.height - 1)
        layoutStrip()
    }

    override func draw(_ dirtyRect: NSRect) {
        ChromeColors.color(infoTheme.palette.borderLight).setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
    }

    /// The previews drawn, for a test.
    var previewCount: Int { strip.previews.count }
    /// How many lists of files it was given, for a test: a step among the same files gives none.
    private(set) var listsShown = 0
}

/// The strip itself: the places it shows, drawn in one pass, with their previews as they come.
private final class FilmstripStrip: NSView {
    var items: [FilmstripItem] = [] {
        didSet {
            previews = [:]
            for handle in loads.values { handle.cancel() }
            loads = [:]
            listing = NSObject()
        }
    }
    var current: Int? {
        didSet { if current != oldValue { needsDisplay = true } }
    }
    var onChoose: (Int) -> Void = { _ in }
    private(set) var previews: [String: NSImage] = [:]
    /// The icons of the kinds of file in the strip, by extension.
    private var icons: [String: NSImage] = [:]
    private var loads: [String: LoadHandle] = [:]
    /// Stands for this list of files in the previews' cache, which checks a preview against its file once for it.
    private var listing = NSObject()
    private var store: ThumbnailStore { IconThumbnails.store }

    override var isFlipped: Bool { true }

    func rect(of index: Int) -> NSRect {
        NSRect(
            x: FilmstripView.inset + CGFloat(index) * (FilmstripView.place + FilmstripView.gap),
            y: (FilmstripView.height - FilmstripView.place) / 2 - 2, width: FilmstripView.place,
            height: FilmstripView.place)
    }

    /// The places on screen, and a screen's width either side.
    private var shownRange: Range<Int> {
        guard !items.isEmpty else { return 0..<0 }
        let visible = visibleRect.insetBy(dx: -max(visibleRect.width, 1), dy: 0)
        let step = FilmstripView.place + FilmstripView.gap
        let first = max(0, Int(((visible.minX - FilmstripView.inset) / step).rounded(.down)))
        let last = min(items.count, Int(((visible.maxX - FilmstripView.inset) / step).rounded(.up)) + 1)
        return first..<max(first, last)
    }

    /// Asks for the previews of the places shown, and takes back those asked for places scrolled away from.
    func askForShown() {
        let range = shownRange
        let wanted = Set(items[range].map(\.path))
        for (path, handle) in loads where !wanted.contains(path) {
            handle.cancel()
            loads[path] = nil
        }
        let size = ThumbnailStore.pixelSize(forIconSize: Double(FilmstripView.place))
        for index in range where previews[items[index].path] == nil && loads[items[index].path] == nil {
            let item = items[index]
            loads[item.path] = store.load(path: item.path, kind: item.kind, size: size, listing: listing) {
                [weak self] picture in
                guard let self, let picture, self.items.indices.contains(index), self.items[index].path == item.path
                else { return }
                self.previews[item.path] = picture.image
                self.setNeedsDisplay(self.rect(of: index).insetBy(dx: -4, dy: -4))
            }
        }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let accent = NSColor.controlAccentColor
        for index in shownRange {
            let place = rect(of: index)
            guard place.intersects(dirtyRect) else { continue }
            let item = items[index]
            let picture = previews[item.path] ?? icon(of: item.path)
            let drawn = Self.fitted(picture.size, in: place.insetBy(dx: 3, dy: 3))
            picture.draw(in: drawn, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            if index == current {
                let ring = NSBezierPath(roundedRect: place.insetBy(dx: 1, dy: 1), xRadius: 5, yRadius: 5)
                ring.lineWidth = 2.5
                accent.setStroke()
                ring.stroke()
            }
            // The dots are round, so drawn in the flipped strip they look as they would upright.
            if !item.tagColors.isEmpty,
                let dots = TagDotsView.picture(
                    item.tagColors, scale: window?.backingScaleFactor ?? 2, appearance: effectiveAppearance)
            {
                let width = TagDotsView.width(count: item.tagColors.count)
                let at = NSRect(
                    x: place.midX - width / 2, y: place.maxY + 3, width: width, height: TagDotsView.diameter)
                NSGraphicsContext.current?.cgContext.draw(dots, in: at)
            }
        }
    }

    /// The icon of a file's kind, drawn until its preview comes: looked up once for each extension, not for each place
    /// each time the strip is drawn.
    private func icon(of path: String) -> NSImage {
        let fileExtension = String(NodePath.extname(path).dropFirst()).lowercased()
        if let known = icons[fileExtension] { return known }
        let icon = NSWorkspace.shared.icon(for: UTType(filenameExtension: fileExtension) ?? .data)
        icons[fileExtension] = icon
        return icon
    }

    /// `size` shrunk or grown to fit `rect`, in its middle.
    private static func fitted(_ size: NSSize, in rect: NSRect) -> NSRect {
        guard size.width > 0, size.height > 0 else { return rect }
        let scale = min(rect.width / size.width, rect.height / size.height)
        let fitted = NSSize(width: size.width * scale, height: size.height * scale)
        return NSRect(
            x: rect.midX - fitted.width / 2, y: rect.midY - fitted.height / 2, width: fitted.width,
            height: fitted.height)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let step = FilmstripView.place + FilmstripView.gap
        let index = Int(((point.x - FilmstripView.inset) / step).rounded(.down))
        guard items.indices.contains(index), rect(of: index).insetBy(dx: -FilmstripView.gap / 2, dy: -8).contains(point)
        else { return }
        onChoose(index)
    }
}
