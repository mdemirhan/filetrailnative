import Foundation
import os

/// A command's place in the shortcut table.
public struct ShortcutCommandDefinition: Sendable, Equatable {
    public var id: ShortcutCommandID
    /// Named as the menus name it.
    public var label: String
    public var group: ShortcutGroup
    public var defaults: [String]
    /// Where the command is in the menus, for text that has no key to name.
    public var menuPath: String?
    /// Never changed in Settings: the key is shared with text fields, or is macOS's own.
    public var fixed: Bool
    /// Keys no command could be given that this one can, beyond its defaults: Space for Quick Look, which Open in
    /// Viewer has by default.
    public var alsoAllowed: [String]
    /// ⌥ with a letter, a digit or punctuation is enough of a key for it, where every other command needs ⌘ or ⌃: the
    /// tag keys, as nothing types ⌥ and a letter into the list.
    public var optionIsEnough: Bool
    /// Never given a key: a choice made once and left (a column, the captions, an option of the folder tree). Settings →
    /// Shortcuts doesn't list it and a key saved for it is dropped; the menus and the command palette have it as any
    /// other command.
    public var keyless: Bool

    init(
        id: ShortcutCommandID, label: String, group: ShortcutGroup, defaults: [String], menuPath: String? = nil,
        fixed: Bool = false, alsoAllowed: [String] = [], optionIsEnough: Bool = false, keyless: Bool = false
    ) {
        self.id = id
        self.label = label
        self.group = group
        self.defaults = defaults
        self.menuPath = menuPath
        self.fixed = fixed
        self.alsoAllowed = alsoAllowed
        self.optionIsEnough = optionIsEnough
        self.keyless = keyless
    }

    /// The keys it may have that `refusal(for:)` refuses: its defaults and `alsoAllowed`.
    var ownKeys: [String] { defaults + alsoAllowed }
}

/// The keys of every command, main first.
public typealias ShortcutBindings = [ShortcutCommandID: [String]]

public struct ResolvedShortcuts: Sendable, Equatable {
    public var bindings: ShortcutBindings
    /// The command a key press runs. Fixed commands are not in it; they have handlers of their own, and neither are
    /// the keys only the viewer's commands may have, which are `viewerCommandByShortcut`.
    public var commandByShortcut: [String: ShortcutCommandID]
    /// The keys of `commandByShortcut` in the order they were claimed.
    public var shortcutOrder: [String]
    /// The viewer's commands given a key no other command may have (Z, ←): theirs only while the viewer has the
    /// keyboard, so the list, the tree and the window never take them for commands, and a letter typed in the list
    /// still filters it.
    public var viewerCommandByShortcut: [String: ShortcutCommandID] = [:]
    /// The keys of `viewerCommandByShortcut` in the order they were claimed.
    public var viewerShortcutOrder: [String] = []

    /// The command of a key as it was pressed. ⌘⇧= pressed is the ⌘+ a command has, when nothing has ⌘⇧= itself: a
    /// press names the key by its place on the keyboard while Shift is down, and Settings records it as ⌘+.
    public func command(pressed: String) -> ShortcutCommandID? {
        commandByShortcut[pressed] ?? commandByShortcut[Shortcuts.plusForShiftEquals(pressed)]
    }

    /// The command of a key pressed while the viewer has the keyboard: one of the viewer's own keys, or any other. ⇧=
    /// pressed is the + one of them has, as Settings records it, when nothing has ⇧= itself.
    public func viewerCommand(pressed: String) -> ShortcutCommandID? {
        let plus = Shortcuts.plusForShiftEquals(pressed)
        return viewerCommandByShortcut[pressed] ?? commandByShortcut[pressed] ?? viewerCommandByShortcut[plus]
            ?? commandByShortcut[plus]
    }
}

/// The one table of keyboard shortcuts. The application menu, the window's key handler, the context menus, tooltips,
/// Help and Settings all read it, so a shortcut changed in Settings changes everywhere at once. The table itself
/// (`all`) is in ShortcutCommandTable.swift.
public enum ShortcutCommands {
    /// How many keys a command can have.
    public static let perCommand = 2

    private static let definitionByID: [ShortcutCommandID: ShortcutCommandDefinition] = Dictionary(
        uniqueKeysWithValues: all.map { ($0.id, $0) })

    public static func definition(_ id: ShortcutCommandID) -> ShortcutCommandDefinition {
        definitionByID[id] ?? all[0]
    }

    private static func normalizeAll(_ shortcuts: [String]) -> [String] {
        shortcuts.compactMap(Shortcuts.normalize)
    }

