// The tag keys: five places of the shortcut table, each holding a tag of the user's choosing, which its key puts on the
// selected items and takes off them, and each with a row of the viewer's for a key of its own there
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

public enum TagKeys {
    /// The commands of Tag Key 1 to 5, in order.
    public static let slotCommands: [ShortcutCommandID] = [.tagKey1, .tagKey2, .tagKey3, .tagKey4, .tagKey5]

    /// The viewer's rows of Tag Key 1 to 5, in order: each puts on its slot's tag, with a key of its own that acts only
    /// while the viewer has the keyboard.
    public static let viewerCommands: [ShortcutCommandID] = [
        .viewerTagKey1, .viewerTagKey2, .viewerTagKey3, .viewerTagKey4, .viewerTagKey5,
    ]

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

    /// How Settings → Shortcuts labels a viewer's row of a tag key: by its slot's tag, "Tag Key 1 (Green) in Viewer",
    /// or as the table does while the slot has none. Nil for any other command.
    public static func viewerLabel(of command: ShortcutCommandID, in tags: TagKeyTags) -> String? {
        guard let index = viewerSlot(of: command) else { return nil }
        guard let tag = tag(of: command, in: tags) else { return ShortcutCommands.definition(command).label }
        return "Tag Key \(index + 1) (\(tag.name)) in Viewer"
    }

    /// How the command palette names a tag key that has a tag.
    public static func paletteTitle(_ tag: TagKeyTag) -> String { "Toggle Tag: \(tag.name)" }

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
