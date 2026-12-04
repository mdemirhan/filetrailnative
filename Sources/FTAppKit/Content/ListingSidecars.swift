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
    /// Each picture's sidecars by their names alone, before any is narrowed to the picture it says it is for: what the
    /// facts of a picture are read with and stamped by (`sidecarFiles(for:)`), so a narrowing read after the folder
    /// shows changes no stamp. The facts read leave a sidecar out that names another picture's extension.
    let byName: [DiskPath: [DirectoryEntry]]
    /// The pictures with an XMP sidecar by name, of a folder's listing whole (`make`): any other picture of the folder
    /// has none (`ListedXMPSidecars`). Nil where that isn't known: search results, a listing given no sidecars.
    let withXMP: Set<DiskPath>?

    static let none = ListingSidecars(folded: [], byPicture: [:], picturesOf: [:], caseSensitive: false)

    var isEmpty: Bool { byPicture.isEmpty }

    /// How many pictures have sidecars.
    var pictureCount: Int { byPicture.count }

    private init(
        folded: [DirectoryEntry], byPicture: [DiskPath: [DirectoryEntry]], picturesOf: [DiskPath: [DiskPath]],
        caseSensitive: Bool, byName: [DiskPath: [DirectoryEntry]]? = nil, withXMP: Set<DiskPath>? = nil
    ) {
        self.folded = folded
        self.byPicture = byPicture
        self.picturesOf = picturesOf
        self.caseSensitive = caseSensitive
        self.byName = byName ?? byPicture
        self.withXMP = withXMP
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
            byName = [:]
            withXMP = []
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
        byName = byPicture
        withXMP = Set(
            byPicture.compactMap { picture, sidecars in
                sidecars.contains { $0.fileExtension == "xmp" } ? picture : nil
            })
    }

    /// The sidecars of the listing of `folder`, worked out away from the main thread: whether its disk tells case
    /// apart is asked of the system once (`pathconf`), nothing else is read.
    static func make(_ entries: [DirectoryEntry], folder: String) async -> ListingSidecars {
        await Task.detached(priority: .userInitiated) {
            // Most folders have no file with a sidecar's extension: nothing is asked of the disk for them.
            guard entries.contains(where: { SidecarIndex.extensions.contains($0.fileExtension) }) else {
                return ListingSidecars(folded: [], byPicture: [:], picturesOf: [:], caseSensitive: false, withXMP: [])
            }
            let caseSensitive = ((try? NativeFS.isCaseSensitive(folder)) ?? nil) ?? false
            return ListingSidecars(entries, caseSensitive: caseSensitive)
        }.value
    }

    /// Search results' sidecars: in each folder the walk listed to its end (`folders`), the results shown there
    /// paired as the folder's listing pairs them with everything else the walk found there: the results the committed
    /// text narrowed away (`found`), and what it found beside them (`companions`: their pictures' sidecars the search
    /// didn't match itself, and the pictures those are shared with). A result that is a sidecar folds into its picture
    /// where the picture is shown too, and stays an item where it isn't; only the results shown are items and have
    /// sidecars of their own (`byPicture`), while a shared sidecar knows every picture it belongs to, so a picture
    /// moved alone takes a copy and one trashed leaves it. A folder the walk didn't list to its end pairs nothing, nor
    /// does a sidecar whose pictures a write may have changed since (`ResultsSidecarFolders.unpairedKeys`). The
    /// pictures of the folders paired anew, or no longer paired, as they were and as they are, are left in `cache`
    /// (`ResultsPairing.repaired`): only theirs can have changed since the last call.
    static func ofResults(
        _ results: [DirectoryEntry], found: [SearchResultItem], companions: [SearchResultItem],
        folders: ResultsSidecarFolders, caseSensitive: Bool, cache: inout ResultsPairing
    ) -> ListingSidecars {
        guard !folders.isEmpty else {
            cache.repaired = Set(cache.folders.values.lazy.flatMap(\.pictures))
            cache.folders = [:]
            return .none
        }
        if cache.caseSensitive != caseSensitive {
            let before = cache.folders.values.flatMap(\.pictures)
            cache = ResultsPairing(caseSensitive: caseSensitive)
            cache.repaired = Set(before)
        } else {
            cache.repaired = []
        }
        // Only the results in those folders are looked at again, whatever the number of results.
        var shownByFolder: [DiskPath: [DirectoryEntry]] = [:]
        for entry in results {
            let folder = DiskPath(NodePath.dirname(entry.path))
            if folders.contains(folder) { shownByFolder[folder, default: []].append(entry) }
        }
        var besideByFolder: [DiskPath: [DirectoryEntry]] = [:]
        for item in companions {
            let folder = DiskPath(NodePath.dirname(item.path))
            if folders.contains(folder) { besideByFolder[folder, default: []].append(SearchResults.entry(item)) }
        }
        // The text narrowed the results shown (it only narrows them, so as many is all of them): those it left out
        // are still beside the rest. The shown ones among them are paired once, as shown.
        if found.count != results.count {
            for item in found {
                let folder = DiskPath(NodePath.dirname(item.path))
                if shownByFolder[folder] != nil {
                    besideByFolder[folder, default: []].append(SearchResults.entry(item))
                }
            }
        }
        var byPicture: [DiskPath: [DirectoryEntry]] = [:]
        var picturesOf: [DiskPath: [DiskPath]] = [:]
        var kept: [DiskPath: ResultsPairing.Folder] = [:]
        for (folder, shownHere) in shownByFolder {
            let besideHere = besideByFolder[folder] ?? []
            let unpaired = folders.unpairedKeys(in: folder, caseSensitive: caseSensitive)
            // A folder whose results and companions are as they were (a poll that brought others) is paired as it was.
            let stamp = ResultsPairing.stamp(shownHere, besideHere)
            let paired: ResultsPairing.Folder
            if let known = cache.folders[folder], known.stamp == stamp, known.unpaired == unpaired {
                paired = known
            } else {
                paired = ResultsPairing.pair(
                    shownHere, besideHere, caseSensitive: caseSensitive, unpaired: unpaired, stamp: stamp)
                cache.repaired.formUnion(paired.pictures)
                if let was = cache.folders[folder] { cache.repaired.formUnion(was.pictures) }
            }
            kept[folder] = paired
            byPicture.merge(paired.byPicture) { first, _ in first }
            picturesOf.merge(paired.picturesOf) { first, _ in first }
        }
        // Folders paired no longer: their pictures lost their sidecars.
        for (folder, was) in cache.folders where kept[folder] == nil { cache.repaired.formUnion(was.pictures) }
        cache.folders = kept
        guard !byPicture.isEmpty else { return .none }
        return ListingSidecars(folded: [], byPicture: byPicture, picturesOf: picturesOf, caseSensitive: caseSensitive)
            .refolded(results)
    }

    /// The same, `whole` without the sidecars folded into a picture shown: a sidecar folds only into a picture that has
    /// it among its own (`byPicture`), so one whose pictures are all out of sight (a search's companions), or given to
    /// such a picture by what it says it is for, stays an item.
    func refolded(_ whole: [DirectoryEntry]) -> ListingSidecars {
        let folded = whole.filter { entry in
            !SidecarIndex.extensions.contains(entry.fileExtension) || !foldsAway(DiskPath(entry.path))
        }
        return ListingSidecars(
            folded: folded, byPicture: byPicture, picturesOf: picturesOf, caseSensitive: caseSensitive, byName: byName,
            withXMP: withXMP)
    }

    /// Whether `sidecar` is folded into a picture shown, one that has it among its own (`byPicture`).
    func foldsAway(_ sidecar: DiskPath) -> Bool {
        picturesOf[sidecar]?.contains { picture in
            byPicture[picture]?.contains { DiskPath($0.path) == sidecar } == true
        } == true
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
            folded: folded, byPicture: byPicture, picturesOf: picturesOf, caseSensitive: caseSensitive, byName: byName,
            withXMP: withXMP)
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

