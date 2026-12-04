import AppKit
import FTFileSystem
import FTFoundation

/// One of the filter bar's menus, as a popover that stays open while values are chosen: each value with a ✓ when
/// chosen, a tag's dot, its title and how many items choosing it would leave, those chosen that no item here has
/// under "Not in This Folder". A click, or Return on the highlighted row, chooses or takes off a value and the counts
/// follow; Esc or a click outside closes it. A long list has a field to narrow it. Tags shows each tag's tag key. It
/// works and looks as Tags… does: ↓ and ↑ move a highlight, the field (or, in a short list, the list) keeping the
/// keyboard.
@MainActor
final class FilterChoicesPopover: NSObject, NSPopoverDelegate {
    let group: FilterGroup
    private let popover = NSPopover()
    /// The window it hangs from, which has the keyboard back when it closes by Escape.
    private weak var parent: NSWindow?
    let view: FilterChoicesView
    /// The rows as they are now, counted again after each choice.
    private let rows: () -> [FilterMenuRow]
    private let onToggle: (String) -> Void
    private let onClearGroup: () -> Void
    /// The tag keys' keys by tag (`FinderTag.key`), for Tags.
    let keys: [String: String]
    var onClose: () -> Void = {}

    static let width: CGFloat = 250
    static let rowHeight: CGFloat = TagsPopover.rowHeight
    /// From this many rows the list has a field to narrow it.
    static let filterFrom = 9

