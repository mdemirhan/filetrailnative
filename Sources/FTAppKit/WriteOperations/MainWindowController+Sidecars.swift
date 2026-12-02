// Which pane says whether a write carries a picture's sidecars
import AppKit
import FTFileSystem
import FTFoundation

extension MainWindowController {
    /// The sidecars a write on `paths` takes with them (`ListingSidecars.carried`). For the items of each folder, the
    /// first pane that shows that folder decides: this tab's active pane, where the command came from, then its other
    /// pane, then the other windows' panes, each window's active one first (a drag whose pane is gone). A drag asks the
    /// pane it came from instead (`TabDragDrop.sidecars`). Only a pane that shows the
    /// folder in the Previews view with its sidecars folded carries them: the active pane showing it in another view or
    /// as files carries none, whatever another pane on the same folder does. Search results in the active pane carry
    /// none: the items came from them, where sidecars are files. A folder no pane shows carries none.
    func sidecarsCarried(with paths: [String], onlyWhenAllGo: Bool) -> [DirectoryEntry] {
        guard !paths.isEmpty, !activePane.showsSearchResults else { return [] }
        let others = (NSApp.delegate as? AppDelegate)?.explorerWindows?.allTabs.filter { $0 !== self } ?? []
        let candidates =
            [activePane] + panes.filter { $0 !== activePane }
            + others.flatMap { tab in [tab.activePane] + tab.panes.filter { $0 !== tab.activePane } }
        // Only a pane that folds can carry anything: with none (Show as Files, the default), nothing is grouped, so a
        // write of thousands of items from many folders pays nothing here.
        guard candidates.contains(where: { !$0.showsSearchResults && $0.content.foldsSidecars }) else { return [] }
        let showing = candidates.filter { !$0.showsSearchResults }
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
                let pane = showing.first(where: { NameKeys.pathsMatchIgnoringEncoding($0.content.folderPath, folder) }),
                pane.content.foldsSidecars
            else { continue }
            carried += pane.content.sidecarsCarried(with: inFolder, onlyWhenAllGo: onlyWhenAllGo)
        }
        return carried
    }
}

extension MainWindowController {
    /// The sidecars a clipboard command on `paths` takes along (Add to Copied or Cut Items, Remove from Clipboard, Copy
    /// Instead of Moving), as Copy and Cut do (`sidecarsCarried`), and those of them another picture of theirs among
    /// `staying` keeps: a sidecar a RAW and its JPEG share stays on the clipboard, as it was, while either of them
    /// does.
    func clipboardSidecars(with paths: [String], keptBy staying: [String]) -> (carried: [String], kept: Set<DiskPath>) {
        let carried = sidecarsCarried(with: paths, onlyWhenAllGo: false).map(\.path)
        guard !carried.isEmpty else { return ([], []) }
        let acted = Set((paths + carried).map(DiskPath.init))
        let others = staying.filter { !acted.contains(DiskPath($0)) }
        guard !others.isEmpty else { return (carried, []) }
        return (carried, Set(sidecarsCarried(with: others, onlyWhenAllGo: false).map { DiskPath($0.path) }))
    }
}
