import AppKit
import FTFoundation
import FTOperations

/// The window's system toolbar, in the unified style Finder uses: a sidebar tracking separator, so the items start
/// over the content column, then one `NSToolbarItem` per item of the user's saved order. The system draws the band
/// (52 points), the Liquid Glass, the » menu, the customizing sheet and the tab bar under the band.
///
/// `topToolbarItems` stays the source of the order, so a saved layout, an imported one and Reset to Defaults need no
/// other format: the toolbar follows the preference, and what the user changes in the toolbar goes back into it. The
/// system's autosave is off, and each tab's toolbar has an identifier of its own (toolbars that share one share their
/// items): the preference keeps them all the same.
@MainActor
final class ExplorerToolbar: NSObject, NSToolbarDelegate, NSMenuItemValidation {
    /// The title takes all the room there is: a width no band reaches, at a priority that gives way.
    private static let titleFillWidth = 100_000.0

    let toolbar: NSToolbar
    weak var context: ExplorerWindowContext?
    /// The search field, whichever item holds it.
    let searchField = ToolbarSearchField()
    /// Opens the system's customizing sheet; a windowless test stands in for it.
    var runCustomizationPalette: (NSToolbar) -> Void = { $0.runCustomizationPalette(nil) }

    private(set) var savedItems: [ToolbarItemID] = ToolbarItems.defaultTopItems
    /// The views of the items in the toolbar, kept when the item is made again.
    private var views: [ToolbarItemID: NSView] = [:]
    private var clipboardCount = 0
    private var clipboardCut = false
    /// What the clipboard button says.
    private var clipboardSummary: FTFoundation.ClipboardSummary?
    private var observation: ExplorerWindowObservation?
    private var identifiersObservation: NSKeyValueObservation?
    private var sheetObservers: [NSObjectProtocol] = []
    private var historyObserver: NSObjectProtocol?
    private var activityObserver: NSObjectProtocol?
    /// What runs in the background, which the title's ring follows, and whether it has just ended with a file operation
    /// completed; a test hands its own.
    var activity: () -> [ActivityItem] = { ActivityCenter.shared.items }
    var activityEndedWell: () -> Bool = { ActivityCenter.shared.endedWell }
    /// The app's file undo history, which Undo, Redo and the Undo History button follow; a test hands its own.
    var undoHistory: () -> UndoHistory? = { AppWriteOperations.current?.undoHistory }
    /// The search field's width: made once, as the field is, however many times its item is made.
    private lazy var searchFieldWidths: [NSLayoutConstraint] = {
        // A field while there is room at all (`searchWidth`, `searchMinWidth`): the title gives way first.
        let preferred = searchField.widthAnchor.constraint(equalToConstant: DesignTokens.toolbar.searchWidth)
        preferred.priority = .defaultHigh
        return [
            searchField.widthAnchor.constraint(greaterThanOrEqualToConstant: DesignTokens.toolbar.searchMinWidth),
            preferred,
        ]
    }()
    /// Whether the toolbar's search item is the field, or folded to the magnifier button (`setSearchOpen`).
    private(set) var searchOpen = true
    private var searchWidthPending = false
    /// The toolbar is being set from the preference, not changed by the user.
    private var applying = false
    private var commitPending = false

    // History buttons: a hold opens the menu, and the click that ends that hold does not step.
    var holdTimer: TimerToken?
    var openedByHold = false
    /// What waits out the hold; tests move it by hand.
    var timers: any TimerScheduling = TaskTimerScheduler()
    /// How a press on the magnifier brings a back window forward. A window that is never shown can't become key, so a
    /// windowless test watches this instead.
    var bringForward: @MainActor (NSWindow) -> Void = { $0.makeKeyAndOrderFront(nil) }

    isolated deinit {
        for observer in sheetObservers { NotificationCenter.default.removeObserver(observer) }
        if let historyObserver { NotificationCenter.default.removeObserver(historyObserver) }
        if let activityObserver { NotificationCenter.default.removeObserver(activityObserver) }
    }

