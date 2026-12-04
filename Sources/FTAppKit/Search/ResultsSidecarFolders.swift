// The folders of search results whose sidecars are paired with their pictures
import FTFileSystem
import FTFoundation
import Foundation

/// The folders of search results whose sidecars can be paired: those the walk on screen listed to their end
/// (`SearchUpdate.foldersListedWhole`), where every picture a sidecar is shared with is a result or a companion,
/// whether the results shown are all of them or not. Any other folder pairs nothing: its pictures carry no sidecar into
/// a write, which leaves their sidecars where they are.
///
/// A write that puts a name into such a folder may give a sidecar there a picture the results don't know of (`Trip.ARW`
/// beside a `Trip.JPG` renamed from the results): the names it put there are kept with the folder, and a sidecar whose
/// pictures they could change (`SidecarIndex.baseKeys(touchedBy:)`) isn't paired until the folder is listed again.
struct ResultsSidecarFolders: Equatable {
    struct Folder: Equatable {
        /// The names writes put into the folder since it was listed.
        var written: [String] = []
        /// How many writes put names into it: a listing begun before one is no longer of the folder as it is.
        var writes = 0
    }

    /// Each folder by its path as the walk spelled it.
    private(set) var folders: [DiskPath: Folder] = [:]

    var isEmpty: Bool { folders.isEmpty }

    func contains(_ folder: DiskPath) -> Bool { folders[folder] != nil }

    var paths: Set<DiskPath> { Set(folders.keys) }

    /// The walk listed `folder` to its end.
    mutating func listed(_ folder: String) {
        let key = DiskPath(folder)
        if folders[key] == nil { folders[key] = Folder() }
    }

    /// A write put `path` into its folder: whether that folder is one of these, which then waits to be listed again.
    @discardableResult
    mutating func put(_ path: String) -> DiskPath? {
        let folder = DiskPath(NodePath.dirname(path))
        guard folders[folder] != nil else { return nil }
        folders[folder]?.written.append(NodePath.basename(path))
        folders[folder]?.writes += 1
        return folder
    }

    /// The folders renamed by a write, or inside one renamed, are known under their new paths.
    mutating func follow(_ renames: SearchResultRenames) {
        guard !renames.isEmpty else { return }
        var moved: [DiskPath: Folder] = [:]
        for (path, folder) in folders {
            let now = renames.path(path.string).map(DiskPath.init) ?? path
            moved[now] = folder
        }
        folders = moved
    }

    /// `folder` was listed again, as it was after `writes` writes: the names they put there are known now. A write
    /// since leaves it waiting.
    mutating func relisted(_ folder: DiskPath, afterWrites writes: Int) {
        guard folders[folder]?.writes == writes else { return }
        folders[folder]?.written = []
    }

    /// The keys of the sidecars in `folder` that aren't paired, those whose pictures a name written there could
    /// change; nil when every sidecar there is.
    func unpairedKeys(in folder: DiskPath, caseSensitive: Bool) -> Set<String>? {
        guard let written = folders[folder]?.written, !written.isEmpty else { return nil }
        var keys = Set<String>()
        for name in written { keys.formUnion(SidecarIndex.baseKeys(touchedBy: name, caseSensitive: caseSensitive)) }
        return keys
    }

    /// The folders waiting to be listed again, each with how many writes had put names there.
    var waiting: [(folder: DiskPath, writes: Int)] {
        folders.compactMap { path, folder in folder.written.isEmpty ? nil : (path, folder.writes) }
    }
}