    /// Each command's keys before any is changed in Settings.
    public static let defaultBindings: ShortcutBindings = Dictionary(
        uniqueKeysWithValues: all.map { ($0.id, normalizeAll($0.defaults)) })

    private static let fixedCommandByShortcut: [String: ShortcutCommandID] = {
        var map: [String: ShortcutCommandID] = [:]
        for command in all where command.fixed {
            for shortcut in normalizeAll(command.defaults) {
                map[shortcut] = command.id
            }
        }
        return map
    }()

    /// Keys that never reach the app: macOS acts on them first.
    private static let macOSShortcuts = Set(
        normalizeAll([
            "Cmd+Tab", "Cmd+Shift+Tab", "Cmd+`", "Cmd+Shift+`", "Cmd+Space", "Ctrl+Space", "Ctrl+Cmd+Space",
            "Cmd+Option+Space", "Cmd+Option+Esc", "Ctrl+Cmd+Q", "Cmd+Shift+Q", "Cmd+Option+Shift+Q", "Cmd+Shift+3",
            "Cmd+Shift+4", "Cmd+Shift+5", "Ctrl+Cmd+Shift+3", "Ctrl+Cmd+Shift+4", "Cmd+Option+D", "Cmd+Shift+/",
        ]))

    /// Keys macOS uses unless they were switched off in System Settings.
    private static let macOSOptionalShortcuts = Set(
        normalizeAll(["Ctrl+Up", "Ctrl+Down", "Ctrl+Left", "Ctrl+Right", "F11"]))

    /// ⌘. cancels a dialog, as Escape does.
    private static let cancelShortcut = "Cmd+."

    // MARK: Refusals

    public enum Refusal: Equatable, Sendable {
        /// Letters, digits, punctuation and Space type into the file list.
        case needsCommandOrControl
        /// Arrows, Tab, Return, Esc and Backspace move around or edit the list.
        case needsModifier
        case fixedCommand(ShortcutCommandID)
        case cancelsDialogs
        case macOS

        /// The reason's name.
        public var reason: String {
            switch self {
            case .needsCommandOrControl: "needsCommandOrControl"
            case .needsModifier: "needsModifier"
            case .fixedCommand: "fixedCommand"
            case .cancelsDialogs: "cancelsDialogs"
            case .macOS: "macOS"
            }
        }
    }

    private static func isTypingKey(_ key: String) -> Bool {
        key.utf16.count == 1 || key == "Plus" || key == "Space"
    }

    /// Why a key can not be given to any command, or nil when it can. `optionIsEnough`: for a command that takes ⌥ and
    /// a typing key (`ShortcutCommandDefinition.optionIsEnough`).
    public static func refusal(for shortcut: String, optionIsEnough: Bool = false) -> Refusal? {
        guard let parsed = Shortcuts.parse(shortcut) else { return .needsCommandOrControl }
        if let fixed = fixedCommandByShortcut[shortcut] {
            return .fixedCommand(fixed)
        }
        if shortcut == cancelShortcut {
            return .cancelsDialogs
        }
        if macOSShortcuts.contains(shortcut) {
            return .macOS
        }
        if isTypingKey(parsed.key), !parsed.cmd, !parsed.ctrl, !(optionIsEnough && parsed.option) {
            return .needsCommandOrControl
        }
        if Shortcuts.motionKeys.contains(parsed.key), !parsed.cmd, !parsed.ctrl, !parsed.option {
            return .needsModifier
        }
        return nil
    }

    /// Why a key can not be given to a command of `group`, or nil when it can. The viewer's commands may also have a
    /// letter, a digit or a punctuation mark on its own, with Shift or not, and ← and →: the viewer never filters, and
    /// those keys are its own only while it has the keyboard (`isViewerOnlyKey`).
    public static func refusal(for shortcut: String, in group: ShortcutGroup, optionIsEnough: Bool = false) -> Refusal?
    {
        if group == .viewer, isViewerOnlyKey(shortcut) { return nil }
        return refusal(for: shortcut, optionIsEnough: optionIsEnough)
    }

    /// A key only the viewer's commands may have: one the list types or moves with, but for Space, which moves within
    /// a file as ↑ and ↓ do.
    public static func isViewerOnlyKey(_ shortcut: String) -> Bool {
        guard let parsed = Shortcuts.parse(shortcut), !parsed.cmd, !parsed.ctrl, !parsed.option else { return false }
        if parsed.key == "Left" || parsed.key == "Right" { return true }
        return isTypingKey(parsed.key) && parsed.key != "Space" && fixedCommandByShortcut[shortcut] == nil
    }

    /// macOS may take the key before the app sees it; it works once that is
    /// switched off.
    public static func isUsedByMacOSByDefault(_ shortcut: String) -> Bool {
        macOSOptionalShortcuts.contains(shortcut)
    }

