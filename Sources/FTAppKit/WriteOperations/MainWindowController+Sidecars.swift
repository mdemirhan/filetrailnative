// Which pane says whether a write carries a picture's sidecars
import AppKit
import FTFileSystem
import FTFoundation

extension MainWindowController {
    /// The sidecars a write on `paths` takes with them (`ListingSidecars.carried`): for the items of each folder, the
    /// pane that shows that folder decides, this tab's active pane first, then its other pane, then the panes of the
    /// other tabs (a drag from another window). Only a pane that shows the folder in the Previews view with its sidecars
    /// folded carries them: one in another view, one that shows them as files, or search results, carries none, and nor
    /// does a folder no pane shows.
    func sidecarsCarried(with paths: [String], onlyWhenAllGo: Bool) -> [DirectoryEntry] {
        guard !paths.isEmpty else { return [] }
        let others = (NSApp.delegate as? AppDelegate)?.explorerWindows?.allTabs.filter { $0 !== self } ?? []
        let candidates = [activePane] + panes.filter { $0 !== activePane } + others.flatMap(\.panes)
        // The items by their folder, in the order given.
        var folders: [(folder: String, paths: [String])] = []
        for path in paths {
            let folder = NodePath.dirname(path)
            if let at = folders.firstIndex(where: { NameKeys.pathsMatchIgnoringEncoding($0.folder, folder) }) {
                folders[at].paths.append(path)
            } else {
                folders.append((folder, [path]))
            }
        }
        var carried: [DirectoryEntry] = []
        for (folder, inFolder) in folders {
            guard
                let pane = candidates.first(where: {
                    !$0.showsSearchResults && NameKeys.pathsMatchIgnoringEncoding($0.content.folderPath, folder)
                })
            else { continue }
            carried += pane.content.sidecarsCarried(with: inFolder, onlyWhenAllGo: onlyWhenAllGo)
        }
        return carried
    }
}
