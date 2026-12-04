// All Metadata…: every field ImageIO reads of the picture the Info panel describes, grouped by where the file keeps
// it, each with its Copy
import AppKit
import FTFileSystem
import FTFoundation

/// The popover of a picture's every field. A filter at its top narrows them to those its words find; a right-click
/// copies a field's value, or a whole group's fields; ⌘C copies the fields selected. Esc empties the filter, then
/// closes it, as does a click outside.
@MainActor
final class ImageMetadataPopover: NSObject, NSPopoverDelegate {
    /// The one shown: opening another closes it.
    private(set) static var shown: ImageMetadataPopover?

    private let popover = NSPopover()
    /// The window it hangs from, which has the keyboard back when it closes by Escape.
    private weak var parent: NSWindow?
    let path: String
    let view: ImageMetadataView

    /// `metadata`: as read before it opens, nil where nothing could be read. `copy` puts a text on the clipboard,
    /// saying what it is ("Exposure Time").
    init(path: String, metadata: ImageMetadata?, copy: @escaping @MainActor (String, String) -> Void) {
        self.path = path
        view = ImageMetadataView(title: ClipboardSummary.leafName(path), metadata: metadata)
        view.onCopy = copy
        super.init()
        view.owner = self
        let controller = NSViewController()
        controller.view = view
        popover.contentViewController = controller
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self
        popover.contentSize = view.frame.size
    }

    /// Shows it at `rect` of `anchor`, beside the panel, closing the one shown before.
    func show(relativeTo rect: NSRect, of anchor: NSView) {
        Self.shown?.close()
        parent = anchor.window
        guard anchor.window?.isVisible == true else { return }
        Self.shown = self
        popover.show(relativeTo: rect, of: anchor, preferredEdge: .minX)
        // The filter has the keyboard, to type a field's name at once; the table where there is nothing to filter.
        view.window?.makeFirstResponder(view.filter.isHidden ? view.table : view.filter)
    }

    func close() {
        popover.close()
        ended()
    }

    /// Closed by Escape: the keyboard goes back to the pane in the window it hung from that last had it, as before it
    /// opened. A click outside needs none of this: the click gives the keyboard to where it lands.
    func closeByKey() {
        close()
        MainWindowController.keyboardBackFromPopover(in: parent)
    }

    var isShown: Bool { popover.isShown }

    nonisolated func popoverDidClose(_ notification: Notification) {
        MainActor.assumeIsolated { ended() }
    }

    private func ended() {
        if Self.shown === self { Self.shown = nil }
    }
}

