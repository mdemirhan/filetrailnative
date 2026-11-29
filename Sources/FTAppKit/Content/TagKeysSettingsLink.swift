import AppKit
import FTFoundation

/// The line that ends the Tags menus (Tags… and the filter bar's Tags): "Keys for tags are set in Settings → Shortcuts →
/// Tags…", the place a link in the accent color. A click anywhere on it opens Settings there; it wraps where the menu
/// is narrow.
final class TagKeysSettingsLink: NSControl {
    static let lead = "Keys for tags are set in "
    /// Its spaces don't break, so the place wraps whole onto a line of its own.
    static let place = "Settings\u{00A0}\u{2192}\u{00A0}Shortcuts\u{00A0}\u{2192}\u{00A0}Tags\u{2026}"
    static var text: String { lead + place }

    private static var font: NSFont { .systemFont(ofSize: NSFont.smallSystemFontSize) }
    private var hovered = false {
        didSet { needsDisplay = true }
    }
    /// Told on a click.
    var onOpen: () -> Void = {}

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityElement(true)
        setAccessibilityRole(.link)
        setAccessibilityLabel(Self.text)
        setAccessibilityIdentifier("tagKeysSettingsLink")
        toolTip = "Open Settings at the tag keys"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    /// The sentence as drawn: the place underlined under the pointer.
    private static func shown(hovered: Bool) -> NSAttributedString {
        let accent = NSColor(AppearanceModel.shared.theme.accent.solid)
        let text = NSMutableAttributedString(
            string: lead, attributes: [.font: font, .foregroundColor: NSColor.secondaryLabelColor])
        var place: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: accent]
        if hovered { place[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        text.append(NSAttributedString(string: Self.place, attributes: place))
        return text
    }

    /// The height the line takes `width` wide.
    static func height(forWidth width: CGFloat) -> CGFloat {
        let size = NSSize(width: max(1, width), height: 1000)
        return ceil(shown(hovered: false).boundingRect(with: size, options: .usesLineFragmentOrigin).height)
    }

    override func draw(_ dirtyRect: NSRect) {
        Self.shown(hovered: hovered).draw(with: bounds, options: .usesLineFragmentOrigin)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self { removeTrackingArea(area) }
        addTrackingArea(
            NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        onOpen()
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override func accessibilityPerformPress() -> Bool {
        onOpen()
        return true
    }
}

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

    /// The keys shown beside each tag, by its key (`FinderTag.key`), as Settings has them now.
    static func labels(_ preferences: AppPreferences) -> [String: String] {
        let bindings = ShortcutCommands.resolve(preferences.shortcutOverrides).bindings
        return TagKeys.shortcuts(tags: preferences.tagKeys, bindings: bindings).mapValues(ShortcutLabels.format)
    }
}
