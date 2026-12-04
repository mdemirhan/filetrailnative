// Survey: two to six pictures selected, shown together in the pane
import AppKit
import FTFileSystem
import FTFoundation

extension MainWindowController {
    /// The pictures selected in the active pane, in the list's order: what Survey shows.
    var surveyPictures: [String] {
        let content = activePane.content
        let selected = Set(content.selection.paths.map(DiskPath.init))
        guard selected.count >= 2 else { return [] }
        return content.entries.lazy.filter {
            !$0.isDirectoryLike && PictureReader.isPicture(extension: $0.fileExtension)
                && selected.contains(DiskPath($0.path))
        }.map(\.path)
    }

    /// Whether two of the pictures `surveyPictures` gives are selected: for the menus, which ask at every change, so
    /// counted from the selection up to two, not from the whole list.
    var hasPicturesToSurvey: Bool {
        let content = activePane.content
        guard content.selection.paths.count >= 2 else { return false }
        var found = 0
        for path in content.selection.paths {
            guard let entry = content.listedEntry(at: path), !entry.isDirectoryLike,
                PictureReader.isPicture(extension: entry.fileExtension)
            else { continue }
            found += 1
            if found == 2 { return true }
        }
        return false
    }

    /// ⇧⌘Y, View ▸ Survey: the pictures selected show together in the pane, the first six, the first of them active.
    func survey() {
        let pane = activePane
        let pictures = surveyPictures
        guard pane.viewer == nil, pictures.count >= 2 else { return NSSound.beep() }
        pane.navigationHistory.record(pictures[0], mode: .push)
        openViewer(in: pane, mode: .inPlace, path: pictures[0], focus: true)
        pane.viewer?.beginSurvey(pictures)
        paneChanged(.history, in: pane)
    }

    /// Esc ended Survey: the viewer closes, and the list selects the pictures it still showed.
    func surveyEnded(_ remaining: [String], in pane: BrowserPane) {
        Task { [weak self] in
            guard let self, await self.closeViewer(in: pane) else { return }
            let listed = remaining.filter { pane.content.listedEntry(at: $0) != nil }
            if !listed.isEmpty { pane.content.select(paths: listed) }
        }
    }
}
