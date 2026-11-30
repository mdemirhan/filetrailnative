import FTFoundation
import Foundation

/// Names kinds as the system does ("Markdown Document"), asking once per extension; a file without one is
/// asked each time, and the system's describer asks Spotlight once per content type. Without a describer, files are
/// called "MD File" and the like.
public final class KindLabeler: @unchecked Sendable {
    public typealias Describer = @Sendable (String) -> String?

    private let describer: Describer?
    private let lock = NSLock()
    private var byExtension: [String: String?] = [:]

    public init(describer: Describer?) {
        self.describer = describer
    }

    /// The system's own kind strings (`FileKind`).
    public static var system: KindLabeler {
        let byContentType = FileKind.ByContentType()
        return KindLabeler(describer: { byContentType.kind(forPath: $0) })
    }

    /// What the system calls a file's kind, or nil.
    func describe(path: @autoclosure () -> String, fileExtension: String) -> String? {
        guard let describer else { return nil }
        if fileExtension.isEmpty { return describer(path()) }
        lock.lock()
        if let known = byExtension[fileExtension] {
            lock.unlock()
            return known
        }
        lock.unlock()
        let described = describer(path())
        lock.lock()
        byExtension[fileExtension] = .some(described)
        lock.unlock()
        return described
    }

    func label(for kind: EntryKind, path: String) -> String {
        label(for: kind, fileExtension: ExplorerListing.extensionName(path), path: path)
    }

    /// The label of an entry, given the facts the caller already has.
    /// What the app names itself first (a folder, a link, an alias, an app: `KindNames`), then what the system calls a
    /// file or any other package ("Keynote Presentation"), and the app's own words where it gives none.
    func label(for kind: EntryKind, fileExtension: String, path: @autoclosure () -> String) -> String {
        let named = FTFoundation.EntryKind(rawValue: kind.rawValue) ?? .other
        if let fixed = KindNames.fixed(named, fileExtension: fileExtension) { return fixed }
        return describe(path: path(), fileExtension: fileExtension)
            ?? KindNames.fallback(named, fileExtension: fileExtension)
    }
}

/// The listing functions, over a file system.
enum ExplorerListing {
    // MARK: Paths

    /// The path made absolute (from the current folder when it is relative), normalized, without a trailing slash.
    static func resolve(_ path: String) -> String {
        if path.hasPrefix("/") { return NodePath.resolve(path) }
        return NodePath.resolve(FileManager.default.currentDirectoryPath + "/" + path)
    }

    static func join(_ directory: String, _ name: String) -> String {
        directory == "/" ? "/" + name : directory + "/" + name
    }

    /// The extension of the path's last name, without its dot, lowercased.
    static func extensionName(_ path: String) -> String {
        extensionName(ofName: NodePath.basename(path))
    }

    /// The same for a name without folders: from the last dot, unless the name starts with it (".bashrc")
    /// or is "..". (FTFoundation's `NodePath.extname` answers "" for any name starting "..".)
    static func extensionName(ofName name: String) -> String {
        var name = name
        return name.withUTF8 { bytes in
            guard let dot = bytes.lastIndex(of: UInt8(ascii: ".")), dot > 0 else { return "" }
            if dot == 1 && bytes.count == 2 { return "" }
            let tail = UnsafeBufferPointer(rebasing: bytes[(dot + 1)...])
            if tail.isEmpty { return "" }
            if tail.allSatisfy({ $0 < 0x80 }) {
                var lowered = [UInt8](tail)
                for index in lowered.indices where lowered[index] >= 65 && lowered[index] <= 90 {
                    lowered[index] += 32
                }
                return String(decoding: lowered, as: UTF8.self)
            }
            return String(decoding: tail, as: UTF8.self).lowercased()
        }
    }

    static func isHidden(_ name: String) -> Bool { ItemNames.isHidden(name) }

    /// Hidden as Finder hides it: by its name, or by the flag.
    static func isHidden(_ record: DirectoryRecord) -> Bool { record.hasHiddenFlag || isHidden(record.name) }

    // MARK: Reading

    /// The folder's real path; it must be a folder.
    static func resolveDirectoryPath(_ path: String, _ fileSystem: any ExplorerFileSystem) throws -> String {
        // Normalize through realpath when possible so folders reached through symbolic links do not fork
        // history/tree state.
        let resolved = resolve(path)
        let stats = try fileSystem.stat(resolved)
        guard stats.isDirectory else { throw ExplorerError.notADirectory(resolved) }
        return (try? fileSystem.realpath(resolved)) ?? resolved
    }

