// What lies beside a search's results in a folder listed to its end: the sidecars of the pictures found, and the
// pictures a sidecar of theirs is shared with
import FTFoundation
import Foundation

public enum SearchCompanions {
    /// The names of a folder, listed to its end, that go with the items a search found there (`found`, each with
    /// whether it is a folder): each sidecar of a picture found that isn't found itself, and each other picture such a
    /// sidecar is shared with, whether the search found the sidecar or not. `sidecars` and `pictures` are the folder's names with a sidecar's
    /// extension and those of its pictures and movies, found or not. Paired as the folder's listing pairs them
    /// (`SidecarIndex`), on a disk that tells case apart or not; in the folder's order of `sidecars` then `pictures`.
    public static func beside(
        found: [(name: String, isFolder: Bool)], sidecars: [String], pictures: [String], caseSensitive: Bool
    ) -> [String] {
        guard !sidecars.isEmpty, !found.isEmpty else { return [] }
        let foundNames = Set(found.lazy.map { FTFoundation.NameKeys.Exact($0.name) })
        // The folder's items as far as sidecars go: those found first, then the rest of its sidecars and pictures.
        let others = (sidecars + pictures).filter { !foundNames.contains(FTFoundation.NameKeys.Exact($0)) }
        let names = found.map(\.name) + others
        let folders = found.map(\.isFolder) + others.map { _ in false }
        let index = SidecarIndex(names: names, isFolder: folders, caseSensitive: caseSensitive)
        let foundCount = found.count
        var beside = Set<Int>()
        for (sidecar, pictures) in index.picturesOf where pictures.contains(where: { $0 < foundCount }) {
            // A sidecar of a picture found: itself, unless found, and the pictures it is shared with.
            if sidecar >= foundCount { beside.insert(sidecar) }
            for picture in pictures where picture >= foundCount { beside.insert(picture) }
        }
        return beside.sorted().map { others[$0 - foundCount] }
    }

    /// Whether a search's walk lists the items whose names start with a dot: asked to, or its conditions look for
    /// hidden items.
    public static func listsHidden(includeHidden: Bool, conditions: [SearchCondition]) -> Bool {
        includeHidden || SearchConditionCheck(conditions).wantsHidden
    }

    /// What lies beside the items found in `folder` (`beside`), the folder listed again to its end as the walk lists
    /// it: its files, those whose names start with a dot only with `includeHidden`. Nil when it can't be listed.
    public static func relisted(
        _ folder: String, rootPath: String, found: [(name: String, isFolder: Bool)], includeHidden: Bool,
        caseSensitive: Bool, read: (String) throws -> [DirectoryRecord] = NativeFileSystem().readDirectory
    ) -> [SearchResultItem]? {
        guard let records = try? read(folder) else { return nil }
        var sidecars: [String] = []
        var pictures: [String] = []
        for record in records where record.type == .file && (includeHidden || !record.name.hasPrefix(".")) {
            let ext = SearchResults.extensionOf(record.name)
            if SidecarIndex.extensions.contains(ext) {
                sidecars.append(record.name)
            } else if !ext.isEmpty {
                let kind = PreviewKind.of(fileExtension: ext)
                if kind == .pictures || kind == .movies { pictures.append(record.name) }
            }
        }
        let prefix = folder.hasSuffix("/") ? folder : folder + "/"
        let byName = Dictionary(records.map { (FTFoundation.NameKeys.Exact($0.name), $0) }) { first, _ in first }
        return beside(found: found, sidecars: sidecars, pictures: pictures, caseSensitive: caseSensitive).map { name in
            var item = SearchResults.item(
                rootPath: rootPath, path: prefix + name, name: name, parentPath: folder, isFolder: false,
                isHidden: name.hasPrefix("."))
            if let stats = byName[FTFoundation.NameKeys.Exact(name)]?.lstat {
                item.modifiedMs = stats.mtimeMs
                item.sizeBytes = stats.size
            }
            return item
        }
    }

    /// `item` with the time and size `info` read of it, as a folder's listing gives them: a folder has no size.
    static func stamp(_ item: inout SearchResultItem, _ info: stat) {
        item.modifiedMs = NativeFileSystem.milliseconds(Int64(info.st_mtimespec.tv_sec), info.st_mtimespec.tv_nsec)
        item.sizeBytes = (info.st_mode & S_IFMT) == S_IFDIR ? nil : Int64(info.st_size)
    }
}
