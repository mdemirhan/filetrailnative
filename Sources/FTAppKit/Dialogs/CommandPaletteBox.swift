import AppKit
import FTFoundation

/// The command palette (⇧⌘P): a panel dropped below the toolbar, as Go To is, with a field, every command that matches
/// what is typed and a line of keys at its foot. What is listed, and in what order, is `CommandPalette`'s.
@MainActor
final class CommandPaletteBox: DialogPanelView, NSTextFieldDelegate {
    private(set) var entries: [CommandPaletteEntry]
    private let recent: [String]
    /// The palette's keys, any of which closes it again.
    private let ownKeys: [String]
    /// Where the pointer was when the keyboard last chose a row (typing, the arrows, the box opening): it selects
    /// nothing until it has moved `pointerSlack` from there, so a hand brushing the trackpad on its way to Return
    /// doesn't change the command Return runs. Nil once it has, and before the pointer is first heard of.
    private var pointerRest: NSPoint?
    private var keyboardChose = true
    static let pointerSlack: CGFloat = 4
    let shell = GoToFieldShell(
        label: "Command name", placeholder: CommandPalette.placeholder, identifier: "commandPalette")
    let scroll = NSScrollView()
    private let listContent = PaletteListView()
    let footer = DialogFooterLine(thickness: DialogLayout.GoTo.footerBorder)
    let hintLabel = PlainLabel(labelWithString: "↑↓ to choose    ↩ to run    esc to close")
    let countLabel = PlainLabel(labelWithString: "")
    /// What the selected command does, in a line: Help's line for it.
    let helpLabel = PlainLabel(labelWithString: "")
    let emptyLabel = PlainLabel(wrappingLabelWithString: "")
    private(set) var sections: [CommandPaletteSection] = []
    /// Every row of every section, in order.
    private(set) var rows: [CommandPaletteRow] = []
    /// Where each row starts in the list, and the heading above it when it is the first of a section.
    private var rowTops: [CGFloat] = []
    private var headings: [(title: String, top: CGFloat)] = []
    /// The rows in view, top down, and the headings in view: only the rows that can be seen have a view, which is
    /// moved to another row as the list scrolls or what is typed changes (opening the box with a view for each of
    /// some two hundred commands took a tenth of a second, and every keystroke as long again).
    private(set) var rowViews: [CommandPaletteRowView] = []
    private var headingViews: [PlainLabel] = []
    private var spareRows: [CommandPaletteRowView] = []
    private var spareHeadings: [PlainLabel] = []
    /// The titles made ready for matching, kept while the app runs.
    private static let titles = CommandPaletteTitles()
    /// The row selected, among every row of every section.
    private(set) var selectedIndex = 0

    /// A command chosen, by Return or a click, that can run: the box is to close and the command run.
    var onRun: (CommandPaletteEntry) -> Void = { _ in }
    /// Escape, ⌘., the palette's key again, or a press on the scrim.
    var onClose: () -> Void = {}

    private static let hintFont = ThemeFonts.sans(DesignTokens.typeScale.small)
    private static let helpFont = ThemeFonts.sans(DesignTokens.typeScale.callout)
    private static let headingFont = ThemeFonts.sans(DesignTokens.typeScale.small, .semibold)
    private static let emptyFont = ThemeFonts.sans(DesignTokens.typeScale.callout)

