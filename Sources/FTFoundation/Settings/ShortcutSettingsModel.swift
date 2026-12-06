// The rows, the search, the recorder and the notes under a row
import Foundation

/// A place for a key: a command and its main (0) or alternate (1) key.
public struct ShortcutSlot: Equatable, Sendable, Hashable {
    public var id: ShortcutCommandID
    public var index: Int

    public init(id: ShortcutCommandID, index: Int) {
        self.id = id
        self.index = index
    }
}

/// What is said under a row: why a key was refused, something to know about the key just given, or whether to take a
/// key from the command that has it.
public enum ShortcutRowNote: Equatable, Sendable {
    case refused(ShortcutCommandID, String)
    case info(ShortcutCommandID, String)
    case conflict(ShortcutCommandID, index: Int, shortcut: String, other: String)

    public var commandID: ShortcutCommandID {
        switch self {
        case .refused(let id, _), .info(let id, _), .conflict(let id, _, _, _): id
        }
    }

    /// The sentence of the note.
    public var text: String {
        switch self {
        case .refused(_, let text), .info(_, let text): text
        case .conflict(_, _, let shortcut, let other): "\(ShortcutLabels.format(shortcut)) is already used by \(other)."
        }
    }
}

/// Keys pressed to search Settings › Shortcuts by: a whole shortcut, which finds the command that has it, or modifiers
/// alone, which find every key with just those modifiers.
public enum ShortcutKeyQuery: Equatable, Sendable {
    case shortcut(String)
    case modifiers(control: Bool, option: Bool, shift: Bool, command: Bool)

    /// Whether `shortcut`, as the table writes it, is what was pressed.
    public func matches(_ shortcut: String) -> Bool {
        let written = Shortcuts.normalize(shortcut) ?? shortcut
        switch self {
        case .shortcut(let pressed): return written == (Shortcuts.normalize(pressed) ?? pressed)
        case .modifiers:
            guard let modifiers = Self.modifiers(of: written) else { return false }
            return modifiers == self
        }
    }

    /// Just the modifiers of `shortcut`.
    public static func modifiers(of shortcut: String) -> ShortcutKeyQuery? {
        guard let parsed = Shortcuts.parse(shortcut) else { return nil }
        return .modifiers(control: parsed.ctrl, option: parsed.option, shift: parsed.shift, command: parsed.cmd)
    }

    /// As the search field shows it: "⌥1", or "⌥⌘" for modifiers alone.
    public var label: String {
        switch self {
        case .shortcut(let shortcut): return ShortcutLabels.format(shortcut)
        case .modifiers(let control, let option, let shift, let command):
            return (control ? "⌃" : "") + (option ? "⌥" : "") + (shift ? "⇧" : "") + (command ? "⌘" : "")
        }
    }
}

/// The texts of Settings › Shortcuts.
public enum ShortcutSettingsText {
    public static let intro =
        "Click a key, or Key 1 or Key 2, then press the new keys. Esc cancels, and ⌫ removes the key."
    public static let standardGroupNote =
        "These are the same in every Mac app or shared with text fields, so they can’t be changed."
    public static let tagsGroupNote =
        "Choose a tag for each tag key, then give it a key for the whole app, a key for the viewer, or both. In the app "
        + "a key needs ⌥, ⌃ or ⌘, as plain letters start the filter; in the viewer a letter on its own is enough while "
        + "the viewer has the keyboard. A tag key puts its tag on the items that don’t have it; Remove All Tags takes "
        + "every tag off. The tags listed are those in use on this Mac and the seven colors."
    /// Before the keys of a row that has a key of the viewer's too: those that act everywhere, and the viewer's.
    public static let appKeysCaption = "App"
    public static let viewerKeysCaption = "Viewer"
    /// The setting under the tag keys, and what it does.
    /// Under a tag key whose tag no item on this Mac has any more: its key still puts it on, in the color it was
    /// chosen in.
    public static let tagNotInUse = "Not in use"
    /// The tag picker's choice of none.
    public static let noTag = "None"

