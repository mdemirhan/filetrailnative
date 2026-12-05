// The folder's files in a strip under the picture
import AppKit
import FTFileSystem
import FTFoundation
import UniformTypeIdentifiers

/// How a file of the filmstrip was clicked, as a list takes its clicks: a plain click selects it alone, a ⌘-click adds
/// it to the selection or takes it out, a ⇧-click extends the selection to it.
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
/// small preview with its tags, the file shown ringed in the accent, and the rest of the selection ringed more
/// lightly. A click selects that file (with ⌘ or ⇧, as a list's), and a right-click opens the list's menu for it.
/// It never takes the keyboard, which stays the viewer's. Only the places on
/// screen and a screen's width either side are drawn and asked for their previews, which come from the Icons view's
/// cache of Quick Look's previews, so a folder of thousands costs what a screen of it does.
final class FilmstripView: NSView {
    static let place: CGFloat = 64
    static let gap: CGFloat = 6
    static let inset: CGFloat = 10
    /// The room above and below a place.
    static let padding: CGFloat = 5
    /// The line along its top.
    static let border: CGFloat = 1
    static let height: CGFloat = border + padding + place + padding

    /// Where `count` tags go in `place`: its top right corner, on a dark backdrop, whatever the place draws, so the
    /// tags along the strip line up, as a file's icon fills its place and a picture may not.
    static func tagBackdrop(in place: NSRect, count: Int) -> NSRect {
        let width = TagDotsView.width(count: count) + tagPadding * 2
        let height = TagDotsView.diameter + tagPadding * 2
        return NSRect(x: place.maxX - tagInset - width, y: place.minY + tagInset, width: width, height: height)
    }

    /// Between the tags' backdrop and the place's corner.
    static let tagInset: CGFloat = 6
    /// Between the tags and the edge of their backdrop.
    static let tagPadding: CGFloat = 3

