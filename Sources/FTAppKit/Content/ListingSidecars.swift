// A folder's sidecar files as its listing has them
import FTFileSystem
import FTFoundation
import FTOperations
import Foundation

/// The sidecars of a folder's listing and the pictures they belong to (`SidecarIndex`), worked out from its names off
/// the main thread as the folder is read, so the views fold them away, and a View ▸ Sidecar Files chosen shows them
/// again, without a pass over the listing on the main thread.
struct ListingSidecars: Sendable {
    /// The listing without its sidecars, in its order.
    let folded: [DirectoryEntry]
    /// Each picture's sidecars, in the listing's order, by the picture's path.
    let byPicture: [DiskPath: [DirectoryEntry]]
    /// The pictures each sidecar belongs to, by the sidecar's path.
    let picturesOf: [DiskPath: [DiskPath]]
    /// The disk the folder is on tells names apart by case.
    let caseSensitive: Bool

    static let none = ListingSidecars(folded: [], byPicture: [:], picturesOf: [:], caseSensitive: false)

    var isEmpty: Bool { byPicture.isEmpty }

    /// How many pictures have sidecars.
    var pictureCount: Int { byPicture.count }

    private init(
        folded: [DirectoryEntry], byPicture: [DiskPath: [DirectoryEntry]], picturesOf: [DiskPath: [DiskPath]],
        caseSensitive: Bool
    ) {
        self.folded = folded
        self.byPicture = byPicture
        self.picturesOf = picturesOf
        self.caseSensitive = caseSensitive
    }

    /// The sidecars of `entries`, the listing of a folder on a disk that tells case apart or not.
    init(_ entries: [DirectoryEntry], caseSensitive: Bool) {
        let index = SidecarIndex(
            names: entries.map(\.name), isFolder: entries.map { $0.kind.isDirectoryKind || $0.kind == .bundle },
            caseSensitive: caseSensitive)
        self.caseSensitive = caseSensitive
        guard !index.isEmpty else {
            folded = []
            byPicture = [:]
            picturesOf = [:]
            return
        }
        var byPicture: [DiskPath: [DirectoryEntry]] = [:]
        byPicture.reserveCapacity(index.sidecarsOf.count)
        for (picture, sidecars) in index.sidecarsOf {
            byPicture[DiskPath(entries[picture].path)] = sidecars.map { entries[$0] }
        }
        var picturesOf: [DiskPath: [DiskPath]] = [:]
        picturesOf.reserveCapacity(index.picturesOf.count)
        for (sidecar, pictures) in index.picturesOf {
            picturesOf[DiskPath(entries[sidecar].path)] = pictures.map { DiskPath(entries[$0].path) }
        }
        var folded: [DirectoryEntry] = []
        folded.reserveCapacity(entries.count - index.picturesOf.count)
        for (position, entry) in entries.enumerated() where index.picturesOf[position] == nil { folded.append(entry) }
        self.folded = folded
        self.byPicture = byPicture
        self.picturesOf = picturesOf
    }

    /// The sidecars of the listing of `folder`, worked out away from the main thread: whether its disk tells case
    /// apart is asked of the system once (`pathconf`), nothing else is read.
    static func make(_ entries: [DirectoryEntry], folder: String) async -> ListingSidecars {
        await Task.detached(priority: .userInitiated) {
            // Most folders have no file with a sidecar's extension: nothing is asked of the disk for them.
            guard entries.contains(where: { SidecarIndex.extensions.contains($0.fileExtension) }) else {
                return ListingSidecars.none
            }
            let caseSensitive = ((try? NativeFS.isCaseSensitive(folder)) ?? nil) ?? false
            return ListingSidecars(entries, caseSensitive: caseSensitive)
        }.value
    }