    public static let searchPlaceholder = "Search commands or keys"
    /// The search field while it takes the keys pressed (`ShortcutKeyQuery`).
    public static let keySearchPlaceholder = "Press keys…"
    public static let keySearchButton = "Search by Keys"

    /// And Rename's while Return renames, in the views `returnRenamesIn` names (Settings → Files → Opening Files).
    public static func hint(_ id: ShortcutCommandID, returnRenamesIn views: [OpeningViews] = OpeningViews.allCases)
        -> String?
    {
        switch id {
        case .renameSelection: renameHint(views)
        case .openSelectedItem: "Opens the selected items in their apps, whatever a double-click does."
        case .toggleFavorite: "Removes the folder when it is a favorite already."
        case .increaseSize, .decreaseSize, .resetSize:
            "Resizes the icons, the Compact List’s columns or the previews, and zooms a PDF or document in a pane."
        case .closePane: "Closes the tab when it has one pane."
        case .closeTab: "Closes the tab with both its panes."
        case .duplicatePane: "Opens a copy of this pane beside it, in place of the other pane if there is one."
        case .nextViewerFile, .previousViewerFile: "Text being edited keeps the arrows for its caret."
        case .viewerExtendSelectionRight, .viewerExtendSelectionLeft:
            "Over pictures, cards and several shown; the Viewer shows what is selected. Text and PDFs keep the keys."
        case .compare:
            "From the list, the pictures selected. The viewer’s key is its only while it has the keyboard."
        case .viewerZoom, .viewerZoomActual, .viewerZoomToFace, .viewerZoomToPreviousFace, .viewerRawPreview,
            .viewerUseSavedEdits, .viewerAutoAdjust, .viewerHistogram,
            .viewerExposureWarnings, .viewerInfo,
            .viewerNavigator, .viewerMakeSelect, .viewerSwapCompare, .viewerFilmstrip,
            .viewerRotateRight, .viewerRotateLeft, .firstViewerFile, .lastViewerFile, .closeViewer, .viewerEditing,
            .viewerFollow, .viewerZoom25, .viewerZoom50, .viewerZoom200, .viewerFocusPeaking, .viewerSyncPictures,
            .viewerFocusPoint, .viewerZoomToFocusPoint, .viewerScores, .viewerZoomTool, .viewerSelectArea,
            .viewerLiveText:
            "A letter on its own is the viewer’s only while it has the keyboard; the list still filters by it."
        default: nil
        }
    }

    /// Rename's hint: where Return renames too.
    private static func renameHint(_ views: [OpeningViews]) -> String? {
        let renames = Set(views)
        if renames.count == OpeningViews.allCases.count { return "Return renames too: Settings → Files." }
        if renames == [.files] { return "Return renames too in Icons, List and Compact List: Settings → Files." }
        if renames == [.previews] { return "Return renames too in Preview Grid and Rows: Settings → Files." }
        return nil
    }

    /// The group's title above its card.
    public static func groupTitle(_ group: ShortcutGroup) -> String {
        group == .standard ? "Standard Shortcuts" : group.label
    }

    /// The note at the top of a group's card, for the groups that have one.
    public static func groupNote(_ group: ShortcutGroup) -> String? {
        switch group {
        case .standard: standardGroupNote
        case .tags: tagsGroupNote
        default: nil
        }
    }

    /// The label without a trailing "…".
    public static func withoutEllipsis(_ label: String) -> String {
        label.hasSuffix("…") ? String(label.dropLast()) : label
    }

    public static func label(_ id: ShortcutCommandID) -> String {
        withoutEllipsis(ShortcutCommands.definition(id).label)
    }

