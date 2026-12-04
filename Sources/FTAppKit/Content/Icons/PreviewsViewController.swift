// The Previews view: the folder's pictures as large previews, in a grid of squares or in rows that keep each
// picture's shape, with captions, over a background of its own; a store of previews that keeps under a memory limit,
// and a cache of them on disk
import AppKit
import FTFileSystem
import FTFoundation

/// The previews of the Previews view: large ones, so they are kept apart from the Icons view's (List and Compact List
/// show only icons) under a budget of memory of their own on this Mac (`ThumbnailStore.previewMemoryLimit`), and kept
/// on disk too (`PreviewDiskCache`), so a folder seen before, in this run or an earlier one, shows its pictures at once.
/// Pictures are read by ImageIO, everything else by Quick Look (`PicturePreviewRenderer`). They go from memory a little
/// after the last pane that shows the Previews view is gone, and half or all of them when macOS is short of memory.
/// Settings → General ▸ Use more memory, disk and processor for speed sets the budgets (`apply`).
@MainActor
enum PreviewThumbnails {
    /// The setting the budgets follow now.
    private(set) static var memory = MemoryForSpeed.standard

    /// The pictures kept on disk: in the app's caches folder, or a folder of the process's own where the process isn't
    /// the app (a test's), or `FILETRAIL_PREVIEWS_CACHE` where that is set (a timed run's).
    static let diskCache = PreviewDiskCache(directory: diskCacheDirectory, limit: memory.previewDiskLimit)

    /// The turns sidecars give RAWs, as their facts are read: their pictures are made turned, and a new turn makes one
    /// again (`SidecarTurns`).
    nonisolated static let sidecarTurns = SidecarTurns()

    /// A picture's version: its file's and the turn it is made with. A sidecar rewritten with the same turn, as
    /// Lightroom does every few seconds while a picture is edited, makes nothing again; a new turn does.
    nonisolated static func previewVersion(ofPath path: String, turns: SidecarTurns) -> String? {
        FileThumbnailService.fileVersion(ofPath: path).map { version in
            turns.turn(ofPath: path).map { "\(version):turn\($0)" } ?? version
        }
    }

    static let store = ThumbnailStore(
        provider: FileThumbnailService(
            renderer: PicturePreviewRenderer(diskCache: diskCache, turn: { sidecarTurns.turn(ofPath: $0) }),
            version: { previewVersion(ofPath: $0, turns: sidecarTurns) }),
        memoryLimit: ThumbnailStore.previewMemoryLimit(physicalMemory: ProcessInfo.processInfo.physicalMemory),
        previewsAliasesOriginals: true)

    /// The facts of pictures (their shapes above all) kept on disk between launches, beside the pictures, so Rows lays a
    /// folder seen before out once, before any header is read again (`PreviewFactsDiskStore`).
    static let factsDisk = PreviewFactsDiskStore(directory: factsDirectory)

    private static var factsDirectory: DiskPath {
        if let named = ProcessInfo.processInfo.environment["FILETRAIL_PREVIEWS_CACHE"], !named.isEmpty {
            return DiskPath(named + "-facts")
        }
        if Bundle.main.bundleIdentifier == AppStatePaths.bundleID {
            return AppStatePaths.previewsCache().parent.appending("PreviewFacts")
        }
        let temporary =
            DiskPath(urlSpelling: FileManager.default.temporaryDirectory) ?? DiskPath(NSTemporaryDirectory())
        return temporary.appending("filetrail-preview-facts-\(ProcessInfo.processInfo.processIdentifier)")
    }

    private static var diskCacheDirectory: DiskPath {
        if let named = ProcessInfo.processInfo.environment["FILETRAIL_PREVIEWS_CACHE"], !named.isEmpty {
            return DiskPath(named)
        }
        if Bundle.main.bundleIdentifier == AppStatePaths.bundleID { return AppStatePaths.previewsCache() }
        let temporary =
            DiskPath(urlSpelling: FileManager.default.temporaryDirectory) ?? DiskPath(NSTemporaryDirectory())
        return temporary.appending("filetrail-previews-\(ProcessInfo.processInfo.processIdentifier)")
    }

    /// The memory the previews may take now.
    static var memoryLimit: Int { store.memoryLimit }

    /// Follows the setting at once: the memory the previews take, the folders left that are kept, and the disk they
    /// take, which is trimmed to it in the background when lowered.
    static func apply(_ memory: MemoryForSpeed) {
        guard memory != self.memory else { return }
        self.memory = memory
        store.setMemoryLimit(
            ThumbnailStore.previewMemoryLimit(physicalMemory: ProcessInfo.processInfo.physicalMemory, memory: memory))
        store.foldersKept = memory.previewFoldersKept
        diskCache.limit = memory.previewDiskLimit
    }

    /// At launch: the setting, and a walk of the disk cache in the background a while later, once the first window's
    /// pictures are in, trimming it if it passes its limit.
    static func start(_ memory: MemoryForSpeed) {
        apply(memory)
        diskCache.walkSoon()
        factsDisk.walkSoon()
    }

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
    override var navigationViewMode: ExplorerViewMode { host?.shownLayout.view ?? .previewGrid }
    override var gridIdentifier: String { "previews.grid" }
    override var itemIdentifier: NSUserInterfaceItemIdentifier { PreviewItem.identifier }

    /// The size, the layout and the captions, as the pane has them.
    private(set) var metrics = PreviewPlaces.Metrics(
        size: AppPreferenceLimits.previewSizeDefault(.grid), layout: .grid, look: PreviewLooks.defaults.grid,
        headerExtent: Double(GroupHeaderView.gridHeight))

    override func metricsChanged() -> Bool {
        // Each preview view has its own size and captions: the other view brings back those set last in it.
        let layout = host?.shownLayout ?? .grid
        let look = host?.columnState.previewLooks[layout] ?? PreviewLooks.defaults[layout]
        let size = host?.columnState.previewSizes[layout] ?? AppPreferenceLimits.previewSizeDefault(layout)
        let next = PreviewPlaces.Metrics(
            size: size, layout: layout, look: look,
            headerExtent: Double(GroupHeaderView.gridHeight))
        guard next != metrics else { return false }
        let resized = next.size != metrics.size || next.layout != metrics.layout
        metrics = next
        placesCache = nil
        collection.collectionViewLayout?.invalidateLayout()
        // The previews on screen keep their pictures, drawn at each size on the way, and are asked for at the new one
        // once the slider or the pinch rests, rather than made again at every step.
        if resized { sharpenOnceTheSizeRests() }
        // From Grid to Rows while shapes are still to come: the rows wait for them now.
        watchFront()
        return true
    }

    // MARK: The places

    private struct PlacesKey: Equatable {
        /// The entries' version (`entriesVersion`).
        var entries: Int
        var width: Double
        var metrics: PreviewPlaces.Metrics
    }
    private var placesCache: (key: PlacesKey, places: PreviewPlaces)?
    /// Counts the changes to the entries the places are made for: the folder read again, files put in or taken out.
    private var entriesVersion = 0
    /// Whether the shapes, the formats and the facts to read are still to be taken from the entries: the folder was
    /// read again.
    private var entriesToTake = true

