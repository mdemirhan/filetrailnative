import AppKit
import FTFoundation

/// One of the filter bar's menus, as a popover that stays open while values are chosen: each value with a ✓ when
/// chosen, a tag's dot, its title and how many items choosing it would leave, those chosen that no item here has
/// under "Not in This Folder". A click chooses or takes off a value and the counts follow; Esc or a click outside
/// closes it. A long list has a field to narrow it. Tags shows each tag's tag key, and ends with the line to the
/// settings where those are set.
@MainActor
final class FilterChoicesPopover: NSObject, NSPopoverDelegate {
    let group: FilterGroup
    private let popover = NSPopover()
    private let view: FilterChoicesView
    /// The rows as they are now, counted again after each choice.
    private let rows: () -> [FilterMenuRow]
    private let onToggle: (String) -> Void
    private let onClearGroup: () -> Void
    /// The tag keys' keys by tag (`FinderTag.key`), for Tags.
    let keys: [String: String]
    private let openSettings: (() -> Void)?
    var onClose: () -> Void = {}

    static let width: CGFloat = 250
    static let rowHeight: CGFloat = 24
    /// From this many rows the list has a field to narrow it.
    static let filterFrom = 9

    /// `keys` and `openSettings`: the tag keys' keys by tag, and Settings opened at them from the line at the foot;
    /// Tags has them, the other menus none.
    init(
        group: FilterGroup, rows: @escaping () -> [FilterMenuRow], onToggle: @escaping (String) -> Void,
        onClearGroup: @escaping () -> Void, keys: [String: String] = [:], openSettings: (() -> Void)? = nil
    ) {
        self.group = group
        self.rows = rows
        self.onToggle = onToggle
        self.onClearGroup = onClearGroup
        self.keys = keys
        self.openSettings = openSettings
        view = FilterChoicesView(title: group.title, linksToTagKeys: openSettings != nil)
        super.init()
        view.owner = self
        let controller = NSViewController()
        controller.view = view
        popover.contentViewController = controller
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self
    }

    var isShown: Bool { popover.isShown }

    func show(from anchor: NSView) {
        refresh()
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .maxY)
        if view.hasFilter { view.window?.makeFirstResponder(view.filter) }
    }

    func close() { popover.close() }

    nonisolated func popoverDidClose(_ notification: Notification) {
        MainActor.assumeIsolated { onClose() }
    }

    /// The rows counted again, narrowed by what the field holds.
    func refresh() {
        let all = rows()
        let typed = view.filter.stringValue
        let matcher = typed.isEmpty ? nil : NameMatcher(typed, mode: .contains)
        let shown = matcher.map { matcher in all.filter { matcher.matches($0.value.title) } } ?? all
        view.show(shown, filtering: all.count >= Self.filterFrom, anyChosen: all.contains(where: \.isChosen))
        popover.contentSize = view.fittingSize(rows: shown.count)
    }

    func choose(_ row: FilterMenuRow) {
        onToggle(row.value.id)
        refresh()
    }

    func clearGroup() {
        onClearGroup()
        refresh()
    }

    /// The line at the foot of Tags: Settings opens at the tag keys, and the popover closes.
    func openTagKeySettings() {
        close()
        openSettings?()
    }

    /// The tag key's key of a value of Tags, for its row.
    func key(of value: FilterValue) -> String? {
        guard group == .tags, value.id.hasPrefix("tag:") else { return nil }
        return keys[String(value.id.dropFirst(4))]
    }

    /// Chooses the value titled `title`, as a click on its row does; false when there is none (scripted runs).
    func choose(title: String) -> Bool {
        guard let row = rows().first(where: { $0.value.title == title }) else { return false }
        choose(row)
        return true
    }
}