    /// Why `shortcut` can't be given to `id`.
    public static func refusal(_ refusal: ShortcutCommands.Refusal, _ shortcut: String, for id: ShortcutCommandID)
        -> String
    {
        let keys = ShortcutLabels.format(shortcut)
        switch refusal {
        case .needsCommandOrControl:
            // A tag key takes ⌥ as well: nothing types ⌥ and a letter into the list.
            let tagKey = ShortcutCommands.definition(id).optionIsEnough
            let add = tagKey ? "Add ⌥, ⌃ or ⌘" : "Add ⌘ or ⌃"
            let keeping = ShortcutCommands.commandsKeeping(shortcut)
            if !keeping.isEmpty {
                return "Only \(keeping.map(label).joined(separator: " or ")) can have \(keys) on its own. "
                    + "\(add) to use it for \(label(id))."
            }
            return "Typing \(keys) in the list filters it. \(add) to use it as \(tagKey ? "a tag key" : "a shortcut")."
        case .needsModifier where ShortcutCommands.definition(id).group == .viewer:
            return "The viewer moves within a file with \(keys). Add ⌘, ⌃ or ⌥ to use it as a shortcut."
        case .needsModifier: return "The list already uses \(keys). Add ⌘, ⌃ or ⌥ to use it as a shortcut."
        case .fixedCommand(let command): return "\(keys) is always \(label(command)). Choose another key."
        case .cancelsDialogs: return "\(keys) cancels dialogs, as Esc does. Choose another key."
        case .macOS: return "macOS uses \(keys) itself, so File Trail never sees it. Choose another key."
        }
    }

    public static func missionControl(_ shortcut: String) -> String {
        "macOS may use \(ShortcutLabels.format(shortcut)) for Mission Control. To use it here, turn it off in "
            + "System Settings → Keyboard → Keyboard Shortcuts → Mission Control."
    }

    public static func takenBack(_ commands: [ShortcutCommandID]) -> String {
        let names = commands.map(label).joined(separator: " and ")
        return commands.count == 1
            ? "\(names) had its default key, and no longer has it."
            : "\(names) had its default keys, and no longer have them."
    }

    public static func noMatch(_ query: String) -> String {
        "No command or key matches “\(JSString.trimmed(query))”."
    }

    /// No command has the keys pressed: they are free to give one.
    public static func noMatch(_ keys: ShortcutKeyQuery) -> String {
        switch keys {
        case .shortcut(let shortcut): "No command has \(ShortcutLabels.format(shortcut))."
        case .modifiers: "No command has a key with \(keys.label)."
        }
    }
}

/// Settings › Shortcuts as it stands: the keys, the place being recorded, the note and the search. Each change returns
/// the overrides to save, or nil when nothing is saved.
public struct ShortcutSettingsModel: Equatable, Sendable {
    public private(set) var bindings: ShortcutBindings
    public var recording: ShortcutSlot?
    public var note: ShortcutRowNote?
    public var query = ""
    /// Keys pressed to search by, in place of `query`.
    public var keyQuery: ShortcutKeyQuery?
    /// The tag of each tag key that has one, which the search finds it by too.
    public var tagNames: [ShortcutCommandID: String] = [:]

    public init(overrides: ShortcutOverrides) {
        bindings = ShortcutCommands.resolve(overrides).bindings
    }

    /// The saved keys changed (here, or in another window).
    public mutating func setOverrides(_ overrides: ShortcutOverrides) {
        bindings = ShortcutCommands.resolve(overrides).bindings
    }

    public func shortcuts(_ id: ShortcutCommandID) -> [String] { bindings[id] ?? [] }

    public func isCustomized(_ id: ShortcutCommandID) -> Bool { ShortcutCommands.isCustomized(bindings, id) }

    public var anyCustomized: Bool { ShortcutCommands.all.contains { isCustomized($0.id) } }

    // MARK: Search

