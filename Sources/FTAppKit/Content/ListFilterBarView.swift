import AppKit
import FTFileSystem
import FTFoundation

/// What the filter bar shows: the name typed now and how it matches, how much of the list is left, and the pane's
/// filters (the names added and the values chosen in the menus).
struct FilterBarState {
    var query = ""
    var mode = NameMatchMode.fuzzy
    var shown = 0
    var total = 0
    var filters = PaneFilters()
    /// The command Space runs while a name is typed, when ⇧Space types the spaces: the bar says so.
    var spaceCommand: String?
    /// The title of a value chosen, for a menu's button.
    var title: (String) -> String? = { _ in nil }
    /// The menus the items here offer: Rating only where there are pictures. A menu with something chosen shows all
    /// the same, so it can be taken off.
    var offered: Set<FilterGroup> = Set(FilterGroup.allCases)
    /// The name typed shows as an item, nothing typed into it (the Viewer view, whose letters are its own tools): no
    /// Fuzzy and Contains, no word on typing a space, and an ✕ that takes it off, as Esc does in a list.
    var typedIsReadOnly = false
}

/// The pane's filter bar, across the top of the list. From the left: the name typed (it has no caret, as typing goes on
/// in the list), its count, how it matches and Add to Filters while a name is typed. From the right: the bar's close
/// button, Clear, then a button each for the names added and for Tags, Kind, Date and Extension. Every button that
/// opens something looks the same: a symbol, a title, no arrow. A menu's popover stays open while values are chosen,
/// and the bar keeps its buttons where they are until it closes.
///
/// It is one line. Where the pane is narrow it gives way a step at a time: the titles of the menus with nothing chosen,
/// the count of items, values as counts, then the menus one at a time from the right end into a » menu, as the
/// toolbar's items go, and how a name matches last. Clear and the close button always stay. It is opaque and tinted
/// with the accent, red while the name typed matches nothing, and the list starts under it.
final class ListFilterBarView: NSView, TextStyleSource {
    private let backdrop = ContentBackdrop()
    /// The accent's wash over the backdrop, red while nothing matches.
    private let tint = NSView()
    private let symbol = NSImageView()
    private let value = ListLabel()
    private let count = ListLabel()
    /// "⇧Space types a space", while Space runs a command of its own.
    private let spaceHint = ListLabel()
    /// How a name typed matches, Fuzzy or Contains: a menu of the two.
    let modes = ListFilterBarView.button("listFilter.mode")
    /// Add to Filters: the name typed becomes one of the bar's filters.
    let add = NSButton()
    /// Takes the name typed off, where it shows as an item (`FilterBarState.typedIsReadOnly`).
    let clearName = NSButton()
    /// The names added: one by its text, several by their count; a menu of each.
    let names = ListFilterBarView.button("listFilter.names")
    /// A button each for Tags, Kind, Date and Extension, opening its popover.
    private(set) var groupButtons: [FilterGroup: NSButton] = [:]
    /// The menus with no room in the bar.
    let overflow = ListFilterBarView.button("listFilter.overflow")
    /// Clear: every name and value off the bar. A link, never an icon; dimmed with nothing to clear.
    let clear = LinkButton(title: "Clear", fontSize: DesignTokens.typeScale.body)
    /// Hides the bar, as Hide Filters does.
    let close = NSButton()
    private var theme = AppearanceModel.shared.theme
    /// What the bar was last given.
    private var state = FilterBarState()
    /// What the buttons say and where they are: `state`, except while a popover is open, when they stay as they were
    /// so the popover doesn't move under the pointer. Brought up to date as it closes.
    private var shownState = FilterBarState()
    /// The popover open now, if any.
    private(set) var choices: FilterChoicesPopover?
    /// The names and menus with no room in the bar, in their order: in the » menu.
    private(set) var overflowed: [OverflowItem] = []
    /// The name typed matches nothing in a list that has items.
    private(set) var nothingMatches = false
    /// Whether the bar is on screen.
    private(set) var isShowingFilter = false
    private var wantsSpaceHint = false

    enum OverflowItem: Equatable {
        case names
        case group(FilterGroup)
    }