    /// `keys`: the tag keys' keys by tag, shown on Tags' rows; the other menus have none.
    init(
        group: FilterGroup, rows: @escaping () -> [FilterMenuRow], onToggle: @escaping (String) -> Void,
        onClearGroup: @escaping () -> Void, keys: [String: String] = [:]
    ) {
        self.group = group
        self.rows = rows
        self.onToggle = onToggle
        self.onClearGroup = onClearGroup
        self.keys = keys
        view = FilterChoicesView(title: group.title)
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
        refresh(keeping: nil)
        parent = anchor.window
        // A window that isn't on screen (a windowless test) shows nothing.
        guard anchor.window?.isVisible == true else { return }
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .maxY)
        // The field has the keyboard, as in Tags…; a short list without one has it itself.
        view.window?.makeFirstResponder(view.hasFilter ? view.filter : view)
    }

    func close() { popover.close() }

    /// Closed by Escape: the keyboard goes back to the pane in the window it hung from that last had it, as before it
    /// opened. A click outside needs none of this: the click gives the keyboard to where it lands.
    func closeByKey() {
        close()
        MainWindowController.keyboardBackFromPopover(in: parent)
    }

    nonisolated func popoverDidClose(_ notification: Notification) {
        MainActor.assumeIsolated { onClose() }
    }

    /// The rows counted again, narrowed by what the field holds; the value `id` stays highlighted.
    func refresh(keeping id: String?) {
        let all = rows()
        let typed = view.filter.stringValue
        let matcher = typed.isEmpty ? nil : NameMatcher(typed, mode: .contains)
        let shown = matcher.map { matcher in all.filter { matcher.matches($0.value.title) } } ?? all
        view.show(
            shown, filtering: all.count >= Self.filterFrom, anyChosen: all.contains(where: \.isChosen), keeping: id)
        // As tall as every row needs, whatever the field leaves: it doesn't jump while typing.
        let size = view.fittingSize(listed: all.count + (all.contains(where: \.isMissing) ? 1 : 0))
        popover.contentSize = size
        if !popover.isShown { view.frame.size = size }
    }

    /// What the field holds changed: the first value left is highlighted, for Return to take, as in Tags….
    func filterChanged() {
        refresh(keeping: nil)
        if !view.filter.stringValue.isEmpty { view.selectFirst() }
    }

    func choose(_ row: FilterMenuRow) {
        onToggle(row.value.id)
        refresh(keeping: row.value.id)
    }

    func clearGroup() {
        onClearGroup()
        refresh(keeping: view.highlighted?.value.id)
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

/// The popover's content: its title, the field (for a long list), the values and, at the foot, Clear for this menu
/// and how the keys work, laid out as Tags… is.
final class FilterChoicesView: NSView, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    weak var owner: FilterChoicesPopover?
    private let title: NSTextField
    let filter = NSSearchField()
    let table = NSTableView()
    private let scroll = NSScrollView()
    let clear = LinkButton(title: "Clear", fontSize: DesignTokens.typeScale.callout)
    private let hint = NSTextField(labelWithString: "↑↓ to move, ↩ to apply")
    private let empty = NSTextField(labelWithString: "Nothing here has any")
    /// The rows, with "Not in This Folder" as a row of its own before those missing.
    private(set) var items: [Item] = []
    private(set) var hasFilter = false

    enum Item {
        case value(FilterMenuRow)
        case heading(String)

        var row: FilterMenuRow? {
            if case .value(let row) = self { row } else { nil }
        }
    }

    static let inset = TagsPopoverView.inset
    static let titleHeight = TagsPopoverView.titleHeight
    static let filterHeight = TagsPopoverView.filterHeight
    static let footHeight = TagsPopoverView.footHeight

    init(title text: String) {
        title = NSTextField(labelWithString: text)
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
        table.selectionHighlightStyle = .regular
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
        hint.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        hint.textColor = .secondaryLabelColor
        hint.alignment = .right
        hint.lineBreakMode = .byTruncatingHead
        empty.textColor = .secondaryLabelColor
        empty.alignment = .center
        for subview in [title, filter, scroll, clear, hint, empty] { addSubview(subview) }
        setAccessibilityIdentifier("filterChoices")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    /// The size for `listed` rows (headings among them), up to as many as Tags… shows.
    func fittingSize(listed: Int) -> NSSize {
        let rows = max(1, min(TagsPopover.mostRowsShown, listed))
        return NSSize(
            width: FilterChoicesPopover.width,
            height: Self.inset + Self.titleHeight + 8 + (hasFilter ? Self.filterHeight + 8 : 0)
                + CGFloat(rows) * FilterChoicesPopover.rowHeight + 8 + Self.footHeight + 4)
    }

    /// Shows `rows`, the value `id` highlighted. When that value has left the list (a value chosen elsewhere, taken
    /// off), the one now in its place is, so the keyboard carries on from there.
    func show(_ rows: [FilterMenuRow], filtering: Bool, anyChosen: Bool, keeping id: String?) {
        let previous = table.selectedRow
        hasFilter = filtering
        filter.isHidden = !filtering
        var made: [Item] = rows.filter { !$0.isMissing }.map { .value($0) }
        let missing = rows.filter(\.isMissing)
        if !missing.isEmpty { made += [.heading("Not in This Folder")] + missing.map { .value($0) } }
        items = made
        empty.isHidden = !rows.isEmpty
        clear.isEnabled = anyChosen
        table.reloadData()
        if let id, let index = items.firstIndex(where: { $0.row?.value.id == id }) {
            select(index)
        } else if id != nil, previous >= 0,
            let near = items.indices.first(where: { $0 >= previous && items[$0].row != nil })
                ?? items.indices.last(where: { items[$0].row != nil })
        {
            select(near)
        } else {
            table.deselectAll(nil)
        }
        needsLayout = true
    }

    func select(_ index: Int) {
        guard items.indices.contains(index), items[index].row != nil else { return }
        table.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        table.scrollRowToVisible(index)
    }

    func selectFirst() {
        if let first = items.indices.first(where: { items[$0].row != nil }) { select(first) }
    }

    /// The value highlighted, which Return takes.
    var highlighted: FilterMenuRow? {
        items.indices.contains(table.selectedRow) ? items[table.selectedRow].row : nil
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
        let listHeight = max(0, bounds.height - y - 8 - Self.footHeight - 4)
        scroll.frame = NSRect(x: inset - 4, y: y, width: width + 8, height: listHeight)
        table.tableColumns.first?.width = scroll.contentSize.width
        empty.frame = NSRect(x: inset, y: y + 4, width: width, height: 17)
        y += listHeight + 8
        let clearSize = clear.preferredSize
        clear.frame = NSRect(
            x: inset, y: y + (Self.footHeight - clearSize.height) / 2, width: clearSize.width,
            height: clearSize.height)
        hint.frame = NSRect(
            x: inset + clearSize.width + 8, y: y + 6, width: max(0, width - clearSize.width - 8),
            height: Self.footHeight - 8)
    }

    func numberOfRows(in tableView: NSTableView) -> Int { items.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let cell =
            tableView.makeView(withIdentifier: FilterChoiceCell.identifier, owner: nil) as? FilterChoiceCell
            ?? FilterChoiceCell()
        let tags = owner?.group == .tags
        switch items[row] {
        case .value(let value): cell.show(value, tags: tags, key: owner?.key(of: value.value))
        case .heading(let text): cell.showHeading(text, tags: tags)
        }
        return cell
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let view = TagChecklistRowView()
        // As in Tags…, a line between one's own tags and the seven colors, and before No Tags.
        if owner?.group == .tags, row > 0, let rank = items[row].row?.value.rank.first,
            let above = items[row - 1].row?.value.rank.first
        {
            view.lineAbove = rank != above
        }
        return view
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { items[row].row != nil }

    @objc private func clicked() {
        let row = table.clickedRow
        guard items.indices.contains(row), let value = items[row].row else { return }
        owner?.choose(value)
    }

    @objc private func clearPressed() { owner?.clearGroup() }

    // MARK: The keyboard

    func controlTextDidChange(_ notification: Notification) { owner?.filterChanged() }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        command(selector)
    }

    /// A short list has no field: the list itself has the keyboard, with the same keys.
    override var acceptsFirstResponder: Bool { !hasFilter }

    override func keyDown(with event: NSEvent) {
        interpretKeyEvents([event])
    }

    override func doCommand(by selector: Selector) {
        if !command(selector) { super.doCommand(by: selector) }
    }

    /// The keys of Tags…: ↓ and ↑ move the highlight, Return chooses or takes off the value highlighted (nothing
    /// with none), Esc empties the field, then closes.
    func command(_ selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveDown(_:)), #selector(NSResponder.moveUp(_:)):
            let down = selector == #selector(NSResponder.moveDown(_:))
            let selectable = items.map { $0.row != nil }
            if let next = ChecklistKeys.step(from: table.selectedRow, down: down, selectable: selectable) {
                select(next)
            }
            return true
        case #selector(NSResponder.insertNewline(_:)):
            if let row = highlighted { owner?.choose(row) }
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            if filter.stringValue.isEmpty {
                owner?.closeByKey()
            } else {
                filter.stringValue = ""
                owner?.filterChanged()
            }
            return true
        default:
            return false
        }
    }
}

