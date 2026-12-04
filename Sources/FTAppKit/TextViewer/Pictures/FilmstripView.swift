// The folder's files in a strip under the picture
import AppKit
import FTFileSystem
import FTFoundation
import UniformTypeIdentifiers

/// How a file of the filmstrip was clicked, as a list takes its clicks: a plain click shows it, a ⌘-click puts it in
/// Survey or takes it out, a ⇧-click extends Survey to it.
enum FilmstripClick: Equatable {
    case plain
    case toggle
    case extend

    /// The click `flags` make: ⌘ before ⇧, as a list's ⌘⇧-click is a ⌘-click.
    init(_ flags: NSEvent.ModifierFlags) {
        if flags.contains(.command) {
            self = .toggle
        } else if flags.contains(.shift) {
            self = .extend
        } else {
            self = .plain
        }
    }
}

/// A file in the filmstrip.
struct FilmstripItem: Equatable {
    var path: String
    /// What its icon is drawn from, as the Icons view draws it: an app, an alias or a file with an icon of its own
    /// shows that icon rather than its kind's.
    var icon: IconEntry
    var tagColors: [FinderTagColor]

    var kind: IconEntryKind { icon.kind }
}

/// The folder's files after the filter bar's choices, in a strip under the picture, as the list orders them: each a
/// small preview with its tags, the file shown ringed in the accent, and in Survey each of its pictures ringed more
/// lightly. A click shows that file (with ⌘ or ⇧, Survey takes it), and a right-click opens the list's menu for it.
/// It never takes the keyboard, which stays the viewer's. Only the places on
/// screen and a screen's width either side are drawn and asked for their previews, which come from the Icons view's
/// cache of Quick Look's previews, so a folder of thousands costs what a screen of it does.
final class FilmstripView: NSView {
    static let height: CGFloat = 84
    static let place: CGFloat = 64
    static let gap: CGFloat = 6
    static let inset: CGFloat = 10

    /// A file was clicked: its place in `items`, and how.
    var onChoose: (Int, FilmstripClick) -> Void = { _, _ in }
    /// A file was right-clicked, by its place in `items`: its menu.
    var onMenu: (Int) -> NSMenu? = { _ in nil }
    /// An item was double-clicked, by its place in `items`, after its first click chose it.
    var onOpen: (Int) -> Void = { _ in }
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
        strip.onChoose = { [weak self] index, click in self?.onChoose(index, click) }
        strip.onMenu = { [weak self] index in self?.onMenu(index) }
        strip.onOpen = { [weak self] index in self?.onOpen(index) }
        NotificationCenter.default.addObserver(
            self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    var items: [FilmstripItem] { strip.items }
    var current: Int? { strip.current }
    /// The places of Survey's pictures, ringed more lightly than the current one; none outside Survey.
    var members: IndexSet { strip.members }

    /// What is drawn behind the strip; nil for the viewer's own background.
    var background: NSColor? {
        didSet {
            wantsLayer = true
            layer?.backgroundColor = background?.cgColor
        }
    }

    /// The places kept on screen beyond the file shown on either side, as a step nears an edge.
    static let margin = 2

    /// The list of files shown anew is to have the file shown in its middle once the strip has its width.
    private var centersOnLayout = false

    /// Shows `items`, `current` ringed and brought on screen: a new list with the file shown in its middle. `members`:
    /// the places of Survey's pictures.
    func show(_ items: [FilmstripItem], current: Int?, members: IndexSet = []) {
        let changed = items != strip.items
        if changed {
            strip.items = items
            listsShown += 1
        }
        let moved = current != strip.current
        strip.current = current
        strip.members = members
        if changed {
            layoutStrip()
            centerCurrent()
        } else if moved {
            followCurrent()
        }
        strip.askForShown()
    }

    /// Rings `current` among the files shown already, and Survey's pictures at `members`, the strip moving only as
    /// the current one nears an edge: a step costs the same in a folder of thousands.
    func ring(_ current: Int?, members: IndexSet = []) {
        strip.members = members
        guard current != strip.current else { return }
        strip.current = current
        followCurrent()
        strip.askForShown()
    }

    private func layoutStrip() {
        let width = Self.inset * 2 + CGFloat(strip.items.count) * (Self.place + Self.gap) - Self.gap
        strip.frame = NSRect(x: 0, y: 0, width: max(width, scroll.bounds.width), height: Self.height)
        strip.needsDisplay = true
    }

    /// The file shown in the middle, as far as the strip goes, at once; once the strip has a width, if it has none yet.
    private func centerCurrent() {
        guard let current = strip.current else { return }
        let visible = scroll.contentView.bounds
        guard visible.width > 0 else {
            centersOnLayout = true
            return
        }
        centersOnLayout = false
        move(to: strip.rect(of: current).midX - visible.width / 2, animated: false)
    }

    /// After a step, the strip moves only when the file shown comes within `margin` places of an edge, as far as
    /// keeps that many beside it, gliding there unless Reduce Motion is on.
    private func followCurrent() {
        guard let current = strip.current else { return }
        let visible = scroll.contentView.bounds
        guard visible.width > 0 else { return centerCurrent() }
        let room = CGFloat(Self.margin) * (Self.place + Self.gap)
        let wanted = strip.rect(of: current).insetBy(dx: -min(room, max(0, (visible.width - Self.place) / 2)), dy: 0)
        if wanted.minX < visible.minX {
            move(to: wanted.minX, animated: true)
        } else if wanted.maxX > visible.maxX {
            move(to: wanted.maxX - visible.width, animated: true)
        }
    }

    private func move(to x: CGFloat, animated: Bool) {
        let clip = scroll.contentView
        let origin = NSPoint(x: max(0, min(x, strip.frame.width - clip.bounds.width)), y: 0)
        guard origin != clip.bounds.origin else { return }
        guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, window != nil else {
            clip.scroll(to: origin)
            scroll.reflectScrolledClipView(clip)
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            context.allowsImplicitAnimation = true
            clip.animator().setBoundsOrigin(origin)
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.scroll.reflectScrolledClipView(self.scroll.contentView)
            }
        }
    }

