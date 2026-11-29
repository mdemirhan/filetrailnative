// The Previews view: the folder's pictures as large previews, in a grid of squares or in rows that keep each
// picture's shape, with captions, over a background of its own; a store of previews that keeps under a memory limit
import AppKit
import FTFileSystem
import FTFoundation

/// The previews of the Previews view: large ones, so they are kept apart from the Icons view's (List and Compact List
/// show only icons) under a budget of memory of their own on this Mac (`ThumbnailStore.previewMemoryLimit`). They go a
/// little after the last pane that shows the Previews view is gone, and half or all of them when macOS is short of
/// memory. Those scrolled far away, or let go, are asked of Quick Look again, whose cache on disk makes that cheap.
@MainActor
enum PreviewThumbnails {
    static let memoryLimit = ThumbnailStore.previewMemoryLimit(
        physicalMemory: ProcessInfo.processInfo.physicalMemory)
    /// A camera's RAWs are read by ImageIO, everything else by Quick Look (`RawPreviewRenderer`).
    static let store = ThumbnailStore(
        provider: FileThumbnailService(renderer: RawPreviewRenderer()), memoryLimit: memoryLimit,
        previewsAliasesOriginals: true)

    /// The panes that show the Previews view now: the previews go once there are none.
    static let panes = PreviewPanes { store.dropCached() }
}

/// Counts the panes that show the Previews view, and lets go of what they shared once the last one is gone: after a
/// short while, so that a change to another view and back, or to another folder's tab, asks for nothing again.
/// Nothing waits while a pane shows the view, or once they were let go.
@MainActor
final class PreviewPanes {
    /// How long after the last pane went.
    var delay: TimeInterval = 10
    private(set) var shown = 0
    private var letGo: DispatchWorkItem?
    private let drop: @MainActor () -> Void

    init(drop: @escaping @MainActor () -> Void) {
        self.drop = drop
    }

    /// Whether it is waiting to let go.
    var isWaiting: Bool { letGo != nil }

    func appeared() {
        shown += 1
        letGo?.cancel()
        letGo = nil
    }

    func disappeared() {
        shown = max(0, shown - 1)
        guard shown == 0 else { return }
        letGo?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.shown == 0 else { return }
                self.letGo = nil
                self.drop()
            }
        }
        letGo = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }
}

/// The folder's files as large previews that scroll down as the other views do (`PreviewPlaces`): in Grid, square
/// places of the pane's size, each picture whole in its own; in Rows, every picture at the row's height in its own
/// shape, the rows filling the pane's width. Each place shows its picture's average color at once and the picture
/// fades in over it. The caption, the picture's format and its tags are drawn on or under it. Everything else is the
/// Icons view's: selection, keys, drags, rename, every command.
final class PreviewsViewController: IconViewController {
    override var navigationViewMode: ExplorerViewMode { .previews }
    override var gridIdentifier: String { "previews.grid" }
    override var itemIdentifier: NSUserInterfaceItemIdentifier { PreviewItem.identifier }

    /// The size, the layout and the captions, as the pane has them.
    private(set) var metrics = PreviewPlaces.Metrics(
        size: AppPreferenceLimits.previewSizeDefault, look: .defaults,
        headerExtent: Double(GroupHeaderView.gridHeight))

    override func metricsChanged() -> Bool {
        let density = host?.columnState.density ?? .standard
        let size = host?.columnState.previewSizes[density] ?? AppPreferenceLimits.previewSizeDefault
        let next = PreviewPlaces.Metrics(
            size: size, look: host?.columnState.previewLook ?? .defaults,
            headerExtent: Double(GroupHeaderView.gridHeight))
        let densityChanged = density != self.density
        guard densityChanged || next != metrics else { return false }
        let resized = next.size != metrics.size || next.layout != metrics.layout
        metrics = next
        if densityChanged { setGrid(density: density, layout: DesignTokens.iconGrid(density: density)) }
        placesCache = nil
        collection.collectionViewLayout?.invalidateLayout()
        // The previews on screen keep their pictures, drawn at each size on the way, and are asked for at the new one
        // once the slider or the pinch rests, rather than made again at every step.
        if resized { sharpenOnceTheSizeRests() }
        return true
    }

    // MARK: The places

    private struct PlacesKey: Equatable {
        var count: Int
        var groups: [Int]
        var width: Double
        var metrics: PreviewPlaces.Metrics
        var shapes: Int
    }
    private var placesCache: (key: PlacesKey, places: PreviewPlaces)?
    /// The listing the places were made for: another (the folder read again) makes them again.
    private weak var placesListing: NSObject?

