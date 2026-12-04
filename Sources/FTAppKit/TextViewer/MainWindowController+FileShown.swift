// The menus' and the keys' commands that act on the file a pane shows in place of the list's selection under it, as
// the right-click menu over that file does
import AppKit
import FTFileSystem
import FTFoundation

extension MainWindowController {
    /// Runs `command` on the file the active pane shows, when it is one of those that act on it there
    /// (`CommandAvailability.actsOnFileShown`): Rename, Duplicate and Tags… on one of the folder's files, as Move to
    /// Trash takes it; Copy Path, Share…, Reveal in Folder, Show in Finder and Open in Other Pane on any file shown.
    /// False for any other command, or with no file shown, for the list's selection to have it.
    func performOnFileShown(_ command: AppCommand) -> Bool {
        guard focusedPane != .tree, activePane.viewer != nil,
            let changes = CommandAvailability.actsOnFileShown[command]
        else { return false }
        guard let path = changes ? fileShownToChange : fileInPlaceToOpen,
            command != .openSelectionInOtherPane || activePane.viewer?.mode == .inPlace
        else {
            NSSound.beep()
            return true
        }
        switch command {
        case .showInFinder:
            contextMenus.revealInFinder([path])
        case .openSelectionInOtherPane:
            openFileInOtherPane(path)
        default:
            guard let action = Self.fileShownAction[command] else { return false }
            let listed = panes.lazy.compactMap { $0.content.listedEntry(at: path) }.first
            let entry = listed.map(ContextMenuCoordinator.commandEntry) ?? CommandEntry(path: path, kind: .file)
            let subject = ContextMenuSubject(
                surface: .viewer, scope: .selection, paths: [path], targetPath: path, entries: [entry])
            contextMenus.contextMenu(perform: action, subject: subject)
        }
        return true
    }

    /// The file Rename, Duplicate and Tags… take while the active pane shows one: in place of the folder, the file Move
    /// to Trash takes (one of the folder's files); beside the list, the file shown. Never one in the Trash or gone.
    var fileShownToChange: String? {
        guard let viewer = activePane.viewer, viewer.gone == nil, let target = viewer.targetPath,
            !Paths.isInsideTrash(target, homePath: trashHomePath)
        else { return nil }
        return viewer.mode == .inPlace ? fileInPlaceToTrash : target
    }

    /// What the File menu's row of tag colors acts on: the list's selection, or over a file shown, that file.
    var tagColorPaths: [String] {
        guard focusedPane != .tree, activePane.viewer != nil else { return selectedPaths }
        return fileShownToChange.map { [$0] } ?? []
    }

    /// A command the file shown has, run while its viewer's text has the keyboard to be read, where no pane counts as
    /// focused (`CommandAvailability.canRun` takes it so too); never while the text is edited.
    func runsFromViewerText(_ command: AppCommand) -> Bool {
        guard focusedPane == nil, let viewer = activePane.viewer, viewer.hasKeyboard, !viewer.isEditing else {
            return false
        }
        return CommandAvailability.actsOnFileShown[command] != nil
    }

    /// The right-click menu's item over the file shown that each command is.
    private static let fileShownAction: [AppCommand: ContextMenuActionID] = [
        .renameSelection: .rename, .duplicateSelection: .duplicate, .editTags: .tags, .copyPath: .copyPath,
        .shareSelection: .share, .revealInFolder: .revealInFolder,
    ]
}