/// The popover's content: its title, the field (for a long list), the values and, at the foot, Clear for this menu.
final class FilterChoicesView: NSView, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    weak var owner: FilterChoicesPopover?
    private let title: NSTextField
    let filter = NSSearchField()
    private let table = NSTableView()
    private let scroll = NSScrollView()
    private let clear = LinkButton(title: "Clear", fontSize: DesignTokens.typeScale.callout)
    private let empty = NSTextField(labelWithString: "Nothing here has any")
    /// The line to Settings → Shortcuts → Tags at the foot of Tags, past a separator.
    let settingsLink: TagKeysSettingsLink?
    private let line = NSBox()
    /// The rows, with "Not in This Folder" as a row of its own before those missing.
    private var items: [Item] = []
    private(set) var hasFilter = false

    enum Item {
        case value(FilterMenuRow)
        case heading(String)
    }

    static let inset: CGFloat = 10
    static let titleHeight: CGFloat = 18
    static let filterHeight: CGFloat = 24
    static let footHeight: CGFloat = 28
    static let maxRows = 14

    init(title text: String, linksToTagKeys: Bool = false) {
        title = NSTextField(labelWithString: text)
        settingsLink = linksToTagKeys ? TagKeysSettingsLink() : nil
        super.init(frame: NSRect(x: 0, y: 0, width: FilterChoicesPopover.width, height: 200))
        title.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        title.alignment = .center
        filter.placeholderString = "Filter \(text)"
        filter.delegate = self
        filter.sendsSearchStringImmediately = true
        filter.setAccessibilityIdentifier("filterChoices.filter")
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("value"))
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = FilterChoicesPopover.rowHeight
        table.intercellSpacing = .zero
        table.backgroundColor = .clear
        table.style = .plain
        table.selectionHighlightStyle = .none
        table.refusesFirstResponder = true
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(clicked)
        table.setAccessibilityIdentifier("filterChoices.list")
        scroll.documentView = table
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        clear.target = self
        clear.action = #selector(clearPressed)
        clear.toolTip = "Take every value of this menu off"
        clear.setAccessibilityIdentifier("filterChoices.clear")
        empty.textColor = .secondaryLabelColor
        empty.alignment = .center
        for subview in [title, filter, scroll, clear, empty] { addSubview(subview) }
        if let settingsLink {
            line.boxType = .separator
            settingsLink.onOpen = { [weak self] in self?.owner?.openTagKeySettings() }
            addSubview(line)
            addSubview(settingsLink)
        }
        setAccessibilityIdentifier("filterChoices")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    /// The separator and the line to Settings, when there is one.
    private var linkHeight: CGFloat {
        guard settingsLink != nil else { return 0 }
        return 1 + 8 + TagKeysSettingsLink.height(forWidth: FilterChoicesPopover.width - 2 * Self.inset) + Self.inset
    }

    func fittingSize(rows: Int) -> NSSize {
        let listed = max(1, min(Self.maxRows, items.count))
        return NSSize(
            width: FilterChoicesPopover.width,
            height: Self.inset + Self.titleHeight + 8 + (hasFilter ? Self.filterHeight + 8 : 0)
                + CGFloat(listed) * FilterChoicesPopover.rowHeight + 6 + Self.footHeight + linkHeight)
    }

    func show(_ rows: [FilterMenuRow], filtering: Bool, anyChosen: Bool) {
        hasFilter = filtering
        filter.isHidden = !filtering
        var made: [Item] = rows.filter { !$0.isMissing }.map { .value($0) }
        let missing = rows.filter(\.isMissing)
        if !missing.isEmpty { made += [.heading("Not in This Folder")] + missing.map { .value($0) } }
        items = made
        empty.isHidden = !rows.isEmpty
        clear.isEnabled = anyChosen
        table.reloadData()
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let inset = Self.inset
        let width = bounds.width - 2 * inset
        var y = inset
        title.frame = NSRect(x: inset, y: y, width: width, height: Self.titleHeight)
        y += Self.titleHeight + 8
        if hasFilter {
            filter.frame = NSRect(x: inset, y: y, width: width, height: Self.filterHeight)
            y += Self.filterHeight + 8
        }
        let listHeight = max(0, bounds.height - y - 6 - Self.footHeight - linkHeight)
        scroll.frame = NSRect(x: inset - 4, y: y, width: width + 8, height: listHeight)
        table.tableColumns.first?.width = scroll.contentSize.width
        empty.frame = NSRect(x: inset, y: y + 4, width: width, height: 17)
        y += listHeight + 6
        let clearSize = clear.preferredSize
        clear.frame = NSRect(
            x: bounds.width - inset - clearSize.width, y: y + (Self.footHeight - clearSize.height) / 2,
            width: clearSize.width, height: clearSize.height)
        if let settingsLink {
            y += Self.footHeight
            line.frame = NSRect(x: inset, y: y, width: width, height: 1)
            y += 1 + 8
            settingsLink.frame = NSRect(
                x: inset, y: y, width: width, height: TagKeysSettingsLink.height(forWidth: width))
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { items.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let cell = FilterChoiceCell()
        switch items[row] {
        case .value(let value): cell.show(value, tags: owner?.group == .tags, key: owner?.key(of: value.value))
        case .heading(let text): cell.showHeading(text)
        }
        return cell
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { false }

    @objc private func clicked() {
        let row = table.clickedRow
        guard items.indices.contains(row), case .value(let value) = items[row] else { return }
        owner?.choose(value)
    }

    @objc private func clearPressed() { owner?.clearGroup() }

    func controlTextDidChange(_ notification: Notification) { owner?.refresh() }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard selector == #selector(NSResponder.insertNewline(_:)) else { return false }
        // Return chooses the only value left, or the first.
        if let first = items.first(where: { if case .value = $0 { true } else { false } }),
            case .value(let value) = first
        {
            owner?.choose(value)
        }
        return true
    }
}

/// A value of a filter menu: ✓ when chosen, a tag's dot, its title, and how many items choosing it would leave.
final class FilterChoiceCell: NSTableCellView {
    private let mark = NSTextField(labelWithString: "")
    private let dot = NSImageView()
    private let name = NSTextField(labelWithString: "")
    private let count = NSTextField(labelWithString: "")
    /// The tag key's key, for a tag that has one.
    private let key = TagKeyLabel.make()
    private var hasDot = false

    init() {
        super.init(frame: .zero)
        mark.font = .systemFont(ofSize: 12, weight: .bold)
        mark.alignment = .center
        mark.textColor = .controlAccentColor
        name.lineBreakMode = .byTruncatingTail
        count.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        count.textColor = .secondaryLabelColor
        count.alignment = .right
        for subview in [mark, dot, name, key, count] as [NSView] { addSubview(subview) }
        textField = name
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(_ row: FilterMenuRow, tags: Bool, key shortcut: String? = nil) {
        key.stringValue = shortcut ?? ""
        mark.stringValue = row.isChosen ? "✓" : ""
        hasDot = tags && row.value.id != FilterValue.noTags.id
        dot.image = hasDot ? ListFilterBarView.dots([row.value.title]) : nil
        name.stringValue = row.value.title
        name.textColor = row.count == 0 && !row.isChosen ? .secondaryLabelColor : .labelColor
        count.stringValue = FormatLocale.count(row.count)
        setAccessibilityIdentifier("filterChoices.row")
        setAccessibilityLabel(row.value.title)
        setAccessibilityValue(row.isChosen ? "Chosen" : "Not chosen")
        needsLayout = true
    }

    func showHeading(_ text: String) {
        mark.stringValue = ""
        hasDot = false
        dot.image = nil
        name.stringValue = text
        name.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
        name.textColor = .secondaryLabelColor
        count.stringValue = ""
    }

    override func layout() {
        super.layout()
        let height = bounds.height
        let line: CGFloat = 17
        let y = (height - line) / 2
        mark.frame = NSRect(x: 2, y: y, width: 16, height: line)
        dot.frame = NSRect(x: 22, y: (height - 10) / 2, width: 10, height: 10)
        let countWidth = count.stringValue.isEmpty ? 0 : ceil(count.intrinsicContentSize.width) + 4
        count.frame = NSRect(x: bounds.width - 6 - countWidth, y: y + 1, width: countWidth, height: line)
        key.frame = TagKeyLabel.frame(
            of: key, before: count.frame.minX, in: bounds, countRoom: 36, y: y + 1, height: line)
        let nameX: CGFloat = hasDot ? 38 : 22
        name.frame = NSRect(x: nameX, y: y, width: max(0, key.frame.minX - nameX - 6), height: line)
    }
}