    /// The shapes of the pictures known, width over height, in the entries' order, nil where none is known: read from
    /// the files' headers ahead of their previews, or learned from the previews of what has no header to read (a
    /// document Quick Look draws). Changed in place as they come, so that nothing is looked up again for every file.
    private var aspects: [Double?] = []
    /// The shapes learned from previews, by path, while the folder lists their files.
    private var learnedShapes: [DiskPath: Double] = [:]
    /// The items whose shapes are in `aspects` and not yet in the places: those away from the screen wait.
    private var unplacedShapes = IndexSet()

    /// The places at a pane this wide.
    func places(width: CGFloat) -> PreviewPlaces {
        takeEntriesIfNeeded()
        let key = PlacesKey(entries: entriesVersion, width: Double(width), metrics: metrics)
        if let cached = placesCache, cached.key == key { return cached.places }
        let grouped = groups.isEmpty ? nil : groups.map(\.range.count)
        let made = PreviewPlaces(metrics: metrics, width: Double(width), aspects: aspects, groupCounts: grouped)
        placesCache = (key, made)
        // Made with every shape known: the rows stop waiting for those read and not yet placed.
        waiting.subtract(unplacedShapes)
        unplacedShapes = IndexSet()
        return made
    }

    var places: PreviewPlaces { places(width: viewport.width) }

    override func contentSize(viewport: NSSize) -> NSSize {
        NSSize(width: viewport.width, height: places(width: viewport.width).contentHeight)
    }

    override func itemFrame(at index: Int, viewport: NSSize) -> NSRect {
        places(width: viewport.width).place(ofItem: index).map(NSRect.init) ?? .zero
    }

    /// The items shown in `rect`: those of the rows settled (`shownEnd`).
    override func items(in rect: NSRect, viewport: NSSize) -> Range<Int> {
        let placed = placedItems(in: rect, viewport: viewport)
        let end = max(placed.lowerBound, min(placed.upperBound, shownEnd))
        return placed.lowerBound..<end
    }

    /// The items laid out in `rect`, shown or waiting for their row to settle: what is read and asked for ahead.
    private func placedItems(in rect: NSRect, viewport: NSSize) -> Range<Int> {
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
        // In Rows a picture fills a place of its own shape; one that came late into another, or beyond the shapes Rows
        // lays out, is drawn whole inside it.
        let fills = metrics.layout == .rows && room == places.pictureRoom(ofItem: index)
        let facts = PreviewFactsCache.shared.facts(of: key, factsStamp(entry, key: key)) ?? nil
        let details =
            metrics.caption == .details
            ? PreviewCaptionText.details(
                exposure: facts?.exposure, sizeBytes: entry.isDirectoryLike ? nil : host?.sizeBytes(of: entry),
                pages: facts?.pages) : nil
        let badge = showsFormats && isPicture(entry) ? PreviewCaptionText.format(ofExtension: entry.fileExtension) : nil
        return PreviewItemLook(
            picture: inItem(room), place: inItem(places.pictureRoom(ofItem: index) ?? room),
            captionFrame: places.caption(ofItem: index).map(inItem), captionPlace: metrics.captionPlace,
            captions: metrics.caption, fills: fills, details: details, badge: badge,
            rating: isPicture(entry) ? facts?.rating : nil, background: background)
    }

    // MARK: The entries

    private func takeEntriesIfNeeded() {
        if entriesToTake || aspects.count != entries.count { takeEntries() }
    }

    /// What a file's extension says, found once for each extension in a folder.
    private struct ExtensionFacts {
        var kind: PreviewFacts.Kind?
        /// The picture's format's badge.
        var format: String?
        /// How many of the folder's pictures have it.
        var pictures = 0
    }

    /// Takes the folder's files in, before any item is placed: the shapes known of them (from the facts read before,
    /// in this pane or another, and from their previews), so a row is laid out once; the formats of its pictures;
    /// and the files whose facts are still to be read, in order. One look at each file's extension, and one at what
    /// is known of it.
    private func takeEntries() {
        entriesToTake = false
        entriesVersion += 1
        placesCache = nil
        unplacedShapes = IndexSet()
        let cache = PreviewFactsCache.shared
        cache.makeRoom(for: entries.count)
        var slots: [String: Int] = [:]
        var found: [ExtensionFacts] = []
        var shapes: [Double?] = []
        shapes.reserveCapacity(entries.count)
        let learnedBefore = learnedShapes
        var learned: [DiskPath: Double] = [:]
        var wanted: [(index: Int, wanted: PreviewFactsReading.Wanted)] = []
        var waits = IndexSet()
        let takenBefore = turnsTaken
        turnsTaken = [:]
        for (index, entry) in entries.enumerated() {
            let key = keys[index]
            if let stamp = takenBefore[key] { turnsTaken[key] = stamp }
            var aspect: Double?
            if !entry.isDirectoryLike {
                let slot: Int
                if let known = slots[entry.fileExtension] {
                    slot = known
                } else {
                    let kind = PreviewFacts.kind(ofExtension: entry.fileExtension)
                    let format = kind == .picture ? PreviewCaptionText.format(ofExtension: entry.fileExtension) : nil
                    found.append(ExtensionFacts(kind: kind, format: format))
                    slot = found.count - 1
                    slots[entry.fileExtension] = slot
                }
                if let kind = found[slot].kind {
                    if kind == .picture { found[slot].pictures += 1 }
                    let read = factsWanted(entry, key: key)
                    switch cache.known(key, read.stamp) {
                    case .read(let facts):
                        aspect = facts?.aspect
                        if kind == .picture { takeTurn(of: facts, path: entry.path, key: key, stamp: read.stamp) }
                    case .forNow(let facts):
                        // In iCloud only, it has no shape to come for now, or its own without a sidecar in iCloud
                        // only, or the one read of a link: its row doesn't wait for it, and it is read again.
                        aspect = facts?.aspect
                        if kind == .picture, let facts {
                            takeTurn(of: facts, path: entry.path, key: key, stamp: read.stamp)
                        }
                        wanted.append((index, read))
                    case .unknown:
                        wanted.append((index, read))
                        waits.insert(index)
                    }
                }
            }
            if aspect == nil, !learnedBefore.isEmpty, let shape = learnedBefore[key] {
                aspect = shape
                learned[key] = shape
            }
            shapes.append(aspect)
        }
        aspects = shapes
        learnedShapes = learned
        var formats: [String: Int] = [:]
        for facts in found where facts.pictures > 0 {
            if let format = facts.format { formats[format, default: 0] += facts.pictures }
        }
        formatCounts = formats
        factsWanted = wanted
        factsToSend = true
        startSettling(waits)
    }

    // MARK: Rows settled