    /// A file was clicked: its place in `items`, and how.
    var onChoose: (Int, FilmstripClick) -> Void = { _, _ in }
    /// A file was right-clicked, by its place in `items`: its menu.
    var onMenu: (Int) -> NSMenu? = { _ in nil }
    /// The strip's empty part was right-clicked, past its files, above or below them: the list's background menu.
    var onBackgroundMenu: () -> NSMenu? = { nil }
    /// An item was double-clicked, by its place in `items`, after its first click chose it.
    var onOpen: (Int) -> Void = { _ in }
    /// An item was pressed and the pointer moved away with the button down: a drag of it, or of the selection it was
    /// in before the press (`selected`), begins from the event; whether a drag session began.
    var onBeginDrag: (_ index: Int, _ event: NSEvent, _ selected: Bool) -> Bool = { _, _, _ in false }
    /// The places on screen, and a screen's width either side, as they come into view: their tags are asked for.
    var onShown: (Range<Int>) -> Void = { _ in }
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
        strip.onBackgroundMenu = { [weak self] in self?.onBackgroundMenu() }
        strip.onOpen = { [weak self] index in self?.onOpen(index) }
        strip.onBeginDrag = { [weak self] index, event, selected in self?.onBeginDrag(index, event, selected) ?? false }
        // Only while the strip shows: hidden (F off), its places' tags aren't asked for.
        strip.onShown = { [weak self] range in
            guard let self, !self.isHidden else { return }
            self.onShown(range)
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    var items: [FilmstripItem] { strip.items }
    var current: Int? { strip.current }

    /// The middle of the place of the item at `index`, in the window's coordinates, where a press on it goes.
    func windowPoint(of index: Int) -> NSPoint {
        let place = strip.rect(of: index)
        return strip.convert(NSPoint(x: place.midX, y: place.midY), to: nil)
    }

    /// The strip's own view, which takes the presses on its items.
    var pressTarget: NSView { strip }

    /// The place of the item under `point`, in the window's coordinates, the near half of the gap on either side with
    /// it; nil off the strip or past the items.
    func index(atWindowPoint point: NSPoint) -> Int? {
        guard !isHidden, bounds.contains(convert(point, from: nil)) else { return nil }
        return strip.index(at: strip.convert(point, from: nil))
    }
    /// The places of the rest of the selection, ringed more lightly than the current one.
    var members: IndexSet { strip.members }

    /// The tags of the items at these places are now these: their dots are drawn again, nothing else changing (the
    /// previews, the scroll).
    func retag(_ changes: [(index: Int, colors: [FinderTagColor])]) { strip.retag(changes) }

    /// The place a drag of files is over, a folder taking them, and what a drop would do: drawn as a list draws its
    /// drop target; nil for none.
    var dropMark: (index: Int, state: DropTargetState)? {
        get { strip.dropMark }
        set { strip.dropMark = newValue }
    }
    /// The place of Compare's select, marked with a small "S"; nil outside Compare.
    var selectMark: Int? { strip.selectMark }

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
    /// the places of the rest of the selection.
    func show(_ items: [FilmstripItem], current: Int?, members: IndexSet = [], selectMark: Int? = nil) {
        // Other items: a new list. Of the same folder (items came or went, another order, a filter), the previews of
        // the items still listed stay, and the file that was shown stays where it was on screen; of another, its
        // previews are asked for anew and the file shown is in its middle. The same items with other tags: their dots
        // drawn again, the previews and the scroll kept.
        let changed = !items.elementsEqual(strip.items) { $0.path == $1.path && $0.icon == $1.icon }
        var anchor: (path: String, offset: CGFloat)?
        var sameFolder = false
        if changed {
            let before = strip.items
            if let shown = strip.current, before.indices.contains(shown) {
                anchor = (before[shown].path, strip.rect(of: shown).minX - scroll.contentView.bounds.minX)
            }
            let listedBefore = Set(before.lazy.map(\.path))
            sameFolder = items.contains { listedBefore.contains($0.path) }
            strip.show(items, sameFolder: sameFolder)
            listsShown += 1
        } else if items != strip.items {
            strip.retag(all: items)
        }
        let moved = current != strip.current
        strip.current = current
        strip.members = members
        strip.selectMark = selectMark
        if changed {
            layoutStrip()
            if sameFolder, scroll.contentView.bounds.width > 0, !centersOnLayout {
                if let anchor, let place = items.firstIndex(where: { $0.path == anchor.path }) {
                    move(to: strip.rect(of: place).minX - anchor.offset, animated: false)
                }
                followCurrent()
            } else {
                centerCurrent()
            }
        } else if moved {
            followCurrent()
        }
        // Before the strip has its width, the places it would ask for are the first ones, not those around the file
        // shown: it asks once laid out (`layout`).
        if !centersOnLayout { strip.askForShown() }
    }

    /// The files at `paths` (nil: any) may have changed on disk though nothing listed of them did: their previews are
    /// checked against them again, the ones kept shown until then.
    func filesChanged(_ paths: Set<DiskPath>?) { strip.picturesChanged(paths) }

    /// Rings `current` among the files shown already, and the rest of the selection at `members`, the strip moving only as
    /// the current one nears an edge: a step costs the same in a folder of thousands.
    func ring(_ current: Int?, members: IndexSet = [], selectMark: Int? = nil) {
        strip.members = members
        strip.selectMark = selectMark
        guard current != strip.current else { return }
        strip.current = current
        followCurrent()
        strip.askForShown()
    }

    private func layoutStrip() {
        let width = Self.inset * 2 + CGFloat(strip.items.count) * (Self.place + Self.gap) - Self.gap
        strip.frame = NSRect(x: 0, y: 0, width: max(width, scroll.bounds.width), height: Self.height - Self.border)
        strip.needsDisplay = true
    }

    /// The file shown in the middle, as far as the strip goes, at once; once the strip has a width, if it has none yet.
    private func centerCurrent() {
        guard let current = strip.current else {
            // Nothing to put in the middle: nothing waits for the strip's width either.
            centersOnLayout = false
            return
        }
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
        scroll.frame = NSRect(x: 0, y: Self.border, width: bounds.width, height: bounds.height - Self.border)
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
        NSRect(x: 0, y: 0, width: bounds.width, height: Self.border).fill()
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

    /// The place at `index`, in this view's coordinates, for a test.
    func placeRect(of index: Int) -> NSRect { strip.convert(strip.rect(of: index), to: self) }

    /// The part of this view its strip shows, under the line along its top, for a test.
    var shownRect: NSRect { scroll.convert(scroll.contentView.frame, to: self) }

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
            guard !retagging else { return }
            tags = [:]
            dropMark = nil
            for handle in loads.values { handle.cancel() }
            loads = [:]
            for handle in iconLoads.values { handle.cancel() }
            iconLoads = [:]
            guard keepsListing else {
                previews = [:]
                standIns = []
                listing = NSObject()
                return
            }
            // The same folder: the previews of the items still listed stay, checked against their files as the
            // folder's changes say (`picturesChanged`), not each again as for a folder read anew.
            // One of another kind at the same path (a file replaced by a folder) has none of the old one's.
            let before = Dictionary(oldValue.lazy.map { ($0.path, $0.icon) }) { first, _ in first }
            let listed = Set(items.lazy.filter { before[$0.path] == $0.icon }.map(\.path))
            previews = previews.filter { listed.contains($0.key) }
            standIns = standIns.filter { listed.contains($0) }
        }
    }

