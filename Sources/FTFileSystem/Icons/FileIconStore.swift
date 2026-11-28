import AppKit
import FTFoundation
import QuickLookThumbnailing
import UniformTypeIdentifiers

/// Draws the icon macOS has for a path.
public protocol IconSource: Sendable {
    /// Reads the item, which may wait on its disk: the store calls it as `BlockingWork`.
    func icon(atPath path: String) -> NSImage?
    /// The icon of a folder as Finder draws it.
    func folderIcon(atPath path: String) async -> NSImage?
    /// The icon of the files with this extension, drawn from their type alone, without reading a file; nil when the
    /// source can't draw it at once.
    func typeIcon(forExtension fileExtension: String) -> NSImage?
}

extension IconSource {
    public func folderIcon(atPath path: String) async -> NSImage? {
        await BlockingWork.run { icon(atPath: path) }
    }

    public func typeIcon(forExtension fileExtension: String) -> NSImage? { nil }
}

public struct WorkspaceIconSource: IconSource {
    /// In points, drawn at twice that in pixels: enough for the largest icon a window shows.
    static let folderIconSide = 128.0

    public init() {}

    public func icon(atPath path: String) -> NSImage? {
        NSWorkspace.shared.icon(forFile: path)
    }

    public func typeIcon(forExtension fileExtension: String) -> NSImage? {
        NSWorkspace.shared.icon(for: UTType(filenameExtension: fileExtension) ?? .data)
    }

    /// Quick Look's icon, as NSWorkspace's has neither the sheet of paper of a folder holding something nor the color
    /// of a tag. NSWorkspace's stands in if Quick Look has none.
    public func folderIcon(atPath path: String) async -> NSImage? {
        let side = Self.folderIconSide
        let request = QLThumbnailGenerator.Request(
            fileAt: DiskPath(path).url(isDirectory: true), size: CGSize(width: side, height: side), scale: 2,
            representationTypes: .icon)
        guard let representation = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request)
        else { return await BlockingWork.run { icon(atPath: path) } }
        return NSImage(cgImage: representation.cgImage, size: NSSize(width: side, height: side))
    }
}

/// What the cache holds for an icon.
public enum IconLookup {
    /// Never asked for (or dropped from the cache).
    case missing
    /// Asked for, and macOS has none.
    case none
    case image(NSImage)
}

/// A request that can be taken back before it answers.
public struct LoadHandle {
    private let action: @MainActor () -> Void

    init(_ action: @escaping @MainActor () -> Void = {}) {
        self.action = action
    }

    @MainActor public func cancel() {
        action()
    }
}

/// The icons macOS draws, most recently used last. The cache is large enough for every row of a big folder
/// whose items each have their own icon (apps, files without an extension); a cache smaller than what is
/// on screen drops icons still in use, and they are then asked for again. An icon's memory can't be counted (macOS
/// draws its sizes as they are wanted), so the cache keeps a number of them; told that macOS is short of memory, it
/// lets go of its oldest half, or of every icon when very short.
@MainActor
public final class FileIconStore {
    public nonisolated static let maxEntries = 2048
    /// The info panel's icon changes with the selection. Its request waits this long, so holding an arrow
    /// key does not ask for the icon of every item passed on the way.
    public nonisolated static let deferredLoadDelay: Duration = .milliseconds(80)
    /// The icons nearly every folder shows, asked for once when the app starts.
    public nonisolated static let preloadedKinds: [GenericIconKind] = [.folder, .emptyFolder, .file]

    private let source: any IconSource
    private let samples: IconSamples
    private let sleep: @Sendable (Duration) async throws -> Void
    /// An icon's cache key (`IconRequest.cacheKey`) compared byte for byte: the key of an item with an icon of its
    /// own holds its path, and two items whose names differ only in how an accent is spelled each have their icon.
    private typealias Key = FTFoundation.NameKeys.Exact
    private var cache = LRUCache<Key, NSImage?>(capacity: FileIconStore.maxEntries)
    /// The drawings under way, each with its number: only the latest for an icon fills the cache.
    private var pending: [Key: (id: Int, task: Task<NSImage?, Never>)] = [:]
    private var fetchCount = 0

    public init(
        source: any IconSource = WorkspaceIconSource(), samples: IconSamples = IconSamples(),
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        pressure: MemoryPressure = .shared
    ) {
        self.source = source
        self.samples = samples
        self.sleep = sleep
        pressure.subscribe(self) { [weak self] level in self?.relieve(level) }
    }