    /// Search results' sidecars: each folder's results, with what the walk found beside them (`companions`: their
    /// pictures' sidecars the search didn't match itself, and the pictures those are shared with), paired as the
    /// folder's listing pairs them, all put together. A result that is a sidecar folds into its picture where the
    /// picture is a result too, and stays an item where it isn't; companions are never items, and only the results
    /// have sidecars of their own (`byPicture`), while a shared sidecar knows every picture it belongs to, so a
    /// picture moved alone takes a copy and one trashed leaves it. Only the folders that hold a sidecar are paired.
    static func ofResults(
        _ results: [DirectoryEntry], companions: [DirectoryEntry], caseSensitive: Bool
    ) -> ListingSidecars {
        var folders = Set<String>()
        for entry in results where SidecarIndex.extensions.contains(entry.fileExtension) {
            folders.insert(NodePath.dirname(entry.path))
        }
        for entry in companions where SidecarIndex.extensions.contains(entry.fileExtension) {
            folders.insert(NodePath.dirname(entry.path))
        }
        guard !folders.isEmpty else { return .none }
        // Only the results in those folders are looked at again, whatever the number of results.
        var byFolder: [String: [DirectoryEntry]] = [:]
        var shown = Set<DiskPath>()
        for entry in results {
            let folder = NodePath.dirname(entry.path)
            guard folders.contains(folder) else { continue }
            byFolder[folder, default: []].append(entry)
            shown.insert(DiskPath(entry.path))
        }
        for entry in companions {
            let folder = NodePath.dirname(entry.path)
            if folders.contains(folder) { byFolder[folder, default: []].append(entry) }
        }
        var byPicture: [DiskPath: [DirectoryEntry]] = [:]
        var picturesOf: [DiskPath: [DiskPath]] = [:]
        for entries in byFolder.values {
            let paired = ListingSidecars(entries, caseSensitive: caseSensitive)
            for (picture, sidecars) in paired.byPicture where shown.contains(picture) { byPicture[picture] = sidecars }
            picturesOf.merge(paired.picturesOf) { first, _ in first }
        }
        guard !byPicture.isEmpty else { return .none }
        // Only a sidecar folds away.
        let folded = results.filter { entry in
            !SidecarIndex.extensions.contains(entry.fileExtension) || picturesOf[DiskPath(entry.path)] == nil
        }
        return ListingSidecars(
            folded: folded, byPicture: byPicture, picturesOf: picturesOf, caseSensitive: caseSensitive)
    }

    /// The XMP sidecars several pictures share by name (a RAW's and its JPEG's `IMG_0138.xmp`): one may say which of
    /// them it is for (`photoshop:SidecarForExtension`), which its names alone can't tell.
    var shared: [DiskPath] {
        picturesOf.compactMap { sidecar, pictures in
            pictures.count > 1 && sidecar.name.lowercased().hasSuffix(".xmp") ? sidecar : nil
        }
    }

    /// The same, each shared sidecar whose contents name one of its pictures' extensions (`named`, by the sidecar) that
    /// picture's alone: it is folded into it, carried with it, and the others leave it be. A sidecar that names an
    /// extension none of its pictures has stays shared, as its names say.
    func narrowed(_ named: [DiskPath: String]) -> ListingSidecars {
        guard !named.isEmpty else { return self }
        var byPicture = self.byPicture
        var picturesOf = self.picturesOf
        for (sidecar, ext) in named {
            guard let pictures = picturesOf[sidecar] else { continue }
            let mine = pictures.filter { ($0.name as NSString).pathExtension.lowercased() == ext.lowercased() }
            guard !mine.isEmpty, mine.count < pictures.count else { continue }
            picturesOf[sidecar] = mine
            for picture in pictures where !mine.contains(picture) {
                let left = (byPicture[picture] ?? []).filter { DiskPath($0.path) != sidecar }
                byPicture[picture] = left.isEmpty ? nil : left
            }
        }
        return ListingSidecars(
            folded: folded, byPicture: byPicture, picturesOf: picturesOf, caseSensitive: caseSensitive)
    }

    /// What a write on `paths` takes with them: the sidecars of each picture among them that has some, each once and
    /// none already among `paths`. A sidecar several pictures share (a RAW's and its JPEG's `IMG_0138.xmp`) goes with
    /// any of them, but when `onlyWhenAllGo` (Move to Trash, a rename) only once every picture it belongs to goes,
    /// so the picture left keeps it.
    func carried(with paths: [String], onlyWhenAllGo: Bool) -> [DirectoryEntry] {
        guard !isEmpty else { return [] }
        let going = Set(paths.lazy.map(DiskPath.init))
        var seen = Set<DiskPath>()
        var carried: [DirectoryEntry] = []
        for path in paths {
            for sidecar in byPicture[DiskPath(path)] ?? [] {
                let key = DiskPath(sidecar.path)
                guard !going.contains(key), seen.insert(key).inserted else { continue }
                if onlyWhenAllGo, let pictures = picturesOf[key], !pictures.allSatisfy(going.contains) { continue }
                carried.append(sidecar)
            }
        }
        return carried
    }

    /// Each sidecar of the pictures among `paths`, once, in their order, with every picture it belongs to, whether
    /// among `paths` or not; a sidecar among `paths` too is one of them.
    func sidecarsWithPictures(of paths: [String]) -> [(sidecar: DirectoryEntry, pictures: [DiskPath])] {
        guard !isEmpty else { return [] }
        var seen = Set<DiskPath>()
        var found: [(sidecar: DirectoryEntry, pictures: [DiskPath])] = []
        for path in paths {
            for sidecar in byPicture[DiskPath(path)] ?? [] {
                let key = DiskPath(sidecar.path)
                guard seen.insert(key).inserted else { continue }
                found.append((sidecar, picturesOf[key] ?? []))
            }
        }
        return found
    }
}