    static func tryResolveDirectoryPath(_ path: String, _ fileSystem: any ExplorerFileSystem) -> String? {
        try? resolveDirectoryPath(path, fileSystem)
    }

    static func safeStat(_ path: String, _ fileSystem: any ExplorerFileSystem) -> FileStats? {
        try? fileSystem.stat(path)
    }

    static func safeLstat(_ path: String, _ fileSystem: any ExplorerFileSystem) -> FileStats? {
        try? fileSystem.lstat(path)
    }

    /// Which extensions the system declares packages, as far as one read has asked: a folder of thousands of
    /// folders named alike ("lodash.merge", "v1.2") asks once for each extension, not for each folder.
    struct PackageTypes {
        private var known: [String: Bool] = [:]

        mutating func isPackage(_ fileExtension: String, _ fileSystem: any ExplorerFileSystem) -> Bool {
            if let answer = known[fileExtension] { return answer }
            let answer = fileSystem.isPackageType(fileExtension)
            known[fileExtension] = answer
            return answer
        }
    }

    /// What an entry is: a symlink is followed to see whether its target is a file or a folder, and a
    /// folder the system shows as one item is a bundle: one named like a package (.app, .framework…), or one with
    /// another extension that has the bundle bit (the read gives it) or whose type the system declares a package,
    /// asked once for each such extension of the read (`types`) and of nothing else (`ItemNames.isPackageFolder`).
    static func classify(
        _ record: DirectoryRecord, path: String, _ fileSystem: any ExplorerFileSystem, types: inout PackageTypes
    ) -> EntryKind {
        switch record.type {
        case .directory:
            let isPackage = ItemNames.isPackageFolder(named: record.name) {
                record.hasBundleBit || types.isPackage(extensionName(ofName: record.name), fileSystem)
            }
            return isPackage ? .bundle : .directory
        case .file:
            return record.isAlias ? .alias : .file
        case .symlink:
            guard let stats = try? fileSystem.stat(path) else { return .other }
            return kind(from: stats, isSymlink: true, path: path, fileSystem)
        case .other:
            return .other
        }
    }

    /// The names whose AppleDouble file ("._name") a folder read listed, by their bytes; none on most disks.
    static func appleDoubleNames(_ records: [DirectoryRecord]) -> Set<FTFoundation.NameKeys.Exact> {
        var names: Set<FTFoundation.NameKeys.Exact> = []
        for record in records where record.type == .file && record.name.utf8.starts(with: "._".utf8) {
            names.insert(FTFoundation.NameKeys.Exact(String(record.name.dropFirst(2))))
        }
        return names
    }

    /// What `stats` of the item at `path` make it, for an item no folder read described or a link. A folder is a
    /// bundle as `classify` says, by the name at `path` (a link's own); the system is asked about the folder itself, or
    /// the one a link leads to, unless a listing has told already (`listedAsPackage`): a look at a folder can cost
    /// 20 ms (`SystemPackages`), which the details of a folder's rows would pay for every row.
    static func kind(
        from stats: FileStats, isSymlink: Bool, path: String, listedAsPackage: Bool? = nil,
        _ fileSystem: any ExplorerFileSystem
    ) -> EntryKind {
        if stats.isDirectory {
            let isPackage = ItemNames.isPackageFolder(named: NodePath.basename(path)) {
                listedAsPackage ?? fileSystem.isPackage(isSymlink ? (try? fileSystem.realpath(path)) ?? path : path)
            }
            if isPackage { return .bundle }
            return isSymlink ? .symlinkDirectory : .directory
        }
        if stats.isFile {
            return isSymlink ? .symlinkFile : .file
        }
        return .other
    }

    /// `stat`, or `lstat` when the target can't be reached (a dangling link). A read that already carries
    /// what `lstat` says serves any entry that isn't a link.
    private static func bestEffortStats(
        _ record: DirectoryRecord, path: String, _ fileSystem: any ExplorerFileSystem
    ) -> FileStats? {
        if record.type != .symlink, let known = record.lstat { return known }
        return safeStat(path, fileSystem) ?? record.lstat ?? safeLstat(path, fileSystem)
    }

    // MARK: Tree