    /// The groups with the commands whose label, group name, keys (as written or as shown) or tag contain the text, or
    /// that have the keys pressed (`keyQuery`), but the `keyless` ones. A command's key in the viewer
    /// (`ViewerKeyRows.viewerCommand`) is on its row, and found with it.
    public var groups: [(group: ShortcutGroup, commands: [ShortcutCommandDefinition])] {
        let needle = JSString.trimmed(query).lowercased()
        return ShortcutGroup.allCases.compactMap { group in
            let commands = ShortcutCommands.all.filter { command in
                guard command.group == group, !command.keyless, !ViewerKeyRows.isShownOnItsCommandsRow(command.id)
                else {
                    return false
                }
                let viewer = ViewerKeyRows.viewerCommand(of: command.id)
                let keys = shortcuts(command.id) + (viewer.map(shortcuts) ?? [])
                if let keyQuery { return keys.contains(where: keyQuery.matches) }
                guard !needle.isEmpty else { return true }
                let texts =
                    [command.label, group.label] + (viewer.map { [ShortcutCommands.definition($0).label] } ?? [])
                    + (tagNames[command.id].map { [$0] } ?? [])
                    + keys.flatMap { [$0, ShortcutLabels.format($0)] }
                return texts.contains { $0.lowercased().contains(needle) }
            }
            return commands.isEmpty ? nil : (group, commands)
        }
    }

    // MARK: Recording

    /// Starts recording on `slot`, or stops with nil; the row's note goes. An empty Key 2 of a command with no key
    /// records Key 1, where its key goes.
    public mutating func record(_ slot: ShortcutSlot?) {
        recording = slot.map { ShortcutSlot(id: $0.id, index: min($0.index, shortcuts($0.id).count)) }
        note = nil
    }

    private mutating func save(_ next: ShortcutBindings) -> ShortcutOverrides {
        bindings = next
        return ShortcutCommands.overrides(for: next)
    }

    /// `give`: the key goes into the place, from whichever command had it.
    public mutating func give(_ slot: ShortcutSlot, _ shortcut: String) -> ShortcutOverrides {
        let saved = save(ShortcutCommands.assign(bindings, slot.id, slot: slot.index, shortcut))
        recording = nil
        note =
            ShortcutCommands.isUsedByMacOSByDefault(shortcut)
            ? .info(slot.id, ShortcutSettingsText.missionControl(shortcut)) : nil
        return saved
    }

    /// `press`: a key pressed while recording.
    public mutating func press(_ slot: ShortcutSlot, _ shortcut: String) -> ShortcutOverrides? {
        switch ShortcutCommands.checkAssignment(bindings, slot.id, shortcut) {
        case .unchanged:
            recording = nil
            note = nil
            return nil
        case .refused(let refusal):
            // Recording goes on, so another key can be tried straight away.
            note = .refused(slot.id, ShortcutSettingsText.refusal(refusal, shortcut, for: slot.id))
            return nil
        case .conflict(let other):
            recording = nil
            note = .conflict(
                slot.id, index: slot.index, shortcut: shortcut, other: ShortcutSettingsText.label(other))
            return nil
        case .ok:
            return give(slot, shortcut)
        }
    }

    public mutating func remove(_ slot: ShortcutSlot) -> ShortcutOverrides {
        let saved = save(ShortcutCommands.remove(bindings, slot.id, slot: slot.index))
        recording = nil
        note = nil
        return saved
    }

    public mutating func reset(_ id: ShortcutCommandID) -> ShortcutOverrides {
        let result = ShortcutCommands.reset(bindings, id)
        let saved = save(result.bindings)
        recording = nil
        note = result.takenFrom.isEmpty ? nil : .info(id, ShortcutSettingsText.takenBack(result.takenFrom))
        return saved
    }

    /// Restore Defaults at the bottom of the tab.
    public mutating func resetAll() -> ShortcutOverrides {
        bindings = ShortcutCommands.defaultBindings
        recording = nil
        note = nil
        return [:]
    }

    /// What a key press while recording `slot` does: nil keeps waiting (only modifiers down).
    public enum RecorderAction: Equatable, Sendable {
        case cancel
        case remove
        case press(String)
    }

    public func recorderAction(_ pressed: String?, slot: ShortcutSlot) -> RecorderAction? {
        guard let pressed else { return nil }
        if pressed == "Esc" { return .cancel }
        if pressed == "Backspace" {
            return shortcuts(slot.id).indices.contains(slot.index) ? .remove : .cancel
        }
        return .press(pressed)
    }
}
