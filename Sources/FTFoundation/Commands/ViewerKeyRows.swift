// The commands whose keys in the viewer Settings → Shortcuts shows on their own row, as a second line of keys: the tag
// keys', Remove All Tags', Compare's and Survey's

public enum ViewerKeyRows {
    /// The viewer's command whose keys are `command`'s in the viewer, shown on its row under "Viewer"; nil for any
    /// other command.
    public static func viewerCommand(of command: ShortcutCommandID) -> ShortcutCommandID? {
        switch command {
        case .compare: .viewerCompare
        case .survey: .viewerSurvey
        default: TagKeys.viewerCommand(of: command)
        }
    }

    /// The viewer's commands shown on another command's row (`viewerCommand`), and not as rows of their own.
    public static func isShownOnItsCommandsRow(_ command: ShortcutCommandID) -> Bool {
        command == .viewerCompare || command == .viewerSurvey || TagKeys.isShownOnItsCommandsRow(command)
    }
}