    /// A command keeps a key of its own that could not be given out today (Space for Open in Viewer or Quick Look).
    private static func isAllowed(_ command: ShortcutCommandDefinition, _ shortcut: String) -> Bool {
        if refusal(for: shortcut, in: command.group, optionIsEnough: command.optionIsEnough) == nil {
            return true
        }
        return has(normalizeAll(command.ownKeys), shortcut)
    }

    /// The commands that may have a key `refusal(for:)` refuses to the rest: Quick Look and Open in Viewer for Space.
    public static func commandsKeeping(_ shortcut: String) -> [ShortcutCommandID] {
        all.filter { !$0.fixed && has(normalizeAll($0.ownKeys), shortcut) }.map(\.id)
    }

    // MARK: Resolution

    /// The keys every command has, given what was saved. Saved keys are taken as far as they make sense: an unknown
    /// command, a `keyless` one or an unusable key is dropped, and a key two commands claim goes to the one that was
    /// given it over the one that has it by default.
    public static func resolve(_ overrides: JSONNode?) -> ResolvedShortcuts {
        let saved = withEarlierIDs(overrides?.object ?? [:])
        var taken: [String: ShortcutCommandID] = [:]
        var takenOrder: [String] = []
        var bindings: ShortcutBindings = [:]
        func claim(_ command: ShortcutCommandDefinition, _ shortcuts: [String]) {
            var kept: [String] = []
            for shortcut in shortcuts {
                if kept.count == perCommand || taken[shortcut] != nil {
                    continue
                }
                taken[shortcut] = command.id
                takenOrder.append(shortcut)
                kept.append(shortcut)
            }
            bindings[command.id] = kept
        }
        for command in all where command.fixed {
            claim(command, defaultBindings[command.id] ?? [])
        }
        func customized(_ command: ShortcutCommandDefinition) -> [String]? {
            guard !command.fixed, !command.keyless, let value = saved[command.id.rawValue]?.array else { return nil }
            return value.compactMap { candidate in
                guard let text = candidate.string, let shortcut = Shortcuts.normalize(text),
                    isAllowed(command, shortcut)
                else { return nil }
                return shortcut
            }
        }
        for command in all {
            if let shortcuts = customized(command) {
                claim(command, shortcuts)
            }
        }
        for command in all where bindings[command.id] == nil {
            claim(command, defaultBindings[command.id] ?? [])
        }
        var resolved = ResolvedShortcuts(bindings: bindings, commandByShortcut: [:], shortcutOrder: [])
        for shortcut in takenOrder {
            guard let id = taken[shortcut], !definition(id).fixed else { continue }
            if definition(id).group == .viewer, isViewerOnlyKey(shortcut) {
                resolved.viewerCommandByShortcut[shortcut] = id
                resolved.viewerShortcutOrder.append(shortcut)
            } else {
                resolved.commandByShortcut[shortcut] = id
                resolved.shortcutOrder.append(shortcut)
            }
        }
        return resolved
    }

    /// `resolve` for overrides held as a dictionary.
    public static func resolve(_ overrides: ShortcutOverrides) -> ResolvedShortcuts {
        if overrides.isEmpty { return defaultResolved }
        // Asked on every key press and by every menu and tooltip that names a key: the last table worked out is kept,
        // as the keys change only in Settings.
        if let last = lastResolved.withLock({ $0 }), last.overrides == overrides { return last.resolved }
        let resolved = resolve(.object(overrides.mapValues { .array($0.map(JSONNode.string)) }))
        lastResolved.withLock { $0 = (overrides, resolved) }
        return resolved
    }

    /// Keys saved for commands since renamed, under their names now, where the new name has none of its own: View as
    /// Previews' and Previews in a Grid's are View as Preview Grid's, Previews in Rows' View as Preview Rows' (the one
    /// Previews view became two, 2026-11-30).
    static func withEarlierIDs(_ saved: [String: JSONNode]) -> [String: JSONNode] {
        let earlier: [(new: ShortcutCommandID, old: [String])] = [
            (.viewAsPreviewGrid, ["viewAsPreviews", "previewLayoutGrid"]), (.viewAsPreviewRows, ["previewLayoutRows"]),
        ]
        var next = saved
        for (new, old) in earlier where next[new.rawValue] == nil {
            if let found = old.lazy.compactMap({ saved[$0] }).first { next[new.rawValue] = found }
        }
        for (_, old) in earlier { for name in old { next[name] = nil } }
        return next
    }

    /// The last table worked out from changed keys, and those keys.
    private static let lastResolved = OSAllocatedUnfairLock<
        (overrides: ShortcutOverrides, resolved: ResolvedShortcuts)?
    >(
        initialState: nil)

