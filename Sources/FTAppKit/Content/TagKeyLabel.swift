// The keys of the tag keys, by tag, as the Tags popovers and the menu's colors show them
import AppKit
import FTFoundation

/// A tag key's keys beside its tag in a Tags menu: "⌥1", in the secondary color, as a menu shows an item's key.
@MainActor
enum TagKeyLabel {
    static func make() -> NSTextField {
        let field = NSTextField(labelWithString: "")
        field.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        field.textColor = .secondaryLabelColor
        field.alignment = .right
        field.setAccessibilityIdentifier("tagKeyLabel")
        return field
    }

    /// Where a row's key goes: right-aligned in a column the same for every row, `countRoom` from the right edge, so
    /// the keys line up whether a row has a count or not; left of a count wider than that.
    static func frame(
        of key: NSTextField, before countLeft: CGFloat, in bounds: NSRect, countRoom: CGFloat, y: CGFloat,
        height: CGFloat
    ) -> NSRect {
        guard !key.stringValue.isEmpty else { return NSRect(x: countLeft, y: y, width: 0, height: height) }
        let width = ceil(key.intrinsicContentSize.width) + 4
        let right = min(bounds.width - 6 - countRoom, countLeft - 8)
        return NSRect(x: right - width, y: y, width: width, height: height)
    }

    /// Where a smaller label of `height` (a count, a key) goes up or down so that its text stands on the line of the
    /// row's name, `name` at `nameY` with `nameHeight`: a label draws its text at its top, so a smaller font in a
    /// frame as tall as the name's sits higher than the name. In a view that isn't flipped.
    static func y(
        of label: NSTextField, height: CGFloat, onLineOf name: NSTextField, nameY: CGFloat, nameHeight: CGFloat
    ) -> CGFloat {
        let baseline = nameY + nameHeight - name.firstBaselineOffsetFromTop
        return (baseline - height + label.firstBaselineOffsetFromTop).rounded()
    }

    /// The keys shown beside each tag, by its key (`FinderTag.key`), as Settings has them now: a default tag is named
    /// by `colorNames`, as the menus name the colors.
    static func labels(_ preferences: AppPreferences, colorNames: TagColorNames) -> [String: String] {
        let bindings = ShortcutCommands.resolve(preferences.shortcutOverrides).bindings
        let tags = preferences.tagKeysInUse(colorNames: colorNames)
        return TagKeys.shortcuts(tags: tags, bindings: bindings).mapValues(ShortcutLabels.format)
    }
}
