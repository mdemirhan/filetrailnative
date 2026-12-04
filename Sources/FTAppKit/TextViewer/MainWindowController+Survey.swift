// Survey: the pictures selected, from two to six, shown together in the Viewer view
import AppKit
import FTFileSystem
import FTFoundation

extension MainWindowController {
    /// The pictures `pane` selects, in the list's order: what Survey shows.
    func surveyPictures(of pane: BrowserPane) -> [String] {
        let content = pane.content
        let selected = Set(content.selection.paths.map(DiskPath.init))
        guard selected.count >= 2 else { return [] }
        return content.entries.lazy.filter {
            !$0.isDirectoryLike && PictureReader.isPicture(extension: $0.fileExtension)
                && selected.contains(DiskPath($0.path))
        }.map(\.path)
    }

    /// Whether two of the pictures `surveyPictures(of:)` gives are selected: for the menus, which ask at every change, so
    /// counted from the selection up to two, not from the whole list.
    var hasPicturesToSurvey: Bool { hasPicturesToSurvey(in: activePane) }

    /// Whether `pane` selects two pictures, counted from the selection up to two.
    func hasPicturesToSurvey(in pane: BrowserPane) -> Bool {
        let content = pane.content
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
}