    /// Told of a press anywhere on the bar, its controls too: the list under it takes the keyboard, and with it its
    /// pane becomes the active one, as a press on the pane's other bars does.
    var onFocusList: () -> Void = {}
    var onChooseMode: (NameMatchMode) -> Void = { _ in }
    var onAddName: () -> Void = {}
    var onClearName: () -> Void = {}
    var onClear: () -> Void = {}
    var onHide: () -> Void = {}
    var onToggleValue: (FilterGroup, String) -> Void = { _, _ in }
    var onClearGroup: (FilterGroup) -> Void = { _ in }
    /// A name filter changed, or was removed (nil).
    var onSetName: (Int, NameFilter?) -> Void = { _, _ in }
    /// Remove All Names: every name filter goes, nothing else.
    var onRemoveAllNames: () -> Void = {}
    /// The rows of a menu, counted for the folder on screen.
    var menuRows: (FilterGroup) -> [FilterMenuRow] = { _ in [] }
    /// A menu's popover is opening (the Tags menu has the folder's tags read, if they weren't).
    var onOpenGroup: (FilterGroup) -> Void = { _ in }
    /// The tag keys' keys by tag (`FinderTag.key`), which Tags shows on its rows.
    var tagKeyLabels: () -> [String: String] = { [:] }
    /// Hide Filters' key as Settings → Shortcuts has it, for the ✕'s tooltip; nil with none.
    var hideKey: String? {
        didSet { close.toolTip = hideKey.map { "Hide Filters (\($0))" } ?? "Hide Filters" }
    }

    var styleTextField: NSTextField? { value }

    override var isFlipped: Bool { true }

    /// The bar's height, its bottom edge included.
    static var height: Double { SelectionLayout.FilterBar.height }

    static let placeholder = "Filter names"
    static let symbolPoints: CGFloat = 13

    /// Each group's symbol, which is all its button shows when there is no room for its title.
    static let groupSymbols: [FilterGroup: String] = [
        .tags: "tag", .category: "square.grid.2x2", .date: "calendar", .fileExtension: "doc.plaintext",
        .rating: "star",
    ]
    /// A group's title on its button, as short as it reads.
    static func shortTitle(_ group: FilterGroup) -> String { group == .fileExtension ? "Ext" : group.title }