    init(entries: [CommandPaletteEntry], recent: [String], ownKeys: [String]) {
        self.entries = entries
        self.recent = recent
        self.ownKeys = ownKeys
        super.init(cornerRadius: GlassSurface.sheetRadius)
        setAccessibilityElement(true)
        setAccessibilityRole(.sheet)
        setAccessibilityLabel("Command Palette")
        setAccessibilityIdentifier("commandPalette")
        addSubview(shell)
        shell.field.delegate = self
        shell.clearButton.target = self
        shell.clearButton.action = #selector(clearPressed(_:))
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        scroll.documentView = listContent
        scroll.setAccessibilityIdentifier("commandPalette.list")
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self, selector: #selector(listScrolled(_:)), name: NSView.boundsDidChangeNotification,
            object: scroll.contentView)
        addSubview(scroll)
        emptyLabel.font = Self.emptyFont
        emptyLabel.alignment = .center
        emptyLabel.setAccessibilityIdentifier("commandPalette.empty")
        addSubview(emptyLabel)
        footer.setAccessibilityIdentifier("commandPalette.footer")
        addSubview(footer)
        for label in [hintLabel, countLabel] {
            label.font = Self.hintFont
            footer.addSubview(label)
        }
        countLabel.alignment = .right
        helpLabel.font = Self.helpFont
        helpLabel.lineBreakMode = .byTruncatingTail
        helpLabel.setAccessibilityIdentifier("commandPalette.help")
        footer.addSubview(helpLabel)
        countLabel.setAccessibilityIdentifier("commandPalette.count")
        applyTheme(theme)
        showRows()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    var field: GoToField { shell.field }

    /// The row selected, if any is shown.
    var selectedRow: CommandPaletteRow? {
        rows.indices.contains(selectedIndex) ? rows[selectedIndex] : nil
    }

    // MARK: Typing

    func controlTextDidChange(_ obj: Notification) {
        textChanged(field.stringValue)
    }

    /// What is typed changed: the rows follow, the best one selected.
    func textChanged(_ value: String) {
        if field.stringValue != value { field.stringValue = value }
        showRows()
    }

    @objc private func clearPressed(_ sender: Any?) {
        textChanged("")
        window?.makeFirstResponder(field)
    }

    // MARK: Keys

    override var initialResponder: NSView? { field }

    override var keepsPaneFocus: Bool { true }

    override func handleKey(_ event: NSEvent) -> Bool {
        if KeyCode.isCancel(event) || isOwnKey(event) {
            onClose()
            return true
        }
        // The keys are the list's while the field has the keyboard and no input method is composing in it: Return on
        // the clear button presses that button, and Return or an arrow in a composition is the input method's.
        guard shell.holdsKeyboard, (window?.firstResponder as? NSTextView)?.hasMarkedText() != true else {
            return false
        }
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        switch (event.keyCode, modifiers) {
        case (KeyCode.down, []): moveSelection(1)
        case (KeyCode.up, []): moveSelection(-1)
        case (Self.pageDown, []): moveSelection(visibleRowCount)
        case (Self.pageUp, []): moveSelection(-visibleRowCount)
        case (Self.letterN, [.control]): moveSelection(1)
        case (Self.letterP, [.control]): moveSelection(-1)
        case (KeyCode.returnKey, []), (KeyCode.keypadEnter, []): runSelected()
        default: return false
        }
        return true
    }

    private static let pageUp: UInt16 = 116
    private static let pageDown: UInt16 = 121
    private static let letterN: UInt16 = 45
    private static let letterP: UInt16 = 35

    private func isOwnKey(_ event: NSEvent) -> Bool {
        guard let pressed = Shortcuts.fromKeyboardEvent(ContentKeyboard.shortcutEvent(event)) else { return false }
        return ownKeys.contains(pressed)
    }

    private var visibleRowCount: Int {
        max(1, Int(scroll.contentSize.height / rowHeight))
    }

    func moveSelection(_ step: Int) {
        let count = rows.count
        guard count > 0 else { return }
        selectedIndex = min(count - 1, max(0, selectedIndex + step))
        keyboardChose = true
        pointerRest = nil
        markSelection()
        scrollSelectionIntoView()
    }

    /// Runs the row selected; one that can't run now beeps.
    func runSelected() {
        guard let row = selectedRow else {
            NSSound.beep()
            return
        }
        run(row.entry)
    }

    private func run(_ entry: CommandPaletteEntry) {
        guard entry.enabled else {
            NSSound.beep()
            return
        }
        onRun(entry)
    }