    /// Items given anew of the folder shown already, whose previews stay (`show(_:sameFolder:)`).
    private var keepsListing = false

    /// Shows `next`: of the folder shown already (`sameFolder`), keeping the previews of the items still listed;
    /// otherwise as a new list, each preview asked for anew and checked against its file.
    func show(_ next: [FilmstripItem], sameFolder: Bool) {
        // An item that came, of a name not listed before or listed as another kind, may be another file than one
        // that had that name (one moved to the Trash and another put in its place): its preview kept is checked
        // against it, as for a folder read anew.
        if sameFolder {
            let before = Dictionary(items.lazy.map { ($0.path, $0.icon) }) { first, _ in first }
            let came = Set(next.lazy.filter { before[$0.path] != $0.icon }.map { DiskPath($0.path) })
            if !came.isEmpty { store.markChanged(came) }
        }
        keepsListing = sameFolder
        items = next
        keepsListing = false
    }
    var iconStore: FileIconStore?
    var current: Int? {
        didSet { if current != oldValue { needsDisplay = true } }
    }
    var members: IndexSet = [] {
        didSet { if members != oldValue { needsDisplay = true } }
    }
    var selectMark: Int? {
        didSet { if selectMark != oldValue { needsDisplay = true } }
    }
    /// The tags of places read after the items were given, by place: drawn in place of the items' own.
    private var tags: [Int: [FinderTagColor]] = [:]
    /// The items given anew with only their tags changed: nothing they had (previews, loads) is let go.
    private var retagging = false
    var dropMark: (index: Int, state: DropTargetState)? {
        didSet {
            guard dropMark?.index != oldValue?.index || dropMark?.state != oldValue?.state else { return }
            for index in [oldValue?.index, dropMark?.index].compactMap({ $0 }) where items.indices.contains(index) {
                setNeedsDisplay(rect(of: index).insetBy(dx: -2, dy: -2))
            }
        }
    }

    func retag(_ changes: [(index: Int, colors: [FinderTagColor])]) {
        for change in changes where items.indices.contains(change.index) {
            tags[change.index] = change.colors
            setNeedsDisplay(rect(of: change.index).insetBy(dx: -2, dy: -2))
        }
    }