/// The popover's content: the picture's name, how many fields it has, the filter, and the fields it finds under their
/// groups' names.
@MainActor
final class ImageMetadataView: NSView, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    weak var owner: ImageMetadataPopover?
    let title: NSTextField
    let subtitle = NSTextField(labelWithString: "")
    let scroll = NSScrollView()
    let table = MetadataTableView()
    /// Said where nothing could be read.
    let empty = NSTextField(wrappingLabelWithString: "No metadata could be read from this picture.")
    /// Narrows the fields to those its words find (`ImageMetadata.matching`); hidden where nothing could be read.
    let filter = NSSearchField()
    /// Said in the table's place where the filter finds no field.
    let noMatch = NSTextField(labelWithString: "No Fields Match")
    let metadata: ImageMetadata?
    /// The fields the table shows: those the filter finds, all of them while it is empty.
    private(set) var shown: ImageMetadata?
    /// What the right-click Copy and ⌘C put on the clipboard: the text, and what it is.
    var onCopy: @MainActor (String, String) -> Void = { _, _ in }

    /// The table's lines: a group's name, then its fields.
    enum Line: Equatable {
        case group(Int)
        case field(group: Int, field: Int)
    }

    private(set) var lines: [Line] = []
    /// The words the table was filtered by last; nil before it was.
    private var filtered: String?

    static let width: CGFloat = 440
    static let inset: CGFloat = 14
    static let nameColumn: CGFloat = 170
    static let rowHeight: CGFloat = 20
    /// The table's height at most: past it, it scrolls.
    static let tableLimit: CGFloat = 440
    /// The filter's height and the room under it.
    static let filterRow: CGFloat = 22 + 8

    init(title text: String, metadata: ImageMetadata?) {
        title = NSTextField(labelWithString: text)
        self.metadata = metadata
        super.init(frame: .zero)
        setAccessibilityIdentifier("metadataPopover")
        title.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        title.alignment = .center
        title.lineBreakMode = .byTruncatingMiddle
        title.setAccessibilityIdentifier("metadataPopover.title")
        subtitle.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        subtitle.textColor = .secondaryLabelColor
        subtitle.alignment = .center
        subtitle.setAccessibilityIdentifier("metadataPopover.subtitle")
        empty.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        empty.textColor = .secondaryLabelColor
        empty.alignment = .center
        empty.setAccessibilityIdentifier("metadataPopover.empty")
        filter.placeholderString = "Filter Fields"
        filter.controlSize = .small
        filter.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        filter.sendsSearchStringImmediately = true
        filter.sendsWholeSearchString = false
        filter.delegate = self
        // Its ✕ empties it by an action, not by typing.
        filter.target = self
        filter.action = #selector(filterChanged)
        filter.setAccessibilityIdentifier("metadataPopover.filter")
        noMatch.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        noMatch.textColor = .secondaryLabelColor
        noMatch.alignment = .center
        noMatch.isHidden = true
        noMatch.setAccessibilityIdentifier("metadataPopover.noMatch")
        shown = metadata
        lines = Self.lines(of: metadata)
        subtitle.stringValue = Self.fieldCount(shown: metadata?.fieldCount ?? 0, of: metadata?.fieldCount ?? 0)

        let name = NSTableColumn(identifier: .init("name"))
        name.width = Self.nameColumn
        let value = NSTableColumn(identifier: .init("value"))
        value.width = Self.width - 2 * Self.inset - Self.nameColumn
        table.addTableColumn(name)
        table.addTableColumn(value)
        table.headerView = nil
        table.style = .plain
        table.rowHeight = Self.rowHeight
        table.intercellSpacing = NSSize(width: 6, height: 0)
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.backgroundColor = .clear
        table.allowsMultipleSelection = true
        table.floatsGroupRows = true
        table.dataSource = self
        table.delegate = self
        table.owner = self
        table.setAccessibilityIdentifier("metadataPopover.table")
        scroll.documentView = table
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        for view in [title, subtitle, filter, scroll, empty, noMatch] as [NSView] { addSubview(view) }
        scroll.isHidden = lines.isEmpty
        empty.isHidden = !lines.isEmpty
        filter.isHidden = lines.isEmpty
        table.reloadData()
        // Sized once, by every field: the filter narrows the list in a popover that keeps its size, so nothing under
        // the pointer moves while typing.
        frame = NSRect(x: 0, y: 0, width: Self.width, height: Self.height(lines: lines.count))
    }

    /// A group's name, then its fields, for each group of `metadata`.
    private static func lines(of metadata: ImageMetadata?) -> [Line] {
        var lines: [Line] = []
        for (index, group) in (metadata?.groups ?? []).enumerated() {
            lines.append(.group(index))
            lines += group.fields.indices.map { .field(group: index, field: $0) }
        }
        return lines
    }

    // MARK: The filter

    /// The filter's words now: the table shows the fields they find, from its top, nothing selected.
    func applyFilter() {
        guard let metadata else { return }
        let query = filter.stringValue
        // A key is heard both as a change of the text and as the field's action: the second finds the same.
        guard query != filtered else { return }
        filtered = query
        shown = metadata.matching(query)
        subtitle.stringValue = Self.fieldCount(shown: shown?.fieldCount ?? 0, of: metadata.fieldCount)
        lines = Self.lines(of: shown)
        table.deselectAll(nil)
        table.reloadData()
        if !lines.isEmpty { table.scrollRowToVisible(0) }
        let found = !lines.isEmpty
        scroll.isHidden = !found
        noMatch.isHidden = found
    }

    func controlTextDidChange(_ notification: Notification) {
        applyFilter()
    }

    @objc private func filterChanged() {
        applyFilter()
    }

    /// Esc in the filter empties it, then closes the popover; ↓ goes into the fields, the first one selected.
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.cancelOperation(_:)):
            cancelOperation(nil)
            return true
        case #selector(NSResponder.moveDown(_:)):
            guard let first = lines.firstIndex(where: { if case .field = $0 { true } else { false } }) else {
                return true
            }
            window?.makeFirstResponder(table)
            table.selectRowIndexes(IndexSet(integer: first), byExtendingSelection: false)
            table.scrollRowToVisible(first)
            return true
        default:
            return false
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    /// The title and the count, then the table at the height of its lines, up to `tableLimit`; the note alone where
    /// there are none.
    static func height(lines: Int) -> CGFloat {
        let table = lines == 0 ? 34 : min(tableLimit, CGFloat(lines) * rowHeight) + filterRow
        return inset + 18 + 16 + 10 + table + inset
    }

    override func layout() {
        super.layout()
        let inset = Self.inset
        let width = bounds.width - 2 * inset
        title.frame = NSRect(x: inset, y: inset, width: width, height: 18)
        subtitle.frame = NSRect(x: inset, y: inset + 18, width: width, height: 16)
        var top = inset + 18 + 16 + 10
        if !filter.isHidden {
            filter.frame = NSRect(x: inset, y: top, width: width, height: 22)
            top += Self.filterRow
        }
        let rest = NSRect(x: inset, y: top, width: width, height: max(0, bounds.height - top - inset))
        scroll.frame = rest
        empty.frame = rest
        noMatch.frame = NSRect(x: inset, y: top + 12, width: width, height: 16)
    }

    /// How many fields there are, as the subtitle says it: "120 fields", or "12 of 120 fields" while the filter
    /// shows fewer, as a list narrowed by its filter says its items. Nothing when there are none.
    static func fieldCount(shown: Int, of total: Int) -> String {
        guard total > 0 else { return "" }
        let noun = total == 1 ? "field" : "fields"
        guard shown != total else { return "\(FormatLocale.count(total)) \(noun)" }
        return "\(FormatLocale.count(shown)) of \(FormatLocale.count(total)) \(noun)"
    }

    /// Esc: a filter with words is emptied, all the fields back, and the keyboard goes back to it from the fields; an
    /// empty one closes the popover.
    override func cancelOperation(_ sender: Any?) {
        guard filter.stringValue.isEmpty else {
            filter.stringValue = ""
            applyFilter()
            if !filter.isHidden, window?.firstResponder !== filter.currentEditor() {
                window?.makeFirstResponder(filter)
            }
            return
        }
        owner?.closeByKey()
    }

    // MARK: The table

    func numberOfRows(in tableView: NSTableView) -> Int { lines.count }

    func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool {
        if case .group = lines[row] { return true }
        return false
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        !self.tableView(tableView, isGroupRow: row)
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let metadata = shown, lines.indices.contains(row) else { return nil }
        switch lines[row] {
        case .group(let index):
            let cell = Self.cell(metadata.groups[index].name, in: tableView, id: "group")
            cell.textField?.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
            cell.textField?.textColor = .secondaryLabelColor
            cell.textField?.toolTip = nil
            return cell
        case .field(let group, let index):
            let field = metadata.groups[group].fields[index]
            let isName = tableColumn?.identifier.rawValue == "name"
            let value = Self.shown(field.value, at: Self.longestShown)
            let cell = Self.cell(isName ? field.name : value, in: tableView, id: isName ? "name" : "value")
            cell.textField?.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            cell.textField?.textColor = isName ? .secondaryLabelColor : .labelColor
            // The name's tooltip is ImageIO's own; the value's its text, which a long one may not show (Copy has it
            // whole).
            cell.textField?.toolTip = isName ? field.key : Self.shown(field.value, at: Self.longestTooltip)
            return cell
        }
    }

    /// A cell of one line of text, cut short at its end.
    /// A value of a field as a row shows it: a text written into a file can be of any length (a whole document in a
    /// comment), and a row and its tooltip take its start, cut with an ellipsis.
    static func shown(_ value: String, at most: Int) -> String {
        value.count <= most ? value : String(value.prefix(most)) + "…"
    }

    static let longestShown = 300
    static let longestTooltip = 2_000

    private static func cell(_ text: String, in tableView: NSTableView, id: String) -> NSTableCellView {
        let identifier = NSUserInterfaceItemIdentifier("metadataPopover.\(id)")
        if let reused = tableView.makeView(withIdentifier: identifier, owner: nil) as? NSTableCellView {
            reused.textField?.stringValue = text
            return reused
        }
        let cell = NSTableCellView()
        cell.identifier = identifier
        let field = NSTextField(labelWithString: text)
        field.lineBreakMode = .byTruncatingTail
        field.translatesAutoresizingMaskIntoConstraints = false
        field.setAccessibilityIdentifier(identifier.rawValue)
        cell.addSubview(field)
        cell.textField = field
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
            field.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2),
            field.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }

    // MARK: Copy

    /// What a Copy of the lines at `rows` copies: one field's value; a group's fields, or several fields, a
    /// "Name: value" line each; of the fields the filter shows. And what it is, for a notice.
    func copyText(rows: IndexSet) -> (text: String, what: String)? {
        guard let metadata = shown else { return nil }
        let picked = rows.filter { lines.indices.contains($0) }.map { lines[$0] }
        if picked.count == 1, case .group(let index) = picked[0] {
            let group = metadata.groups[index]
            return (group.text, group.name)
        }
        let fields = picked.compactMap { line -> ImageMetadata.Field? in
            guard case .field(let group, let index) = line else { return nil }
            return metadata.groups[group].fields[index]
        }
        guard let first = fields.first else { return nil }
        if fields.count == 1 { return (first.value, first.name) }
        return (fields.map { "\($0.name): \($0.value)" }.joined(separator: "\n"), "Fields")
    }

    /// The right-click menu of the line at `row`: the selection's Copy when the line is one of several selected, else
    /// the line's own.
    func menu(forRow row: Int) -> NSMenu? {
        guard lines.indices.contains(row) else { return nil }
        let selected = table.selectedRowIndexes
        let rows = selected.contains(row) && selected.count > 1 ? selected : IndexSet(integer: row)
        guard let copy = copyText(rows: rows) else { return nil }
        let menu = NSMenu()
        menu.autoenablesItems = false
        let title = rows.count > 1 ? "Copy \(FormatLocale.count(rows.count)) Fields" : "Copy \(copy.what)"
        let item = NSMenuItem(title: title, action: #selector(copyFromMenu(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = [copy.text, copy.what]
        item.setAccessibilityIdentifier("metadataPopover.copy")
        menu.addItem(item)
        return menu
    }

    @objc private func copyFromMenu(_ sender: NSMenuItem) {
        guard let parts = sender.representedObject as? [String], parts.count == 2 else { return }
        onCopy(parts[0], parts[1])
    }

    /// ⌘C: the fields selected.
    func copySelection() -> Bool {
        guard let copy = copyText(rows: table.selectedRowIndexes) else { return false }
        onCopy(copy.text, copy.what)
        return true
    }
}