    /// Tree loading only returns navigable folders, not every entry in the directory.
    static func treeChildren(
        path: String, includeHidden: Bool, trash: TrashFolders? = nil, _ fileSystem: any ExplorerFileSystem,
        order: NameOrder
    ) throws -> TreeChildren {
        let directoryPath = try resolveDirectoryPath(path, fileSystem)
        let records = try fileSystem.readDirectory(directoryPath)
        var children: [TreeChild] = []
        var keys = NameKeys(order: order)
        var types = PackageTypes()
        for record in records {
            let hidden = isHidden(record)
            if !includeHidden && hidden { continue }
            if trash?.isAlwaysHidden(record.name, in: directoryPath) == true { continue }
            let entryPath = join(directoryPath, record.name)
            let kind = classify(record, path: entryPath, fileSystem, types: &types)
            guard kind == .directory || kind == .symlinkDirectory else { continue }
            children.append(
                TreeChild(
                    path: entryPath, name: record.name, kind: kind, isHidden: hidden,
                    isSymlink: kind == .symlinkDirectory))
            keys.append(record.name)
        }
        return TreeChildren(path: directoryPath, children: keys.sortedPositions().map { children[$0] })
    }

    // MARK: Snapshot

    /// How many items' tags a listing reads at most. Those of the others are read once they are on screen.
    static let listedTagLimit = 500

