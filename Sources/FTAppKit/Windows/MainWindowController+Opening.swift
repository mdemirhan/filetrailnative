// What a double-click and Return do to the selected files, as Settings → Files → Opening Files says for the view on
// screen: open them in their apps, show them in the viewer, or (Return) rename
import AppKit
import FTFileSystem
import FTFoundation

extension MainWindowController {
    /// The views of Opening Files the active pane shows: Previews, or the file views; search results' own view.
    var openingViews: OpeningViews { OpeningViews(shownViewMode) }

    /// Return in the file list, with something selected: Rename, or Show in Viewer, as Settings says for this view.
    func pressedReturn() {
        let selected = content.selectedEntries
        guard !selected.isEmpty else { return }
        switch preferences.returnKeyAction(in: openingViews) {
        case .rename: renameSelected()
        case .viewer: showInViewer(selected, clicked: nil)
        }
    }

    /// A double-click on `clicked`, of the items `entries` (several when it was made on one of several selected):
    /// they open in their apps, all of them, as Finder opens them, or show in the viewer, as Settings says for this
    /// view; ⌥ makes the other choice once. ⌘-double-click on a folder opens it in a new tab, as before.
    func doubleClicked(_ entries: [DirectoryEntry], on clicked: DirectoryEntry, newTab: Bool, option: Bool) {
        if newTab { return open([clicked], inNewTab: true) }
        let setting = preferences.doubleClickAction(in: openingViews)
        switch option ? setting.other : setting {
        case .open: open(entries)
        case .viewer: showInViewer(entries, clicked: clicked)
        }
    }

    /// Show in Viewer, for a double-click or Return: one file the viewer shows the content of shows there, in place
    /// of the folder; anything else opens as it always does (a folder goes in, an app launches, an installer, a disk
    /// image, an archive or a script opens). Several items show in the viewer as a set it steps through, from the one
    /// double-clicked (from the first file for Return), unless that one is itself something that opens.
    func showInViewer(_ entries: [DirectoryEntry], clicked: DirectoryEntry?) {
        guard let lead = clicked ?? (entries.count == 1 ? entries.first : nil) else {
            if !viewSelection(in: activePane, start: nil) { NSSound.beep() }
            return
        }
        let pane = activePane
        let navigations = pane.navigationCount
        whenTheViewerShows(lead) { [weak self] shows in
            guard let self, pane === self.activePane, pane.navigationCount == navigations, pane.viewer == nil else {
                return
            }
            guard shows else { return self.open([lead]) }
            if entries.count > 1 {
                _ = self.viewSelection(in: pane, start: lead.path)
            } else {
                self.openInViewer(lead.path)
            }
        }
    }

    /// Whether the viewer shows what is in `entry` (`ViewerContent`): at once by its name where that says, or once
    /// a link's original or the first bytes of a file of a kind the rule doesn't know are read, off the main thread.
    func whenTheViewerShows(_ entry: DirectoryEntry, _ then: @escaping @MainActor (Bool) -> Void) {
        let kind = AliasOriginals.shared.commandKind(entry)
        guard kind.isViewerFile else { return then(false) }
        let path = entry.path
        if !kind.isLink, kind != .alias {
            switch ViewerContent.of(name: entry.name, isPackage: kind == .bundle) {
            case .shows: return then(true)
            case .card: return then(false)
            case .showsIfText: break
            }
        }
        Task {
            let shows = await BlockingWork.run { Self.viewerShows(path) }
            then(shows)
        }
    }

    /// `whenTheViewerShows`, of the item at `path`, a link followed to its original: may wait on its disk.
    nonisolated static func viewerShows(_ path: String) -> Bool {
        guard let original = Links.original(of: path) else { return false }
        let url = DiskPath(original).url(isDirectory: false)
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        if values?.isDirectory == true, values?.isPackage != true { return false }
        return ViewerContent.shows(name: NodePath.basename(original), isPackage: values?.isPackage == true) {
            guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
            defer { try? handle.close() }
            return try? handle.read(upToCount: TextDecoding.sniffLength)
        }
    }

    // MARK: The viewer on several items

    /// The viewer on the files of `pane`'s selection of several items, in place of the folder, from `start` (else
    /// the first selected file in the list's order): ← and → step through them only, the folders among them passed
    /// over, and the list's selection stays as it is while they are stepped through, coming back with the last file
    /// shown leading once the viewer closes. False with no file among them, or a viewer there already.
    @discardableResult
    func viewSelection(in pane: BrowserPane, start: String?) -> Bool {
        guard pane.viewer == nil else { return false }
        let selection = pane.content.selection
        let files = pane.content.selectedEntries.filter { $0.kind.isViewableFile || $0.kind == .alias }.map(\.path)
        guard let first = start.flatMap({ start in files.first { samePath($0, start) } }) ?? files.first else {
            return false
        }
        if pane !== activePane { activate(pane) }
        let set = ViewerSelectionSet(selection: selection, files: files)
        pane.navigationHistory.record(first, mode: .push)
        openViewer(in: pane, mode: .inPlace, path: first, focus: true, selectionSet: set)
        paneChanged(.history, in: pane)
        return true
    }
}

/// The items of a list's selection the viewer steps through, and the selection itself, to give back to the list as it
/// was when the viewer closes.
@MainActor
final class ViewerSelectionSet {
    let selection: ContentSelection
    /// The files among them, as the disk spells them.
    let files: Set<DiskPath>

    init(selection: ContentSelection, files: [String]) {
        self.selection = selection
        self.files = Set(files.map(DiskPath.init))
    }

    func contains(_ path: String) -> Bool { files.contains(DiskPath(path)) }
}