/// Search results' pairing, kept by folder while the same results show: a folder whose results and companions didn't
/// change since the last poll isn't paired again.
struct ResultsPairing {
    struct Folder {
        /// The folder's results and companions, by their paths, hashed with which is which.
        var stamp: Int
        /// The keys of the sidecars left unpaired there (`ResultsSidecarFolders.unpairedKeys`).
        var unpaired: Set<String>?
        /// The folder's results' sidecars, and every sidecar's pictures there, results or not.
        var byPicture: [DiskPath: [DirectoryEntry]]
        var picturesOf: [DiskPath: [DiskPath]]

        /// The pictures whose sidecars the folder's pairing says.
        var pictures: Dictionary<DiskPath, [DirectoryEntry]>.Keys { byPicture.keys }
    }

    var folders: [DiskPath: Folder] = [:]
    /// The pictures of the folders the last `ofResults` paired anew or let go of, as they were paired and as they are:
    /// a picture elsewhere is paired as it was.
    var repaired = Set<DiskPath>()
    /// Whether they were paired telling case apart: paired the other way, every folder is paired again.
    var caseSensitive = false

    /// What a folder's pairing is of: its results and its companions, in any order, each path by its bytes, so two
    /// spellings of one name are two.
    static func stamp(_ shown: [DirectoryEntry], _ beside: [DirectoryEntry]) -> Int {
        var sum = shown.count &* 31 &+ beside.count
        for entry in shown { sum = sum &+ DiskPath(entry.path).hashValue }
        for entry in beside { sum = sum &+ (DiskPath(entry.path).hashValue &* 3) }
        return sum
    }

    /// A folder's results paired with each other and with what lies beside them, as its listing would pair them; one
    /// beside them that is a result shown too (found again by a search that grew) is paired once, as the result. A
    /// sidecar whose key is `unpaired` belongs to no picture.
    static func pair(
        _ shown: [DirectoryEntry], _ beside: [DirectoryEntry], caseSensitive: Bool, unpaired: Set<String>? = nil,
        stamp: Int
    ) -> Folder {
        let shownPaths = Set(shown.lazy.map { DiskPath($0.path) })
        var besidePaths = Set<DiskPath>()
        let others = beside.filter { entry in
            let path = DiskPath(entry.path)
            return !shownPaths.contains(path) && besidePaths.insert(path).inserted
        }
        let paired = ListingSidecars(shown + others, caseSensitive: caseSensitive)
        var picturesOf = paired.picturesOf
        var byPicture = paired.byPicture.filter { shownPaths.contains($0.key) }
        if let unpaired {
            let left = picturesOf.keys.filter { sidecar in
                SidecarIndex.baseKey(ofSidecar: sidecar.name, caseSensitive: caseSensitive).map(unpaired.contains)
                    ?? false
            }
            if !left.isEmpty {
                let gone = Set(left)
                for sidecar in left { picturesOf[sidecar] = nil }
                byPicture = byPicture.compactMapValues { sidecars in
                    let kept = sidecars.filter { !gone.contains(DiskPath($0.path)) }
                    return kept.isEmpty ? nil : kept
                }
            }
        }
        return Folder(stamp: stamp, unpaired: unpaired, byPicture: byPicture, picturesOf: picturesOf)
    }
}