    /// The shapes of the pictures known, width over height, by path: read from the files' headers ahead of their
    /// previews, or learned from the previews of what has no header to read (a document Quick Look draws).
    private var shapes: [DiskPath: Double] = [:]
    /// Counts the changes to `shapes`, which lay the places out again.
    private var shapesVersion = 0

    /// The places at a pane this wide.
    func places(width: CGFloat) -> PreviewPlaces {
        let grouped = groups.isEmpty ? nil : groups.map(\.range.count)
        let key = PlacesKey(
            count: entries.count, groups: grouped ?? [], width: Double(width), metrics: metrics,
            shapes: shapesVersion)
        if let cached = placesCache, cached.key == key, placesListing === listing { return cached.places }
        let made = PreviewPlaces(
            metrics: metrics, width: Double(width), aspects: keys.map { shapes[$0] }, groupCounts: grouped)
        placesCache = (key, made)
        placesListing = listing
        return made
    }

    var places: PreviewPlaces { places(width: viewport.width) }

    override func contentSize(viewport: NSSize) -> NSSize {
        NSSize(width: viewport.width, height: places(width: viewport.width).contentHeight)
    }

    override func itemFrame(at index: Int, viewport: NSSize) -> NSRect {
        places(width: viewport.width).place(ofItem: index).map(NSRect.init) ?? .zero
    }

    override func items(in rect: NSRect, viewport: NSSize) -> Range<Int> {
        places(width: viewport.width).items(from: Double(rect.minY), to: Double(rect.maxY))
    }

    /// What an item draws where: its picture's room and its caption, from its own top left corner.
    func itemLook(for entry: DirectoryEntry, key: DiskPath) -> PreviewItemLook? {
        guard let index = indexByPath[key] else { return nil }
        let places = self.places
        guard let place = places.place(ofItem: index), let room = places.picture(ofItem: index) else { return nil }
        func inItem(_ rect: GridRect) -> NSRect {
            NSRect(x: rect.x - place.x, y: rect.y - place.y, width: rect.width, height: rect.height)
        }
        let aspect = shapes[key]
        let fills = metrics.layout == .rows && (aspect.map(PreviewPlaces.aspectRange.contains) ?? true)
        let facts = PreviewFactsCache.shared.facts(of: key, entry) ?? nil
        let details =
            metrics.caption == .details
            ? PreviewCaptionText.details(
                exposure: facts?.exposure, sizeBytes: entry.isDirectoryLike ? nil : host?.sizeBytes(of: entry),
                pages: facts?.pages) : nil
        let badge = showsFormats && isPicture(entry) ? PreviewCaptionText.format(ofExtension: entry.fileExtension) : nil
        return PreviewItemLook(
            picture: inItem(room), captionFrame: places.caption(ofItem: index).map(inItem),
            captionPlace: metrics.captionPlace, captions: metrics.caption, fills: fills,
            centred: metrics.layout == .grid, details: details, badge: badge, lightText: background.wantsLightText)
    }

    // MARK: Shapes

    /// A preview came, and with it the shape of a file whose header said none: the places are laid out again for it,
    /// once the main loop turns, all the shapes learned meanwhile together.
    func pictureShapeKnown(of key: DiskPath, size: NSSize) {
        guard size.width > 0, size.height > 0, shapes[key] == nil else { return }
        shapes[key] = Double(size.width / size.height)
        shapesChanged()
    }

    /// The facts of these files were read: their shapes are taken in, and the places laid out again where one changed.
    private func factsRead(_ read: [DiskPath]) {
        let listed = indexByPath
        var changed = false
        for key in read {
            guard let index = listed[key],
                let aspect = (PreviewFactsCache.shared.facts(of: key, entries[index]) ?? nil)?.aspect
            else { continue }
            if let known = shapes[key], abs(known - aspect) < 0.01 { continue }
            shapes[key] = aspect
            changed = true
        }
        if changed { shapesChanged() }
        // The details shown come with the facts.
        if metrics.caption == .details {
            let keys = Set(read)
            forEachVisibleIndex { item, index in
                if keys.contains(self.keys[index]) { self.refreshLook(of: item, at: index) }
            }
        }
    }

    private var shapesWait = false