    init(identifier: String) {
        toolbar = NSToolbar(identifier: identifier)
        super.init()
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = true
        toolbar.autosavesConfiguration = false
        toolbar.allowsDisplayModeCustomization = false
        identifiersObservation = toolbar.observe(\.itemIdentifiers) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.toolbarChanged() }
        }
        searchField.onEditingChange = { [weak self] in self?.scheduleSearchWidth() }
        searchField.onWillTakeKeyboard = { [weak self] in self?.widenSearchField(true) }
        searchField.onTextChange = { [weak self] in self?.growSearchFieldIfLong() }
    }

    func attach(_ context: ExplorerWindowContext) {
        self.context = context
        observation = context.observe { [weak self] change in
            switch change {
            // What the other pane does changes only what the commands that read it can do.
            case .selection, .focusedPane, .commands, .otherPane: self?.refreshStates()
            default: self?.reload()
            }
        }
        if let window = context.window {
            WindowEventRouting.add(window, last: true) { [weak self] event in self?.pressSearchOptions(event) ?? false }
            // The sheet comes and goes: the items wait under it, as under any sheet.
            for name in [NSWindow.willBeginSheetNotification, NSWindow.didEndSheetNotification] {
                sheetObservers.append(
                    NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) {
                        [weak self] _ in
                        MainActor.assumeIsolated {
                            self?.applySavedOrder(sheetEnded: name == NSWindow.didEndSheetNotification)
                            self?.refreshStates()
                        }
                        // The system's flag is still up as the sheet ends, and nothing else need come along after it.
                        guard name == NSWindow.didEndSheetNotification else { return }
                        DispatchQueue.main.async { [weak self] in
                            MainActor.assumeIsolated { self?.refreshStates() }
                        }
                    })
            }
        }
        // Undo and Redo, and the Undo History button, follow the history.
        historyObserver = NotificationCenter.default.addObserver(
            forName: UndoHistoryMenu.changed, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.refreshStates() } }
        // The title's ring follows what runs in the background.
        activityObserver = NotificationCenter.default.addObserver(
            forName: ActivityCenter.changed, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.refreshActivity() } }
        reload()
    }

    // MARK: Identifiers

    /// The system's space is `topSeparator`: it ends one group of items and starts the next. A search item has the
    /// form it rests in: Search the field, Compact Search the magnifier button.
    static func identifier(_ id: ToolbarItemID) -> NSToolbarItem.Identifier {
        id == .topSeparator ? .space : NSToolbarItem.Identifier("filetrail.toolbar.\(id.rawValue)")
    }

    /// The other form of a search item, which the toolbar holds while it isn't resting: Search folded, Compact Search
    /// open.
    static func otherFormIdentifier(_ id: ToolbarItemID) -> NSToolbarItem.Identifier {
        NSToolbarItem.Identifier("filetrail.toolbar.\(id.rawValue)\(id == .search ? foldedSuffix : openSuffix)")
    }

    private static let foldedSuffix = ".folded"
    private static let openSuffix = ".open"

    static func itemID(_ identifier: NSToolbarItem.Identifier) -> ToolbarItemID? {
        if identifier == .space { return .topSeparator }
        let prefix = "filetrail.toolbar."
        guard identifier.rawValue.hasPrefix(prefix) else { return nil }
        var name = String(identifier.rawValue.dropFirst(prefix.count))
        for suffix in [foldedSuffix, openSuffix] where name.hasSuffix(suffix) { name.removeLast(suffix.count) }
        return ToolbarItemID(rawValue: name)
    }

    /// Whether the item `identifier` names is the search field rather than the magnifier button.
    static func isSearchFieldForm(_ identifier: NSToolbarItem.Identifier) -> Bool {
        switch itemID(identifier) {
        case .search: identifier == Self.identifier(.search)
        case .compactSearch: identifier == otherFormIdentifier(.compactSearch)
        default: false
        }
    }

    private static func identifiers(_ items: [ToolbarItemID]) -> [NSToolbarItem.Identifier] {
        [.sidebarTrackingSeparator] + items.map(identifier)
    }

    /// The identifiers of `items`, each search item in the form it has now.
    private func currentIdentifiers(_ items: [ToolbarItemID]) -> [NSToolbarItem.Identifier] {
        [.sidebarTrackingSeparator] + items.map(currentIdentifier)
    }

    private func currentIdentifier(_ id: ToolbarItemID) -> NSToolbarItem.Identifier {
        guard ToolbarItems.isSearchField(id) else { return Self.identifier(id) }
        let resting = id == .search
        return searchOpen == resting ? Self.identifier(id) : Self.otherFormIdentifier(id)
    }

    /// The items a saved order draws, with room for them all: a space that divides nothing isn't one of them.
    /// The saved order keeps it.
    private static func row(_ items: [ToolbarItemID]) -> [ToolbarItemID] {
        ToolbarItems.withoutIdleSeparators(items)
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        Self.identifiers(ToolbarItems.defaultTopItems)
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        // Every item, in the palette's groups: the ones every toolbar holds among them.
        Self.identifiers(ToolbarItems.paletteItems(excluding: []))
    }

    func toolbarImmovableItemIdentifiers(_ toolbar: NSToolbar) -> Set<NSToolbarItem.Identifier> {
        [.sidebarTrackingSeparator]
    }

    /// Nothing goes before the sidebar's separator: the items stay over the content column.
    func toolbar(
        _ toolbar: NSToolbar, itemIdentifier: NSToolbarItem.Identifier, canBeInsertedAt index: Int
    ) -> Bool {
        itemIdentifier == .sidebarTrackingSeparator ? index == 0 : index > 0
    }

    // MARK: The order

    /// What the user changed in the toolbar (dragged, added, taken off, the sheet's default set) goes into the
    /// preference, once the toolbar has settled. A required item taken off comes back at the end, as it does when a
    /// saved order lacks it (`sanitizeTopItems`).
    private func toolbarChanged() {
        guard !applying, !commitPending else { return }
        commitPending = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            MainActor.assumeIsolated {
                self.commitPending = false
                self.commitToolbarOrder()
            }
        }
    }

    private func commitToolbarOrder() {
        guard !applying, context != nil else { return }
        let held = ToolbarItems.replacingTheOtherSearch(
            toolbar.items.compactMap { Self.itemID($0.itemIdentifier) }, previous: savedItems)
        let items = ToolbarItems.sanitizeTopItems(.array(held.map { .string($0.rawValue) }))
        // Against what the saved order draws: a saved idle space the toolbar never held is no change of the user's.
        let changed = Self.row(items) != Self.row(savedItems)
        savedItems = items
        if changed {
            context?.updatePreferences { $0.topToolbarItems = items }
        }
        applySavedOrder()
    }

    func toolbarWillAddItem(_ notification: Notification) {
        toolbarChanged()
    }

    func toolbarDidRemoveItem(_ notification: Notification) {
        toolbarChanged()
    }

    /// The toolbar takes up the saved order, keeping the items it holds already. In the sheet a space stays where the
    /// user put it, with the item meant to go past it still to come; the idle ones go when the sheet ends.
    private func applySavedOrder(sheetEnded: Bool = false) {
        // A sheet that has ended is over, whatever the system's flag says at this moment.
        let sheetUp = isCustomizing && !sheetEnded
        // A search item comes into the toolbar in the form it rests in, Search open and Compact Search folded, and
        // keeps it while the sheet is up, where only those forms are offered.
        if searchID == nil || sheetUp { searchOpen = !savedItems.contains(.compactSearch) }
        let wanted = currentIdentifiers(sheetUp ? savedItems : Self.row(savedItems))
        guard toolbar.items.map(\.itemIdentifier) != wanted else { return }
        applying = true
        defer { applying = false }
        closeSortMenu()
        toolbar.itemIdentifiers = wanted
    }

    // MARK: State

    var shortcuts: ShortcutDisplay {
        guard let preferences = context?.preferences else { return .defaults }
        return ShortcutDisplay(
            shortcuts: ShortcutCommands.resolve(preferences.shortcutOverrides),
            returnKeyAction: preferences.returnKeyAction)
    }

    var tooltipState: ToolbarTooltipState {
        guard let context else { return ToolbarTooltipState() }
        let panels = context.panels
        let view = context.viewState
        let labels = undoHistory().map { history in
            // A tooltip has room for a long name whole.
            let menu = history.menu(whole: true)
            return ApplicationMenu.undoLabels(undo: menu.undo, redo: menu.redo, cantUndo: menu.cantUndo)
        }
        return ToolbarTooltipState(
            foldersFirst: view.foldersFirst, hiddenFilesShown: view.includeHidden,
            folderTreeOpen: panels.folderTreeOpen, infoPanelOpen: context.infoPanelShown,
            infoRowOpen: panels.detailRowOpen, textEditorName: context.preferences.defaultTextEditor.appName,
            undoLabel: labels?.undo, redoLabel: labels?.redo,
            filterBarShown: (context as? MainWindowController)?.content.filterBarShows)
    }

    /// Whether the history has an operation for Undo (or Redo) to take, or one that can't be undone for Undo to say
    /// so of.
    func hasUndo(_ direction: UndoDirection) -> Bool {
        guard let history = undoHistory() else { return false }
        return history.top(direction) != nil || (direction == .undo && history.cantUndoNext != nil)
    }

    /// Whether the Undo History button has anything to list: it shows only then.
    var hasUndoHistory: Bool {
        guard let history = undoHistory() else { return false }
        return !history.undoItems().isEmpty || history.top(.redo) != nil
    }

    /// The toolbar's Undo or Redo: the files', even while a text field has the keyboard.
    func performFileUndo(_ command: AppCommand) {
        if let tab = context as? MainWindowController {
            tab.performFileUndo(command)
        } else {
            context?.perform(command)
        }
    }

    /// Reads the order, the clipboard and every item's state from the window.
    func reload() {
        guard let context else { return }
        savedItems = ToolbarItems.sanitizeTopItems(
            .array(context.preferences.topToolbarItems.map { .string($0.rawValue) }))
        clipboardSummary = ClipboardRules.describe(context.services.clipboard.contents)
        clipboardCount = clipboardSummary?.count ?? 0
        clipboardCut = clipboardSummary?.mode == .cut
        applySavedOrder()
        refreshStates()
    }

    /// Every item's look: on or off, enabled, its tooltip, and what the » menu says for it.
    func refreshStates() {
        guard let context else { return }
        // Which commands can run is read from the window once, for every item.
        let canPerform = context.commandAvailability()
        toolbar.allowsUserCustomization = isCustomizing || canPerform(.customizeToolbar)
        for item in toolbar.items {
            if let id = Self.itemID(item.itemIdentifier), id != .topSeparator { refresh(item, id, canPerform) }
        }
        // Results shown or put away, the sheet up or down: the field may open or fold.
        scheduleSearchWidth()
    }

    /// What runs in the background changed: only the title's ring follows it, several times a second while something
    /// runs, so no other item is looked at.
    func refreshActivity() {
        guard let title = titleView else { return }
        showActivity(in: title)
    }

    private func showActivity(in title: ToolbarTitleView) {
        let running = activity()
        title.activity.setSummary(ActivityList.summary(running))
        title.activity.show(ActivityList.indicator(running), endedWell: activityEndedWell())
    }

    /// The system's customizing sheet is up.
    var isCustomizing: Bool { toolbar.customizationPaletteIsRunning }

    private func refresh(
        _ item: NSToolbarItem, _ id: ToolbarItemID, _ canPerform: @escaping (AppCommand) -> Bool
    ) {
        guard let context else { return }
        let view = context.viewState
        let panels = context.panels
        if let button = views[id] as? ToolbarButton {
            // Set once: the items whose tooltip says their state set it below.
            if ![.viewMenu, .sort, .groupBy, .viewOptions, .folderTreeOptions, .theme, .clipboard].contains(id) {
                button.tooltip = Tooltips.toolbarItemTooltip(itemID: id, state: tooltipState, shortcuts: shortcuts)
            }
            switch id {
            case .back: button.isEnabled = context.canGoBack
            case .forward: button.isEnabled = context.canGoForward
            case .up: button.isEnabled = ExplorerTabs.parentDirectoryPath(context.shownFolderPath) != nil
            case .foldersFirst:
                button.isOn = view.foldersFirst
                // Search results have no Folders First.
                button.isEnabled = canPerform(.toggleFoldersFirst)
            case .hidden: button.isOn = view.includeHidden
            case .filters:
                // On while the bar shows, as every toggle is while what it shows is on screen; its funnel in the
                // accent while the bar's filters narrow the list.
                let content = (context as? MainWindowController)?.content
                button.isOn = content?.filterBarShows == true
                button.contentTintColor = content?.paneFilters.isFiltering == true ? .controlAccentColor : nil
                button.isEnabled = canPerform(.toggleFilterBar)
            case .folderTree: button.isOn = panels.folderTreeOpen
            case .infoPanel: button.isOn = context.infoPanelShown
            case .twoPanes: button.isOn = (context as? MainWindowController)?.showsTwoPanes == true
            case .infoRow: button.isOn = panels.detailRowOpen
            case .viewMenu:
                // The view on screen, as the switch shows it: search results show in one of their own.
                let mode = context.searchRootPath != nil ? view.searchViewMode : view.viewMode
                button.iconName = Self.viewIcon(mode)
                button.isEnabled = canPerform(.viewAsIcons)
                button.tooltip = "View as \(mode.menuName)"
            case .sort:
                button.isEnabled = canPerform(.sortByName)
                let sorted = "Sort By: \(view.sortTitle)"
                // Grouped, both: the groups decide where an item is, the order where it is in its group.
                let groups = context.searchRootPath != nil ? view.searchGroupBy : view.groupBy
                button.tooltip = groups == .none ? sorted : "Group By: \(groups.title) \u{00B7} " + sorted
            case .groupBy:
                let grouped = context.searchRootPath != nil ? view.searchGroupBy : view.groupBy
                button.isEnabled = canPerform(.groupByNone)
                button.isOn = grouped != .none
                button.tooltip = "Group By: \(grouped.title)"
            case .viewOptions: button.tooltip = "View Options"
            case .folderTreeOptions: button.tooltip = "Folder Tree Options"
            case .theme:
                let theme = context.preferences.theme
                let label = AppPreferenceLimits.themeOptions.first { $0.value == theme }?.label ?? theme.rawValue
                button.tooltip = "Theme: \(label)"
            case .clipboard:
                if let clipboard = button as? ToolbarClipboardButton {
                    if let summary = clipboardSummary, summary.mode == nil {
                        clipboard.set(count: summary.cutCount, cut: true, copied: summary.copiedCount)
                    } else {
                        clipboard.set(count: clipboardCount, cut: clipboardCut)
                    }
                    // The title is the label ("notes.md copied", "3 items copied"); the name says how many.
                    button.tooltip = clipboardSummary?.label ?? ""
                    if let summary = clipboardSummary { button.setAccessibilityLabel(summary.accessibilityLabel) }
                }
                // Only while something is copied, or the toolbar is being customized: it can then be moved, put beside
                // other buttons or taken off like any other.
                let hidden = clipboardCount == 0 && !isCustomizing
                if hidden { button.letKeyboardGo() }
                item.isHidden = hidden
            case .undo, .redo:
                let undo = id == .undo
                button.isEnabled = canPerform(undo ? .undo : .redo) && hasUndo(undo ? .undo : .redo)
            case .undoHistory:
                // Only while there is something to undo or redo, or the toolbar is being customized, as the clipboard's.
                let hidden = !hasUndoHistory && !isCustomizing
                if hidden { button.letKeyboardGo() }
                item.isHidden = hidden
            default:
                if let command = ToolbarItems.definition(id).commandType {
                    button.isEnabled = canPerform(command)
                }
            }
        } else if let switcher = views[id] as? ToolbarViewSwitch {
            // Search results show in a view of their own (`searchViewMode`).
            let mode = context.searchRootPath != nil ? view.searchViewMode : view.viewMode
            switcher.selected = mode
            switcher.isEnabled = canPerform(.viewAsIcons)
            switcher.setTooltips(shortcuts)
        } else if let title = views[id] as? ToolbarTitleView {
            title.field.stringValue = Self.title(of: context)
            title.field.toolTip = context.shownFolderPath
            showActivity(in: title)
        } else if ToolbarItems.isSearchField(id) {
            // A search of the folder under a file the pane shows would run out of sight.
            searchField.isEnabled = !isCustomizing && !context.activePaneShowsFile
            searchField.takeClearButton()
            searchField.editButton.toolTip = Tooltips.format(
                SearchBarText.advancedSearchName, shortcut: shortcuts.written(.advancedSearch))
            if let magnifier = item.view as? ToolbarButton {
                magnifier.tooltip = Tooltips.format(
                    SearchBarText.fieldPlaceholder, shortcut: shortcuts.written(.focusFileSearch))
            }
        }
        if !ToolbarItems.isSearchField(id) {
            item.menuFormRepresentation = overflowEntry(id, canPerform)
        } else if !Self.isSearchFieldForm(item.itemIdentifier) {
            // The magnifier in the » menu opens the field, as it does on the toolbar.
            item.menuFormRepresentation = overflowItem(SearchBarText.fieldPlaceholder) { [weak self] in
                self?.beginSearch()
            }
        }
    }

    /// The folder's name as the toolbar shows it (the startup disk's name for `/`, "Trash" for the Trash); while searching, "Searching “…”"
    /// with the folder the search runs from. `inMenu`: a long name is shortened, as the menus show names (the » menu).
    static func title(of context: ExplorerWindowContext, inMenu: Bool = false) -> String {
        let disk = context.services.startupDisk.name
        func name(_ path: String) -> String {
            let name = ExplorerTabs.folderDisplayName(path, homePath: context.trashHomePath, startupDiskName: disk)
            return inMenu ? MenuName.shortened(name) : name
        }
        if let root = context.searchRootPath {
            return "Searching “\(name(root))”"
        }
        return name(context.shownFolderPath)
    }

    // MARK: Looking at the items

    /// The item in the toolbar for `id`, a search item in either form.
    func item(_ id: ToolbarItemID) -> NSToolbarItem? {
        toolbar.items.first { Self.itemID($0.itemIdentifier) == id }
    }

    /// The button of `id`, while the toolbar holds it.
    func button(_ id: ToolbarItemID) -> ToolbarButton? {
        item(id) == nil ? nil : views[id] as? ToolbarButton
    }

    var viewSwitch: ToolbarViewSwitch? { item(.view) == nil ? nil : views[.view] as? ToolbarViewSwitch }
    var titleView: ToolbarTitleView? { views[.title] as? ToolbarTitleView }
    var clipboardButton: ToolbarClipboardButton? { views[.clipboard] as? ToolbarClipboardButton }
    var undoHistoryButton: ToolbarButton? { views[.undoHistory] as? ToolbarButton }
    /// The search field's item, Search's or Compact Search's, while the toolbar holds it open.
    var searchItem: NSSearchToolbarItem? {
        guard searchOpen, let id = searchID else { return nil }
        return item(id) as? NSSearchToolbarItem
    }
    /// Which search item the toolbar holds, in either form.
    private var searchID: ToolbarItemID? {
        item(.search) != nil ? .search : item(.compactSearch) != nil ? .compactSearch : nil
    }

    /// The keys of the items on the toolbar, in order: the clipboard and Undo History buttons only while they show.
    var rowKeys: [String] {
        toolbar.items.compactMap { item in
            guard let id = Self.itemID(item.itemIdentifier) else { return nil }
            if id == .clipboard, clipboardCount == 0, !isCustomizing { return nil }
            if id == .undoHistory, !hasUndoHistory, !isCustomizing { return nil }
            return id.rawValue
        }
    }

    /// Whether `location` (window coordinates) is on something in the band that takes presses: any control, the system's
    /// » button and a folded search's magnifier as well as the items' own, and the title's activity ring while it shows. Not
    /// the rest of the title, which drags the window as the band's empty room does.
    func hasPressableItem(at location: NSPoint) -> Bool {
        guard let band = context?.window?.standardWindowButton(.closeButton)?.superview else { return false }
        return Self.hasControl(in: band, at: location)
    }

    private static func hasControl(in view: NSView, at location: NSPoint) -> Bool {
        if view.isHidden { return false }
        if let title = view as? ToolbarTitleView {
            // The title drags the window; its ring is pressed.
            let ring = title.activity
            return ring.isShown && !ring.isHidden && ring.convert(ring.bounds, to: nil).contains(location)
        }
        if view is NSControl, view.convert(view.bounds, to: nil).contains(location) { return true }
        return view.subviews.contains { hasControl(in: $0, at: location) }
    }

    // MARK: Search

    /// A press on the magnifier is the options button's, and one on the button at the field's end is Advanced Search's. It has to be taken before the window sends it on: the button is
    /// the view under the mouse, but the system's search field has a gesture recognizer that holds the press back from
    /// the views in it and only starts editing. Whatever is over the magnifier, a dialog's scrim or a folded item, keeps it,
    /// and a sheet or a modal window keeps the press, as AppKit does. Taken here, it skips the step of AppKit that brings
    /// a window forward on a press, so that happens here: typing after the menu goes to this window's field.
    private func pressSearchOptions(_ event: NSEvent) -> Bool {
        let button = searchField.optionsButton
        guard event.type == .leftMouseDown, searchItem != nil, searchField.isEnabled,
            let window = context?.window, window.attachedSheet == nil,
            NSApp.modalWindow == nil || NSApp.modalWindow === window,
            let frame = window.contentView?.superview,
            let hit = frame.hitTest(
                frame.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow),
            hit === button || hit === searchField.editButton
        else { return false }
        if !window.isKeyWindow, window.canBecomeKey { bringForward(window) }
        hit.mouseDown(with: event)
        return true
    }

    /// The search field takes the keyboard, the folded search item opening first.
    func beginSearch() {
        setSearchOpen(true)
        // The system's item gives the field the keyboard without asking it (`becomeFirstResponder`): it widens here.
        widenSearchField(true)
        searchItem?.beginSearchInteraction()
        if !searchField.isActive { searchField.window?.makeFirstResponder(searchField) }
    }

    /// The field lets go of the keyboard: it folds again if it is Compact Search or has no room.
    func endSearch() {
        searchItem?.endSearchInteraction()
        scheduleSearchWidth()
    }

    // MARK: Open or folded

    /// How far over its least width the title may be when Search folds: none to speak of, so it folds before an item
    /// has to go to the » menu.
    static let searchFoldSlack = 1.0
    /// The room over its least width the title needs before a folded Search opens: what the field takes over its
    /// magnifier, and a margin, so a window at the edge doesn't open and fold it in turn.
    static var searchOpenRoom: Double {
        DesignTokens.toolbar.searchWidth - ToolbarButton.iconOnlyWidth + 12
    }

    /// Whether Search is open, by the room the title has over its least width: an open field folds once the title has
    /// none to speak of, and a folded one opens once the title has room for it and a margin.
    static func searchStaysOpen(wasOpen: Bool, titleSpare: Double) -> Bool {
        wasOpen ? titleSpare > searchFoldSlack : titleSpare >= searchOpenRoom
    }

    /// The field is in use: it or one of its stops has the keyboard, it has text, or its pane shows search results.
    var searchInUse: Bool {
        searchField.holdsKeyboard || !SearchTiming.trimmed(searchField.stringValue).isEmpty
            || context?.searchRootPath != nil
    }

    /// Looked at again once the toolbar has settled.
    func scheduleSearchWidth() {
        guard !searchWidthPending else { return }
        searchWidthPending = true
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.updateSearchWidth() }
        }
    }

    /// The field while it is in use. Otherwise Compact Search is its magnifier, and Search is the field while the
    /// title has room to spare and the magnifier once the title is down to its least width, before any item goes to
    /// the » menu for want of room. While the toolbar is customized each keeps the form it rests in.
    func updateSearchWidth() {
        searchWidthPending = false
        guard !isCustomizing, let id = searchID else { return }
        widenSearchField(searchField.holdsKeyboard)
        growSearchFieldIfLong()
        if searchInUse {
            setSearchOpen(true)
        } else if id == .compactSearch {
            setSearchOpen(false)
        } else if let title = titleView, title.window?.isVisible == true {
            setSearchOpen(
                Self.searchStaysOpen(
                    wasOpen: searchOpen, titleSpare: Double(title.frame.width) - DesignTokens.toolbar.titleMinWidth))
        }
    }

    /// The window is about to take `width`. Search folds first if the title won't have room for it, so the toolbar lays
    /// out the new width with the item it will hold; it opens first only while no item waits in the » menu, as those
    /// come back before it opens.
    func windowWillResize(toWidth width: Double) {
        dropSearchFieldGrowth()
        guard searchID == .search, !isCustomizing, !searchInUse, let window = context?.window, window.isVisible,
            let title = titleView
        else { return }
        let spare = Double(title.frame.width) - DesignTokens.toolbar.titleMinWidth + width - Double(window.frame.width)
        let open = Self.searchStaysOpen(wasOpen: searchOpen, titleSpare: spare)
        guard !open || !hasOverflowedItems else { return }
        setSearchOpen(open)
    }

    /// The field is wider while it has the keyboard, so what is typed shows: the title gives way first, as it does to
    /// the field's own width (`searchFieldWidths`), then the items the system puts in the » menu. It widens before it
    /// takes the keyboard (`ToolbarSearchField.onWillTakeKeyboard`, `beginSearch`), so its width never
    /// changes while it is typed in, and narrows as soon as it has let it go, before the toolbar decides whether it
    /// folds (`updateSearchWidth`). Both in one step: eased, the items the system put in the » menu came back one at a
    /// time as it narrowed, and a field that had let go of the keyboard but was still wide looked like a toolbar with
    /// no room for it, folded, and opened again in the room it left, over and over.
    private func widenSearchField(_ wide: Bool) {
        let layout = DesignTokens.toolbar
        if !wide, searchFieldLong != nil {
            searchFieldLong = nil
            restoreItemPriorities()
        }
        let width = wide ? (searchFieldLong ?? layout.searchFocusedWidth) : layout.searchWidth
        // Grown, the field's width is also its least, so the items before it give it their room.
        let least = searchFieldLong ?? layout.searchMinWidth
        // Each time: a search item made again, as the toolbar is customized, holds its field to its limit again.
        liftSystemSearchWidthLimit()
        guard let preferred = searchFieldWidths.last, let minimum = searchFieldWidths.first,
            preferred.constant != width || minimum.constant != least
        else { return }
        minimum.constant = least
        preferred.constant = width
        searchItem?.preferredWidthForSearchField = searchFieldLong ?? layout.searchWidth
        context?.window?.standardWindowButton(.closeButton)?.superview?.layoutSubtreeIfNeeded()
    }

    /// The width the field grew to once its text outgrew its focused width, until it lets the keyboard go.
    private var searchFieldLong: Double?
    /// The items' priorities before the field grew, given back as it narrows.
    private var savedPriorities: [(NSToolbarItem, NSToolbarItem.VisibilityPriority)] = []

    /// A search typed past the field's focused width widens it once more, as far as back and forward when they come
    /// before it: the title and the items between go to the » menu for it, and those after it stay. It doesn't grow
    /// again while typed in, and goes back to its own width, the items with it, when it lets the keyboard go. Where
    /// there isn't room for more than its focused width, it doesn't grow.
    private func growSearchFieldIfLong() {
        guard searchFieldLong == nil, !isCustomizing, searchField.holdsKeyboard, searchField.textOverflows,
            let window = searchField.window, !window.inLiveResize
        else { return }
        let items = toolbar.items
        guard
            let search = items.firstIndex(where: {
                Self.itemID($0.itemIdentifier).map(ToolbarItems.isSearchField) ?? false
            }),
            let history = items[..<search].lastIndex(where: {
                [.back, .forward].contains(Self.itemID($0.itemIdentifier))
            }),
            items[history].view?.window === window,
            searchFieldRoom(search: search, history: history, overflowComing: true) ?? 0
                > DesignTokens.toolbar.searchFocusedWidth
        else { return }
        savedPriorities = items.map { ($0, $0.visibilityPriority) }
        for (index, item) in items.enumerated() where index != search {
            item.visibilityPriority = index > history && index < search ? .low : .user
        }
        // Each width laid out moves what is around the field (items between go to the » menu, the » button comes,
        // items after the field come back from it), so the room is measured again until it stays the same.
        for _ in 0..<Self.growthPasses {
            guard let room = searchFieldRoom(search: search, history: history, overflowComing: false),
                room > DesignTokens.toolbar.searchFocusedWidth
            else {
                dropSearchFieldGrowth()
                return
            }
            if let current = searchFieldLong, abs(current - room) < 1 { break }
            searchFieldLong = room
            widenSearchField(true)
        }
    }

    /// How many times the grown field's room is measured, at most: twice settles it, as the second width leaves the
    /// items where the first put them.
    static let growthPasses = 3

    /// The room between the glass of back and forward (the item at `history`) and what follows the field (the next
    /// item's glass, the » button, or the toolbar's end), a gap from each, as the toolbar is laid out now; nil once
    /// back and forward aren't in the toolbar. `overflowComing`: the » button isn't there yet and will be, once the
    /// items between go to it, and the items after the field move over for it.
    private func searchFieldRoom(search: Int, history: Int, overflowComing: Bool) -> Double? {
        guard let window = searchField.window, let historyView = toolbar.items[history].view,
            historyView.window === window, toolbar.items[history].isVisible
        else { return nil }
        let left = Self.glassFrame(of: historyView).maxX + Self.searchGrowthGap
        let next = toolbar.items[(search + 1)...].first { $0.isVisible && $0.view?.window === window }?.view
        let overflow = overflowButtonFrame
        var right: CGFloat
        if let next {
            right = Self.glassFrame(of: next).minX - Self.searchGrowthGap
        } else if let overflow {
            right = overflow.minX - Self.searchGrowthGap
        } else {
            right = searchField.convert(searchField.bounds, to: nil).maxX
        }
        if overflowComing, overflow == nil { right -= Self.overflowButtonRoom }
        return Double(right - left)
    }

    /// The frame, in the window, of the glass `view` is drawn on: the toolbar's platter behind it and the items grouped
    /// with it, or the view's own where there is none.
    private static func glassFrame(of view: NSView) -> NSRect {
        var glass: NSView? = view
        while let current = glass, !String(describing: type(of: current)).contains("Platter") {
            glass = current.superview
        }
        let holder = glass ?? view
        return holder.convert(holder.bounds, to: nil)
    }

    /// The frame, in the window, of the system's » button while it shows: the glass of its button, without the room
    /// around it.
    private var overflowButtonFrame: NSRect? {
        guard let titlebar = searchField.window?.standardWindowButton(.closeButton)?.superview?.superview else {
            return nil
        }
        func find(_ view: NSView) -> NSView? {
            if String(describing: type(of: view)) == "NSToolbarClippedItemsIndicator",
                !view.isHiddenOrHasHiddenAncestor,
                view.window != nil
            {
                return view
            }
            for child in view.subviews { if let found = find(child) { return found } }
            return nil
        }
        return find(titlebar).map { $0.convert($0.bounds, to: nil) }
    }

    /// The window changes width: the grown field goes back to its focused width, so the toolbar lays the new width out
    /// with the items in their own places, and grows again, to the new back and forward, once the toolbar has settled
    /// (`updateSearchWidth`) and the window is no longer being dragged.
    private func dropSearchFieldGrowth() {
        guard searchFieldLong != nil else { return }
        searchFieldLong = nil
        restoreItemPriorities()
        widenSearchField(true)
    }

    /// The system holds a search item's field to 325 points, whatever width the item is asked for, by a constraint of
    /// its own on the view that holds the field; raising it didn't last, as the item set it back as it laid out.
    /// Switched off, it stays off, and the field's own constraints (`searchFieldWidths`) decide its width.
    private func liftSystemSearchWidthLimit() {
        guard let holder = searchField.superview else { return }
        for limit in holder.constraints
        where limit.firstItem === holder && limit.firstAttribute == .width && limit.relation == .lessThanOrEqual
            && limit.secondItem == nil
        {
            limit.isActive = false
        }
    }

    private func restoreItemPriorities() {
        for (item, priority) in savedPriorities { item.visibilityPriority = priority }
        savedPriorities = []
    }

    /// What the grown field leaves between itself and back and forward: the toolbar's gap between items.
    static let searchGrowthGap = 8.0
    /// The room the toolbar's » button takes once items go to its menu: its 44 points and the 4 before it.
    static let overflowButtonRoom = 48.0

    /// Whether any of the app's items is in the » menu: the system's separator over the sidebar never counts as shown.
    private var hasOverflowedItems: Bool {
        toolbar.items.contains { item in
            guard let id = Self.itemID(item.itemIdentifier), id != .topSeparator else { return false }
            return !item.isVisible && !item.isHidden
        }
    }

    /// The search item becomes the field or the magnifier button, in its place. The toolbar lays its items out again
    /// whenever one is put in or taken out, so it does so once, here, and the field itself never folds: the system's
    /// own folding of a search field keeps a mode of its own and gave the field the keyboard back after Esc, and its
    /// round magnifier made items in the » menu wait for more room than they needed before coming back.
    private func setSearchOpen(_ open: Bool) {
        guard open != searchOpen else { return }
        searchOpen = open
        guard let id = searchID, let index = toolbar.items.firstIndex(where: { Self.itemID($0.itemIdentifier) == id })
        else { return }
        applying = true
        defer { applying = false }
        closeSortMenu()
        toolbar.removeItem(at: index)
        toolbar.insertItem(withItemIdentifier: currentIdentifier(id), at: index)
        // The toolbar puts the new item's view in the window as it lays out: at once, so the field can take the
        // keyboard now and the change is drawn in one step.
        context?.window?.standardWindowButton(.closeButton)?.superview?.layoutSubtreeIfNeeded()
    }

    // MARK: Customizing

    func beginCustomizing() {
        guard !isCustomizing else { return }
        runCustomizationPalette(toolbar)
    }

    // MARK: Items

    func toolbar(
        _ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        guard let id = Self.itemID(itemIdentifier) else { return nil }
        let definition = ToolbarItems.definition(id)
        let item: NSToolbarItem
        if ToolbarItems.isSearchField(id), Self.isSearchFieldForm(itemIdentifier) {
            let search = NSSearchToolbarItem(itemIdentifier: itemIdentifier)
            if flag {
                // One field for both items: the other, on its way out, lets it go first.
                for case let other as NSSearchToolbarItem in toolbar.items where other.searchField === searchField {
                    other.searchField = NSSearchField()
                }
                search.searchField = searchField
                // Always its width: it never folds itself (`setSearchOpen`).
                NSLayoutConstraint.activate(searchFieldWidths)
                searchOpen = true
                // The ✕ keeps the keyboard in the field (TabSearch).
                search.resignsFirstResponderWithCancel = false
            }
            search.preferredWidthForSearchField = DesignTokens.toolbar.searchWidth
            item = search
        } else if ToolbarItems.isSearchField(id) {
            // Folded: a magnifier button like the others, which opens the field; the same in the customizing sheet.
            item = NSToolbarItem(itemIdentifier: itemIdentifier)
            let magnifier = ToolbarButton(
                icon: .search, label: SearchBarText.fieldPlaceholder, identifier: flag ? "toolbar.search.folded" : "")
            if flag {
                magnifier.onClick = { [weak self] in self?.beginSearch() }
                searchOpen = false
            }
            item.view = magnifier
        } else {
            item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.view = flag ? liveView(id) : makeView(id, wired: false)
            // The title is plain text in the band, not on the glass the system puts behind the other items.
            if id == .title { item.isBordered = false }
        }
        item.label = definition.label
        item.paletteLabel = definition.label
        item.autovalidates = false
        // The other items go to the » menu first; the required ones, the clipboard and Undo History last, and the
        // search item after them all, as ⌘F needs it on the toolbar: the system keeps the field so of itself, and the
        // magnifier is told.
        item.visibilityPriority =
            ToolbarItems.isSearchField(id) ? .user : definition.highPriority ? .high : .standard
        if flag, let context { refresh(item, id, context.commandAvailability()) }
        return item
    }

    private func liveView(_ id: ToolbarItemID) -> NSView {
        if let view = views[id] { return view }
        let view = makeView(id, wired: true)
        views[id] = view
        return view
    }

    /// An item's view; `wired` is false for the copy the system shows in its sheet, which does nothing.
    private func makeView(_ id: ToolbarItemID, wired: Bool) -> NSView {
        let definition = ToolbarItems.definition(id)
        switch id {
        case .title:
            let title = ToolbarTitleView()
            title.translatesAutoresizingMaskIntoConstraints = false
            title.heightAnchor.constraint(equalToConstant: ToolbarTitleView.height).isActive = true
            let minWidth = DesignTokens.toolbar.titleMinWidth
            if wired {
                // The room the title is left decides whether Search is open.
                title.onLayout = { [weak self] in self?.scheduleSearchWidth() }
                title.widthAnchor.constraint(greaterThanOrEqualToConstant: minWidth).isActive = true
                // As wide as the band lets it be, below every priority the toolbar lays its items out with.
                let fill = title.widthAnchor.constraint(equalToConstant: Self.titleFillWidth)
                fill.priority = NSLayoutConstraint.Priority(1)
                fill.isActive = true
                title.activity.onClick = { [weak self, weak title] in
                    guard let ring = title?.activity, let tab = self?.context as? MainWindowController else { return }
                    tab.activityUI.toggle(from: ring)
                }
            } else {
                title.widthAnchor.constraint(equalToConstant: minWidth).isActive = true
                title.field.stringValue = definition.label
            }
            return title
        case .view:
            let switcher = ToolbarViewSwitch()
            if wired {
                switcher.onChoose = { [weak self] mode in
                    self?.context?.perform(Self.viewCommand(mode))
                    // A choice that did nothing puts the segment back.
                    self?.refreshStates()
                }
            }
            return switcher
        case .clipboard:
            let button = ToolbarClipboardButton()
            if wired {
                button.onClick = { [weak self, weak button] in
                    guard let button, let tab = self?.context as? MainWindowController else { return }
                    tab.clipboardUI.toggle(from: button)
                }
            } else {
                button.setAccessibilityIdentifier("")
            }
            return button
        default:
            break
        }
        // Every item left is a button with an icon.
        guard let icon = definition.icon else { return NSView() }
        let identifier = wired ? "toolbar.\(id.rawValue)" : ""
        let button = ToolbarButton(icon: icon, label: Self.accessibilityLabel(id), identifier: identifier)
        if wired { wire(button, id) }
        return button
    }

    private func wire(_ button: ToolbarButton, _ id: ToolbarItemID) {
        switch id {
        case .back, .forward:
            let back = id == .back
            button.onPress = { [weak self, weak button] in
                guard let self, let button else { return }
                self.openedByHold = false
                self.holdTimer?.cancel()
                self.holdTimer = self.timers.schedule(after: Self.historyHoldSeconds) { [weak self, weak button] in
                    guard let self, let button else { return }
                    self.holdTimer = nil
                    self.openedByHold = true
                    self.showHistoryMenu(back: back, from: button)
                }
            }
            button.onRelease = { [weak self] _ in self?.cancelHold() }
            button.onClick = { [weak self, weak button] in
                guard let self, let button else { return }
                if self.openedByHold {
                    self.openedByHold = false
                    return
                }
                if AppMenuPresenter.shared.isOpen(from: button) {
                    AppMenuPresenter.shared.close()
                    return
                }
                self.context?.perform(back ? .goBack : .goForward)
            }
            button.onRightClick = { [weak self, weak button] in
                guard let self, let button else { return }
                self.cancelHold()
                self.showHistoryMenu(back: back, from: button)
            }
        case .viewMenu:
            button.onClick = { [weak self, weak button] in
                guard let self, let button else { return }
                self.toggleMenu(from: button) { self.viewModeMenu(anchor: button) }
            }
        case .sort:
            button.onClick = { [weak self, weak button] in
                guard let self, let button else { return }
                self.toggleMenu(from: button) { self.sortMenu(anchor: button) }
            }
        case .groupBy:
            button.onClick = { [weak self, weak button] in
                guard let self, let button else { return }
                self.toggleMenu(from: button) { self.groupByMenu(anchor: button) }
            }
        case .viewOptions:
            button.onClick = { [weak self, weak button] in
                guard let self, let button else { return }
                self.toggleMenu(from: button) { self.viewOptionsMenu(anchor: button) }
            }
        case .folderTreeOptions:
            button.onClick = { [weak self, weak button] in
                guard let self, let button else { return }
                self.toggleMenu(from: button) { self.folderTreeOptionsMenu(anchor: button) }
            }
        case .theme:
            button.onClick = { [weak self, weak button] in
                guard let self, let button else { return }
                self.toggleMenu(from: button) { self.themeMenu(anchor: button) }
            }
        case .undo: button.onClick = { [weak self] in self?.performFileUndo(.undo) }
        case .redo: button.onClick = { [weak self] in self?.performFileUndo(.redo) }
        case .undoHistory:
            button.onClick = { [weak self, weak button] in
                guard let button, let tab = self?.context as? MainWindowController else { return }
                tab.undoHistoryUI.toggle(from: button)
            }
        case .share:
            // The popover hangs from the button.
            button.onClick = { [weak self, weak button] in
                guard let button, let tab = self?.context as? MainWindowController else { return }
                tab.shareSelection(from: button)
            }
        case .up: button.onClick = { [weak self] in self?.context?.goToParentFolder() }
        case .foldersFirst: button.onClick = { [weak self] in self?.context?.perform(.toggleFoldersFirst) }
        case .hidden: button.onClick = { [weak self] in self?.context?.perform(.toggleHiddenFiles) }
        case .filters: button.onClick = { [weak self] in self?.context?.perform(.toggleFilterBar) }
        case .folderTree: button.onClick = { [weak self] in self?.context?.perform(.toggleFolderTree) }
        case .infoPanel: button.onClick = { [weak self] in self?.context?.perform(.toggleInfoPanel) }
        case .twoPanes: button.onClick = { [weak self] in self?.context?.perform(.toggleTwoPanes) }
        case .infoRow: button.onClick = { [weak self] in self?.context?.perform(.toggleInfoRow) }
        default:
            if let command = ToolbarItems.definition(id).commandType {
                button.onClick = { [weak self] in self?.context?.perform(command) }
            }
        }
    }

    static func viewCommand(_ mode: ExplorerViewMode) -> AppCommand {
        switch mode {
        case .icons: .viewAsIcons
        case .details: .viewAsDetails
        case .list: .viewAsList
        case .previewGrid: .viewAsPreviewGrid
        case .previewRows: .viewAsPreviewRows
        }
    }

    /// The view's symbol, the one its segment of the view switch shows.
    static func viewIcon(_ mode: ExplorerViewMode) -> CommandIcon {
        ToolbarViewSwitch.modes.first { $0.0 == mode }?.1 ?? .viewAs
    }

    /// The buttons' accessibility labels.
    static func accessibilityLabel(_ id: ToolbarItemID) -> String {
        switch id {
        case .back: "Back"
        case .forward: "Forward"
        case .up: "Enclosing Folder"
        case .viewMenu: "View Mode"
        case .sort: "Sort By"
        case .groupBy: "Group By"
        case .viewOptions: "View Options"
        case .folderTreeOptions: "Folder Tree Options"
        case .foldersFirst: "Folders First"
        case .hidden: "Hidden Files"
        case .filters: "Filters"
        case .folderTree: "Folder Tree"
        case .infoPanel: "Info Panel"
        case .twoPanes: "Two Panes"
        case .infoRow: "Info Row"
        case .theme: "Choose theme"
        default: ToolbarItems.definition(id).label
        }
    }

    // MARK: The » menu's entries

    /// What an entry of the » menu runs, and whether it can.
    final class OverflowAction: NSObject {
        let enabled: Bool
        let run: () -> Void

        init(enabled: Bool, run: @escaping () -> Void) {
            self.enabled = enabled
            self.run = run
        }
    }

    func overflowItem(
        _ title: String, checked: Bool = false, enabled: Bool = true, run: @escaping () -> Void
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(runOverflowItem(_:)), keyEquivalent: "")
        item.target = self
        item.state = checked ? .on : .off
        item.representedObject = OverflowAction(enabled: enabled, run: run)
        return item
    }

    @objc private func runOverflowItem(_ sender: NSMenuItem) {
        (sender.representedObject as? OverflowAction)?.run()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        // A dialog's scrim covers the » button: nothing in its menu runs, whatever got the menu open.
        if let window = context?.window, DialogScrim.front(in: window) != nil { return false }
        return (menuItem.representedObject as? OverflowAction)?.enabled ?? true
    }
}