    /// Snapshot listing fetches extra stat data only for sort modes that require it so the common
    /// name-sorted path stays as cheap as possible. The items of `alsoListing` are listed as if in the folder, under
    /// their own paths (the Trash of each disk); one that can't be read has nothing to add.
    static func snapshot(
        path: String, includeHidden: Bool, sortBy: DirectorySortKey, sortDirection: SortDirection,
        foldersFirst: Bool, groupRead: DirectoryGroupRead = .none, tagNames readsTagNames: Bool = false,
        alsoListing: [String] = [],
        trash: TrashFolders? = nil,
        _ fileSystem: any ExplorerFileSystem, kinds: KindLabeler, order: NameOrder
    ) throws -> DirectorySnapshot {
        let directoryPath = try resolveDirectoryPath(path, fileSystem)
        // Before the entries: a change made while they are read, or after, gives the folder another time.
        let modifiedTime = FolderModifiedTime.read(directoryPath, alsoListing: alsoListing, fileSystem)
        var folders = [(path: directoryPath, records: try fileSystem.readDirectory(directoryPath))]
        for other in alsoListing {
            if let records = try? fileSystem.readDirectory(other) { folders.append((other, records)) }
        }
        let recordCount = folders.reduce(0) { $0 + $1.records.count }

        // What each kept entry is, one column per fact, so sorting touches only what it compares.
        var entries: [DirectoryEntry] = []
        entries.reserveCapacity(recordCount)
        var keys = NameKeys(capacity: recordCount, order: order)
        // The time compared: modified, created, added or last opened.
        var times: [Int64?] = []
        var sizes: [Int64?] = []
        var labels: [String] = []
        var categories: [FileCategory] = []
        // The names of the tags, one line a name: nil for an item without.
        var tagNames: [String?] = []
        var tagsLeft = listedTagLimit
        // Asked for once for the read: what it takes to read the date is the same for every item.
        let lastOpened = sortBy == .lastOpened || groupRead == .lastOpened ? fileSystem.lastOpenedReader() : nil
        let readsDateTaken = sortBy == .dateTaken || groupRead == .dateTaken
        // The groups' values are read as an order's are: the dates and sizes from the item's look, which the folder
        // read gives, Date Last Opened and the tags with one more look at each item; the tags once for both.
        let groupNeedsStats = groupRead == .modified || groupRead == .created || groupRead == .size
        // The photos' dates read ahead, several at once, so the loop below finds each known.
        if readsDateTaken {
            DatesTaken.readAhead(
                folders.flatMap { folder in
                    folder.records.lazy.filter { includeHidden || !isHidden($0) }.map { join(folder.path, $0.name) }
                })
        }
        var types = PackageTypes()
        for folder in folders {
            // On FAT and exFAT a file's Finder flags are in its AppleDouble file ("._name") beside it, which the
            // folder read doesn't look into: an alias there is known by asking about the file, only for a file that
            // has one. Other disks keep the flags with the file and list no such files.
            let appleDouble = Self.appleDoubleNames(folder.records)
            for record in folder.records {
                let hidden = isHidden(record)
                if !includeHidden && hidden { continue }
                if trash?.isAlwaysHidden(record.name, in: folder.path) == true { continue }
                let entryPath = join(folder.path, record.name)
                var kind = classify(record, path: entryPath, fileSystem, types: &types)
                if kind == .file, !appleDouble.isEmpty, appleDouble.contains(FTFoundation.NameKeys.Exact(record.name)),
                    fileSystem.isFinderAlias(entryPath)
                {
                    kind = .alias
                }
                // An alias of a folder is listed with the folders, as Finder lists it: its original is looked up,
                // without mounting a disk or asking for a server's password.
                if kind == .alias, fileSystem.aliasLeadsToFolder(entryPath) { kind = .aliasDirectory }
                let fileExtension = extensionName(ofName: record.name)
                // A file without an extension is drawn as a document or as an executable, which only its
                // permissions tell apart. Other entries are not looked at unless the sort needs it.
                let needsExecutableFlag = kind == .file && fileExtension.isEmpty
                let stats =
                    sortBy == .modified || sortBy == .created || sortBy == .size || groupNeedsStats
                        || needsExecutableFlag
                    ? bestEffortStats(record, path: entryPath, fileSystem) : nil
                var entry = DirectoryEntry(
                    path: entryPath, name: record.name, fileExtension: fileExtension, kind: kind, isHidden: hidden,
                    isSymlink: kind == .symlinkDirectory || kind == .symlinkFile)
                entry.addedMs = record.addedMs
                if needsExecutableFlag, let stats {
                    entry.isExecutable = stats.mode & 0o111 != 0
                }
                if kind == .directory {
                    if record.hasCustomIcon { entry.hasCustomIcon = true }
                    entry.tagColor = record.tagColor
                    if record.isEmptyFolder { entry.isEmptyFolder = true }
                }
                // Only an item with a label can have a colored tag, so the others cost nothing.
                if record.tagColor != nil, tagsLeft > 0 {
                    entry.tagColors = fileSystem.tagColors(entryPath)
                    tagsLeft -= 1
                }
                // Not in the folder read: one look at each item, only while sorted or grouped by them or the filter bar
                // shows; its names A to Z, so items with the same tags sit together whatever order they were put on in.
                let names =
                    sortBy == .tags || groupRead == .tags || readsTagNames
                    ? TagNameList.sorted(fileSystem.tagNames(entryPath), order: order) : nil
                // Not in the folder read either: a photo's header is read, only while sorted or grouped by it; what
                // isn't one goes by its creation date, which the folder read gives.
                var taken: Int64?
                if readsDateTaken {
                    let created =
                        (record.type == .symlink ? nil : record.lstat)?.birthtimeMs
                        ?? (stats ?? bestEffortStats(record, path: entryPath, fileSystem))?.birthtimeMs
                    taken = DatesTaken.milliseconds(of: entryPath, createdMs: created)
                    entry.dateTakenMs = taken
                }
                if readsTagNames {
                    entry.tagNames =
                        names?.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) ?? []
                }
                switch groupRead {
                case .modified: entry.groupTimeMs = stats?.mtimeMs
                case .created: entry.groupTimeMs = stats?.birthtimeMs
                case .added: entry.groupTimeMs = record.addedMs
                case .lastOpened: entry.groupTimeMs = lastOpened?(entryPath)
                case .dateTaken: entry.groupTimeMs = taken
                case .size: entry.sizeBytes = listedSize(record, kind: kind, stats: stats, path: entryPath, fileSystem)
                case .tags: entry.firstTag = TagNameList.first(of: names)
                case .kind: entry.kindLabel = kinds.label(for: kind, fileExtension: fileExtension, path: entryPath)
                case .none: break
                }
                switch sortBy {
                case .modified:
                    times.append(stats?.mtimeMs)
                case .created:
                    // The folder read gives it, as it gives the time modified.
                    times.append(stats?.birthtimeMs)
                case .added:
                    // The folder read gives it; a disk that doesn't keep it leaves every item without one.
                    times.append(record.addedMs)
                case .lastOpened:
                    // Not in the folder read: one look at each item, only while sorted by it.
                    times.append(lastOpened?(entryPath))
                case .dateTaken:
                    times.append(taken)
                case .size:
                    sizes.append(listedSize(record, kind: kind, stats: stats, path: entryPath, fileSystem))
                case .kind:
                    let label = entry.kindLabel ?? kinds.label(for: kind, fileExtension: fileExtension, path: entryPath)
                    entry.kindLabel = label
                    labels.append(label)
                case .category:
                    categories.append(FileCategory.of(kind: kind, fileExtension: fileExtension))
                case .tags:
                    tagNames.append(names)
                case .name:
                    break
                }
                // What the folder read gave (getattrlistbulk gives it with each item) is kept, in every view and order:
                // the status text has a selected file's size, and the List its dates and permissions, with nothing
                // more to read. A link's are its target's, asked for only when the order needs them.
                if record.type != .symlink, let known = record.lstat {
                    if entry.sizeBytes == nil, kind == .file || kind.isAlias { entry.sizeBytes = known.size }
                    entry.modifiedMs = known.mtimeMs
                    entry.createdMs = known.birthtimeMs
                    entry.permissionMode = Int(known.mode & 0o777)
                }
                entries.append(entry)
                keys.append(record.name)
            }
        }