    private func shapesChanged() {
        guard !shapesWait else { return }
        shapesWait = true
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.shapesWait = false
                self.layOutAgainKeepingPlace()
            }
        }
    }

    /// The places are laid out again where they are on screen now: the item at the top left stays where it is.
    private func layOutAgainKeepingPlace() {
        let anchor = scrollAnchor()
        shapesVersion += 1
        gridLayout.invalidateLayout()
        placeItems()
        anchor?()
        forEachVisibleIndex { item, index in self.refreshLook(of: item, at: index) }
        positionRenameField()
    }

    /// The facts of the folder's pictures and PDFs, read for the files in view first and then for the rest of the
    /// folder in order, off the main thread ("What the folder on screen needs is read for it, ahead of the scroll").
    private let factsReading = PreviewFactsReading()

    private func readFactsAhead() {
        guard view.window != nil, !entries.isEmpty else {
            factsReading.stop()
            return
        }
        let clip = scroll.contentView.bounds
        let shown = items(in: clip, viewport: clip.size)
        let order = Array(shown) + Array(0..<shown.lowerBound) + Array(shown.upperBound..<entries.count)
        let cache = PreviewFactsCache.shared
        var wanted: [PreviewFactsReading.Wanted] = []
        var known: [DiskPath] = []
        for index in order {
            let entry = entries[index]
            guard !entry.isDirectoryLike, PreviewFacts.kind(ofExtension: entry.fileExtension) != nil else { continue }
            if cache.facts(of: keys[index], entry) != nil {
                known.append(keys[index])
            } else {
                wanted.append(.init(key: keys[index], path: entry.path, stamp: PreviewFactsCache.Stamp(entry)))
            }
        }
        // What was read before, in this pane or another, is taken in at once.
        if !known.isEmpty { factsRead(known) }
        factsReading.read(wanted)
    }

    // MARK: Formats

    /// The listing whether the folder has more than one format was found for.
    private weak var formatsListing: NSObject?
    private var formatsShown = false

    /// Whether the pictures carry their format's badge, to tell a RAW from a JPEG of the same shot: only where the
    /// folder has pictures of more than one format. A document's page says what it is, and its preview's margins
    /// would leave a badge beside it.
    private var showsFormats: Bool {
        if formatsListing === listing { return formatsShown }
        var formats = Set<String>()
        for entry in entries where isPicture(entry) {
            if let format = PreviewCaptionText.format(ofExtension: entry.fileExtension) { formats.insert(format) }
            if formats.count > 1 { break }
        }
        formatsListing = listing
        formatsShown = formats.count > 1
        return formatsShown
    }

    private func isPicture(_ entry: DirectoryEntry) -> Bool {
        !entry.isDirectoryLike && PreviewFacts.kind(ofExtension: entry.fileExtension) == .picture
    }

    // MARK: The background

    /// What is behind the pictures.
    var background: PictureBackground { host?.pictureBackground ?? .window }

    override func pictureBackgroundChanged() {
        applyBackground()
        refreshLook()
        placeGroupHeaders()
    }

    private func applyBackground() {
        root.wantsLayer = true
        root.layer?.backgroundColor = backgroundColor?.cgColor
    }

    /// The background's color; nil for the window's own.
    var backgroundColor: NSColor? { background.color }

    override var groupHeaderBackground: NSColor? { backgroundColor }
    override var groupHeaderLightText: Bool { background.wantsLightText }

    // MARK: Groups

    override func headerFrames(viewport: NSSize) -> [NSRect] {
        guard !groups.isEmpty else { return [] }
        return places(width: viewport.width).groups.map {
            NSRect(x: 0, y: $0.headerTop, width: viewport.width, height: CGFloat(metrics.headerExtent))
        }
    }

    override var groupsEnd: Double { places.contentHeight }
    override var groupedLines: GroupedLines? { nil }
    /// The arrow keys go by the places, grouped or not: in Rows a row holds as many as fit.
    override var groupNavigation: (any GroupNavigation)? { entries.isEmpty ? nil : places }

    // MARK: Keeping the place

    /// A new size or layout, or shapes come in, keeps the item at the top left where it is on screen.
    override func scrollAnchor() -> (() -> Void)? {
        guard !entries.isEmpty else { return nil }
        let clip = scroll.contentView
        let top = Double(clip.bounds.origin.y)
        let before = places
        let shown = before.items(from: top, to: top + Double(clip.bounds.height))
        guard let index = shown.first(where: { (before.place(ofItem: $0)?.maxY ?? 0) > top }),
            let place = before.place(ofItem: index)
        else { return nil }
        let offset = place.y - top
        return { [self] in
            guard let now = places.place(ofItem: index) else { return }
            scrollClamped(to: NSPoint(x: 0, y: now.y - offset))
        }
    }

    /// An item is brought into view by as little a scroll as shows it whole, under the group's title held at the top.
    override func revealOffset(for index: Int) -> NSPoint? {
        let clip = scroll.contentView.bounds
        guard clip.height > 0, let place = places.place(ofItem: index) else { return nil }
        let held = groups.isEmpty ? 0 : metrics.headerExtent
        let top = place.y - held - PreviewPlaces.gap
        let bottom = place.maxY + PreviewPlaces.gap
        var y = Double(clip.origin.y)
        if top < y { y = top } else if bottom > y + Double(clip.height) { y = bottom - Double(clip.height) }
        return NSPoint(x: clip.origin.x, y: max(0, min(y, Double(collection.frame.height - clip.height))))
    }

    override func isWhollyInView(index: Int) -> Bool {
        guard let offset = revealOffset(for: index) else { return false }
        return abs(offset.y - scroll.contentView.bounds.origin.y) <= 1
    }

    // MARK: Keys

    /// The places in a row: Grid's columns; in Rows, as many as the first row holds, which is what a key with nothing
    /// selected starts from.
    override var itemsPerLine: Int {
        metrics.layout == .grid ? places.gridColumns : max(1, places.rows.first?.items.count ?? 1)
    }

    override var pageGeometry: (viewportSize: Double, lineExtent: Double) {
        (Double(scroll.contentView.bounds.height), metrics.size + metrics.captionExtent + PreviewPlaces.gap)
    }

    /// A page key goes by rows, to the item nearest across in the row as far on as a page is.
    override func item(lines: Int, from index: Int, forward: Bool) -> Int? {
        places.item(rows: lines, from: index, forward: forward)
    }

    // MARK: Drag-to-select

    override func marqueeHits(box: DragSelectionBox, sizes: [DiskPath: DragSelectionSize]) -> [DragSelectionHit] {
        places.hits(box: box, entryPaths: entryPaths)
    }

    // MARK: A pinch

    /// The size at the start of a pinch.
    private var pinchStart: Double?

    /// A pinch on the trackpad makes the previews bigger or smaller as the fingers spread or close, as the slider does,
    /// and the size is kept once it ends.
    override func magnify(_ event: NSEvent) -> Bool {
        guard let host else { return false }
        switch event.phase {
        case .began:
            pinchStart = metrics.size
        case .changed:
            let start = pinchStart ?? metrics.size
            pinchStart = start
            host.previewSizePinched(to: start * (1 + Double(event.magnification)), done: false)
        case .ended, .cancelled:
            host.previewSizePinched(to: metrics.size, done: true)
            pinchStart = nil
        default:
            break
        }
        return true
    }

    // MARK: Items

    override func configure(_ item: NSCollectionViewItem, entry: DirectoryEntry, index: Int) {
        (item as? PreviewItem)?.configure(entry: entry, key: keys[index], pane: self)
    }

    override func refreshLook(of item: NSCollectionViewItem, at index: Int) {
        (item as? PreviewItem)?.relook(pane: self, entry: entries[index], key: keys[index])
    }

    /// Most previews come within this; a file that isn't a picture shows its icon if its preview hasn't come by then.
    static var iconWait: TimeInterval = 0.2
    override var iconWait: TimeInterval { Self.iconWait }
    override var thumbnailStore: ThumbnailStore { PreviewThumbnails.store }

    /// Every file's preview, whatever kinds the Icons view leaves without: previews are what the view is for.
    override func showsPreview(of entry: DirectoryEntry) -> Bool {
        thumbnailStore.mayHaveThumbnail(entry.iconEntry.kind)
    }

    /// The kinds the Icons view shows change nothing here.
    override func previewKindsChanged() {}

    // MARK: The pixels asked for

    /// A screen's scale and longer side in points, in place of the window's own: a test's.
    static var screenForTests: (scale: Double, longestSide: Double)?

    /// The pixels a preview is asked for at: a square twice the rows' height in Rows, which a picture up to twice as
    /// wide as it is high fills at the row's height; the place's side in Grid. At most the screen's longer side.
    override var thumbnailPixelSize: Int {
        if let pixelSizeInUse { return pixelSizeInUse }
        // Not kept while the pane is in no window: its screen is not known yet.
        guard view.window != nil else { return pixelSizeForThePane }
        let size = pixelSizeForThePane
        pixelSizeInUse = size
        return size
    }

    /// The size the previews are asked for at now: the pane's, as it was when its size last rested.
    private var pixelSizeInUse: Int?

    private var pixelSizeForThePane: Int {
        let screen = view.window?.screen ?? NSScreen.main
        let scale = Self.screenForTests?.scale ?? Double(screen?.backingScaleFactor ?? 2)
        let side = Self.screenForTests?.longestSide ?? screen.map { Double(max($0.frame.width, $0.frame.height)) }
        let longest = side.map { $0 * scale } ?? 4096
        let box = metrics.layout == .rows ? metrics.size * 2 : metrics.size
        return ThumbnailStore.pixelSize(forPreviewSize: box, scale: scale, limit: Int(longest))
    }

    /// How long a new size rests before its previews are asked for at it.
    static var sizeRest: TimeInterval = 0.25
    private var sharpen: DispatchWorkItem?

    private func sharpenOnceTheSizeRests() {
        // The first size of all is asked for at once.
        guard pixelSizeInUse != nil else { return }
        sharpen?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.sharpen = nil
                guard self.pixelSizeForThePane != self.pixelSizeInUse else { return }
                self.screenChanged()
            }
        }
        sharpen = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.sizeRest, execute: work)
    }

    /// The window moved to a screen with other pixels, or the previews' size rested at another: those on screen are
    /// asked for again at it, each keeping its picture until a sharper one comes, and the others as they come into
    /// view.
    func screenChanged() {
        pixelSizeInUse = nil
        forEachVisibleIndex { item, index in
            (item as? ThumbnailItem)?.loadThumbnail(entries[index], key: keys[index], pane: self)
        }
        dropPrefetches()
        prefetchSoon()
    }

    // MARK: The next pages

    /// The previews asked for ahead of need, by path.
    private var prefetched: [DiskPath: LoadHandle] = [:]
    private var prefetchWaits = false
    /// Whether the pane last scrolled up: the page above is then asked for first.
    private var wentUp = false
    private var lastTop = 0.0

    /// The paths whose previews are asked for ahead of need, for a test.
    var prefetchedPaths: Set<String> { Set(prefetched.keys.lazy.map(\.string)) }

    /// Asks for the page past the one on screen once the items on screen have asked for theirs, so that it shows its
    /// previews as soon as it comes into view.
    private func prefetchSoon() {
        guard !prefetchWaits else { return }
        prefetchWaits = true
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                self?.prefetchWaits = false
                self?.prefetchNextPages()
            }
        }
    }

    /// The previews of the page after the one on screen, the way the pane last went, then of the page before, are
    /// asked for ahead of need: behind every preview on screen, so they never hold one up. Those no longer a page
    /// away are taken back if they have not started.
    func prefetchNextPages() {
        let clip = scroll.contentView.bounds
        var wanted: [Int] = []
        if view.window != nil, !entries.isEmpty, clip.height > 0 {
            let shown = items(in: clip, viewport: clip.size)
            let below = items(
                in: NSRect(x: 0, y: clip.maxY, width: clip.width, height: clip.height), viewport: clip.size)
            let above = items(
                in: NSRect(x: 0, y: clip.minY - clip.height, width: clip.width, height: clip.height),
                viewport: clip.size)
            let after = below.filter { !shown.contains($0) }
            let before = above.filter { !shown.contains($0) }.reversed()
            wanted = wentUp ? before + after : after + before
        }
        let paths = Set(wanted.lazy.map { self.keys[$0] })
        for (path, handle) in prefetched where !paths.contains(path) { handle.cancel() }
        prefetched = prefetched.filter { paths.contains($0.key) }
        let size = thumbnailPixelSize
        for index in wanted where prefetched[keys[index]] == nil {
            let entry = entries[index]
            prefetched[keys[index]] = thumbnailStore.prefetch(
                path: entry.path, kind: entry.iconEntry.kind, size: size, listing: listing)
        }
        for handle in outdated.values { handle.cancel() }
        outdated = [:]
    }

    /// The pane scrolled: the next page is asked for the way it went.
    private func scrolled() {
        let top = Double(scroll.contentView.bounds.origin.y)
        guard top != lastTop else { return }
        wentUp = top < lastTop
        lastTop = top
        prefetchSoon()
    }

    /// The next pages' previews are checked again too.
    override func filesChanged(paths: Set<DiskPath>?) {
        super.filesChanged(paths: paths)
        askAgainForPrefetches()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        prefetchSoon()
        readFactsAhead()
    }

    override func viewDidDisappear() {
        super.viewDidDisappear()
        factsReading.stop()
    }

    /// The folder was read again, or files in it changed: the previews a page away are asked for again, for the
    /// folder as it is now, and only then are the earlier requests taken back. A load under way for a file still a
    /// page away so goes on and answers the new request, rather than being stopped and begun again, which a folder
    /// that keeps changing (a download, a camera's card being copied in) would do to it over and over.
    private func askAgainForPrefetches() {
        for (path, handle) in prefetched {
            outdated[path]?.cancel()
            outdated[path] = handle
        }
        prefetched = [:]
        prefetchSoon()
    }

    /// The requests made before the folder was last read, until the next page is asked for again.
    private var outdated: [DiskPath: LoadHandle] = [:]

    /// Takes back every preview asked for ahead of need: the pane shows other items, or other sizes of them.
    private func dropPrefetches() {
        for handle in prefetched.values { handle.cancel() }
        prefetched = [:]
        for handle in outdated.values { handle.cancel() }
        outdated = [:]
    }

    isolated deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        sharpen?.cancel()
        for handle in prefetched.values { handle.cancel() }
        for handle in outdated.values { handle.cancel() }
        if isCounted { PreviewThumbnails.panes.disappeared() }
    }

    /// Drawn again whole: the places of every item after one put in or taken out move.
    override func apply(_ change: ListChange) -> Bool { false }

    /// Its pages ahead are its own (`prefetchNextPages`).
    override var asksForThePageAhead: Bool { false }
    override var fitsNamesAhead: Bool { false }

    override func reload(scrollToTop: Bool) {
        super.reload(scrollToTop: scrollToTop)
        let listed = indexByPath
        shapes = shapes.filter { listed[$0.key] != nil }
        askAgainForPrefetches()
        readFactsAhead()
    }

    override func columnsChanged() {
        super.columnsChanged()
        // The previews come at another size now: those asked for ahead at the old one are asked for again.
        dropPrefetches()
        prefetchSoon()
    }

    // MARK: Rename

    /// The rename field goes where the caption is, or over the picture's foot with no caption: as wide as the place.
    override func renameFrame(at index: Int) -> NSRect {
        let places = self.places
        guard let place = places.place(ofItem: index), let picture = places.picture(ofItem: index) else {
            return super.renameFrame(at: index)
        }
        let height = CGFloat(style.renameHeight)
        let top =
            places.caption(ofItem: index).map { CGFloat($0.y) - 2 }
            ?? CGFloat(picture.maxY) - height - CGFloat(PreviewPlaces.overInset)
        return NSRect(x: CGFloat(place.x), y: top, width: CGFloat(place.width), height: height)
    }

    /// The caption's place is as wide as the picture's: the field wraps there.
    override func renameMaxWidth(base: NSRect) -> CGFloat { base.width }

    /// The name, and how big the file is.
    override func toolTip(for entry: DirectoryEntry) -> String {
        guard !entry.isDirectoryLike, let bytes = host?.sizeBytes(of: entry) else { return entry.name }
        return "\(entry.name)\n\(SizeText.size(bytes))"
    }

    // MARK: View

    private var observers: [any NSObjectProtocol] = []

    override func loadView() {
        super.loadView()
        collection.register(PreviewItem.self, forItemWithIdentifier: PreviewItem.identifier)
        isCounted = true
        PreviewThumbnails.panes.appeared()
        applyBackground()
        factsReading.onRead = { [weak self] read in self?.factsRead(read) }
        let center = NotificationCenter.default
        observers = [
            center.addObserver(
                forName: NSView.boundsDidChangeNotification, object: scroll.contentView, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.scrolled() }
            }
        ]
        // The window's screen: its scale, or another screen altogether.
        for name in [NSWindow.didChangeBackingPropertiesNotification, NSWindow.didChangeScreenNotification] {
            observers.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                    let changed = (note.object as? NSWindow).map(ObjectIdentifier.init)
                    MainActor.assumeIsolated {
                        guard let self, self.isViewLoaded, let window = self.view.window,
                            changed == ObjectIdentifier(window)
                        else { return }
                        self.screenChanged()
                    }
                })
        }
    }

    /// Whether this pane is one of those `PreviewThumbnails.panes` counts: from when it has its view until it is
    /// let go, which a pane is when its tab shows another view or closes.
    private var isCounted = false
}