    // MARK: Mouse

    func rowClicked(_ index: Int) {
        guard rows.indices.contains(index) else { return }
        selectedIndex = index
        markSelection()
        run(rows[index].entry)
    }

    /// The pointer moved over row `index`, at `point` in the window: the row is selected, unless the keyboard chose
    /// the row selected and the pointer has only stirred since.
    func pointerMoved(over index: Int, at point: NSPoint) {
        if keyboardChose {
            guard let rest = pointerRest else {
                pointerRest = point
                return
            }
            guard hypot(point.x - rest.x, point.y - rest.y) >= Self.pointerSlack else { return }
            keyboardChose = false
            pointerRest = nil
        }
        guard index != selectedIndex else { return }
        selectedIndex = index
        markSelection()
    }

    // MARK: Showing

    override func applyTheme(_ theme: Theme) {
        super.applyTheme(theme)
        shell.applyTheme(theme)
        footer.applyTheme(theme)
        let secondary = NSColor(theme.palette.textSecondary)
        for label in [hintLabel, countLabel, emptyLabel] + headingViews + spareHeadings { label.textColor = secondary }
        helpLabel.textColor = NSColor(theme.palette.textPrimary)
        for row in rowViews + spareRows { row.applyTheme(theme) }
    }

    /// The sections for what is typed, drawn again.
    private func showRows() {
        sections = CommandPalette.sections(entries, query: field.stringValue, recent: recent, titles: Self.titles)
        rows = []
        rowTops = []
        headings = []
        let headingHeight = CGFloat(DialogLayout.CommandPalette.headingHeight)
        var y: CGFloat = 0
        for section in sections {
            if let title = section.title {
                headings.append((title, y))
                y += headingHeight
            }
            for row in section.rows {
                rows.append(row)
                rowTops.append(y)
                y += rowHeight
            }
        }
        // The first row that can run: Return does something.
        selectedIndex = rows.firstIndex { $0.entry.enabled } ?? 0
        keyboardChose = true
        pointerRest = nil
        let typed = !field.stringValue.trimmingCharacters(in: .whitespaces).isEmpty
        shell.clearButton.isHidden = field.stringValue.isEmpty
        emptyLabel.stringValue = "No command matches \u{201C}\(field.stringValue)\u{201D}."
        emptyLabel.isHidden = !rows.isEmpty
        scroll.isHidden = rows.isEmpty
        let count = rows.count
        countLabel.stringValue =
            typed
            ? "\(FormatLocale.count(count)) \(count == 1 ? "command" : "commands")"
            : "\(FormatLocale.count(entries.count)) commands"
        // Every row view is given the row now in its place.
        for view in rowViews { view.index = -1 }
        // From the top, before the rows are given their views: filling them where the list was scrolled would be done
        // twice.
        listContent.frame.size.height = listHeight
        listContent.scroll(.zero)
        showRowsInView()
        markSelection()
        shell.needsLayout = true
        needsLayout = true
        superview?.needsLayout = true
    }

    @objc private func listScrolled(_ notification: Notification) {
        showRowsInView()
    }

    /// How far past the top and the bottom of the list's view rows are given a view, so a scroll shows them drawn.
    private var overscan: CGFloat { rowHeight * 6 }