/// The popover's table: its right-click menu is the line's Copy, and ⌘C copies the fields selected.
@MainActor
final class MetadataTableView: NSTableView {
    weak var owner: ImageMetadataView?

    override func menu(for event: NSEvent) -> NSMenu? {
        let row = self.row(at: convert(event.locationInWindow, from: nil))
        return owner?.menu(forRow: row)
    }

    @objc func copy(_ sender: Any?) {
        if owner?.copySelection() != true { NSSound.beep() }
    }

    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(copy(_:)) { return selectedRowIndexes.count > 0 }
        return super.validateUserInterfaceItem(item)
    }
}

extension MainWindowController {
    /// The popover of every field of the picture at `path`, hung from `anchor` (the Info panel's All Metadata…). It is
    /// read when asked for, off the main thread, and opens only if the panel still describes the picture once it is
    /// read: one opened for the item before would take the keyboard from the list that moved on.
    func showAllMetadata(_ path: String, from anchor: NSView) {
        // The place is taken now, in the window's content, which stays: the Info panel builds its rows again as the
        // item changes.
        guard let host = anchor.window?.contentView else { return }
        let rect = anchor.convert(anchor.bounds, to: host)
        Task { @MainActor [weak self] in
            let metadata = await BlockingWork.run(qos: .userInitiated) { ImageMetadataReader.read(path) }
            guard let self, self.infoController?.metadataPath.map({ samePath($0, path) }) == true else { return }
            let popover = ImageMetadataPopover(path: path, metadata: metadata) { [weak self] text, what in
                _ = self?.infoController?.actions.copy(text, what: what)
            }
            popover.show(relativeTo: rect, of: host)
            self.shownMetadataPopover?(popover)
        }
    }
}