    /// A button of the bar: the pane bars' 24 pt control, a symbol and a title, no arrow.
    static func button(_ id: String) -> NSButton {
        let button = NSButton()
        button.bezelStyle = .accessoryBarAction
        button.setButtonType(.pushOnPushOff)
        button.refusesFirstResponder = true
        button.imagePosition = .imageLeading
        button.setAccessibilityIdentifier(id)
        return button
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        isHidden = true
        addSubview(backdrop)
        tint.wantsLayer = true
        addSubview(tint)
        symbol.image = Self.symbol("magnifyingglass", "Filter names")
        symbol.imageScaling = .scaleProportionallyDown
        value.font = ThemeFonts.sans(DesignTokens.typeScale.body, .semibold)
        value.lineBreakMode = .byTruncatingTail
        value.setAccessibilityIdentifier("listFilter.value")
        count.font = NSFont.monospacedDigitSystemFont(ofSize: CGFloat(DesignTokens.typeScale.callout), weight: .regular)
        count.setAccessibilityIdentifier("listFilter.count")
        spaceHint.font = ThemeFonts.sans(DesignTokens.typeScale.small)
        spaceHint.stringValue = Self.spaceHintText
        spaceHint.setAccessibilityIdentifier("listFilter.spaceHint")
        spaceHint.isHidden = true
        modes.toolTip = "How a name typed matches"
        modes.setAccessibilityLabel("Match names by")
        modes.target = self
        modes.action = #selector(openedModes(_:))
        iconButton(add, "plus.circle", "Add to Filters: keep this name as a filter in every folder", "listFilter.add")
        add.action = #selector(addedName(_:))
        iconButton(clearName, "xmark.circle.fill", "Clear the name typed", "listFilter.clearName")
        clearName.action = #selector(clearedName(_:))
        iconButton(close, "xmark", "Hide Filters", "listFilter.close")
        close.action = #selector(hid(_:))
        clear.toolTip = "Clear Filters: take every name and value off the bar"
        clear.setAccessibilityIdentifier("listFilter.clear")
        clear.target = self
        clear.action = #selector(cleared(_:))
        overflow.image = Self.symbol("chevron.right.2", "More filters")
        overflow.imagePosition = .imageOnly
        overflow.setButtonType(.momentaryPushIn)
        overflow.toolTip = "More filters"
        overflow.target = self
        overflow.action = #selector(openedOverflow(_:))
        names.image = Self.symbol("character.textbox", "Names")
        names.target = self
        names.action = #selector(openedNames(_:))
        for group in FilterGroup.allCases {
            let button = Self.button("listFilter." + group.rawValue)
            button.image = Self.symbol(Self.groupSymbols[group] ?? "circle", group.title)
            button.target = self
            button.action = #selector(openedGroup(_:))
            groupButtons[group] = button
        }
        for view in [symbol, value, count, spaceHint, modes, clearName, add, names] as [NSView] { addSubview(view) }
        for group in FilterGroup.allCases { if let button = groupButtons[group] { addSubview(button) } }
        for view in [overflow, clear, close] as [NSView] { addSubview(view) }
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityIdentifier("listFilter")
        setAccessibilityLabel("Filters")
        applyColors()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func iconButton(_ button: NSButton, _ name: String, _ tip: String, _ id: String) {
        button.image = Self.symbol(name, tip)
        button.imagePosition = .imageOnly
        button.isBordered = false
        button.title = ""
        button.refusesFirstResponder = true
        button.toolTip = tip
        button.setAccessibilityIdentifier(id)
        button.target = self
    }

    static func symbol(_ name: String, _ label: String) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: label)?
            .withSymbolConfiguration(.init(pointSize: symbolPoints, weight: .regular))
    }

    static let spaceHintText = ShortcutLabels.format("Shift+Space") + " types a space"

    /// Whether the bar says how a space is typed.
    var showsSpaceHint: Bool { !spaceHint.isHidden }

    // MARK: Showing

    /// Shows the bar with `state`, or takes it away (`shown` false).
    func show(_ shown: Bool, state: FilterBarState, theme: Theme) {
        self.theme = theme
        self.state = state
        guard shown else {
            isShowingFilter = false
            nothingMatches = false
            isHidden = true
            choices?.close()
            shownState = state
            return
        }
        isShowingFilter = true
        isHidden = false
        let typed = !state.query.isEmpty
        nothingMatches = typed && state.shown == 0 && state.total > 0
        clear.isEnabled = typed || state.filters.hasChoices
        applyColors()
        needsDisplay = true
        // While a popover is open only what doesn't move the buttons follows: which are highlighted, Clear, and the
        // popover's own rows, counted again.
        if let choices, choices.isShown {
            highlight()
            choices.refresh(keeping: choices.view.highlighted?.value.id)
            return
        }
        catchUp()
    }

    /// The buttons say what `state` holds, and the bar is laid out again.
    private func catchUp() {
        shownState = state
        let typed = !state.query.isEmpty
        value.stringValue = typed ? state.query : Self.placeholder
        count.stringValue = typed ? "\(FormatLocale.count(state.shown)) of \(FormatLocale.count(state.total))" : ""
        modes.title = state.mode.label
        add.isHidden = !typed
        clearName.isHidden = !typed || !state.typedIsReadOnly
        wantsSpaceHint = typed && !state.typedIsReadOnly && state.spaceCommand != nil
        spaceHint.toolTip = state.spaceCommand.map { "Space: \($0). \(Self.spaceHintText) into the filter." }
        applyColors()
        needsLayout = true
    }

    /// A menu's button is highlighted while something is chosen in it or its popover is open.
    private func highlight() {
        for group in FilterGroup.allCases {
            groupButtons[group]?.state =
                !state.filters.chosenIDs(group).isEmpty || choices?.group == group ? .on : .off
        }
        names.state = .off
        modes.state = .off
        overflow.state = .off
    }

    // MARK: Titles

    /// How much the bar says, from the most to the least: the steps it gives way by where the pane is narrow.
    struct Stage: Equatable {
        /// The menus with nothing chosen show their titles.
        var titles = true
        /// The count of items the name typed leaves.
        var count = true
        /// A value chosen shows by its title; otherwise only how many are chosen.
        var values = true
        /// How many names and menus have left the bar, from its right end, for the » menu.
        var overflowed = 0
        /// How a name matches, while a name is typed.
        var modes = true
    }

    private(set) var stage = Stage()

    /// What a button shows: its title and its picture (a symbol, or a tag's dots), by a key the pictures are kept by.
    struct Look: Hashable {
        var title: String
        var image: String
    }

    /// What the names' button and each menu's button show at `stage`: a group's symbol, its title while there is room,
    /// one value by its title (a tag with its dot), several by their count.
    private func look(_ item: OverflowItem, _ stage: Stage) -> Look {
        let filters = shownState.filters
        switch item {
        case .names:
            let names = filters.names
            if names.count == 1, stage.values {
                return Look(
                    title: (names[0].excludes ? "≠ " : "") + "“\(names[0].text)”", image: "symbol:character.textbox")
            }
            return Look(
                title: stage.values ? "Names · \(names.count)" : "\(names.count)", image: "symbol:character.textbox")
        case .group(let group):
            let ids = filters.chosenIDs(group)
            let symbol = "symbol:" + (Self.groupSymbols[group] ?? "circle")
            let dots =
                group == .tags && stage.values && ids.count == 1 ? shownState.title(ids[0]).map { "dots:" + $0 } : nil
            switch (ids.count, stage.values) {
            case (0, _): return Look(title: stage.titles ? Self.shortTitle(group) : "", image: symbol)
            case (1, true):
                return Look(title: shownState.title(ids[0]) ?? PaneFilters.fallbackTitle(ids[0]), image: dots ?? symbol)
            case (_, true): return Look(title: "\(Self.shortTitle(group)) · \(ids.count)", image: symbol)
            default: return Look(title: "\(ids.count)", image: symbol)
            }
        }
    }

    /// The pictures the buttons show, made once.
    private static var images: [String: NSImage] = [:]

    static func image(_ key: String) -> NSImage? {
        if let made = images[key] { return made }
        let made: NSImage?
        if key.hasPrefix("dots:") {
            made = dots([String(key.dropFirst(5))])
        } else {
            let name = String(key.dropFirst(7))
            made = symbol(name, name)
        }
        images[key] = made
        return made
    }

    /// A button no window holds, which measures the bar's buttons' widths, and the widths it measured: laying the bar
    /// out tries several steps, and measuring the real buttons would change them and lay the bar out again.
    private static let sizer = ListFilterBarView.button("listFilter.sizer")
    private static var widths: [Look: CGFloat] = [:]

    static func width(_ look: Look) -> CGFloat {
        if let measured = widths[look] { return measured }
        sizer.title = look.title
        sizer.image = image(look.image)
        sizer.imagePosition = look.title.isEmpty ? .imageOnly : .imageLeading
        let measured = ceil(sizer.fittingSize.width)
        if widths.count > 500 { widths.removeAll() }
        widths[look] = measured
        return measured
    }

    /// The looks applied, so a button is changed only when what it shows changes.
    private var applied: [ObjectIdentifier: Look] = [:]

    private func apply(_ look: Look, to button: NSButton) {
        let id = ObjectIdentifier(button)
        guard applied[id] != look else { return }
        applied[id] = look
        button.title = look.title
        button.image = Self.image(look.image)
        button.imagePosition = look.title.isEmpty ? .imageOnly : .imageLeading
    }

    /// The buttons show what `stage` lets them, with their tooltips and highlights.
    private func showTitles(_ stage: Stage) {
        let filters = shownState.filters
        apply(look(.names, stage), to: names)
        names.toolTip = filters.names.map(\.title).joined(separator: "\n")
        for group in FilterGroup.allCases {
            guard let button = groupButtons[group] else { continue }
            apply(look(.group(group), stage), to: button)
            button.toolTip = summary(group, in: filters)
        }
        highlight()
    }

    /// "Tags: Green, Red", or the group's title with nothing chosen.
    private func summary(_ group: FilterGroup, in filters: PaneFilters) -> String {
        let chosen = filters.chosenIDs(group).map { state.title($0) ?? PaneFilters.fallbackTitle($0) }
        return chosen.isEmpty ? group.title : "\(group.title): " + chosen.joined(separator: ", ")
    }

    private func applyColors() {
        let palette = theme.palette
        symbol.contentTintColor = NSColor(nothingMatches ? palette.dangerText : palette.textSecondary)
        value.textColor = NSColor(shownState.query.isEmpty ? palette.textSecondary : palette.textPrimary)
        count.textColor = NSColor(nothingMatches ? palette.dangerText : palette.textSecondary)
        spaceHint.textColor = NSColor(palette.textSecondary)
        add.contentTintColor = NSColor(theme.accent.solid)
        close.contentTintColor = NSColor(palette.textSecondary)
        clearName.contentTintColor = NSColor(palette.textSecondary)
        clear.applyTheme(theme)
        let wash =
            nothingMatches ? palette.danger.withAlpha(SelectionLayout.FilterBar.dangerWashAlpha) : theme.accent.softBg
        tint.layer?.backgroundColor = NSColor(wash).cgColor
    }

    /// The edge under the bar: the accent's, red while nothing matches.
    var edgeColor: RGBA { nothingMatches ? theme.palette.danger : theme.accent.border }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(edgeColor).setFill()
        let edge = CGFloat(SelectionLayout.FilterBar.edgeWidth)
        NSRect(x: 0, y: bounds.height - edge, width: bounds.width, height: edge).fill()
    }

    // MARK: Buttons

    @objc private func cleared(_ sender: Any?) {
        onFocusList()
        onClear()
    }

    @objc private func hid(_ sender: Any?) {
        onFocusList()
        onHide()
    }

    @objc private func addedName(_ sender: Any?) {
        onFocusList()
        onAddName()
    }

    @objc private func clearedName(_ sender: Any?) {
        onFocusList()
        onClearName()
    }

    @objc private func openedGroup(_ sender: NSButton) {
        guard let group = FilterGroup.allCases.first(where: { groupButtons[$0] === sender }) else { return }
        onFocusList()
        open(group, from: sender)
    }

    /// The popover of `group`, under `anchor` (its button, or » for a menu with no room in the bar); a second press on
    /// the same button closes it.
    func open(_ group: FilterGroup, from anchor: NSView) {
        let wasOpen = choices?.group == group && choices?.isShown == true
        choices?.close()
        guard !wasOpen else { return }
        let popover = FilterChoicesPopover(
            group: group, rows: { [weak self] in self?.menuRows(group) ?? [] },
            onToggle: { [weak self] id in self?.onToggleValue(group, id) },
            onClearGroup: { [weak self] in self?.onClearGroup(group) },
            keys: group == .tags ? tagKeyLabels() : [:])
        popover.onClose = { [weak self, weak popover] in
            guard let self, self.choices === popover else { return }
            self.choices = nil
            self.catchUp()
            self.highlight()
        }
        choices = popover
        highlight()
        onOpenGroup(group)
        popover.show(from: anchor)
    }

    /// A menu under `button`, as the toolbar's buttons show theirs.
    private func popUp(_ menu: NSMenu, under button: NSButton) {
        button.state = .off
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.isFlipped ? button.bounds.height + 4 : -4), in: button)
    }

    @objc private func openedModes(_ sender: NSButton) {
        onFocusList()
        popUp(modeMenu(), under: sender)
    }

    /// Fuzzy and Contains, the one in use checked.
    func modeMenu() -> NSMenu {
        Self.modeMenu(current: state.mode, target: self, action: #selector(choseMode(_:)))
    }

    /// Fuzzy and Contains, `current` checked, each item's represented object its mode's raw value: the list's bar's
    /// menu, and the folder tree's.
    static func modeMenu(current: NameMatchMode, target: AnyObject, action: Selector) -> NSMenu {
        let menu = NSMenu(title: "Match Names By")
        menu.autoenablesItems = false
        for mode in NameMatchMode.allCases {
            let item = NSMenuItem(title: mode.label, action: action, keyEquivalent: "")
            item.target = target
            item.representedObject = mode.rawValue
            item.state = mode == current ? .on : .off
            item.toolTip =
                mode == .fuzzy
                ? "Names with the letters you type in that order" : "Names with the letters you type side by side"
            menu.addItem(item)
        }
        return menu
    }

    /// Chooses `mode` as picking it in the mode's menu does.
    func chooseMode(_ mode: NameMatchMode) {
        guard mode != state.mode else { return }
        onChooseMode(mode)
    }

    @objc private func choseMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let mode = NameMatchMode(rawValue: raw),
            mode != state.mode
        else { return }
        onChooseMode(mode)
    }

    @objc private func openedNames(_ sender: NSButton) {
        onFocusList()
        popUp(namesMenu(), under: sender)
    }

    /// The names button's menu: each name added, then Remove All Names.
    func namesMenu() -> NSMenu {
        let menu = NSMenu(title: "Names")
        menu.autoenablesItems = false
        addNameItems(to: menu)
        return menu
    }

    @objc private func openedOverflow(_ sender: NSButton) {
        onFocusList()
        popUp(overflowMenu(), under: sender)
    }

    /// The names and menus with no room in the bar: a menu's item opens its popover under ».
    func overflowMenu() -> NSMenu {
        let menu = NSMenu(title: "More Filters")
        menu.autoenablesItems = false
        for item in overflowed {
            switch item {
            case .names:
                let entry = NSMenuItem(title: "Names", action: nil, keyEquivalent: "")
                entry.image = Self.symbol("character.textbox", "Names")
                let submenu = NSMenu(title: "Names")
                submenu.autoenablesItems = false
                addNameItems(to: submenu)
                entry.submenu = submenu
                menu.addItem(entry)
            case .group(let group):
                let entry = NSMenuItem(
                    title: summary(group, in: state.filters), action: #selector(choseOverflowGroup(_:)),
                    keyEquivalent: "")
                entry.target = self
                entry.representedObject = group.rawValue
                entry.image = Self.symbol(Self.groupSymbols[group] ?? "circle", group.title)
                entry.state = state.filters.chosenIDs(group).isEmpty ? .off : .on
                menu.addItem(entry)
            }
        }
        return menu
    }

    @objc private func choseOverflowGroup(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let group = FilterGroup(rawValue: raw) else { return }
        open(group, from: overflow)
    }

    /// Each name added, with Matches or Doesn't Match, how it matches, and Remove; then Remove All Names.
    private func addNameItems(to menu: NSMenu) {
        for (index, name) in state.filters.names.enumerated() {
            let item = NSMenuItem(title: name.title, action: nil, keyEquivalent: "")
            let submenu = NSMenu(title: name.title)
            submenu.autoenablesItems = false
            func choice(_ title: String, _ changed: NameFilter?, on: Bool = false) {
                let choice = NSMenuItem(title: title, action: #selector(changedName(_:)), keyEquivalent: "")
                choice.target = self
                choice.representedObject = NameChange(index: index, name: changed)
                choice.state = on ? .on : .off
                submenu.addItem(choice)
            }
            var matching = name
            matching.excludes = false
            choice("Matches", matching, on: !name.excludes)
            var excluding = name
            excluding.excludes = true
            choice("Doesn’t Match", excluding, on: name.excludes)
            submenu.addItem(.separator())
            for mode in NameMatchMode.allCases {
                var changed = name
                changed.mode = mode
                choice(mode.label, changed, on: name.mode == mode)
            }
            submenu.addItem(.separator())
            choice("Remove", nil)
            item.submenu = submenu
            menu.addItem(item)
        }
        guard !state.filters.names.isEmpty else { return }
        menu.addItem(.separator())
        let removeAll = NSMenuItem(title: "Remove All Names", action: #selector(removedAllNames(_:)), keyEquivalent: "")
        removeAll.target = self
        menu.addItem(removeAll)
    }

    @objc private func removedAllNames(_ sender: Any?) {
        onRemoveAllNames()
    }

    private final class NameChange: NSObject {
        let index: Int
        let name: NameFilter?
        init(index: Int, name: NameFilter?) {
            self.index = index
            self.name = name
        }
    }

    @objc private func changedName(_ sender: NSMenuItem) {
        guard let change = sender.representedObject as? NameChange else { return }
        onSetName(change.index, change.name)
    }

    /// Chooses the value titled `title` in the menu `button` opens, as a click on its row does; nil when `button`
    /// isn't one of the bar's menus (scripted runs).
    func choose(_ title: String, in button: NSView) -> Bool? {
        guard let group = FilterGroup.allCases.first(where: { groupButtons[$0] === button }) else { return nil }
        guard let row = menuRows(group).first(where: { $0.value.title == title }) else { return false }
        onToggleValue(group, row.value.id)
        return true
    }

    /// The color of a tag by its name: a color tag's own, nil for one's own tags (drawn as a ring).
    static func tagColor(named name: String) -> FinderTagColor? {
        let key = name.lowercased()
        return FinderTagColor.allCases.first {
            $0.systemName.lowercased() == key || String(describing: $0).lowercased() == key
        }
    }

    /// The dots of tags by name: a color tag in its color, one's own tags as a ring.
    static func dots(_ names: [String]) -> NSImage? {
        guard !names.isEmpty else { return nil }
        let shown = Array(names.prefix(4))
        let diameter: CGFloat = 10
        let step: CGFloat = 5
        let size = NSSize(width: diameter + step * CGFloat(shown.count - 1), height: diameter)
        return NSImage(size: size, flipped: false) { _ in
            for (index, name) in shown.enumerated().reversed() {
                let rect = NSRect(x: step * CGFloat(index), y: 0, width: diameter, height: diameter)
                let circle = NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5))
                if let color = tagColor(named: name) {
                    color.dotColor.withAlphaComponent(1).setFill()
                    circle.fill()
                } else {
                    NSColor.secondaryLabelColor.setStroke()
                    circle.lineWidth = 1.2
                    circle.stroke()
                }
            }
            return true
        }
    }

    // MARK: Layout

    /// The steps the bar gives way by, the first that fits taken: the titles of the menus with nothing chosen, the
    /// count of items, values as counts, then the names and menus one at a time from the right end into the » menu,
    /// and how a name matches last.
    static func stages(menuCount: Int) -> [Stage] {
        var steps = [Stage()]
        var next = Stage()
        next.titles = false
        steps.append(next)
        next.count = false
        steps.append(next)
        next.values = false
        steps.append(next)
        for each in 1...max(1, menuCount) {
            next.overflowed = each
            steps.append(next)
        }
        next.modes = false
        steps.append(next)
        return steps
    }

    override func layout() {
        super.layout()
        let layout = SelectionLayout.FilterBar.self
        let edge = CGFloat(layout.edgeWidth)
        let gap = CGFloat(layout.gap)
        let tight: CGFloat = 4
        backdrop.frame = NSRect(x: 0, y: 0, width: bounds.width, height: max(0, bounds.height - edge))
        tint.frame = backdrop.frame
        let middle = (bounds.height - edge) / 2
        func place(_ view: NSView, x: CGFloat, width: CGFloat, height: CGFloat) {
            view.frame = NSRect(x: x, y: (middle - height / 2).rounded(), width: max(0, width), height: height)
        }
        let controlHeight = CGFloat(SystemButton.height)
        let iconSide: CGFloat = 22
        let typed = !shownState.query.isEmpty
        let readOnly = shownState.typedIsReadOnly
        let hasNames = !shownState.filters.names.isEmpty
        let groups = FilterGroup.allCases.filter {
            shownState.offered.contains($0) || !shownState.filters.chosenIDs($0).isEmpty
        }
        let menuItems: [OverflowItem] = (hasNames ? [.names] : []) + groups.map { .group($0) }
        func view(_ item: OverflowItem) -> NSButton {
            switch item {
            case .names: names
            case .group(let group): groupButtons[group] ?? names
            }
        }
        let symbolSide: CGFloat = 16
        let leftStart = CGFloat(layout.paddingLeft)
        let nameLeast: CGFloat = typed ? 60 : 44
        let modesWidth = Self.width(Look(title: shownState.mode.label, image: ""))
        let overflowWidth = Self.width(Look(title: "", image: "symbol:chevron.right.2"))
        let clearSize = clear.preferredSize
        let fixedRight = iconSide + gap + clearSize.width + gap
        func leftWidth(_ stage: Stage) -> CGFloat {
            leftStart + symbolSide + 6 + nameLeast + (typed && stage.count ? gap + count.textWidth : 0)
                + (typed && !readOnly && stage.modes ? gap + modesWidth : 0) + (typed && readOnly ? gap + iconSide : 0)
                + (typed ? gap + iconSide : 0) + gap
        }
        func rightWidth(_ stage: Stage) -> CGFloat {
            let kept = menuItems.dropLast(stage.overflowed)
            var total = kept.reduce(0) { $0 + Self.width(look($1, stage)) + tight }
            if stage.overflowed > 0 { total += overflowWidth + tight }
            return total + fixedRight
        }
        let available = bounds.width - CGFloat(layout.paddingRight)
        let steps = Self.stages(menuCount: menuItems.count)
        let chosen = steps.first { leftWidth($0) + rightWidth($0) <= available } ?? steps.last ?? Stage()
        stage = chosen
        showTitles(chosen)
        let kept = Array(menuItems.dropLast(chosen.overflowed))
        overflowed = Array(menuItems.suffix(chosen.overflowed))
        names.isHidden = !kept.contains(.names)
        for group in FilterGroup.allCases { groupButtons[group]?.isHidden = !kept.contains(.group(group)) }
        overflow.isHidden = overflowed.isEmpty
        let countShown = typed && chosen.count
        let modesShown = typed && !readOnly && chosen.modes
        count.isHidden = !countShown
        modes.isHidden = !modesShown
        // From the right: the close button, Clear, », the menus.
        var right = available - iconSide
        place(close, x: right, width: iconSide, height: iconSide)
        right -= gap + clearSize.width
        place(clear, x: right, width: clearSize.width, height: clearSize.height)
        right -= gap
        if !overflow.isHidden {
            right -= overflowWidth
            place(overflow, x: right, width: overflowWidth, height: controlHeight)
            right -= tight
        }
        for item in kept.reversed() {
            let itemWidth = Self.width(look(item, chosen))
            right -= itemWidth
            place(view(item), x: right, width: itemWidth, height: controlHeight)
            right -= tight
        }
        right -= gap
        // From the left; the name's field takes what is left between.
        var x = leftStart
        place(symbol, x: x, width: symbolSide, height: symbolSide)
        x += symbolSide + 6
        var tail: CGFloat = 0
        if countShown { tail += gap + count.textWidth }
        if modesShown { tail += gap + modesWidth }
        if typed && readOnly { tail += gap + iconSide }
        if typed { tail += gap + iconSide }
        let valueWidth = max(0, min(value.textWidth, right - x - tail))
        spaceHint.isHidden = !wantsSpaceHint || right - x - tail - valueWidth < spaceHint.textWidth + gap
        // A name too narrow for even a few of its letters isn't drawn at all; where nothing is typed into the bar (the
        // Viewer view), neither its field's place nor its symbol shows until a name typed in a list does.
        let typingPlace = !readOnly || typed
        symbol.isHidden = !typingPlace
        value.isHidden = !typingPlace || valueWidth < min(value.textWidth, 24)
        place(value, x: x, width: valueWidth, height: value.lineHeight)
        x += valueWidth
        if countShown {
            place(count, x: x + gap, width: count.textWidth, height: count.lineHeight)
            x += gap + count.textWidth
        }
        if !spaceHint.isHidden {
            place(spaceHint, x: x + gap, width: spaceHint.textWidth, height: spaceHint.lineHeight)
            x += gap + spaceHint.textWidth
        }
        if modesShown {
            place(modes, x: x + gap, width: modesWidth, height: controlHeight)
            x += gap + modesWidth
        }
        if typed && readOnly {
            place(clearName, x: x + gap, width: iconSide, height: iconSide)
            x += gap + iconSide
        }
        if typed { place(add, x: x + gap, width: iconSide, height: iconSide) }
    }

    /// The controls take the pointer and the bar never has the keyboard: a press on it gives the keyboard to its list.
    override var acceptsFirstResponder: Bool { false }

    override func mouseDown(with event: NSEvent) { onFocusList() }
}