    /// Gives a view to each row and heading in view, or about to be, taking them from rows gone out of view, and
    /// puts them in place.
    private func showRowsInView() {
        let visible = listContent.visibleRect
        // Before the box is first laid out, the first page.
        let top = visible.isEmpty ? 0 : visible.minY
        let height = visible.isEmpty ? CGFloat(DialogLayout.CommandPalette.visibleRows) * rowHeight : visible.height
        let from = top - overscan
        let to = top + height + overscan
        let width = listContent.bounds.width
        // The rows that start before the bottom and end after the top.
        let first = firstRow(endingAfter: from)
        var shown: [Int] = []
        var index = first
        while index < rows.count, rowTops[index] < to {
            shown.append(index)
            index += 1
        }
        var kept: [Int: CommandPaletteRowView] = [:]
        for view in rowViews {
            if view.index >= 0, shown.contains(view.index), kept[view.index] == nil {
                kept[view.index] = view
            } else {
                view.isHidden = true
                spareRows.append(view)
            }
        }
        rowViews = shown.map { index in
            let view: CommandPaletteRowView
            if let known = kept[index] {
                view = known
            } else if let spare = spareRows.popLast() {
                view = spare
                view.show(index: index, row: rows[index])
                view.isHidden = false
            } else {
                view = CommandPaletteRowView(index: index, row: rows[index], theme: theme)
                view.box = self
                listContent.addSubview(view)
            }
            view.isSelected = index == selectedIndex
            view.frame = NSRect(x: 0, y: rowTops[index], width: width, height: rowHeight)
            return view
        }
        // The headings over the rows in view.
        let headingHeight = CGFloat(DialogLayout.CommandPalette.headingHeight)
        spareHeadings += headingViews
        headingViews = []
        let goTo = DialogLayout.GoTo.self
        let inset = GoToRowView.cellInset
        let padding = CGFloat(goTo.rowPaddingHorizontal)
        let textHeight = GoToRowView.lineHeight(Self.headingFont)
        for heading in headings where heading.top + headingHeight > from && heading.top < to {
            let label: PlainLabel
            if let spare = spareHeadings.popLast() {
                label = spare
            } else {
                label = PlainLabel(labelWithString: "")
                label.font = Self.headingFont
                label.textColor = NSColor(theme.palette.textSecondary)
                label.setAccessibilityIdentifier("commandPalette.heading")
                listContent.addSubview(label)
            }
            label.stringValue = heading.title
            label.isHidden = false
            label.frame = NSRect(
                x: padding - inset, y: heading.top + headingHeight - textHeight - 4,
                width: max(0, width - 2 * padding) + 2 * inset, height: textHeight)
            headingViews.append(label)
        }
        for label in spareHeadings { label.isHidden = true }
    }

    /// The first row whose bottom is below `y`.
    private func firstRow(endingAfter y: CGFloat) -> Int {
        var low = 0
        var high = rows.count
        while low < high {
            let middle = (low + high) / 2
            if rowTops[middle] + rowHeight <= y { low = middle + 1 } else { high = middle }
        }
        return low
    }

    private func markSelection() {
        for view in rowViews { view.isSelected = view.index == selectedIndex }
        let entry = selectedRow?.entry
        helpLabel.stringValue = entry.map { $0.help.isEmpty ? $0.title : $0.help } ?? ""
    }

    private func scrollSelectionIntoView() {
        guard rowTops.indices.contains(selectedIndex) else { return }
        var rect = NSRect(x: 0, y: rowTops[selectedIndex], width: listContent.bounds.width, height: rowHeight)
        // The first row of a section brings its heading along.
        let headingHeight = CGFloat(DialogLayout.CommandPalette.headingHeight)
        if headings.contains(where: { abs($0.top + headingHeight - rect.minY) < 1 }) {
            rect.origin.y -= headingHeight
            rect.size.height += headingHeight
        }
        listContent.scrollToVisible(rect)
    }

    // MARK: Layout

    private var rowHeight: CGFloat { CGFloat(DesignTokens.controlHeights.large) }

    /// The list's height with every row and heading.
    private var listHeight: CGFloat {
        CGFloat(rows.count) * rowHeight + CGFloat(headings.count) * CGFloat(DialogLayout.CommandPalette.headingHeight)
    }

    private var footerHeight: CGFloat {
        let layout = DialogLayout.CommandPalette.self
        return CGFloat(DialogLayout.GoTo.footerBorder + layout.footerTop + layout.helpBottom + layout.footerBottom)
            + GoToRowView.lineHeight(Self.helpFont) + GoToRowView.lineHeight(Self.hintFont)
    }

