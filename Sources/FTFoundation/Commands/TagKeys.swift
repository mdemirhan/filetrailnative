// The tag keys: five places of the shortcut table, each holding a tag of the user's choosing, which its key puts on the
// selected items and never takes off, and each with a row of the viewer's for a key of its own there
import Foundation

/// The tag a tag key puts on: its name, and its color as the files store it (0 for none, Finder's numbers 1 to 7 for
/// the seven colors). It is kept as it was chosen, so the key still puts it on once no item on this Mac has it.
public struct TagKeyTag: Codable, Equatable, Hashable, Sendable {
    public var name: String
    public var color: Int

    public init(name: String, color: Int) {
        self.name = name
        self.color = color
    }

    /// The name tags are told apart by: case aside, as Finder keeps one tag of a name.
    public var key: String { name.lowercased() }
}

/// The tag of each tag key that has one, by its command's id ("tagKey1").
public typealias TagKeyTags = [String: TagKeyTag]

/// The name of each of the seven colors' tags by Finder's number (1 to 7), as macOS names them
/// (`NSWorkspace.fileLabels`): in the Mac's language, and as renamed in Finder's settings. The tag keys' default tags
/// are named from them where they are used.
public typealias TagColorNames = [Int: String]

public enum TagKeys {
    /// The commands of Tag Key 1 to 5, in order.
    public static let slotCommands: [ShortcutCommandID] = [.tagKey1, .tagKey2, .tagKey3, .tagKey4, .tagKey5]

    /// The viewer's rows of Tag Key 1 to 5, in order: each puts on its slot's tag, with a key of its own that acts only
    /// while the viewer has the keyboard.
    public static let viewerCommands: [ShortcutCommandID] = [
        .viewerTagKey1, .viewerTagKey2, .viewerTagKey3, .viewerTagKey4, .viewerTagKey5,
    ]

    /// The key a command has in the viewer, which Settings → Shortcuts shows on the command's own row under Tags: each
    /// tag key's and Remove All Tags'. Nil for any other command.
    public static func viewerCommand(of command: ShortcutCommandID) -> ShortcutCommandID? {
        if command == .removeAllTags { return .viewerRemoveAllTags }
        return slot(of: command).map { viewerCommands[$0] }
    }

    /// The viewer's keys shown on another command's row (`viewerCommand`), and not as rows of their own.
    public static func isShownOnItsCommandsRow(_ command: ShortcutCommandID) -> Bool {
        command == .viewerRemoveAllTags || viewerSlot(of: command) != nil
    }

    /// Which tag key a command is, from 0; nil for any other command, the viewer's rows too.
    public static func slot(of command: ShortcutCommandID) -> Int? {
        slotCommands.firstIndex(of: command)
    }

    /// Which tag key a viewer's row is, from 0; nil for any other command.
    public static func viewerSlot(of command: ShortcutCommandID) -> Int? {
        viewerCommands.firstIndex(of: command)
    }

    /// The tag key a key pressed in the viewer acts as: a tag key itself, or the one whose viewer's row it is. Nil for
    /// any other command.
    public static func slotCommand(of command: ShortcutCommandID) -> ShortcutCommandID? {
        if slot(of: command) != nil { return command }
        return viewerSlot(of: command).map { slotCommands[$0] }
    }

    /// The colors whose tags the slots start with, Finder's first five in its order, by Finder's numbers (red 6,
    /// orange 7, yellow 5, green 2, blue 4): a slot never chosen nor set to None puts its color's tag on, named as
    /// macOS names it (`defaultTag`), so it is the tag Finder and the color row put on, in any language.
    public static let defaultColors: [String: Int] = [
        "tagKey1": 6, "tagKey2": 7, "tagKey3": 5, "tagKey4": 2, "tagKey5": 4,
    ]

    /// The tag a slot starts with: its color's tag, by the name `colorNames` gives it. Nil for any other command, and
    /// for a color the names lack (the app passes all seven).
    public static func defaultTag(of command: ShortcutCommandID, colorNames: TagColorNames) -> TagKeyTag? {
        guard let color = defaultColors[command.rawValue], let name = colorNames[color] else { return nil }
        return TagKeyTag(name: name, color: color)
    }

    /// The tag each slot puts on: the one chosen for it, none for a slot set to None (`cleared`, by command id), and
    /// its default for a slot never chosen nor cleared.
    public static func inUse(chosen: TagKeyTags, cleared: [String], colorNames: TagColorNames) -> TagKeyTags {
        var tags: TagKeyTags = [:]
        for command in slotCommands {
            let id = command.rawValue
            if let tag = chosen[id] {
                tags[id] = tag
            } else if !cleared.contains(id), let tag = defaultTag(of: command, colorNames: colorNames) {
                tags[id] = tag
            }
        }
        return tags
    }

