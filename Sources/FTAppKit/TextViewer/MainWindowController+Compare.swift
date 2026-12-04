// Compare from the list: View ▸ Compare opens the viewer on the pictures selected, comparing them, as Space and then C
// do; over a file shown it is the viewer's own C
import AppKit
import FTFileSystem
import FTFoundation

extension MainWindowController {
    /// The pictures selected in the active pane, in the list's order.
    var selectedPictures: [String] {
        let content = activePane.content
        let selected = Set(content.selection.paths.map(DiskPath.init))
        guard !selected.isEmpty else { return [] }
        return content.entries.lazy.filter {
            !$0.isDirectoryLike && PictureReader.isPicture(extension: $0.fileExtension)
                && selected.contains(DiskPath($0.path))
        }.map(\.path)
    }

    /// Whether View ▸ Compare can act now: over a file shown, as the viewer's C can; from the list, two pictures among
    /// those selected, or one picture selected alone and another in the folder, as Space and then C would compare.
    /// Asked at every change of the menus, so counted up to two, not over the whole list.
    var canCompareNow: Bool {
        let pane = activePane
        if let viewer = pane.viewer { return viewer.pictureCommandApplies(.viewerCompare) }
        let content = pane.content
        var selectedPictures = 0
        for path in content.selection.paths {
            guard let entry = content.listedEntry(at: path), !entry.isDirectoryLike,
                PictureReader.isPicture(extension: entry.fileExtension)
            else { continue }
            selectedPictures += 1
            if selectedPictures == 2 { return true }
        }
        guard selectedPictures == 1, content.selection.paths.count == 1 else { return false }
        return content.entries.lazy.filter {
            !$0.isDirectoryLike && PictureReader.isPicture(extension: $0.fileExtension)
        }.prefix(2).count == 2
    }

    /// ⌃⌘Y, View ▸ Compare. Over a file shown, Compare begins or ends, as C does there. From the list, what Space and
    /// then C do: two pictures or more selected open in the viewer as a set, the first the select and the second the
    /// candidate, which steps through the rest; one picture selected alone opens alone, compared with the picture
    /// after it in the folder (before it, from the last); one picture among other items has nothing to compare with
    /// in the set Space would open, and beeps. Compare begins once the first picture is read.
    func compareSelection() {
        let pane = activePane
        if let viewer = pane.viewer {
            if !viewer.runPictureCommand(.viewerCompare) { NSSound.beep() }
            return
        }
        let pictures = selectedPictures
        guard let first = pictures.first, pictures.count >= 2 || pane.content.selection.paths.count == 1 else {
            return NSSound.beep()
        }
        if pictures.count >= 2 {
            guard viewSelection(in: pane, start: first), let viewer = pane.viewer else { return NSSound.beep() }
            viewer.compareWhenShown = pictures[1]
            return
        }
        let folder = pane.content.entries.filter {
            !$0.isDirectoryLike && PictureReader.isPicture(extension: $0.fileExtension)
        }.map(\.path)
        guard let index = folder.firstIndex(where: { samePath($0, first) }), folder.count > 1 else {
            return NSSound.beep()
        }
        let candidate = folder[index + 1 < folder.count ? index + 1 : index - 1]
        pane.navigationHistory.record(first, mode: .push)
        let viewer = openViewer(in: pane, mode: .inPlace, path: first, focus: true)
        viewer.compareWhenShown = candidate
        paneChanged(.history, in: pane)
    }
}