    /// The field, the room around the list, and the foot.
    private var fixedHeight: CGFloat {
        let goTo = DialogLayout.GoTo.self
        return CGFloat(goTo.paddingTop) + CGFloat(DesignTokens.controlHeights.large)
            + CGFloat(goTo.sectionTop + goTo.sectionBottom) + footerHeight
    }

    private func emptyHeight(width: CGFloat) -> CGFloat {
        let inner = width - 2 * CGFloat(DialogLayout.GoTo.sectionHorizontal + DialogLayout.GoTo.emptyHorizontal)
        return ceil(emptyLabel.sizeThatFits(NSSize(width: max(1, inner), height: .greatestFiniteMagnitude)).height)
    }

    override func panelSize(in size: NSSize) -> NSSize {
        let goTo = DialogLayout.GoTo.self
        let layout = DialogLayout.CommandPalette.self
        let width = min(CGFloat(layout.width), max(0, size.width - CGFloat(goTo.viewportInset)))
        let maxHeight = max(0, size.height - CGFloat(goTo.heightInset))
        let list: CGFloat =
            rows.isEmpty
            ? CGFloat(layout.emptyTop + layout.emptyBottom) + emptyHeight(width: width)
            : min(listHeight, CGFloat(layout.visibleRows) * rowHeight)
        return NSSize(width: width, height: min(fixedHeight + list, maxHeight))
    }

    override func layout() {
        super.layout()
        let goTo = DialogLayout.GoTo.self
        let layout = DialogLayout.CommandPalette.self
        let width = bounds.width
        var y = CGFloat(goTo.paddingTop)
        let section = CGFloat(goTo.inputSectionHorizontal)
        let fieldHeight = CGFloat(DesignTokens.controlHeights.large)
        shell.frame = NSRect(x: section, y: y, width: max(0, width - 2 * section), height: fieldHeight)
        y += fieldHeight + CGFloat(goTo.sectionTop)
        footer.frame = NSRect(x: 0, y: bounds.height - footerHeight, width: width, height: footerHeight)
        let inset = GoToRowView.cellInset
        let helpY = CGFloat(goTo.footerBorder + layout.footerTop)
        let helpHeight = GoToRowView.lineHeight(Self.helpFont)
        let textWidth = max(0, width - 2 * CGFloat(layout.footerHorizontal))
        helpLabel.frame = NSRect(
            x: CGFloat(layout.footerHorizontal) - inset, y: helpY, width: textWidth + 2 * inset, height: helpHeight)
        let lineY = helpY + helpHeight + CGFloat(layout.helpBottom)
        let textHeight = GoToRowView.lineHeight(Self.hintFont)
        hintLabel.frame = NSRect(
            x: CGFloat(layout.footerHorizontal) - inset, y: lineY, width: textWidth * 0.7 + 2 * inset,
            height: textHeight)
        countLabel.frame = NSRect(
            x: CGFloat(layout.footerHorizontal) + textWidth * 0.7 - inset, y: lineY, width: textWidth * 0.3 + 2 * inset,
            height: textHeight)
        let sectionX = CGFloat(goTo.sectionHorizontal)
        let listBottom = bounds.height - footerHeight - CGFloat(goTo.sectionBottom)
        if rows.isEmpty {
            let emptyInset = sectionX + CGFloat(goTo.emptyHorizontal)
            emptyLabel.frame = NSRect(
                x: emptyInset, y: y + CGFloat(layout.emptyTop), width: max(0, width - 2 * emptyInset),
                height: emptyHeight(width: width))
            return
        }
        scroll.frame = NSRect(x: sectionX, y: y, width: max(0, width - 2 * sectionX), height: max(0, listBottom - y))
        listContent.frame = NSRect(x: 0, y: 0, width: scroll.contentSize.width, height: listHeight)
        showRowsInView()
    }
}

/// The palette's list, top down.
@MainActor
final class PaletteListView: NSView {
    override var isFlipped: Bool { true }
}