/// The filter's mode as a word on a rounded rectangle of the accent, its corners the small radius inside the field's, in the search results' filter field: a press switches Fuzzy
/// and Contains. It never takes the keyboard, so typing goes on where it was.
final class ListFilterModeChip: NSControl {
    private let label = ListLabel()
    private var isHovering = false { didSet { needsDisplay = true } }
    private var trackingArea: NSTrackingArea?

    var mode = NameMatchMode.fuzzy {
        didSet {
            label.stringValue = mode.label
            updateToolTip()
            needsLayout = true
            needsDisplay = true
        }
    }

    private func updateToolTip() {
        switch mode {
        case .fuzzy: toolTip = "Fuzzy: names with the letters you type in that order. Click for Contains."
        case .contains: toolTip = "Contains: names with the letters you type side by side. Click for Fuzzy."
        }
    }

    var theme = AppearanceModel.shared.theme {
        didSet {
            label.textColor = NSColor(theme.accent.solid)
            needsDisplay = true
        }
    }

    override var font: NSFont? {
        get { label.font }
        set { label.font = newValue }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        label.stringValue = mode.label
        addSubview(label)
        setAccessibilityRole(.button)
        mode = .fuzzy
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    var fittingWidth: CGFloat {
        label.textWidth + 2 * CGFloat(SelectionLayout.FilterChip.chipPaddingHorizontal)
    }

    var fittingHeight: CGFloat {
        label.lineHeight + 2 * CGFloat(SelectionLayout.FilterChip.chipPaddingVertical)
    }

    override func layout() {
        super.layout()
        label.frame = NSRect(
            x: CGFloat(SelectionLayout.FilterChip.chipPaddingHorizontal), y: (bounds.height - label.lineHeight) / 2,
            width: label.textWidth, height: label.lineHeight)
    }

    override func draw(_ dirtyRect: NSRect) {
        let layout = SelectionLayout.FilterChip.self
        let alpha = isHovering ? layout.chipHoverFillAlpha : layout.chipFillAlpha
        NSColor(theme.accent.solid.withAlpha(alpha)).setFill()
        let radius = CGFloat(DesignTokens.radii.xs)
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: bounds, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) { isHovering = true }
    override func mouseExited(with event: NSEvent) { isHovering = false }

    override func mouseDown(with event: NSEvent) {
        sendAction(action, to: target)
    }

    override func accessibilityPerformPress() -> Bool {
        sendAction(action, to: target)
    }
}
