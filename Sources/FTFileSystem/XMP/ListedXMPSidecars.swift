// Which pictures of the folders on screen have an XMP sidecar, as their listings' names tell
import FTFoundation
import Foundation
import os

/// The pictures with an XMP sidecar by name of each folder a pane shows, as its listing pairs them (`SidecarIndex`):
/// a picture of such a folder with none isn't looked for one beside it on disk (`XMPLookup.turn`), four looks a
/// picture that on a network share are a trip each. A pane gives its folder's when it is read and takes them back
/// when it leaves it, so what is kept is of folders being watched; a folder no pane shows is looked in as ever.
public enum ListedXMPSidecars {
    private struct Folder {
        /// What the folder's listing read last says.
        var pictures: Set<DiskPath>
        /// The panes showing the folder.
        var owners: Set<ObjectIdentifier>
    }

    private static let folders = OSAllocatedUnfairLock(initialState: [DiskPath: Folder]())

    /// The pane `owner` shows `folder`, whose listing gives `pictures` an XMP sidecar by name; any other folder it
    /// showed is let go.
    public static func listed(_ folder: String, pictures: Set<DiskPath>, by owner: ObjectIdentifier) {
        let key = DiskPath(folder)
        folders.withLock { folders in
            leave(owner, except: key, in: &folders)
            var entry = folders[key] ?? Folder(pictures: [], owners: [])
            entry.owners.insert(owner)
            entry.pictures = pictures
            folders[key] = entry
        }
    }

    /// The pane `owner` shows no folder whose listing it gave, or one whose listing says nothing of its sidecars.
    public static func left(by owner: ObjectIdentifier) {
        folders.withLock { leave(owner, except: nil, in: &$0) }
    }

    /// Whether the picture at `path` has an XMP sidecar by name, as the listing of its folder on screen says; nil when
    /// no pane shows its folder.
    public static func hasSidecar(_ path: String) -> Bool? {
        let picture = DiskPath(path)
        return folders.withLock { $0[picture.parent].map { $0.pictures.contains(picture) } }
    }

    private static func leave(_ owner: ObjectIdentifier, except kept: DiskPath?, in folders: inout [DiskPath: Folder]) {
        for (key, var entry) in folders where key != kept && entry.owners.contains(owner) {
            entry.owners.remove(owner)
            if entry.owners.isEmpty {
                folders[key] = nil
            } else {
                folders[key] = entry
            }
        }
    }
}