/// One command of the palette: its symbol, its name with the letters typed in bold, where it is in the menus, a check
/// for what is on, and its keys as a menu shows them. The selected one is filled with the accent, as a menu row; one
/// that can't run now is dimmed.
@MainActor
final class CommandPaletteRowView: NSView, ThemeApplying {
    /// The row it shows, which changes as the list scrolls or what is typed changes; -1 while it waits for one.
    var index: Int
    private(set) var row: CommandPaletteRow
    let iconView = NSImageView()
    let titleLabel = NSTextField(labelWithString: "")
    let placeLabel = PlainLabel(labelWithString: "")
    let checkLabel = PlainLabel(labelWithString: "")
    let keysLabel = PlainLabel(labelWithString: "")
    weak var box: CommandPaletteBox?
    var isSelected = false { didSet { if isSelected != oldValue { applyColors() } } }
    private var theme: Theme
    private var trackingArea: NSTrackingArea?
    private static let titleFont = ThemeFonts.sans(DesignTokens.typeScale.body)
    private static let matchFont = ThemeFonts.sans(DesignTokens.typeScale.body, .bold)
    private static let detailFont = ThemeFonts.sans(DesignTokens.typeScale.callout)

    init(index: Int, row: CommandPaletteRow, theme: Theme) {
        self.index = index
        self.row = row
        self.theme = theme
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityIdentifier("commandPalette.row")
        for label in [titleLabel, placeLabel, checkLabel, keysLabel] {
            label.isBordered = false
            label.drawsBackground = false
            label.usesSingleLineMode = true
            label.cell?.wraps = false
            label.cell?.isScrollable = false
            addSubview(label)
        }
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setAccessibilityIdentifier("commandPalette.row.title")
        placeLabel.font = Self.detailFont
        placeLabel.lineBreakMode = .byTruncatingTail
        placeLabel.setAccessibilityIdentifier("commandPalette.row.place")
        checkLabel.font = Self.detailFont
        checkLabel.alignment = .center
        checkLabel.setAccessibilityIdentifier("commandPalette.row.check")
        keysLabel.font = Self.detailFont
        keysLabel.alignment = .right
        keysLabel.setAccessibilityIdentifier("commandPalette.row.keys")
        iconView.imageScaling = .scaleProportionallyDown
        addSubview(iconView)
        show(index: index, row: row)
    }

    /// Shows `row`, the list's row `index`.
    func show(index: Int, row: CommandPaletteRow) {
        self.index = index
        self.row = row
        let entry = row.entry
        setAccessibilityLabel(entry.title)
        setAccessibilityEnabled(entry.enabled)
        placeLabel.stringValue = entry.place.map { $0.replacingOccurrences(of: " > ", with: " \u{203A} ") } ?? ""
        checkLabel.stringValue = entry.checked ? "\u{2713}" : ""
        keysLabel.stringValue = entry.keys.map { $0 == "esc" ? "Esc" : $0 }.joined()
        iconView.image = entry.icon.map { Self.symbol($0.symbolName) }
        applyColors()
        needsLayout = true
    }

    /// The commands' symbols, made once each.
    private static var symbols: [String: NSImage] = [:]