    /// The items whose shapes are still to come, from the disk or their files' headers. In Rows the first row not
    /// settled (`PreviewPlaces.settledEnd`) and every row after it wait to show, so no row shown moves as shapes come:
    /// the rows fill in from the top as their shapes are read.
    private var waiting = IndexSet()
    /// Whether this listing's rows wait for their shapes: until the pane goes past the rows waiting (a jump deep into a
    /// folder never seen), when they show laid out with the shapes known and move as the rest come, as they did.
    private var settles = true
    private var frontWatched = false
    /// Files put in or changed in place since the folder was listed: their shapes are laid out with the rows after
    /// them, which their coming moved anyway, rather than in their own row alone.
    private var freshKeys = Set<DiskPath>()
    /// How long a file's read may take before the first row waiting on screen shows without its shape: the file is
    /// late, its place a square, and its shape, once it comes, changes its own row alone (`PreviewPlaces.settleLate`).
    /// A file not read yet isn't late: it is behind one that is, and another reader goes on to it (`stuckAfter`).
    static var lateAfter: TimeInterval = 0.5
    /// How long a row takes to move to take a late shape in.
    static var lateMoveDuration: TimeInterval = 0.2

    /// Where the items shown end: in Rows while shapes are to come, before the first row not settled; the end
    /// otherwise.
    var shownEnd: Int {
        guard settles, metrics.layout == .rows, let first = waiting.first else { return entries.count }
        return places.settledEnd(firstWaiting: first)
    }

    /// Whether rows wait for shapes now.
    var isSettling: Bool { settles && metrics.layout == .rows && !waiting.isEmpty }

    /// Whether a shape that came for the item now changes its own row alone (`settleLate`), rather than laying out
    /// the rows from its own on: where those would move what shows. That is where the item shows, or is the picture a
    /// row shown looked at (the first of the first row hidden), and that row is on screen or above it. A file put in
    /// or changed in place lays the rows out, as its coming moved them already; and below the screen nothing seen
    /// moves, so a shape there is laid out as a new layout would, not left in a place of another shape.
    private func takesShapeInItsRow(_ index: Int, key: DiskPath) -> Bool {
        guard settles, metrics.layout == .rows, !freshKeys.contains(key) else { return false }
        let places = self.places
        guard let number = places.row(ofItem: index) else { return false }
        let row = places.rows[number]
        let end = shownEnd
        let looked = index == row.items.lowerBound && number > 0 && places.rows[number - 1].group == row.group
        guard index < end || (index == end && looked) else { return false }
        let first = looked ? number - 1 : number
        return places.rows[first].top < Double(scroll.contentView.bounds.maxY)
    }

    /// A new listing: its rows wait for the shapes of `waits`.
    private func startSettling(_ waits: IndexSet) {
        waiting = waits
        freshKeys = []
        settles = true
        watchFront()
    }

    /// The shapes of these items are placed, or known to change nothing: the rows that waited for them show.
    private func shapesSettled(_ indices: IndexSet) {
        guard !waiting.isEmpty, !waiting.intersection(indices).isEmpty else { return }
        let before = shownEnd
        waiting.subtract(indices)
        showSettledRows(after: before)
    }

    private func showSettledRows(after before: Int) {
        guard shownEnd != before else { return }
        gridLayout.invalidateLayout()
        placeItems()
        prefetchSoon()
    }

