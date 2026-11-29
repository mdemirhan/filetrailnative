// The tag keys: nine places of the shortcut table, each holding a tag of the user's choosing, which its key puts on the
// selected items and takes off them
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
    /// The commands of Tag Key 1 to 9, in order.
    public static let slotCommands: [ShortcutCommandID] = [
        .tagKey1, .tagKey2, .tagKey3, .tagKey4, .tagKey5, .tagKey6, .tagKey7, .tagKey8, .tagKey9,
    ]

    /// Which tag key a command is, from 0; nil for any other command.
    public static func slot(of command: ShortcutCommandID) -> Int? {
        slotCommands.firstIndex(of: command)
    }

    /// The tag the key puts on, or nil while it has none.
    public static func tag(of command: ShortcutCommandID, in tags: TagKeyTags) -> TagKeyTag? {
        tags[command.rawValue]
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
