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
        // Only a pane that folds can carry anything: with none (Show as Files, the default), nothing is grouped, so a
        // write of thousands of items from many folders pays nothing here.
        let folding = candidates.filter { !$0.showsSearchResults && $0.content.foldsSidecars }
        guard !folding.isEmpty else { return [] }
        // The items by their folder, in the order given, keyed by the folder's spelling in one encoding: one pass,
        // where matching each against every folder seen took seconds for thousands of folders.
        var order: [String] = []
        var byFolder: [String: (folder: String, paths: [String])] = [:]
        for path in paths {
            let folder = NodePath.dirname(path)
            let key = folder.decomposedStringWithCanonicalMapping
            if byFolder[key] == nil {
                order.append(key)
                byFolder[key] = (folder, [])
            }
            byFolder[key]?.paths.append(path)
        }
        var carried: [DirectoryEntry] = []
        for key in order {
            guard let (folder, inFolder) = byFolder[key],
                let pane = folding.first(where: { NameKeys.pathsMatchIgnoringEncoding($0.content.folderPath, folder) })
            else { continue }
            carried += pane.content.sidecarsCarried(with: inFolder, onlyWhenAllGo: onlyWhenAllGo)
        }
        return carried
    }
}