    /// Every tenth of a second while rows wait: the first row waiting on screen stops waiting for the files whose reads
    /// have taken `lateAfter`, and a pane gone past the rows waiting stops waiting for them.
    private func watchFront() {
        guard !frontWatched, isSettling, mayReadAhead else { return }
        frontWatched = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.frontWatched = false
                self.checkFront()
                self.watchFront()
            }
        }
    }

    private func checkFront() {
        stopSettlingIfPassed()
        guard isSettling else { return }
        let end = shownEnd
        let clip = scroll.contentView.bounds
        // Below the screen nothing waits on it: it is read before it comes into view.
        guard view.window != nil, clip.height > 0, let place = places.place(ofItem: end), place.y < Double(clip.maxY)
        else { return }
        // Every reader held (a share that stopped answering): the files not read yet won't be either, so they are late
        // too; otherwise only the files whose reads are slow.
        let slow =
            factsReading.isHeld
            ? Set(waiting.filter { $0 < keys.count }.map { keys[$0] })
            : factsReading.stuckFiles(longerThan: .milliseconds(Int(Self.lateAfter * 1000)))
        if !slow.isEmpty { giveUp(at: end, slow: slow) }
    }

    /// The first row waiting stops waiting for the files of `slow` among its pictures and the picture after it: they
    /// are late, and show as squares. The rows after it go on waiting for their own.
    private func giveUp(at end: Int, slow: Set<DiskPath>) {
        guard let number = places.row(ofItem: end) else { return }
        let row = places.rows[number]
        let late = waiting.filter {
            $0 >= end && $0 <= row.items.upperBound && $0 < keys.count && slow.contains(keys[$0])
        }
        guard !late.isEmpty else { return }
        let before = shownEnd
        waiting.subtract(IndexSet(late))
        showSettledRows(after: before)
    }

    /// Gone past the rows waiting (a jump deep into a folder never seen, Back to a place far down it): waiting would
    /// leave the screen empty until every shape above it is read, so the rows show laid out with what is known, and
    /// move as the rest come, as they did before they waited.
    private func stopSettlingIfPassed() {
        guard isSettling, let place = places.place(ofItem: shownEnd) else { return }
        let clip = scroll.contentView.bounds
        guard clip.height > 0, place.y + place.height < Double(clip.minY) else { return }
        settles = false
        waiting = []
        gridLayout.invalidateLayout()
        placeItems()
        prefetchSoon()
        if !unplacedShapes.isEmpty { placeShapesSoon() }
    }

    /// Shapes that came for pictures already shown: each changes its own row alone, the pictures after it in the row
    /// sliding left where it is narrower than its place, or is drawn whole inside its place where it is wider.
    private func settleLate(_ late: [(Int, Double)]) {
        guard !late.isEmpty, let cached = placesCache, cached.key.entries == entriesVersion else { return }
        var places = cached.places
        placesCache = nil
        var changed = IndexSet()
        for (index, aspect) in late { changed.insert(integersIn: places.settleLate(index, aspect: aspect)) }
        placesCache = (cached.key, places)
        guard !changed.isEmpty else { return }
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || view.window == nil
        NSAnimationContext.runAnimationGroup { context in
            context.duration = still ? 0 : Self.lateMoveDuration
            context.allowsImplicitAnimation = !still
            gridLayout.invalidateLayout()
            collection.layoutSubtreeIfNeeded()
        }
        forEachVisibleIndex { item, index in
            if changed.contains(index) { self.refreshLook(of: item, at: index) }
        }
    }

    // MARK: Shapes

    /// A preview came, and with it the shape of a file whose header said none: the places are laid out again for it,
    /// with the other shapes that came meanwhile. A shape learned from an earlier preview gives way to a new one of
    /// another shape, as the file changed (a document edited); one read from the file's header stands.
    func pictureShapeKnown(of key: DiskPath, size: NSSize) {
        takeEntriesIfNeeded()
        guard size.width > 0, size.height > 0, let index = indexByPath[key], aspects.indices.contains(index) else {
            return
        }
        let aspect = Double(size.width / size.height)
        if let known = aspects[index] {
            guard learnedShapes[key] != nil, abs(known - aspect) > 0.01 else { return }
        }
        learnedShapes[key] = aspect
        aspects[index] = aspect
        if takesShapeInItsRow(index, key: key) {
            settleLate([(index, aspect)])
        } else {
            shapesKnown(IndexSet(integer: index))
        }
    }

    /// The facts of these files were read: their shapes are taken in, and the places laid out again where one changed.
    private func factsRead(_ read: [DiskPath]) {
        takeEntriesIfNeeded()
        let listed = indexByPath
        let cache = PreviewFactsCache.shared
        var changed = IndexSet()
        var late: [(Int, Double)] = []
        var known = IndexSet()
        for key in read {
            guard let index = listed[key], aspects.indices.contains(index) else { continue }
            guard let aspect = (cache.facts(of: key, factsStamp(entries[index], key: key)) ?? nil)?.aspect else {
                known.insert(index)
                continue
            }
            // The header's shape stands from now on, whatever a preview showed.
            learnedShapes[key] = nil
            if let had = aspects[index], abs(had - aspect) < 0.01 {
                known.insert(index)
                continue
            }
            aspects[index] = aspect
            // A row shown keeps its place: the picture takes its shape in it alone.
            if takesShapeInItsRow(index, key: key) { late.append((index, aspect)) } else { changed.insert(index) }
            freshKeys.remove(key)
        }
        settleLate(late)
        shapesKnown(changed)
        takeTurns(read)
        // The rows waiting for these, whose shapes change nothing, may show now.
        if !known.isEmpty { shapesSettled(known) }
        // The details shown come with the facts, and the stars: only the items in view whose details or rating these
        // change are drawn again, and of those only the parts that changed.
        let keys = Set(read)
        let details = metrics.caption == .details
        forEachVisibleIndex { item, index in
            let key = self.keys[index]
            guard keys.contains(key) else { return }
            if details || self.ratingChanged(of: item, at: index, key: key) { self.refreshLook(of: item, at: index) }
        }
    }

    /// Shapes came: those of items near the screen are placed once the main loop turns; the others wait until the
    /// scroll rests, and are placed at most once a second, so that a folder whose shapes are being read doesn't lay
    /// itself out ten times a second for items no one sees.
    private func shapesKnown(_ indices: IndexSet) {
        guard !indices.isEmpty else { return }
        unplacedShapes.formUnion(indices)
        // Rows wait for these to show: those within a screen of the view placed at once, out of sight, so the rows show
        // as soon as they settle; those further away as when nothing waits, so a folder being read doesn't lay itself
        // out ten times a second for rows no one sees.
        if isSettling {
            let near = unplacedShapes.intersection(IndexSet(integersIn: itemsNearTheScreen))
            if !near.isEmpty { placeShapes(near) }
            placeFarShapesLater()
            return
        }
        placeShapesSoon()
    }

    /// How long the shapes of items away from the screen wait to be placed, at the most often, and how long the scroll
    /// rests before they are.
    static var farShapesWait: TimeInterval = 1
    static var scrollRest: TimeInterval = 0.2

    private var nearShapesWait = false
    private var farShapesWaits = false
    private var lastFarShapes: TimeInterval?
    /// When the pane last scrolled, by `ProcessInfo.systemUptime`.
    private var lastScrolled: TimeInterval = 0

    /// In view, and a screen above and below.
    private var itemsNearTheScreen: Range<Int> {
        let clip = scroll.contentView.bounds
        guard clip.height > 0 else { return 0..<0 }
        return placedItems(in: clip.insetBy(dx: 0, dy: -clip.height), viewport: clip.size)
    }

    private func placeShapesSoon() {
        guard !unplacedShapes.isEmpty else { return }
        guard !nearShapesWait, unplacedShapes.intersects(integersIn: itemsNearTheScreen) else {
            placeFarShapesLater()
            return
        }
        nearShapesWait = true
        // At most once in `nearShapesEvery`: the files in view are told of as soon as they are read, which while the
        // pane scrolls into files not read yet is many times a second.
        let now = ProcessInfo.processInfo.systemUptime
        let wait = max(0, lastNearShapes + Self.nearShapesEvery - now)
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.nearShapesWait = false
                self.lastNearShapes = ProcessInfo.processInfo.systemUptime
                self.placeShapes(self.unplacedShapes.intersection(IndexSet(integersIn: self.itemsNearTheScreen)))
                self.placeFarShapesLater()
            }
        }
    }

    /// How often the shapes of the items near the screen are placed, at most.
    static var nearShapesEvery: TimeInterval = 0.1
    private var lastNearShapes: TimeInterval = 0

    private func placeFarShapesLater() {
        guard !farShapesWaits, !unplacedShapes.isEmpty else { return }
        farShapesWaits = true
        let now = ProcessInfo.processInfo.systemUptime
        let wait = max(
            lastFarShapes.map { Self.farShapesWait - (now - $0) } ?? Self.farShapesWait,
            Self.scrollRest - (now - lastScrolled), 0)
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.farShapesWaits = false
                guard !self.unplacedShapes.isEmpty else { return }
                // Still scrolling: once it rests.
                if ProcessInfo.processInfo.systemUptime - self.lastScrolled < Self.scrollRest {
                    self.placeFarShapesLater()
                    return
                }
                self.lastFarShapes = ProcessInfo.processInfo.systemUptime
                self.placeShapes(self.unplacedShapes)
            }
        }
    }

    /// Whether shapes taken in wait to be placed, for a test.
    var hasUnplacedShapes: Bool { !unplacedShapes.isEmpty }

    /// Places the shapes of these items: the rows they move are laid out again where they are on screen now, the
    /// item at the top left staying where it is, and the items whose places or pictures changed are drawn again.
    private func placeShapes(_ wanted: IndexSet) {
        let indices = wanted.intersection(unplacedShapes)
        guard !indices.isEmpty else { return }
        unplacedShapes.subtract(indices)
        defer { shapesSettled(indices) }
        // No places yet: they are made with every shape known.
        guard let key = placesCache?.key, key.entries == entriesVersion else { return }
        let anchor = metrics.layout == .rows ? scrollAnchor() : nil
        guard var places = placesCache?.places else { return }
        // Changed in place: the cache lets go of its copy first.
        placesCache = nil
        let redrawn = places.reshape(
            indices.map { (index: $0, aspect: aspects.indices.contains($0) ? aspects[$0] : nil) })
        placesCache = (key, places)
        guard !redrawn.isEmpty else { return }
        // Drawn again: the items whose shapes changed, and those of the rows laid out again that changed size; the
        // others only move.
        var sizes: [Int: NSSize] = [:]
        forEachVisibleIndex { item, index in
            if redrawn.contains(index) { sizes[index] = item.view.frame.size }
        }
        if metrics.layout == .rows {
            gridLayout.invalidateLayout()
            placeItems()
            anchor?()
        }
        forEachVisibleIndex { item, index in
            guard redrawn.contains(index) else { return }
            if indices.contains(index) || sizes[index] != item.view.frame.size { self.refreshLook(of: item, at: index) }
        }
        positionRenameField()
    }

    /// The turns sidecars give the RAWs whose facts were read: a turn that comes, changes or goes (its sidecar removed)
    /// makes that picture's preview again; a RAW with sidecars that waited for its facts has its preview asked for now.
    /// The turn facts known already give a picture (read by the Rating filter in another view, or before): its preview
    /// is made turned as its shape is.
    private func takeTurn(of facts: PreviewFacts?, path: String, key: DiskPath, stamp: PreviewFactsCache.Stamp) {
        let turns = PreviewThumbnails.sidecarTurns
        let turn = facts?.sidecarTurn
        if turns.turn(ofPath: path) != turn { _ = turns.set(turn, forPath: path) }
        turnsTaken[key] = stamp
    }

    /// The pictures whose turn was taken from their facts, by the stamp the facts were read for: their previews no
    /// longer wait for the facts, which the cache may let go of since (macOS short of memory, another folder's facts)
    /// with nothing to read them again, the turn being kept in `PreviewThumbnails.sidecarTurns`.
    private var turnsTaken: [DiskPath: PreviewFactsCache.Stamp] = [:]

    private func takeTurns(_ read: [DiskPath]) {
        let listed = indexByPath
        let cache = PreviewFactsCache.shared
        var turned = Set<DiskPath>()
        var waited = Set<DiskPath>()
        for key in read {
            guard let index = listed[key], entries.indices.contains(index) else { continue }
            let entry = entries[index]
            let sidecars = host?.sidecarFiles(for: key) ?? []
            guard isPicture(entry) else { continue }
            guard !sidecars.isEmpty else {
                // No sidecar now: a turn one gave before goes.
                if PreviewThumbnails.sidecarTurns.set(nil, forPath: entry.path) { turned.insert(key) }
                continue
            }
            let stamp = PreviewFactsCache.Stamp(entry, sidecars: sidecars)
            guard let known = cache.facts(of: key, stamp) else { continue }
            turnsTaken[key] = stamp
            let facts = known
            if PreviewThumbnails.sidecarTurns.set(facts?.sidecarTurn, forPath: entry.path) {
                turned.insert(key)
            } else {
                waited.insert(key)
            }
        }
        if !turned.isEmpty { filesChanged(paths: turned) }
        guard !waited.isEmpty else { return }
        forEachVisibleIndex { item, index in
            let key = self.keys[index]
            guard waited.contains(key) else { return }
            (item as? ThumbnailItem)?.loadThumbnail(self.entries[index], key: key, pane: self)
        }
    }

    /// Whether the file's preview waits for its facts: a RAW with sidecars, one of which may turn it, whose facts
    /// aren't read yet. Made before them, it could be drawn on its side and then turned; the facts of the files in view
    /// come within a frame or two.
    func previewWaitsForTurn(_ entry: DirectoryEntry, key: DiskPath) -> Bool {
        guard isPicture(entry), PicturePreviewRenderer.isRaw(extension: entry.fileExtension) else { return false }
        let sidecars = host?.sidecarFiles(for: key) ?? []
        guard !sidecars.isEmpty else { return false }
        let stamp = PreviewFactsCache.Stamp(entry, sidecars: sidecars)
        if turnsTaken[key] == stamp { return false }
        return PreviewFactsCache.shared.facts(of: key, stamp) == nil
    }

    /// Whether the rating an item shows isn't its file's as read now.
    private func ratingChanged(of item: NSCollectionViewItem, at index: Int, key: DiskPath) -> Bool {
        guard let item = item as? PreviewItem, entries.indices.contains(index) else { return false }
        let entry = entries[index]
        let rating =
            isPicture(entry)
            ? (PreviewFactsCache.shared.facts(of: key, factsStamp(entry, key: key)) ?? nil)?.rating : nil
        return item.ratingMark.rating != rating
    }

    // MARK: Facts read ahead

    /// The facts of the folder's pictures and PDFs, read for the files in view first and then for the rest of the
    /// folder, off the main thread ("What the folder on screen needs is read for it, ahead of the scroll"); the files
    /// coming into view are read first as the pane scrolls.
    private lazy var factsReading = PreviewFactsReading(read: Self.factsReader(), disk: PreviewThumbnails.factsDisk)

    /// What reads a file's facts: its header and its sidecars, or a test's stand-in.
    static func factsReader() -> @Sendable (String, [String]) -> PreviewFacts.Found {
        if let read = readFactsForTests { return { path, _ in read(path) } }
        return { path, sidecars in
            SlowDiskForTrying.wait(before: path)
            return PreviewFacts.find(path, sidecars: sidecars)
        }
    }
    /// What reads a file's facts in place of its header, for a test, which holds some to see the rows wait for them.
    static var readFactsForTests: (@Sendable (String) -> PreviewFacts.Found)?

    /// The file's facts as they are now: its stamp, with its sidecars'.
    private func factsStamp(_ entry: DirectoryEntry, key: DiskPath) -> PreviewFactsCache.Stamp {
        PreviewFactsCache.Stamp(entry, sidecars: host?.sidecarFiles(for: key) ?? [])
    }

    /// The file to read the facts of, with its sidecars, whose rating and turn are read with them.
    private func factsWanted(_ entry: DirectoryEntry, key: DiskPath) -> PreviewFactsReading.Wanted {
        let sidecars = host?.sidecarFiles(for: key) ?? []
        return PreviewFactsReading.Wanted(
            key: key, path: entry.path, stamp: PreviewFactsCache.Stamp(entry, sidecars: sidecars),
            sidecars: sidecars.map(\.path))
    }
    /// Whether the files' headers are being read now, for a test.
    var isReadingFacts: Bool { factsReading.isReading }
    /// The files whose facts are to be read, in the entries' order, until they are sent to be read.
    private var factsWanted: [(index: Int, wanted: PreviewFactsReading.Wanted)] = []
    private var factsToSend = false

    /// Sends the files whose facts are to be read: those in view first, then those after them and those before,
    /// nearest first. Once the pane is in a window, where what is in view is known.
    private func readFactsAhead() {
        takeEntriesIfNeeded()
        guard factsToSend, mayReadAhead else { return }
        factsToSend = false
        let wanted = factsWanted
        factsWanted = []
        guard !wanted.isEmpty else {
            factsReading.stop()
            return
        }
        let clip = scroll.contentView.bounds
        let shown = placedItems(in: clip, viewport: clip.size)
        let firstShown = wanted.firstIndex { $0.index >= shown.lowerBound } ?? wanted.endIndex
        let afterShown = wanted[firstShown...].firstIndex { $0.index >= shown.upperBound } ?? wanted.endIndex
        let inView = wanted[firstShown..<afterShown].map(\.wanted)
        let order = inView + wanted[afterShown...].map(\.wanted) + wanted[..<firstShown].reversed().map(\.wanted)
        factsReading.read(order)
        factsReading.readFirst(inView)
    }

    /// How long after the scroll moves the files coming into view are read first.
    static var factsFirstDelay: TimeInterval = 0.1
    private var factsFirstWaits = false

    private func readFactsFirstSoon() {
        guard !factsFirstWaits, factsReading.isReading else { return }
        factsFirstWaits = true
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.factsFirstDelay) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.factsFirstWaits = false
                self.readFactsFirst()
            }
        }
    }

    /// The files in view whose facts aren't known, and those of the next screen the way the pane scrolls, are read
    /// before the rest.
    private func readFactsFirst() {
        guard mayReadAhead, factsReading.isReading else { return }
        let clip = scroll.contentView.bounds
        guard clip.height > 0 else { return }
        let shown = placedItems(in: clip, viewport: clip.size)
        let next = NSRect(
            x: clip.minX, y: wentUp ? clip.minY - clip.height : clip.maxY, width: clip.width, height: clip.height)
        let page = placedItems(in: next, viewport: clip.size).filter { !shown.contains($0) }
        let cache = PreviewFactsCache.shared
        var wanted: [PreviewFactsReading.Wanted] = []
        for index in Array(shown) + (wentUp ? page.reversed() : page) where entries.indices.contains(index) {
            let entry = entries[index]
            guard !entry.isDirectoryLike, PreviewFacts.kind(ofExtension: entry.fileExtension) != nil else { continue }
            let read = factsWanted(entry, key: keys[index])
            guard case .unknown = cache.known(keys[index], read.stamp) else { continue }
            wanted.append(read)
        }
        factsReading.readFirst(wanted)
    }

    /// What reads the facts, for a test.
    var factsReader: PreviewFactsReading { factsReading }

    // MARK: Formats

    /// How many of the folder's pictures have each format.
    private var formatCounts: [String: Int] = [:]

    /// Whether the pictures carry their format's badge, to tell a RAW from a JPEG of the same shot: only where
    /// Settings → Previews turns it on, off at first, as a caption's name says it already, and where the folder has
    /// pictures of more than one format. A document's page says what it is, and its preview's margins would leave a
    /// badge beside it.
    private var showsFormats: Bool {
        guard host?.showsFormatBadges == true else { return false }
        takeEntriesIfNeeded()
        return formatCounts.count > 1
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

    override var itemsBackground: PictureBackground { background }

    // MARK: Groups

    override func headerFrames(viewport: NSSize) -> [NSRect] {
        guard !groups.isEmpty else { return [] }
        // A group shows its header once its first row shows.
        let end = shownEnd
        return places(width: viewport.width).groups.filter { $0.items.lowerBound < end || $0.items.isEmpty }.map {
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

    /// A page key goes by rows, each of its own height, as a page of icons goes by its rows: a full page as many as
    /// show whole on a screen from the row of the selection, less one, so the last stays in view; half a page half of
    /// them; one at least. It goes to the item nearest across, and the view scrolls by how far that row's top is from
    /// the one left, so the selection keeps its place on screen however many pictures, and how high, the rows between
    /// hold. The first or the last row where there are fewer that way.
    override func item(page size: SelectionNavigation.PageSize, from index: Int, forward: Bool) -> (
        index: Int, distance: Double
    )? {
        let places = self.places
        guard let row = places.row(ofItem: index) else { return nil }
        let rows = places.rows
        let screen = Double(scroll.contentView.bounds.height)
        /// From a row's top to the next one's, or the last's foot.
        func pitch(_ number: Int) -> Double {
            number + 1 < rows.count
                ? rows[number + 1].top - rows[number].top
                : rows[number].pictureHeight + metrics.captionExtent + PreviewPlaces.gap
        }
        // The rows that show whole on a screen with this one, the way the key goes.
        var shown = 1
        var next = forward ? row + 1 : row - 1
        while rows.indices.contains(next) {
            let span =
                forward ? rows[next].top + pitch(next) - rows[row].top : rows[row].top + pitch(row) - rows[next].top
            guard span <= screen else { break }
            shown += 1
            next += forward ? 1 : -1
        }
        let step = max(1, size == .full ? shown - 1 : shown / 2)
        let target = forward ? min(rows.count - 1, row + step) : max(0, row - step)
        guard target != row, let item = places.item(rows: abs(target - row), from: index, forward: forward) else {
            return nil
        }
        return (item, rows[target].top - rows[row].top)
    }

    // MARK: Drag-to-select

    /// What a drag-to-select's box touches: by the places, and for an item on screen only where it takes a click (what
    /// is drawn and its caption's text), so a box over the empty room beside a short name or above a picture in its
    /// square selects nothing, as a click there does.
    override func marqueeHits(box: DragSelectionBox, sizes: [DiskPath: DragSelectionSize]) -> [DragSelectionHit] {
        let rect = NSRect(x: box.left, y: box.top, width: box.right - box.left, height: box.bottom - box.top)
        return places.hits(box: box, entryPaths: entryPaths).filter { hit in
            guard let index = indexByPath[DiskPath(hit.path)],
                let item = collection.item(at: IndexPath(item: index, section: 0)) as? PreviewItem
            else { return true }
            return item.clickAreas.contains { item.view.convert($0, to: collection).intersects(rect) }
        }
    }

    // MARK: Rows' steps

    /// The size Make Bigger or Make Smaller goes to from `size`: in Rows, the next at which a full row holds one
    /// picture fewer or more, for the whole folder's shapes (`PreviewPlaces.rowsSize`); nil in Grid, whose size is in
    /// points.
    func previewSize(after size: Int, bigger: Bool) -> Int? {
        guard metrics.layout == .rows, viewport.width > 0 else { return nil }
        takeEntriesIfNeeded()
        return PreviewPlaces.rowsSize(
            after: size, bigger: bigger, aspects: aspects, width: Double(viewport.width),
            sizes: AppPreferenceLimits.previewSizeRange, step: AppPreferenceLimits.previewSizeStep)
    }

    // MARK: A pinch

    /// The size at the start of a pinch, and how far the fingers have spread (above 0) or closed since.
    private var pinchStart: Double?
    private var pinchScale = 0.0

    /// A pinch on the trackpad makes the previews bigger or smaller as the fingers spread or close, as the slider does,
    /// and the size is kept once it ends.
    override func magnify(_ event: NSEvent) -> Bool {
        pinch(event.phase, by: Double(event.magnification))
    }

    /// Each event of a pinch says how far the fingers moved since the one before: the moves are added up, held to
    /// the sizes there are, so that fingers turned back answer at once however far past the largest or the smallest
    /// they went.
    func pinch(_ phase: NSEvent.Phase, by magnification: Double) -> Bool {
        guard let host else { return false }
        switch phase {
        case .began:
            pinchStart = metrics.size
            pinchScale = 0
        case .changed:
            let start = pinchStart ?? metrics.size
            pinchStart = start
            let sizes = AppPreferenceLimits.previewSizeRange
            pinchScale = min(
                max(pinchScale + magnification, Double(sizes.lowerBound) / start - 1),
                Double(sizes.upperBound) / start - 1)
            let size = start * (1 + pinchScale)
            host.previewSizePinched(to: size, done: false)
        case .ended, .cancelled:
            host.previewSizePinched(to: metrics.size, done: true)
            pinchStart = nil
            pinchScale = 0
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
        followTheScreensColorSpace()
        return size
    }

    /// The pictures are made in the colour space of the window's screen (`PicturePreviewRenderer.screenColorSpace`), so
    /// Core Animation draws them without converting them on the main thread. A screen of another space lets go of
    /// those kept, made in the old one: they come back from the disk cache, drawn in the new.
    private func followTheScreensColorSpace() {
        let space =
            view.window?.screen?.colorSpace?.cgColorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)
            ?? CGColorSpaceCreateDeviceRGB()
        guard !CFEqual(space, PicturePreviewRenderer.screenColorSpace) else { return }
        PicturePreviewRenderer.screenColorSpace = space
        PreviewThumbnails.store.dropCached()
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

    /// How many pages past the one on screen are asked for ahead, the way the pane last went and the other way, as
    /// Settings → General says (`MemoryForSpeed.previewPagesAhead`: two and one at Standard, four and two with More):
    /// the rows a scroll brings in show their pictures, not their colors. Their previews stay in the store (its share
    /// of memory, `PreviewThumbnails.memoryLimit`). More than one page ahead only while a page holds at most
    /// `pagesAheadItems`: at the smallest sizes a page holds hundreds, whose pictures, coming in as the pane scrolls,
    /// held its frames up (32% of a slow scroll's frames late at 64 pt in a folder of 20,000, against 21% with one).
    static var pagesAheadItems = 120

    /// The pages asked for ahead and behind when a page holds `perPage` previews of `pixels` a side: as the setting
    /// says, but More's further pages only as far as half the previews' memory holds the screen and them (the other
    /// half may be the folders kept), so that the pictures read ahead don't push each other out; Standard's as ever.
    static func pages(
        _ memory: MemoryForSpeed, perPage: Int, pixels: Int, memoryLimit: Int
    ) -> (ahead: Int, behind: Int) {
        let standard = MemoryForSpeed.standard
        let few = perPage > pagesAheadItems
        var ahead = few ? min(1, memory.previewPagesAhead) : memory.previewPagesAhead
        var behind = memory.previewPagesBehind
        let floor = (
            ahead: few ? min(1, standard.previewPagesAhead) : standard.previewPagesAhead,
            behind: standard.previewPagesBehind
        )
        // A picture of 3:2 in its square of `pixels`, at four bytes a pixel.
        let page = perPage * pixels * pixels * 4 * 2 / 3
        while page * (1 + ahead + behind) > memoryLimit / 2, ahead > floor.ahead || behind > floor.behind {
            if behind > floor.behind { behind -= 1 } else { ahead -= 1 }
        }
        return (ahead, behind)
    }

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

    /// The previews of the pages after the one on screen, the way the pane last went, then of the page before, are
    /// asked for ahead of need: behind every preview on screen, so they never hold one up. Those no longer that near
    /// are taken back if they have not started.
    func prefetchNextPages() {
        let clip = scroll.contentView.bounds
        var wanted: [Int] = []
        if mayReadAhead, !entries.isEmpty, clip.height > 0 {
            let shown = items(in: clip, viewport: clip.size)
            // The items on screen whose rows wait to settle: their previews are made meanwhile, so a row shows whole.
            let waiting = placedItems(in: clip, viewport: clip.size).filter { !shown.contains($0) }
            // As many pages the way the pane goes as the setting says, and fewer the other way.
            let (ahead, behind) = Self.pages(
                PreviewThumbnails.memory, perPage: shown.count, pixels: thumbnailPixelSize,
                memoryLimit: PreviewThumbnails.memoryLimit)
            let down = CGFloat(wentUp ? behind : ahead)
            let up = CGFloat(wentUp ? ahead : behind)
            let below = placedItems(
                in: NSRect(x: 0, y: clip.maxY, width: clip.width, height: clip.height * down), viewport: clip.size)
            let above = placedItems(
                in: NSRect(x: 0, y: clip.minY - clip.height * up, width: clip.width, height: clip.height * up),
                viewport: clip.size)
            let after = below.filter { !shown.contains($0) && !waiting.contains($0) }
            let before = above.filter { !shown.contains($0) && !waiting.contains($0) }.reversed()
            wanted = waiting + (wentUp ? before + after : after + before)
        }
        let paths = Set(wanted.lazy.map { self.keys[$0] })
        for (path, handle) in prefetched where !paths.contains(path) { handle.cancel() }
        prefetched = prefetched.filter { paths.contains($0.key) }
        let size = thumbnailPixelSize
        for index in wanted where prefetched[keys[index]] == nil {
            let entry = entries[index]
            guard !previewWaitsForTurn(entry, key: keys[index]) else { continue }
            prefetched[keys[index]] = thumbnailStore.prefetch(
                path: entry.path, kind: entry.iconEntry.kind, size: size, listing: listing)
        }
        for handle in outdated.values { handle.cancel() }
        outdated = [:]
    }

    /// The pane scrolled: the next page is asked for the way it went, the facts of the files coming into view are read
    /// first, and the shapes waiting for the items coming near the screen are placed.
    private func scrolled() {
        let top = Double(scroll.contentView.bounds.origin.y)
        guard top != lastTop else { return }
        wentUp = top < lastTop
        lastTop = top
        lastScrolled = ProcessInfo.processInfo.systemUptime
        stopSettlingIfPassed()
        prefetchSoon()
        readFactsFirstSoon()
        if !unplacedShapes.isEmpty { placeShapesSoon() }
    }

    /// The next pages' previews are checked again too.
    override func filesChanged(paths: Set<DiskPath>?) {
        super.filesChanged(paths: paths)
        askAgainForPrefetches()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        outOfSight = false
        factsReading.resume()
        prefetchSoon()
        if factsToSend { readFactsAhead() }
        watchFront()
    }

    /// Out of sight, its tab in the background: the pages ahead are taken back, and the facts' reading is held where
    /// it is until the pane shows again.
    override func viewDidDisappear() {
        super.viewDidDisappear()
        outOfSight = true
        dropPrefetches()
        factsReading.pause()
    }

    /// Gone from the screen since it showed (`viewDidDisappear`), until it shows again.
    private var outOfSight = false

    /// Whether the pane reads ahead now (the pages of previews past the screen, the files' headers): in a window, and
    /// not out of sight, its tab behind another (AppKit takes the window off the screen and the pane hears of it) or
    /// its window minimized ("Reading ahead stops when … its tab or window is hidden"). A settings change or a folder
    /// read again doesn't start it in a pane out of sight; it starts once the pane shows. The window's tab group isn't
    /// asked: asking makes one, which changed the window's layout.
    var mayReadAhead: Bool {
        guard let window = view.window, !outOfSight, !window.isMiniaturized else { return false }
        return true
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

    /// Files put in and taken out are taken in place, as in the Icons view: the shapes known of the others stay, the
    /// places are made again from them, and the facts of those put in are read before the rest.
    override func apply(_ change: ListChange) -> Bool {
        guard let host else { return false }
        takeEntriesIfNeeded()
        let after = host.entries
        let afterKeys = host.entryKeys
        guard after.count == afterKeys.count, aspects.count == entries.count,
            entries.count - change.removed.count + change.inserted.count == after.count,
            change.removed.allSatisfy({ $0 < entries.count }), change.inserted.allSatisfy({ $0 < after.count })
        else { return false }
        let aspectsBefore = aspects
        let formatsBefore = formatCounts
        let showedFormats = showsFormats
        // The shapes of those that stay, in their new places; those put in, as far as they are known.
        let cache = PreviewFactsCache.shared
        var shapes: [Double?] = []
        shapes.reserveCapacity(after.count)
        var wanted: [PreviewFactsReading.Wanted] = []
        for gone in change.removed {
            let entry = entries[gone]
            guard isPicture(entry), let format = PreviewCaptionText.format(ofExtension: entry.fileExtension) else {
                continue
            }
            formatCounts[format, default: 0] -= 1
            if formatCounts[format] ?? 0 <= 0 { formatCounts[format] = nil }
        }
        var removed = change.removed.makeIterator()
        var nextRemoved = removed.next()
        var inserted = change.inserted.makeIterator()
        var nextInserted = inserted.next()
        var old = 0
        // The items whose shapes rows wait for, in their new places: those put in are fresh, laid out with the rows
        // after them as their shapes come, as they move those rows anyway.
        var waitsAfter = IndexSet()
        for index in after.indices {
            if index == nextInserted {
                nextInserted = inserted.next()
                let entry = after[index]
                let key = afterKeys[index]
                freshKeys.insert(key)
                var aspect = learnedShapes[key]
                if !entry.isDirectoryLike, PreviewFacts.kind(ofExtension: entry.fileExtension) != nil {
                    let read = factsWanted(entry, key: key)
                    switch cache.known(key, read.stamp) {
                    case .read(let facts):
                        aspect = facts?.aspect ?? aspect
                        if isPicture(entry) { takeTurn(of: facts, path: entry.path, key: key, stamp: read.stamp) }
                    case .forNow(let facts):
                        aspect = facts?.aspect ?? aspect
                        if isPicture(entry), let facts {
                            takeTurn(of: facts, path: entry.path, key: key, stamp: read.stamp)
                        }
                        wanted.append(read)
                    case .unknown:
                        wanted.append(read)
                    }
                }
                if isPicture(entry), let format = PreviewCaptionText.format(ofExtension: entry.fileExtension) {
                    formatCounts[format, default: 0] += 1
                }
                shapes.append(aspect)
                continue
            }
            while let gone = nextRemoved, gone == old {
                old += 1
                nextRemoved = removed.next()
            }
            shapes.append(aspects[old])
            if waiting.contains(old) { waitsAfter.insert(index) }
            old += 1
        }
        let waitingBefore = waiting
        aspects = shapes
        waiting = waitsAfter.subtracting(unplacedShapesInNewPlaces(change, count: after.count))
        entriesVersion += 1
        placesCache = nil
        unplacedShapes = IndexSet()
        guard super.apply(change) else {
            aspects = aspectsBefore
            waiting = waitingBefore
            formatCounts = formatsBefore
            entriesVersion += 1
            return false
        }
        factsReading.add(wanted)
        if showsFormats != showedFormats { refreshLook() }
        prefetchSoon()
        return true
    }

    /// The items whose shapes were read and not yet placed, in their places after `change`: the places made anew take
    /// them, so the rows stop waiting for them.
    private func unplacedShapesInNewPlaces(_ change: ListChange, count: Int) -> IndexSet {
        guard !unplacedShapes.isEmpty else { return [] }
        var placed = IndexSet()
        var removed = change.removed.makeIterator()
        var nextRemoved = removed.next()
        var inserted = change.inserted.makeIterator()
        var nextInserted = inserted.next()
        var old = 0
        for index in 0..<count {
            if index == nextInserted {
                nextInserted = inserted.next()
                continue
            }
            while let gone = nextRemoved, gone == old {
                old += 1
                nextRemoved = removed.next()
            }
            if unplacedShapes.contains(old) { placed.insert(index) }
            old += 1
        }
        return placed
    }

    /// Its pages ahead are its own (`prefetchNextPages`).
    override var asksForThePageAhead: Bool { false }
    override var fitsNamesAhead: Bool { false }

    override func reload(scrollToTop: Bool) {
        keepTheFolderLeft()
        // Taken in from the entries as the items are first placed.
        entriesToTake = true
        super.reload(scrollToTop: scrollToTop)
        askAgainForPrefetches()
        readFactsAhead()
    }

    /// The folder the items are of: its previews are kept as the pane leaves it.
    private var shownFolder: DiskPath?

    /// Another folder is shown: the previews of the one left are kept apart for a Back, with More memory for speed
    /// (`ThumbnailStore.keepFolder`), those that were on screen first, then the nearest to them: as many files as the
    /// store keeps pictures, twice over, and no more, so that leaving a folder of 100,000 doesn't go through them all
    /// on the main thread (32 ms in a debug build, against 2.5 ms offering 6,300 for a store of 3,000 pictures).
    private func keepTheFolderLeft() {
        let folder = host.map { DiskPath($0.folderPath) }
        defer { shownFolder = folder }
        guard let left = shownFolder, left != folder, !keys.isEmpty, thumbnailStore.foldersKept > 0 else { return }
        let clip = scroll.contentView.bounds
        let shown = clip.height > 0 ? items(in: clip, viewport: clip.size).clamped(to: 0..<keys.count) : 0..<0
        let offered = min(keys.count, shown.count + 2 * thumbnailStore.picturesKept)
        var order = Array(shown)
        order.reserveCapacity(offered)
        var below = shown.upperBound
        var above = shown.lowerBound - 1
        while order.count < offered, below < keys.count || above >= 0 {
            if below < keys.count { order.append(below) }
            if above >= 0 { order.append(above) }
            below += 1
            above -= 1
        }
        thumbnailStore.keepFolder(left, order.prefix(offered).map { keys[$0] })
    }

    /// Settings → General changed how far ahead the previews are read: the pages ahead are asked for again.
    override func memoryForSpeedChanged() {
        dropPrefetches()
        prefetchSoon()
    }

    /// The same files in the same order, some of them changed: those whose facts are no longer known are read again,
    /// before the rest.
    override func reloadRows(paths: Set<DiskPath>) {
        super.reloadRows(paths: paths)
        let listed = indexByPath
        let cache = PreviewFactsCache.shared
        var wanted: [PreviewFactsReading.Wanted] = []
        var known: [DiskPath] = []
        for key in paths {
            guard let index = listed[key], entries.indices.contains(index) else { continue }
            let entry = entries[index]
            guard !entry.isDirectoryLike, PreviewFacts.kind(ofExtension: entry.fileExtension) != nil else { continue }
            let read = factsWanted(entry, key: key)
            // Changed in place (turned, cropped): its new shape is laid out with the rows after it, however it comes.
            freshKeys.insert(key)
            switch cache.known(key, read.stamp) {
            case .unknown:
                wanted.append(read)
            case .read:
                // Read as it is now already, by another pane on the folder: taken as if read here.
                known.append(key)
            case .forNow:
                // Its facts for now are taken, and it is read again.
                known.append(key)
                wanted.append(read)
            }
        }
        if !known.isEmpty { factsRead(known) }
        factsReading.add(wanted)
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
        factsReading.onRead = { [weak self] read in self?.factsRead(read.map(\.key)) }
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