    /// Gives memory back as macOS asks: the oldest half of the icons, or all of them when very short.
    private func relieve(_ level: MemoryPressureLevel) {
        cache.keepNewest(level == .critical ? 0 : cache.count / 2)
    }

    public var cachedCount: Int { cache.count }

    public func lookup(_ request: IconRequest) -> IconLookup {
        let key = Key(request.cacheKey)
        if let slot = cache.read(key) {
            return slot.map(IconLookup.image) ?? .none
        }
        return drawnAtOnce(request, key).map(IconLookup.image) ?? .missing
    }

    /// Calls `completion` with the icon (nil when macOS has none): at once when it is cached, otherwise when
    /// it arrives, unless the handle is cancelled first. `deferLoad` waits a moment before asking for an icon
    /// that is not known yet. Requests for the same icon that overlap share one fetch.
    @discardableResult
    public func load(
        _ request: IconRequest, deferLoad: Bool = false, completion: @escaping @MainActor (NSImage?) -> Void
    ) -> LoadHandle {
        // The icon's key, made once for the request.
        let key = Key(request.cacheKey)
        if let slot = cache.read(key) {
            completion(slot)
            return LoadHandle()
        }
        if let image = drawnAtOnce(request, key) {
            completion(image)
            return LoadHandle()
        }
        let sleep = self.sleep
        // Without the delay the icon is asked for now, and taking the request back only stops the answer.
        let started = deferLoad ? nil : fetch(request, key)
        let task = Task { [weak self] in
            if deferLoad {
                try? await sleep(Self.deferredLoadDelay)
            }
            guard !Task.isCancelled, let self else { return }
            let image = await (started ?? self.fetch(request, key)).value
            guard !Task.isCancelled else { return }
            completion(image)
        }
        return LoadHandle { task.cancel() }
    }

    /// The icon may have changed: the next request draws it again, rather than waiting for a drawing from before.
    public func forget(_ request: IconRequest) {
        let key = Key(request.cacheKey)
        cache.remove(key)
        pending[key] = nil
    }

    // MARK: The system's colors

    /// Posted, with the store as its object, once the icons macOS draws in the accent's color were dropped: what
    /// shows them asks for them again.
    public nonisolated static let accentDrawnIconsDropped = Notification.Name("FileIconStore.accentDrawnIconsDropped")
    /// How long after System Settings' colors change the icons are dropped: one change comes as several notices, and
    /// the system draws its icons in the new color only once it has taken the change itself.
    public nonisolated static let systemColorsSettleDelay: Duration = .milliseconds(500)
    private var colorsObserver: (observer: any NSObjectProtocol, center: NotificationCenter)?
    private var notices = NotificationCenter.default
    private var droppingAfterColorChange: Task<Void, Never>?

    /// Whether macOS draws the icon of this key in the accent's color: a plain folder, and anything drawn from its own
    /// path (the home folder's special folders, a disk, a folder's alias or link). A folder of a tag's color, a
    /// document's or an app's icon is the same in every accent, and stays.
    public nonisolated static func isDrawnInAccent(key: String) -> Bool {
        key == GenericIconKind.folder.cacheKey || key == GenericIconKind.emptyFolder.cacheKey || key.hasPrefix("path:")
    }