        let positions = sortedPositions(
            entries: entries, keys: keys, times: times, sizes: sizes, labels: labels, categories: categories,
            tagNames: tagNames,
            sortBy: sortBy,
            sortDirection: sortDirection, foldersFirst: foldersFirst, order: order)
        let parent = NodePath.dirname(directoryPath)
        var sorted: [DirectoryEntry] = []
        sorted.reserveCapacity(positions.count)
        for position in positions {
            var entry = entries[position]
            if sortBy == .size { entry.sizeBytes = sizes[position] }
            sorted.append(entry)
        }
        return DirectorySnapshot(
            path: directoryPath, parentPath: DiskPath(directoryPath) == DiskPath(parent) ? nil : parent,
            entries: sorted,
            modifiedTime: modifiedTime)
    }

    /// The size a listing gives an item: a file's, a link to a folder's own (see readEntrySize); nil for a folder,
    /// whose size is measured.
    private static func listedSize(
        _ record: DirectoryRecord, kind: EntryKind, stats: FileStats?, path: String,
        _ fileSystem: any ExplorerFileSystem
    ) -> Int64? {
        if kind == .symlinkDirectory { return (record.lstat ?? safeLstat(path, fileSystem))?.size }
        // An alias has its own size, as Finder shows it: the file that says where its original is.
        if let stats, kind == .file || kind == .symlinkFile || kind.isAlias { return stats.size }
        return nil
    }

    /// The order of the entries.
    private static func sortedPositions(
        entries: [DirectoryEntry], keys: NameKeys, times: [Int64?], sizes: [Int64?], labels: [String],
        categories: [FileCategory], tagNames: [String?], sortBy: DirectorySortKey, sortDirection: SortDirection,
        foldersFirst: Bool,
        order: NameOrder
    ) -> [Int] {
        let isFolder = entries.map { $0.kind.isDirectoryKind }
        // Kinds compare as labels (words); each distinct label is ranked once.
        var labelRanks: [Int] = []
        if sortBy == .kind {
            let sortedLabels = stableSorted(Array(Set(labels)).sorted(), by: order.compareWords)
            var rankOf: [String: Int] = [:]
            var rank = 0
            for (index, label) in sortedLabels.enumerated() {
                if index > 0 && order.compareWords(sortedLabels[index - 1], label) != 0 {
                    rank += 1
                }
                rankOf[label] = rank
            }
            labelRanks = labels.map { rankOf[$0] ?? 0 }
        }
        let descending = sortDirection == .descending
        return keys.withComparator { compareNames in
            var positions = Array(0..<entries.count)
            positions.sort { left, right in
                // `foldersFirst` is applied before the requested sort mode, matching Finder-style behavior.
                if foldersFirst && isFolder[left] != isFolder[right] {
                    return isFolder[left]
                }
                var compared = 0
                switch sortBy {
                case .modified, .created, .added, .lastOpened, .dateTaken:
                    // Items without a value stay at the end in both directions.
                    let missing = compareMissing(times[left], times[right])
                    if missing != 0 { return missing < 0 }
                    compared = compareValues(times[left], times[right])
                case .size:
                    let missing = compareMissing(sizes[left], sizes[right])
                    if missing != 0 { return missing < 0 }
                    compared = compareValues(sizes[left], sizes[right])
                case .kind:
                    compared =
                        labelRanks[left] == labelRanks[right] ? 0 : (labelRanks[left] < labelRanks[right] ? -1 : 1)
                case .category:
                    compared = FileCategory.compare(
                        categories[left], categories[right], compareWords: order.compareWords)
                case .tags:
                    // Items without tags stay at the end in both directions.
                    switch (tagNames[left], tagNames[right]) {
                    case (let l?, let r?): compared = TagNameList.compare(l, r, order: order)
                    case (.some, nil): return true
                    case (nil, .some): return false
                    case (nil, nil): break
                    }
                case .name:
                    break
                }
                if compared == 0 {
                    compared = compareNames(left, right)
                }
                if descending { compared = -compared }
                return compared != 0 ? compared < 0 : left < right
            }
            return positions
        }
    }

    /// A sort that keeps the order of items that compare equal.
    private static func stableSorted<T>(_ items: [T], by compare: (T, T) -> Int) -> [T] {
        var order = Array(items.indices)
        order.sort { left, right in
            let result = compare(items[left], items[right])
            return result != 0 ? result < 0 : left < right
        }
        return order.map { items[$0] }
    }

    /// Nulls sort last so missing metadata does not float directories/unknown values to the top: negative
    /// when only `right` lacks a value, positive when only `left` does, else 0.
    private static func compareMissing(_ left: Int64?, _ right: Int64?) -> Int {
        if left != nil && right != nil { return 0 }
        if left == nil && right == nil { return 0 }
        return left == nil ? 1 : -1
    }

    private static func compareValues(_ left: Int64?, _ right: Int64?) -> Int {
        guard let left, let right else { return 0 }
        return left == right ? 0 : (left < right ? -1 : 1)
    }

    // MARK: Metadata

    /// The details of items of one folder: every path must be directly inside `directoryPath`, so a batch can't be
    /// used to look at any path on the disk. `listedAdded` has the Date Added the folder read gave each item that came
    /// from a listing (nil where the disk keeps none): it is shown as it is, so a row shows the date its folder is
    /// sorted by, which for a mount point is not the one the item itself gives, and no row is asked for it again.
    /// An item not in it (a search result) is asked. `listedKinds` has what the folder read made of each item, so a
    /// folder is not asked again whether it is a package.
    static func metadataBatch(
        directoryPath: String, paths: [String], listedAdded: [DiskPath: Int64?] = [:],
        listedKinds: [DiskPath: EntryKind] = [:], _ fileSystem: any ExplorerFileSystem, kinds: KindLabeler
    ) throws -> MetadataBatch {
        let resolvedDirectoryPath = try resolveDirectoryPath(directoryPath, fileSystem)
        let directory = DiskPath(resolvedDirectoryPath)
        var items: [EntryMetadata] = []
        items.reserveCapacity(paths.count)
        for path in paths {
            let resolvedPath = resolve(path)
            if DiskPath(resolvedPath).parent != directory {
                throw ExplorerError.outsideDirectory(path: resolvedPath, directory: resolvedDirectoryPath)
            }
            items.append(
                entryMetadata(
                    path: resolvedPath, added: listedAdded[DiskPath(path)].map(DateAdded.listed) ?? .unread,
                    listedKind: listedKinds[DiskPath(path)], fileSystem, kinds: kinds))
        }
        return MetadataBatch(directoryPath: resolvedDirectoryPath, items: items)
    }

    /// Where an item's Date Added comes from.
    private enum DateAdded {
        /// The folder read gave it with the listing (nil: the disk keeps none).
        case listed(Int64?)
        /// No listing gave it: the item is asked.
        case unread
    }

    private static func entryMetadata(
        path: String, added: DateAdded, listedKind: EntryKind?, _ fileSystem: any ExplorerFileSystem,
        kinds: KindLabeler
    ) -> EntryMetadata {
        // Directory sizes are intentionally deferred; everything else is cheap enough for bulk reads.
        let details = readDetails(path: path, added: added, listedKind: listedKind, fileSystem, kinds: kinds)
        return EntryMetadata(
            path: path, kindLabel: details.kindLabel, createdAt: details.createdAt, modifiedAt: details.modifiedAt,
            sizeBytes: details.sizeBytes, sizeStatus: details.sizeStatus, permissionMode: details.permissionMode,
            addedAt: details.addedAt, lastOpenedAt: details.lastOpenedAt)
    }

    private struct Details {
        var kind: EntryKind
        var kindLabel: String
        var isSymlink: Bool
        var createdAt: Date?
        var modifiedAt: Date?
        var sizeBytes: Int64?
        var sizeStatus: SizeStatus
        var permissionMode: Int?
        var addedAt: Date?
        var lastOpenedAt: Date?
    }

    /// The kind the system calls an item, as its Kind column shows it: what it is read as it is now (a folder, a
    /// package, a link, an alias, a file), then named.
    static func kindLabel(path: String, _ fileSystem: any ExplorerFileSystem, kinds: KindLabeler) -> String {
        let resolved = resolve(path)
        let symlinkStats = safeLstat(resolved, fileSystem)
        let isSymlink = symlinkStats?.isSymbolicLink ?? false
        guard let stats = safeStat(resolved, fileSystem) else {
            return isSymlink ? kinds.label(for: .symlinkFile, path: resolved) : kinds.label(for: .other, path: resolved)
        }
        var kind = self.kind(from: stats, isSymlink: isSymlink, path: resolved, listedAsPackage: nil, fileSystem)
        if kind == .file, fileSystem.isFinderAlias(resolved) {
            kind = fileSystem.aliasLeadsToFolder(resolved) ? .aliasDirectory : .alias
        }
        return kinds.label(for: kind, path: resolved)
    }

    /// `listedKind`: what a folder read made of the item, which tells whether a folder is a package; everything else
    /// is read from the item as it is now.
    private static func readDetails(
        path: String, added: DateAdded = .unread, listedKind: EntryKind? = nil, _ fileSystem: any ExplorerFileSystem,
        kinds: KindLabeler
    ) -> Details {
        let symlinkStats = safeLstat(path, fileSystem)
        let stats = safeStat(path, fileSystem)
        let metadataStats = stats ?? symlinkStats
        let isSymlink = symlinkStats?.isSymbolicLink ?? false
        let listedAsPackage = listedKind.map { $0 == .bundle }
        var kind =
            stats.map {
                self.kind(from: $0, isSymlink: isSymlink, path: path, listedAsPackage: listedAsPackage, fileSystem)
            } ?? .other
        if kind == .file, fileSystem.isFinderAlias(path) {
            kind = fileSystem.aliasLeadsToFolder(path) ? .aliasDirectory : .alias
        }
        let size = readEntrySize(kind: kind, stats: stats, symlinkStats: symlinkStats)
        let addedMs: Int64? =
            switch added {
            case .listed(let known): known
            case .unread: fileSystem.addedMs(path)
            }
        return Details(
            kind: kind, kindLabel: kinds.label(for: kind, path: path), isSymlink: isSymlink,
            createdAt: metadataStats?.birthtimeMs.flatMap(FileTime.date(milliseconds:)),
            modifiedAt: metadataStats?.mtimeMs.flatMap(FileTime.date(milliseconds:)),
            sizeBytes: size.bytes, sizeStatus: size.status,
            permissionMode: metadataStats.map { Int($0.mode & 0o777) },
            addedAt: symlinkStats == nil ? nil : addedMs.flatMap(FileTime.date(milliseconds:)),
            lastOpenedAt: symlinkStats == nil
                ? nil : fileSystem.lastOpenedMs(path).flatMap(FileTime.date(milliseconds:)))
    }

    /// Folder sizes are calculated separately, so a folder's is deferred. A link to a folder has the size
    /// of the link itself, as measuring the folder it is in counts it: the folder it points to may be
    /// counted elsewhere already.
    private static func readEntrySize(
        kind: EntryKind, stats: FileStats?, symlinkStats: FileStats?
    ) -> (bytes: Int64?, status: SizeStatus) {
        if kind == .symlinkDirectory, let symlinkStats { return (symlinkStats.size, .ready) }
        guard let stats else { return (nil, .unavailable) }
        return stats.isDirectory ? (nil, .deferred) : (stats.size, .ready)
    }

    /// The info panel uses this richer single-item shape rather than stitching fields together from
    /// snapshot + metadata batch responses.
    static func itemProperties(
        path: String, _ fileSystem: any ExplorerFileSystem, kinds: KindLabeler,
        startupDiskName: String = VolumePaths.defaultStartupDiskName
    ) -> ItemProperties {
        let resolvedPath = resolve(path)
        let details = readDetails(path: resolvedPath, fileSystem, kinds: kinds)
        let name = NodePath.basename(resolvedPath)
        return ItemProperties(
            path: resolvedPath,
            // `/` has no base name, and the response needs one: the startup disk's name.
            name: resolvedPath == "/" ? startupDiskName : name,
            fileExtension: extensionName(resolvedPath), kind: details.kind, kindLabel: details.kindLabel,
            isHidden: isHidden(name) || safeLstat(resolvedPath, fileSystem)?.hasHiddenFlag == true,
            isSymlink: details.isSymlink, createdAt: details.createdAt,
            modifiedAt: details.modifiedAt, sizeBytes: details.sizeBytes, sizeStatus: details.sizeStatus,
            permissionMode: details.permissionMode, addedAt: details.addedAt, lastOpenedAt: details.lastOpenedAt,
            originalPath: details.isSymlink || details.kind.isAlias ? Links.original(of: resolvedPath) : nil)
    }

    // MARK: Suggestions

    /// Suggestions resolve the deepest existing directory prefix, then match only directory-like children
    /// under that base path whose names start with what is typed, accents and case as `NameMatcher` takes them.
    static func pathSuggestions(
        inputPath: String, includeHidden: Bool, limit: Int, trash: TrashFolders? = nil,
        _ fileSystem: any ExplorerFileSystem, order: NameOrder
    ) throws -> PathSuggestions {
        guard let query = suggestionQuery(inputPath, fileSystem) else {
            return PathSuggestions(inputPath: inputPath, basePath: nil, suggestions: [])
        }
        if trash?.isTrashesOfDisk(query.basePath) == true {
            return PathSuggestions(inputPath: inputPath, basePath: query.basePath, suggestions: [])
        }
        let records = try fileSystem.readDirectory(query.basePath)
        let typed = NameMatcher(query.typedName, mode: .contains)
        var matches: [PathSuggestion] = []
        var keys = NameKeys(order: order)
        var types = PackageTypes()
        for record in records {
            if !includeHidden && isHidden(record) { continue }
            if trash?.isAlwaysHidden(record.name, in: query.basePath) == true { continue }
            if let typed, !typed.isPrefix(of: record.name) { continue }
            let entryPath = join(query.basePath, record.name)
            let kind = classify(record, path: entryPath, fileSystem, types: &types)
            guard kind == .directory || kind == .symlinkDirectory else { continue }
            matches.append(PathSuggestion(path: entryPath, name: record.name, isDirectory: true))
            keys.append(record.name)
        }
        return PathSuggestions(
            inputPath: inputPath, basePath: query.basePath,
            suggestions: keys.sortedPositions().prefix(limit).map { matches[$0] })
    }

    private static func suggestionQuery(
        _ inputPath: String, _ fileSystem: any ExplorerFileSystem
    ) -> (basePath: String, typedName: String)? {
        // Example:
        // `/Users/al/Doc` => basePath `/Users/al`, typedName `Doc`
        // `/Users/al/Documents/` => basePath `/Users/al/Documents`, typedName ``
        let trimmed = SearchResults.jsTrimmed(inputPath)
        let normalizedPath = resolve(trimmed.isEmpty ? "/" : trimmed)
        let parts = normalizedPath.split(separator: "/", omittingEmptySubsequences: true).map(String.init)

        if trimmed.hasSuffix("/"), let exact = tryResolveDirectoryPath(normalizedPath, fileSystem) {
            return (exact, "")
        }

        var index = parts.count
        while index >= 0 {
            let candidate = index == 0 ? "/" : "/" + parts[..<index].joined(separator: "/")
            // A folder typed in full (no "/" after it) is matched among the items of the folder holding it, as it is
            // typed: through a link, the folder holding the link, not the one holding where it leads.
            if index == parts.count, index > 0 {
                index -= 1
                continue
            }
            if let resolved = tryResolveDirectoryPath(candidate, fileSystem) {
                if index == parts.count {
                    return (NodePath.dirname(resolve(resolved)), parts.last ?? "")
                }
                return (resolved, parts[index])
            }
            index -= 1
        }
        return nil
    }
}

extension DirectoryEntry {
    /// The dates the folder read gave, as the details give them: shown until the item's own details are read.
    public var listedModifiedAt: Date? { modifiedMs.flatMap(FileTime.date(milliseconds:)) }
    public var listedCreatedAt: Date? { createdMs.flatMap(FileTime.date(milliseconds:)) }
    public var listedAddedAt: Date? { addedMs.flatMap(FileTime.date(milliseconds:)) }
    /// When its photo was taken, as a listing sorted or grouped by Date Taken read it.
    public var listedDateTakenAt: Date? { dateTakenMs.flatMap(FileTime.date(milliseconds:)) }
}

/// A file's time, from milliseconds since 1970, as the details show it. A time past the year 9999 (or before
/// the year -271821) is a broken one: it counts as unknown.
enum FileTime {
    private static let earliest: Int64 = -8_640_000_000_000_000
    /// The first millisecond of the year 10000.
    private static let pastLatest: Int64 = 253_402_300_800_000

    static func date(milliseconds: Int64) -> Date? {
        guard milliseconds >= earliest, milliseconds < pastLatest else { return nil }
        return Date(epochMilliseconds: Double(milliseconds))
    }
}