    /// The shortcuts with nothing changed.
    public static let defaultResolved = resolve(JSONNode.object([:]))

    /// Whether `shortcuts` holds `shortcut`: strings are equal scalar for scalar.
    private static func has(_ shortcuts: [String], _ shortcut: String) -> Bool {
        shortcuts.contains { sameKey($0, shortcut) }
    }

    /// Whether two keys are one: as written, or ⌘⇧= and ⌘+ (see `Shortcuts.plusForShiftEquals`).
    private static func sameKey(_ left: String, _ right: String) -> Bool {
        JSString.equals(left, right)
            || JSString.equals(Shortcuts.plusForShiftEquals(left), Shortcuts.plusForShiftEquals(right))
    }

    private static func same(_ left: [String], _ right: [String]) -> Bool {
        left.count == right.count && zip(left, right).allSatisfy { JSString.equals($0, $1) }
    }

    /// What to save for a set of keys, the commands that differ from their defaults.
    public static func overrides(for bindings: ShortcutBindings) -> ShortcutOverrides {
        var overrides: ShortcutOverrides = [:]
        for command in all {
            let shortcuts = bindings[command.id] ?? []
            if !same(shortcuts, defaultBindings[command.id] ?? []) {
                overrides[command.id.rawValue] = shortcuts
            }
        }
        return overrides
    }

    /// Saved keys as the app will use them, whatever shape they arrived in.
    public static func sanitizeOverrides(_ value: JSONNode?) -> ShortcutOverrides {
        overrides(for: resolve(value).bindings)
    }

    public static func isCustomized(_ bindings: ShortcutBindings, _ id: ShortcutCommandID) -> Bool {
        !same(bindings[id] ?? [], defaultBindings[id] ?? [])
    }

    // MARK: Changing keys (Settings)

    public enum Assignment: Equatable, Sendable {
        case ok
        /// The command already has the key.
        case unchanged
        case refused(Refusal)
        /// Another command has the key; it can be moved here.
        case conflict(ShortcutCommandID)
    }

    /// Whether a key can be given to a command, as things stand.
    public static func checkAssignment(_ bindings: ShortcutBindings, _ id: ShortcutCommandID, _ shortcut: String)
        -> Assignment
    {
        let command = definition(id)
        if has(bindings[id] ?? [], shortcut) {
            return .unchanged
        }
        if let refusal = refusal(for: shortcut, in: command.group, optionIsEnough: command.optionIsEnough),
            !has(normalizeAll(command.ownKeys), shortcut)
        {
            return .refused(refusal)
        }
        for other in all where other.id != id && has(bindings[other.id] ?? [], shortcut) {
            return .conflict(other.id)
        }
        return .ok
    }

    /// Gives a key to a command in the main (0) or alternate (1) place, taking it away from any
    /// command that had it. A key put in an empty main place stays the only one.
    public static func assign(_ bindings: ShortcutBindings, _ id: ShortcutCommandID, slot: Int, _ shortcut: String)
        -> ShortcutBindings
    {
        var next = bindings
        for command in all where command.id != id && has(next[command.id] ?? [], shortcut) {
            next[command.id] = (next[command.id] ?? []).filter { !sameKey($0, shortcut) }
        }
        var own = (next[id] ?? []).filter { !sameKey($0, shortcut) }
        if slot < own.count {
            if slot >= 0 {
                own[slot] = shortcut
            }
        } else {
            own.append(shortcut)
        }
        next[id] = Array(own.prefix(perCommand))
        return next
    }

    /// Takes a key away from a command; the alternate, if there is one, becomes the main key.
    public static func remove(_ bindings: ShortcutBindings, _ id: ShortcutCommandID, slot: Int) -> ShortcutBindings {
        var next = bindings
        next[id] = (bindings[id] ?? []).enumerated().filter { $0.offset != slot }.map(\.element)
        return next
    }

    /// Gives a command its default keys back. A default key another command was given since is taken
    /// back from it; the commands it was taken from are returned.
    public static func reset(_ bindings: ShortcutBindings, _ id: ShortcutCommandID)
        -> (bindings: ShortcutBindings, takenFrom: [ShortcutCommandID])
    {
        let defaults = defaultBindings[id] ?? []
        var next = bindings
        next[id] = defaults
        var takenFrom: [ShortcutCommandID] = []
        for command in all where command.id != id {
            let current = next[command.id] ?? []
            let kept = current.filter { !has(defaults, $0) }
            if kept.count != current.count {
                next[command.id] = kept
                takenFrom.append(command.id)
            }
        }
        return (next, takenFrom)
    }
}