    /// Follows System Settings' colors: when they change, the icons drawn in the accent's color are drawn again.
    public func followSystemColors(center: NotificationCenter = .default) {
        guard colorsObserver == nil else { return }
        notices = center
        let observer = center.addObserver(
            forName: NSColor.systemColorsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.systemColorsChanged() }
        }
        colorsObserver = (observer, center)
    }

    isolated deinit {
        if let colorsObserver { colorsObserver.center.removeObserver(colorsObserver.observer) }
        droppingAfterColorChange?.cancel()
    }

    /// The system's colors changed: once they have settled, the icons drawn in the accent are dropped.
    func systemColorsChanged() {
        droppingAfterColorChange?.cancel()
        let sleep = self.sleep
        let samples = self.samples
        droppingAfterColorChange = Task { [weak self] in
            try? await sleep(Self.systemColorsSettleDelay)
            guard !Task.isCancelled else { return }
            // Quick Look keeps the pictures it drew of a folder until the folder changes.
            await BlockingWork.run { samples.markFoldersChanged() }
            guard !Task.isCancelled, let self else { return }
            self.dropAccentDrawnIconsQuietly()
            // The plain folders are drawn again before anything is told, so most rows go from the old color to the new
            // one with no empty frame between.
            let plain = [GenericIconKind.folder, .emptyFolder].map { kind in
                self.fetch(.generic(kind), Key(kind.cacheKey))
            }
            for drawing in plain { _ = await drawing.value }
            guard !Task.isCancelled else { return }
            self.notices.post(name: Self.accentDrawnIconsDropped, object: self)
        }
    }

    /// Drops the icons drawn in the accent's color, and drawings of them under way, and says so.
    public func dropAccentDrawnIcons() {
        dropAccentDrawnIconsQuietly()
        notices.post(name: Self.accentDrawnIconsDropped, object: self)
    }

    private func dropAccentDrawnIconsQuietly() {
        cache.removeAll { Self.isDrawnInAccent(key: $0.string) }
        for key in pending.keys where Self.isDrawnInAccent(key: key.string) { pending[key] = nil }
    }

    /// Asks for the plain folder icons, those of each tag color and the document icon, so the first folder already
    /// draws them: Quick Look takes a moment to draw a folder.
    public func preloadGenericIcons() {
        let tinted = FinderTagColor.allCases.flatMap { color in
            [false, true].map { IconRequest.tintedFolder(color, isEmpty: $0) }
        }
        for request in Self.preloadedKinds.map(IconRequest.generic) + tinted {
            let key = Key(request.cacheKey)
            if !cache.contains(key) { _ = fetch(request, key) }
        }
    }

    /// The icon files share by their extension depends on their type alone, which macOS draws at once: it is drawn
    /// now and kept, so the first item of a kind shows it in its first frame, not an empty space.
    private func drawnAtOnce(_ request: IconRequest, _ key: Key) -> NSImage? {
        guard let fileExtension = IconCacheKey.fileExtension(ofKey: request.cacheKey),
            let image = source.typeIcon(forExtension: fileExtension)
        else { return nil }
        cache.write(image, for: key)
        return image
    }

    private func fetch(_ request: IconRequest, _ key: Key) -> Task<NSImage?, Never> {
        if let running = pending[key] {
            return running.task
        }
        let source = self.source
        let samples = self.samples
        fetchCount += 1
        let id = fetchCount
        let task = Task { [weak self] () -> NSImage? in
            let image = await Self.draw(request, source: source, samples: samples)
            self?.finish(key, image, id: id)
            return image
        }
        pending[key] = (id, task)
        return task
    }

    /// A drawing forgotten since it began answers its own requests but leaves the cache to the next one.
    private func finish(_ cacheKey: Key, _ image: NSImage?, id: Int) {
        guard pending[cacheKey]?.id == id else { return }
        pending[cacheKey] = nil
        cache.write(image, for: cacheKey)
    }

    /// The generic kinds are drawn from sample items; a sample that can't be made gives no icon. A folder's is asked of
    /// Quick Look, which answers in its own time; the rest read the disk, as `BlockingWork`, so an item whose disk
    /// stopped answering holds up no task but its own.
    private nonisolated static func draw(_ request: IconRequest, source: any IconSource, samples: IconSamples) async
        -> NSImage?
    {
        enum Drawing: Sendable {
            case drawn(NSImage?)
            case folder(String)
        }
        let drawing = await BlockingWork.run { () -> Drawing in
            // macOS draws an alias file as a plain document: Finder draws it by its original's kind, with the arrow a
            // symbolic link has, which a link of ours to an item of that kind is drawn with. One whose original can't
            // be found keeps the plain one.
            if request.isAlias, let original = Links.originalItem(of: request.path),
                let link = try? samples.aliasLink(to: original.path, isFolder: original.isFolder)
            {
                return .drawn(source.icon(atPath: link))
            }
            if let tint = request.tint {
                let plain: GenericIconKind = request.isEmptyFolder ? .emptyFolder : .folder
                guard
                    let sample = (try? samples.path(forTint: tint, isEmpty: request.isEmptyFolder))
                        ?? (try? samples.path(for: plain))
                else { return .drawn(nil) }
                return .folder(sample)
            }
            guard let kind = request.generic else {
                return request.isFolder ? .folder(request.path) : .drawn(source.icon(atPath: request.path))
            }
            guard let path = try? samples.path(for: kind) else { return .drawn(nil) }
            switch kind {
            case .folder, .emptyFolder: return .folder(path)
            case .file, .executable: return .drawn(source.icon(atPath: path))
            }
        }
        switch drawing {
        case .drawn(let image): return image
        case .folder(let path): return await source.folderIcon(atPath: path)
        }
    }
}