    @objc private func scrolled() { strip.askForShown() }

    override func layout() {
        super.layout()
        scroll.frame = NSRect(x: 0, y: 1, width: bounds.width, height: bounds.height - 1)
        layoutStrip()
        if centersOnLayout { centerCurrent() }
        // The previews of the places on screen are asked for once the strip has its size: shown first before it had
        // one, it would wait for a step to ask.
        strip.askForShown()
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        strip.askForShown()
    }

    override func draw(_ dirtyRect: NSRect) {
        ChromeColors.color(infoTheme.palette.borderLight).setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
    }

    /// The places of `count` that `shown`, a part of the strip, shows, and a screen's width either side: none past
    /// the last, where the strip is scrolled further than its places go (a list grown shorter, before the strip is
    /// laid out again).
    static func range(shown: NSRect, count: Int) -> Range<Int> {
        guard count > 0 else { return 0..<0 }
        let visible = shown.insetBy(dx: -max(shown.width, 1), dy: 0)
        let step = place + gap
        let first = min(count, max(0, Int(((visible.minX - inset) / step).rounded(.down))))
        let last = min(count, Int(((visible.maxX - inset) / step).rounded(.up)) + 1)
        return first..<max(first, last)
    }

    /// The window's icons, which a file without a preview shows until one comes, or for good.
    var iconStore: FileIconStore? {
        get { strip.iconStore }
        set { strip.iconStore = newValue }
    }

    /// What the place at `index` draws now, for a test.
    func drawnPicture(at index: Int) -> NSImage { strip.picture(of: strip.items[index]) }

    /// The pictures of `changed` are made again: their sidecars changed (a RAW's turn).
    func picturesChanged(_ changed: Set<DiskPath>) { strip.picturesChanged(changed) }

