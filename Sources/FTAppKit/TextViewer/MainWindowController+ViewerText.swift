// The window's keys while the Viewer view's text has the keyboard to be read: those the text keeps for nothing act on
// the selection, as from a list

import AppKit
import FTFileSystem
import FTFoundation

extension MainWindowController {
    /// The key's command, when it is one the window runs while the Viewer view's text has the keyboard to be read
    /// (`CommandAvailability.runsFromViewerText`): the text keeps no key for it (⌘⌫ moves the file to the Trash), and
    /// the window takes it (F2 renames it). The text being read counts as the pane's view (`focusedPane` is the
    /// content).
    func viewerTextCommand(_ event: NSEvent) -> AppCommand? {
        guard viewerInView?.keyboardInReadText == true, focusedPane == .content,
            let pressed = Shortcuts.fromKeyboardEvent(ContentKeyboard.shortcutEvent(event)),
            let id = windowShortcuts.shortcuts.command(pressed: pressed),
            let command = AppCommand(rawValue: id.rawValue), CommandAvailability.runsFromViewerText.contains(command)
        else { return nil }
        return command
    }

    /// A key of those commands while the Viewer view's text is read (`viewerTextCommand`): run, or a beep where it
    /// can't act now. Whether the key was taken.
    func viewerTextKey(_ event: NSEvent) -> Bool {
        guard let command = viewerTextCommand(event) else { return false }
        guard canPerform(command) else {
            NSSound.beep()
            return true
        }
        if WriteStartingShortcuts.runs(command.rawValue, isRepeat: event.isARepeat) { perform(command) }
        return true
    }
}
