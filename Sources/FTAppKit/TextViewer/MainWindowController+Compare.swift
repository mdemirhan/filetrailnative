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

    /// Whether View ▸ Compare can act now: in the Viewer view, as its C can; from another view, two pictures among
    /// those selected, or one picture selected alone and another in the folder. Asked at every change of the menus,
    /// so counted up to two, not over the whole list.
    var canCompareNow: Bool {
        let pane = activePane
        if let viewer = viewerOfView(in: pane) { return viewer.pictureCommandApplies(.viewerCompare) }
        guard pane.viewer == nil else { return false }
        let content = pane.content
        var selectedPictures = 0
        for path in content.selection.paths {
            guard let entry = content.listedEntry(at: path), Self.isPictureEntry(entry) else { continue }
            selectedPictures += 1
            if selectedPictures == 2 { return true }
        }
        guard selectedPictures == 1, content.selection.paths.count == 1 else { return false }
        return content.entries.lazy.filter(Self.isPictureEntry).prefix(2).count == 2
    }

    /// ⌃⌘Y, View ▸ Compare. In the Viewer view, Compare begins or ends, as C does there. From another view, the pane
    /// goes to the Viewer view and Compare begins there: two pictures or more selected, the first the select and the
    /// second the candidate, which steps through the rest; one picture selected alone, compared with the picture
    /// after it in the folder (before it, from the last). One picture among other items has nothing to compare it
    /// with, and beeps.
    func compareSelection() {
        let pane = activePane
        if let viewer = viewerOfView(in: pane) {
            if !viewer.runPictureCommand(.viewerCompare) { NSSound.beep() }
            return
        }
        guard canCompareNow, let first = selectedPictures.first,
            viewFile(
                leading: first,
                then: { [weak self, weak pane] in
                    guard let self, let pane else { return }
                    self.compare(true, in: pane)
                })
        else {
            return NSSound.beep()
        }
    }
}