    /// The previews drawn, for a test.
    var previewCount: Int { strip.previews.count }
    /// The files whose previews are kept, for a test.
    var previewPaths: Set<String> { Set(strip.previews.keys) }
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
            for handle in iconLoads.values { handle.cancel() }
            iconLoads = [:]
            listing = NSObject()
        }
    }
    var iconStore: FileIconStore?
    var current: Int? {
        didSet { if current != oldValue { needsDisplay = true } }
    }
    var members: IndexSet = [] {
        didSet { if members != oldValue { needsDisplay = true } }
    }
    var onChoose: (Int, FilmstripClick) -> Void = { _, _ in }
    var onMenu: (Int) -> NSMenu? = { _ in nil }
    var onOpen: (Int) -> Void = { _ in }
    private(set) var previews: [String: NSImage] = [:]
    /// The icons of the kinds of file in the strip, by extension.
    private var icons: [String: NSImage] = [:]
    private var loads: [String: LoadHandle] = [:]
    /// The icons asked of the window's store, by their key in it.
    private var iconLoads: [String: LoadHandle] = [:]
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

    /// The places on screen, and a screen's width either side: what the strip's scroll view shows of it, which is
    /// known before the strip is in a window or shown.
    private var shownRange: Range<Int> {
        FilmstripView.range(shown: (superview as? NSClipView)?.bounds ?? visibleRect, count: items.count)
    }

    /// Asks for the previews of the places shown, and takes back those asked for places scrolled away from. The
    /// previews of places scrolled away from are let go: the previews' cache keeps them under its budget, and gives
    /// one back at once when its place comes on screen again.
    func askForShown() {
        let range = shownRange
        let wanted = Set(items[range].map(\.path))
        for (path, handle) in loads where !wanted.contains(path) {
            handle.cancel()
            loads[path] = nil
        }
        if previews.keys.contains(where: { !wanted.contains($0) }) {
            previews = previews.filter { wanted.contains($0.key) }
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
        if range != drawnRange {
            drawnRange = range
            needsDisplay = true
        }
    }

    /// The previews of `changed` are asked for again: those on screen now, the old ones shown until the new come, and
    /// the others once they come on screen.
    func picturesChanged(_ changed: Set<DiskPath>) {
        // Their files didn't change, only what is beside them: the previews kept are checked again all the same.
        store.markChanged(changed)
        for (path, handle) in loads where changed.contains(DiskPath(path)) {
            handle.cancel()
            loads[path] = nil
        }
        let range = shownRange
        for (index, item) in items.enumerated() where !range.contains(index) && changed.contains(DiskPath(item.path)) {
            previews[item.path] = nil
        }
        let size = ThumbnailStore.pixelSize(forIconSize: Double(FilmstripView.place))
        for index in range where changed.contains(DiskPath(items[index].path)) {
            let item = items[index]
            loads[item.path] = store.load(path: item.path, kind: item.kind, size: size, listing: listing) {
                [weak self] picture in
                guard let self, let picture, self.items.indices.contains(index), self.items[index].path == item.path
                else { return }
                self.previews[item.path] = picture.image
                self.setNeedsDisplay(self.rect(of: index).insetBy(dx: -4, dy: -4))
            }
        }
    }

    /// The places drawn last, to draw again only once others come on screen.
    private var drawnRange = 0..<0

    override func draw(_ dirtyRect: NSRect) {
        let accent = NSColor.controlAccentColor
        for index in shownRange {
            let place = rect(of: index)
            guard place.intersects(dirtyRect) else { continue }
            let item = items[index]
            let picture = picture(of: item)
            let drawn = Self.fitted(picture.size, in: place.insetBy(dx: 3, dy: 3))
            picture.draw(in: drawn, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            if index == current {
                let ring = NSBezierPath(roundedRect: place.insetBy(dx: 1, dy: 1), xRadius: 5, yRadius: 5)
                ring.lineWidth = 2.5
                accent.setStroke()
                ring.stroke()
            } else if members.contains(index) {
                // One of Survey's pictures, not the active one: the accent's ring, thinner and lighter.
                let ring = NSBezierPath(roundedRect: place.insetBy(dx: 1.5, dy: 1.5), xRadius: 5, yRadius: 5)
                ring.lineWidth = 1.5
                accent.withAlphaComponent(0.55).setStroke()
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

    /// What a place draws: the file's preview, or its icon.
    func picture(of item: FilmstripItem) -> NSImage { previews[item.path] ?? icon(of: item) }

    /// The icon of a file, drawn until its preview comes or where it has none: the one the Icons view draws, from the
    /// window's store, whose kinds share an icon; the icon of its kind while that is read.
    private func icon(of item: FilmstripItem) -> NSImage {
        if let iconStore {
            let request = IconRequest(entry: item.icon)
            switch iconStore.lookup(request) {
            case .image(let image): return image
            case .missing where iconLoads[request.cacheKey] == nil:
                let key = request.cacheKey
                let handle = iconStore.load(request) { [weak self] _ in
                    guard let self else { return }
                    self.iconLoads[key] = nil
                    self.needsDisplay = true
                }
                // A load that finished at once has nothing left to take back.
                if case .missing = iconStore.lookup(request) { iconLoads[key] = handle }
            case .missing, .none: break
            }
        }
        return kindIcon(of: item.path)
    }

    /// The icon of a file's kind: looked up once for each extension, not for each place each time the strip is drawn.
    private func kindIcon(of path: String) -> NSImage {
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
        guard let index = index(at: convert(event.locationInWindow, from: nil)) else { return }
        // The second click of a plain double-click opens what the first chose, as a list's does.
        let click = FilmstripClick(event.modifierFlags)
        if event.clickCount == 2, click == .plain { return onOpen(index) }
        onChoose(index, click)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        index(at: convert(event.locationInWindow, from: nil)).flatMap(onMenu)
    }

    /// The place of the file at `point`, the near half of the gap on either side with it; nil past the files.
    func index(at point: NSPoint) -> Int? {
        let step = FilmstripView.place + FilmstripView.gap
        let index = Int(((point.x - FilmstripView.inset) / step).rounded(.down))
        guard items.indices.contains(index), rect(of: index).insetBy(dx: -FilmstripView.gap / 2, dy: -8).contains(point)
        else { return nil }
        return index
    }
}