/// A value of a filter menu, as a tag of Tags… shows: ✓ when chosen, a tag's dot (a ring for one's own), its title,
/// its tag key, and how many items choosing it would leave.
final class FilterChoiceCell: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("filterChoiceCell")
    private let mark = NSTextField(labelWithString: "")
    private let dot = TagDotView()
    private let name = NSTextField(labelWithString: "")
    private let count = NSTextField(labelWithString: "")
    /// The tag key's key, for a tag that has one.
    private let key = TagKeyLabel.make()
    /// Tags' rows leave room for a dot, so every name of the menu starts at one place.
    private var dotRoom = false

    init() {
        super.init(frame: .zero)
        identifier = Self.identifier
        mark.font = .systemFont(ofSize: 12, weight: .bold)
        mark.alignment = .center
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
        dotRoom = tags
        dot.isHidden = !tags || row.value.id == FilterValue.noTags.id
        dot.color = ListFilterBarView.tagColor(named: row.value.title)
        name.stringValue = row.value.title
        name.font = .systemFont(ofSize: NSFont.systemFontSize)
        name.textColor = row.countKnown && row.count == 0 && !row.isChosen ? .secondaryLabelColor : .labelColor
        count.stringValue = row.countKnown ? FormatLocale.count(row.count) : ""

        setAccessibilityIdentifier("filterChoices.row")
        setAccessibilityLabel(row.value.title)
        setAccessibilityValue(row.isChosen ? "Chosen" : "Not chosen")
        needsLayout = true
    }

    func showHeading(_ text: String, tags: Bool) {
        key.stringValue = ""
        mark.stringValue = ""
        dotRoom = tags
        dot.isHidden = true
        name.stringValue = text
        name.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
        name.textColor = .secondaryLabelColor
        count.stringValue = ""
        setAccessibilityIdentifier("filterChoices.heading")
        setAccessibilityLabel(text)
        setAccessibilityValue(nil)
        needsLayout = true
    }

    override var backgroundStyle: NSView.BackgroundStyle {
        didSet { dot.emphasized = backgroundStyle == .emphasized }
    }

    override func layout() {
        super.layout()
        let height = bounds.height
        let line: CGFloat = 17
        let y = (height - line) / 2
        mark.frame = NSRect(x: 4, y: y, width: 16, height: line)
        dot.frame = NSRect(x: 24, y: (height - 10) / 2, width: 10, height: 10)
        let countWidth = count.stringValue.isEmpty ? 0 : ceil(count.intrinsicContentSize.width) + 4
        // The count and the key, smaller, on the line of the name.
        let small = TagKeyLabel.y(of: count, height: line, onLineOf: name, nameY: y, nameHeight: line)
        count.frame = NSRect(x: bounds.width - 6 - countWidth, y: small, width: countWidth, height: line)
        key.frame = TagKeyLabel.frame(
            of: key, before: count.frame.minX, in: bounds, countRoom: 36, y: small, height: line)
        let nameX: CGFloat = dotRoom ? 40 : 24
        name.frame = NSRect(x: nameX, y: y, width: max(0, key.frame.minX - nameX - 6), height: line)
    }
}