    /// The tags every slot has before anything is chosen or set to None.
    public static func defaultsInUse(colorNames: TagColorNames) -> TagKeyTags {
        inUse(chosen: [:], cleared: [], colorNames: colorNames)
    }

    /// A tag key whose tag is not its default, as Settings → Shortcuts shows it customized (its ↺, and Restore
    /// Defaults): another tag, or None. False for any other command.
    public static func isChanged(_ command: ShortcutCommandID, in tags: TagKeyTags, colorNames: TagColorNames) -> Bool {
        guard slot(of: command) != nil else { return false }
        return tags[command.rawValue] != defaultTag(of: command, colorNames: colorNames)
    }

    /// Some tag key's tag is not its default.
    public static func anyChanged(_ tags: TagKeyTags, colorNames: TagColorNames) -> Bool {
        slotCommands.contains { isChanged($0, in: tags, colorNames: colorNames) }
    }

    /// What Settings saves for the tags `inUse` would give: as chosen, only the slots whose tag is not their default,
    /// so a slot on its default keeps following the names macOS gives the colors (another language, a color renamed
    /// in Finder); as set to None, the slots that have no tag, so a default never comes back to a slot someone
    /// emptied. Every slot on its default, as Restore Defaults leaves them, is saved as nothing chosen and nothing set
    /// to None.
    public static func saved(_ tags: TagKeyTags, colorNames: TagColorNames) -> (chosen: TagKeyTags, cleared: [String]) {
        var chosen: TagKeyTags = [:]
        var cleared: [String] = []
        for command in slotCommands {
            let id = command.rawValue
            if let tag = tags[id] {
                if tag != defaultTag(of: command, colorNames: colorNames) { chosen[id] = tag }
            } else {
                cleared.append(id)
            }
        }
        return (chosen, cleared)
    }

    /// The slots saved as set to None, as the app uses them: ids of tag keys there are, once each, in their order.
    public static func sanitizeCleared(_ node: JSONNode?) -> [String] {
        let saved = Set(node?.array?.compactMap(\.string) ?? [])
        return slotCommands.map(\.rawValue).filter(saved.contains)
    }

    /// The tag the key puts on, or nil while it has none: a viewer's row puts on its slot's.
    public static func tag(of command: ShortcutCommandID, in tags: TagKeyTags) -> TagKeyTag? {
        slotCommand(of: command).flatMap { tags[$0.rawValue] }
    }

    /// The tag's name of each tag key and viewer's row that has one, which Settings → Shortcuts finds them by.
    public static func names(_ tags: TagKeyTags) -> [ShortcutCommandID: String] {
        var names: [ShortcutCommandID: String] = [:]
        for command in slotCommands + viewerCommands {
            if let tag = tag(of: command, in: tags) { names[command] = tag.name }
        }
        return names
    }

    /// How the command palette names a tag key that has a tag.
    public static func paletteTitle(_ tag: TagKeyTag) -> String { "Add Tag: \(tag.name)" }

    /// The key shown beside each tag in the Tags menus and the File menu's colors, by the tag's `key`: the main key of
    /// the first tag key that puts the tag on and has one.
    public static func shortcuts(tags: TagKeyTags, bindings: ShortcutBindings) -> [String: String] {
        var shortcuts: [String: String] = [:]
        for command in slotCommands {
            guard let tag = tags[command.rawValue], shortcuts[tag.key] == nil,
                let shortcut = bindings[command]?.first
            else { continue }
            shortcuts[tag.key] = shortcut
        }
        return shortcuts
    }

    /// The tags saved, as the app uses them: those of tag keys there are, with a name, and a color of 0 to 7 (another
    /// number is no color). Anything else is dropped.
    public static func sanitize(_ node: JSONNode?) -> TagKeyTags {
        guard let saved = node?.object else { return [:] }
        var tags: TagKeyTags = [:]
        for command in slotCommands {
            guard let entry = saved[command.rawValue]?.object, let name = entry["name"]?.string,
                !JSString.trimmed(name).isEmpty
            else { continue }
            let color = entry["color"]?.integer.flatMap { Int(exactly: $0) } ?? 0
            tags[command.rawValue] = TagKeyTag(name: name, color: (0...7).contains(color) ? color : 0)
        }
        return tags
    }

    /// Where the selection goes after a tag key, as places in the list shown: the item after the last one selected;
    /// with none after it and `orBefore`, the one before the first selected. Nil when there is no such item, or nothing
    /// selected is shown.
    public static func nextIndex(selected: [Int], count: Int, orBefore: Bool) -> Int? {
        let shown = selected.filter { (0..<count).contains($0) }
        guard let last = shown.max(), let first = shown.min() else { return nil }
        if last + 1 < count { return last + 1 }
        return orBefore && first > 0 ? first - 1 : nil
    }
}
