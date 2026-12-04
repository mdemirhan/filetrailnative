// The menus' and the keys' commands that act on the file a viewer beside the other pane's list shows, as the
// right-click menu over that file does; the Viewer view's act on the pane's selection, as any view's

import AppKit
import FTFileSystem
import FTFoundation

extension MainWindowController {
    /// The active pane's viewer when it shows a file beside the other pane's list, not as the pane's view.
    var besideViewer: TextViewerController? {
        guard let viewer = activePane.viewer, viewer.mode != .inPlace else { return nil }
        return viewer
    }

    /// Runs `command` on the file the active pane shows, when it is one of those that act on it there
    /// (`CommandAvailability.actsOnFileShown`): Rename, Duplicate and Tags… on one of the folder's files, as Move to
    /// Trash takes it; Copy Path, Share…, Reveal in Folder, Show in Finder and Open in Other Pane on any file shown.
    /// False for any other command, or with no file shown, for the list's selection to have it.
    func performOnFileShown(_ command: AppCommand) -> Bool {
        guard focusedPane != .tree, besideViewer != nil,
            let changes = CommandAvailability.actsOnFileShown[command]
        else { return false }
        guard let path = changes ? fileShownToChange : fileInPlaceToOpen, command != .openSelectionInOtherPane else {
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

    /// The file Rename, Duplicate and Tags… take while the active pane shows one beside the list: the file shown.
    /// Never one in the Trash or gone.
    var fileShownToChange: String? {
        guard let viewer = besideViewer, viewer.gone == nil, let target = viewer.targetPath,
            !Paths.isInsideTrash(target, homePath: trashHomePath)
        else { return nil }
        return target
    }

    /// What the File menu's row of tag colors acts on: what the commands act on, or beside the list, the file shown.
    var tagColorPaths: [String] {
        guard focusedPane != .tree, besideViewer != nil else { return selectedPaths }
        return fileShownToChange.map { [$0] } ?? []
    }

    /// The active pane's file shows its text with the keyboard, to be read: not edited, and no field of the viewer's
    /// (its find bar's) has the keyboard.
    var viewerTextIsRead: Bool {
        guard let text = textEditingWindow?.firstResponder as? ViewerTextView, !text.isEditable,
            let viewer = besideViewer, viewer.hasKeyboard
        else { return false }
        return text.isDescendant(of: viewer.view)
    }

    /// A command the file shown has, run while its text has the keyboard to be read, where no pane counts as focused
    /// (`CommandAvailability.runsFromViewerText`, which `canRun` takes so too); never while the text is edited.
    func runsFromViewerText(_ command: AppCommand) -> Bool {
        focusedPane == nil && viewerTextIsRead && CommandAvailability.runsFromViewerText.contains(command)
    }

    /// The key's command, when it is one the file shown runs while its text is read: the text keeps no key for it
    /// (⌘⌫ moves the file to the Trash), and the window takes it (F2 renames it).
    func viewerTextCommand(_ event: NSEvent) -> AppCommand? {
        // The Viewer view's text being read counts as the pane's view (`focusedPane` is the content): the same keys
        // the text keeps for nothing go to the window there.
        let inView = viewerInView?.keyboardInReadText == true && focusedPane == .content
        guard viewerTextIsRead || inView,
            let pressed = Shortcuts.fromKeyboardEvent(ContentKeyboard.shortcutEvent(event)),
            let id = ShortcutCommands.resolve(preferences.shortcutOverrides).command(pressed: pressed),
            let command = AppCommand(rawValue: id.rawValue),
            inView ? CommandAvailability.runsFromViewerText.contains(command) : runsFromViewerText(command)
        else { return nil }
        return command
    }

    /// A key of the file shown's commands while its text is read (`viewerTextCommand`): run, or a beep where it can't
    /// act now (a file gone). Whether the key was taken.
    func viewerTextKey(_ event: NSEvent) -> Bool {
        guard let command = viewerTextCommand(event) else { return false }
        guard canPerform(command) else {
            NSSound.beep()
            return true
        }
        if WriteStartingShortcuts.runs(command.rawValue, isRepeat: event.isARepeat) { perform(command) }
        return true
    }

    /// The right-click menu's item over the file shown that each command is.
    private static let fileShownAction: [AppCommand: ContextMenuActionID] = [
        .renameSelection: .rename, .duplicateSelection: .duplicate, .editTags: .tags, .copyPath: .copyPath,
        .shareSelection: .share, .revealInFolder: .revealInFolder,
    ]
}