    func retag(all next: [FilmstripItem]) {
        retagging = true
        items = next
        retagging = false
        tags = [:]
        needsDisplay = true
    }
    var onChoose: (Int, FilmstripClick) -> Void = { _, _ in }
    var onMenu: (Int) -> NSMenu? = { _ in nil }
    var onBackgroundMenu: () -> NSMenu? = { nil }
    var onOpen: (Int) -> Void = { _ in }
    var onBeginDrag: (Int, NSEvent, Bool) -> Bool = { _, _, _ in false }
    var onShown: (Range<Int>) -> Void = { _ in }
    private(set) var previews: [String: NSImage] = [:]
    /// The places whose preview drawn is the Preview views', until the strip's own comes.
    private var standIns: Set<String> = []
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
            y: FilmstripView.padding, width: FilmstripView.place, height: FilmstripView.place)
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
        if !range.isEmpty { onShown(range) }
        let wanted = Set(items[range].map(\.path))
        for (path, handle) in loads where !wanted.contains(path) {
            handle.cancel()
            loads[path] = nil
        }
        if previews.keys.contains(where: { !wanted.contains($0) }) {
            previews = previews.filter { wanted.contains($0.key) }
        }
        let size = ThumbnailStore.pixelSize(forIconSize: Double(FilmstripView.place))
        // The places on screen first, outward from the file shown (or from the nearest place on screen to it), then
        // those either side of the screen: the store makes them in the order asked.
        let clip = (superview as? NSClipView)?.bounds ?? visibleRect
        let step = FilmstripView.place + FilmstripView.gap
        let first = max(range.lowerBound, Int(((clip.minX - FilmstripView.inset) / step).rounded(.down)))
        let last = min(range.upperBound - 1, Int(((clip.maxX - FilmstripView.inset) / step).rounded(.down)))
        let onScreen = first <= last ? first...last : nil
        let middle =
            onScreen.map { screen in
                current.map { min(max($0, screen.lowerBound), screen.upperBound) } ?? screen.lowerBound
            } ?? range.lowerBound
        let order = range.sorted {
            let (a, b) = (onScreen?.contains($0) == true, onScreen?.contains($1) == true)
            return a != b ? a : abs($0 - middle) < abs($1 - middle)
        }
        for index in order where previews[items[index].path] == nil && loads[items[index].path] == nil {
            let item = items[index]
            loads[item.path] = store.load(path: item.path, kind: item.kind, size: size, listing: listing) {
                [weak self] picture in
                guard let self, self.items.indices.contains(index), self.items[index].path == item.path else { return }
                let standIn = self.standIns.remove(item.path) != nil
                guard let picture else {
                    // None of the strip's own: a stand-in drawn meanwhile goes, for the kind's icon.
                    if standIn {
                        self.previews[item.path] = nil
                        self.setNeedsDisplay(self.rect(of: index).insetBy(dx: -4, dy: -4))
                    }
                    return
                }
                self.previews[item.path] = picture.image
                self.setNeedsDisplay(self.rect(of: index).insetBy(dx: -4, dy: -4))
            }
            // The Preview views' own preview of it, kept already, is drawn until the strip's comes, rather than its
            // kind's icon: coming from Preview Grid or Rows, the strip's first frame has the pictures. Only while the
            // strip's own is being made: a file the store makes none of keeps its icon.
            if previews[item.path] == nil, store.wasAsked(path: item.path),
                let kept = PreviewThumbnails.store.loadedPicture(forPath: item.path)
            {
                previews[item.path] = kept.image
                standIns.insert(item.path)
            }
        }
        if range != drawnRange {
            drawnRange = range
            needsDisplay = true
        }
    }

    /// The previews of `changed` are asked for again: those on screen now, the old ones shown until the new come, and
    /// the others once they come on screen.
    func picturesChanged(_ changed: Set<DiskPath>?) {
        // Their files didn't change, only what is beside them: the previews kept are checked again all the same. Nil:
        // any file may have, and the strip keeps previews only of the places shown, which are asked for again.
        store.markChanged(changed)
        func isChanged(_ path: String) -> Bool { changed?.contains(DiskPath(path)) ?? true }
        for (path, handle) in loads where isChanged(path) {
            handle.cancel()
            loads[path] = nil
        }
        let range = shownRange
        if let changed {
            for (index, item) in items.enumerated()
            where !range.contains(index) && changed.contains(DiskPath(item.path)) {
                previews[item.path] = nil
            }
        } else {
            let shown = Set(items[range].lazy.map(\.path))
            previews = previews.filter { shown.contains($0.key) }
        }
        let size = ThumbnailStore.pixelSize(forIconSize: Double(FilmstripView.place))
        for index in range where isChanged(items[index].path) {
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
            let drop = dropMark.flatMap { $0.index == index ? $0.state : nil }
            if let drop {
                let look = DropHighlight.iconLook(drop, theme: AppearanceModel.shared.theme)
                NSColor(look.fill).setFill()
                NSBezierPath(roundedRect: place, xRadius: 6, yRadius: 6).fill()
            }
            let picture = picture(of: item)
            let drawn = Self.fitted(picture.size, in: place.insetBy(dx: 3, dy: 3))
            picture.draw(in: drawn, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            if index == current {
                let ring = NSBezierPath(roundedRect: place.insetBy(dx: 1, dy: 1), xRadius: 5, yRadius: 5)
                ring.lineWidth = 2.5
                accent.setStroke()
                ring.stroke()
            } else if members.contains(index) {
                // Another of the selection, not the lead: the accent's ring, thinner and lighter.
                let ring = NSBezierPath(roundedRect: place.insetBy(dx: 1.5, dy: 1.5), xRadius: 5, yRadius: 5)
                ring.lineWidth = 1.5
                accent.withAlphaComponent(0.55).setStroke()
                ring.stroke()
            }
            if index == selectMark { drawSelectMark(in: place, accent: accent) }
            if let drop {
                let look = DropHighlight.iconLook(drop, theme: AppearanceModel.shared.theme)
                let edge = NSBezierPath(
                    roundedRect: place.insetBy(dx: look.edgeWidth / 2, dy: look.edgeWidth / 2), xRadius: 6, yRadius: 6)
                edge.lineWidth = look.edgeWidth
                NSColor(look.edge).setStroke()
                edge.stroke()
            }
            let tagColors = tags[index] ?? item.tagColors
            // On the place's corner, whatever it draws. The dots are round, so drawn in the flipped strip they look as
            // they would upright.
            if !tagColors.isEmpty,
                let dots = TagDotsView.picture(
                    tagColors, scale: window?.backingScaleFactor ?? 2, appearance: effectiveAppearance)
            {
                let backdrop = FilmstripView.tagBackdrop(in: place, count: tagColors.count)
                NSColor.black.withAlphaComponent(0.35).setFill()
                NSBezierPath(roundedRect: backdrop, xRadius: backdrop.height / 2, yRadius: backdrop.height / 2).fill()
                let padding = FilmstripView.tagPadding
                NSGraphicsContext.current?.cgContext.draw(
                    dots, in: backdrop.insetBy(dx: padding, dy: padding))
            }
        }
    }

    /// Compare's select: a small "S" on the accent in the place's top left corner, as Lightroom marks its select, the
    /// candidate having the accent's ring.
    private func drawSelectMark(in place: NSRect, accent: NSColor) {
        let side: CGFloat = 16
        let badge = NSRect(x: place.minX + 2, y: place.minY + 2, width: side, height: side)
        accent.setFill()
        NSBezierPath(roundedRect: badge, xRadius: 4, yRadius: 4).fill()
        // White on the accent, black on a light one (Yellow), as the system writes on an accent.
        let rgb = accent.usingColorSpace(.sRGB)
        let light = rgb.map { 0.2126 * $0.redComponent + 0.7152 * $0.greenComponent + 0.0722 * $0.blueComponent > 0.6 }
        let letter = NSAttributedString(
            string: "S",
            attributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: .bold),
                .foregroundColor: light == true ? NSColor.black : NSColor.white,
            ])
        let size = letter.size()
        letter.draw(at: NSPoint(x: badge.midX - size.width / 2, y: badge.midY - size.height / 2))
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

    /// A press chooses at once, as a list's does, but a plain press on one of several selected waits for the button
    /// to go up, so the whole selection can be dragged; the pointer moved with the button down drags the selection, or
    /// the item pressed alone.
    override func mouseDown(with event: NSEvent) {
        // ⌃-click is a right-click, as in a list.
        if event.modifierFlags.contains(.control) {
            if let menu = menu(for: event) { NSMenu.popUpContextMenu(menu, with: event, for: self) }
            return
        }
        guard let index = index(at: convert(event.locationInWindow, from: nil)) else { return }
        // The second click of a plain double-click opens what the first chose, as a list's does.
        let click = FilmstripClick(event.modifierFlags)
        if event.clickCount == 2, click == .plain { return onOpen(index) }
        let selected = index == current || members.contains(index)
        let waits = click == .plain && selected && !members.isEmpty
        if !waits { onChoose(index, click) }
        let start = event.locationInWindow
        while let window, let next = PointerTracker.next(in: window, matching: [.leftMouseUp, .leftMouseDragged]) {
            guard next.type == .leftMouseDragged else {
                if waits { onChoose(index, click) }
                return
            }
            let here = next.locationInWindow
            if hypot(here.x - start.x, here.y - start.y) >= DragSelection.threshold {
                _ = onBeginDrag(index, next, selected)
                return
            }
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let index = index(at: convert(event.locationInWindow, from: nil)) else { return onBackgroundMenu() }
        return onMenu(index)
    }

    /// The place of the file at `point`, the near half of the gap on either side with it; nil past the files.
    func index(at point: NSPoint) -> Int? {
        let step = FilmstripView.place + FilmstripView.gap
        // Each file's place reaches half the gap on either side of it.
        let index = Int(((point.x - FilmstripView.inset + FilmstripView.gap / 2) / step).rounded(.down))
        guard items.indices.contains(index), rect(of: index).insetBy(dx: -FilmstripView.gap / 2, dy: -8).contains(point)
        else { return nil }
        return index
    }
}

#if DEBUG
    extension FilmstripView {
        /// The previews drawn of the items, and the strip's background, for `ViewerOpeningProbe`.
        var probeState: String {
            "\(isHidden ? "hidden" : "shown") previews \(strip.previews.count)/\(strip.items.count) bg \(ViewerOpeningProbe.hex(background))"
        }
    }
#endif
