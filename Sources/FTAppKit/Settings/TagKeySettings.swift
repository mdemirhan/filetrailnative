// Settings → Shortcuts → Tags: the tag each tag key puts on, chosen from the tags in use on this Mac and the seven
// colors
import AppKit
import FTFileSystem
import FTFoundation

/// The tags a tag key can be given, as Tags… lists them: one's own in use on this Mac by name, then the seven colors
/// in the color row's order, each by the name macOS gives it.
@MainActor
enum TagKeyChoices {
    struct Choice: Equatable {
        var tag: TagKeyTag
        /// One of the seven colors' own tags, listed after the others.
        var isColor: Bool
    }

    /// The choices, with a tag a key was given that no item on this Mac has any more among one's own, so it stays
    /// chosen. The colors are named by `colorNames`, as macOS names them.
    static func choices(inUse: [FinderTag], saved: [TagKeyTag], colorNames: TagColorNames) -> [Choice] {
        let kept = saved.map { FinderTag(name: $0.name, color: FinderTagColor(rawValue: $0.color)) }
        let rows = FinderTagChecklist.rows(
            on: FinderTagsOnItems(itemCount: 0, tags: [], counts: [:], failures: []), inUse: kept + inUse,
            colorNames: byColor(colorNames))
        return rows.map { Choice(tag: TagKeyTag($0.tag), isColor: $0.isColor) }
    }

    /// Whether `tag` is in use: one of the seven colors, which are always there, or a tag some item on this Mac has.
    static func isInUse(_ tag: TagKeyTag, inUse: [FinderTag], colorNames: TagColorNames) -> Bool {
        colorNames.values.contains { $0.lowercased() == tag.key } || inUse.contains { $0.key == tag.key }
    }

    /// The names by color, as the checklist takes them; a color the names lack has the one macOS gives it.
    private static func byColor(_ names: TagColorNames) -> [FinderTagColor: String] {
        Dictionary(uniqueKeysWithValues: FinderTagColor.allCases.map { ($0, names[$0.rawValue] ?? $0.systemName) })
    }
}

extension TagKeyTag {
    init(_ tag: FinderTag) {
        self.init(name: tag.name, color: tag.color?.rawValue ?? 0)
    }
}

/// A tag key's tag: the system's pop-up button, None then the tags with their dots, a line between one's own tags and
/// the seven colors.
final class TagKeyPicker: NSPopUpButton, SettingsSized {
    private(set) var choices: [TagKeyChoices.Choice] = []
    private(set) var chosenTag: TagKeyTag?
    /// Told the tag chosen, or nil for None.
    var onChange: (TagKeyTag?) -> Void = { _ in }

    /// Every tag key's picker is this wide, whatever its tag, so they line up; a longer name is cut short.
    static let width: CGFloat = 150

    init(label: String) {
        super.init(frame: .zero, pullsDown: false)
        autoenablesItems = false
        font = ThemeFonts.sans(DesignTokens.typeScale.body)
        target = self
        action = #selector(chose(_:))
        setAccessibilityLabel(label)
        setAccessibilityIdentifier("settings.shortcuts.tagPicker")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var acceptsFirstResponder: Bool { isEnabled }
    override var canBecomeKeyView: Bool { acceptsFirstResponder }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func update(choices: [TagKeyChoices.Choice], tag: TagKeyTag?) {
        chosenTag = tag
        if choices != self.choices {
            self.choices = choices
            removeAllItems()
            menu?.addItem(NSMenuItem(title: ShortcutSettingsText.noTag, action: nil, keyEquivalent: ""))
            menu?.addItem(.separator())
            for (index, choice) in choices.enumerated() {
                if index > 0, choice.isColor, !choices[index - 1].isColor { menu?.addItem(.separator()) }
                let item = NSMenuItem(title: choice.tag.name, action: nil, keyEquivalent: "")
                item.image = Self.dot(FinderTagColor(rawValue: choice.tag.color))
                item.representedObject = index
                menu?.addItem(item)
            }
        }
        let index = tag.flatMap { tag in choices.firstIndex { $0.tag.key == tag.key } }
        if let index, let item = menu?.items.first(where: { $0.representedObject as? Int == index }) {
            select(item)
        } else {
            selectItem(at: 0)
        }
    }

    var preferredSize: NSSize {
        let size = cell?.cellSize ?? intrinsicContentSize
        return NSSize(width: Self.width, height: ceil(size.height))
    }

    /// Chooses as the menu does: a tag by its name, or None.
    func choose(_ name: String?) {
        if let name, let index = choices.firstIndex(where: { $0.tag.name == name }),
            let item = menu?.items.first(where: { $0.representedObject as? Int == index })
        {
            select(item)
        } else {
            selectItem(at: 0)
        }
        chose(self)
    }

    @objc private func chose(_ sender: Any?) {
        let chosen = (selectedItem?.representedObject as? Int).map { choices[$0].tag }
        guard chosen != chosenTag else { return }
        chosenTag = chosen
        onChange(chosen)
    }

    override func keyDown(with event: NSEvent) {
        // The up and down arrows open the menu, as Space does.
        if event.keyCode == 125 || event.keyCode == 126 {
            performClick(nil)
        } else {
            super.keyDown(with: event)
        }
    }

    /// A tag's dot in its menu item: its color, or a ring for a tag without one.
    static func dot(_ color: FinderTagColor?) -> NSImage {
        let image = NSImage(size: NSSize(width: 10, height: 10), flipped: false) { rect in
            let circle = NSBezierPath(ovalIn: rect.insetBy(dx: color == nil ? 1 : 0.5, dy: color == nil ? 1 : 0.5))
            if let color {
                color.dotColor.setFill()
                circle.fill()
            } else {
                NSColor.secondaryLabelColor.setStroke()
                circle.lineWidth = 1.2
                circle.stroke()
            }
            return true
        }
        image.accessibilityDescription = color?.systemName
        return image
    }
}