    private static func symbol(_ name: String) -> NSImage {
        if let known = symbols[name] { return known }
        let image = SymbolGlyph.image(name, pointSize: DesignTokens.typeScale.body)
        symbols[name] = image
        return image
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    func applyTheme(_ theme: Theme) {
        self.theme = theme
        applyColors()
    }

    private func applyColors() {
        let palette = theme.palette
        let enabled = row.entry.enabled
        let onAccent = isSelected && enabled
        // A dimmed row that is selected is read against its fill: a step darker than the dimmed rows around it.
        let dimmed: RGBA = isSelected ? palette.textSecondary : palette.textTertiary
        let text: RGBA = onAccent ? theme.accent.onSolid : enabled ? palette.textPrimary : dimmed
        let detail: RGBA =
            onAccent
            ? theme.accent.onSolid.withAlpha(DialogLayout.GoTo.selectedPathAlpha)
            : enabled ? palette.textSecondary : dimmed
        let title = row.entry.title
        let name = NSMutableAttributedString(
            string: title, attributes: [.font: Self.titleFont, .foregroundColor: NSColor(text)])
        let length = (title as NSString).length
        for mark in row.marks where mark.start < length {
            name.addAttribute(
                .font, value: Self.matchFont,
                range: NSRange(location: mark.start, length: min(mark.end, length) - mark.start))
        }
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        name.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: length))
        titleLabel.attributedStringValue = name
        for label in [placeLabel, keysLabel] { label.textColor = NSColor(detail) }
        checkLabel.textColor = NSColor(
            onAccent ? theme.accent.onSolid : enabled ? theme.accent.solid : dimmed)
        iconView.contentTintColor = NSColor(detail)
        needsDisplay = true
    }

    override func layout() {
        super.layout()
        let goTo = DialogLayout.GoTo.self
        let layout = DialogLayout.CommandPalette.self
        let padding = CGFloat(goTo.rowPaddingHorizontal)
        let gap = CGFloat(layout.rowGap)
        let iconSize = CGFloat(layout.rowIconSize)
        let inset = GoToRowView.cellInset
        let inner = max(0, bounds.width - 2 * padding)
        func centered(_ height: CGFloat) -> CGFloat { ((bounds.height - height) / 2).rounded() }
        iconView.frame = NSRect(x: padding, y: centered(iconSize), width: iconSize, height: iconSize)
        // The keys at the right, the check before them, the title and its place in what is left.
        let detailHeight = GoToRowView.lineHeight(Self.detailFont)
        let keysWidth = keysLabel.stringValue.isEmpty ? 0 : ceil(keysLabel.attributedStringValue.size().width)
        let right = padding + inner
        keysLabel.frame = NSRect(
            x: right - keysWidth - inset, y: centered(detailHeight), width: keysWidth + 2 * inset,
            height: detailHeight)
        let checkWidth = CGFloat(layout.checkWidth)
        let checkX = right - keysWidth - (keysWidth > 0 ? gap : 0) - checkWidth
        checkLabel.frame = NSRect(
            x: checkX - inset, y: centered(detailHeight), width: checkWidth + 2 * inset, height: detailHeight)
        let titleX = padding + iconSize + gap
        let room = max(0, checkX - gap - titleX)
        let natural = ceil(titleLabel.attributedStringValue.size().width)
        let titleWidth = min(natural, (inner * CGFloat(layout.titleMaxFraction)).rounded(.down), room)
        let titleHeight = GoToRowView.lineHeight(Self.titleFont)
        titleLabel.frame = NSRect(
            x: titleX - inset, y: centered(titleHeight), width: titleWidth + 2 * inset, height: titleHeight)
        let placeX = titleX + titleWidth + gap
        placeLabel.frame = NSRect(
            x: placeX - inset, y: centered(detailHeight), width: max(0, checkX - gap - placeX) + 2 * inset,
            height: detailHeight)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard isSelected else { return }
        let radius = CGFloat(DesignTokens.radii.control)
        // A dimmed row's fill is faint, so its dimmed text still reads on it.
        let fill =
            row.entry.enabled
            ? theme.accent.solidButton : theme.palette.textTertiary.withAlpha(Self.dimmedFillAlpha)
        NSColor(fill).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
    }

    static let dimmedFillAlpha = 0.12

    // MARK: Mouse

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: bounds, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        box?.pointerMoved(over: index, at: event.locationInWindow)
    }

    // The field keeps the keyboard while the list is used with the mouse.
    override func mouseDown(with event: NSEvent) {}

    override func mouseUp(with event: NSEvent) {
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        box?.rowClicked(index)
    }
}
