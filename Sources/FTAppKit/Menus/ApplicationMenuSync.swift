import AppKit
import FTFoundation
import FTOperations

/// What the file undo history says Undo and Redo would do.
struct UndoHistoryMenu: Equatable, Sendable {
    var undo: String?
    var redo: String?
    var cantUndo: Bool

    init(undo: String? = nil, redo: String? = nil, cantUndo: Bool = false) {
        self.undo = undo
        self.redo = redo
        self.cantUndo = cantUndo
    }

    /// What the file history's `menu()` says.
    init(_ labels: UndoMenuLabels) {
        self.init(undo: labels.undo, redo: labels.redo, cantUndo: labels.cantUndo)
    }

    /// Posted (on the main thread) each time the file history changes, with what it says now in `userInfo["menu"]`.
    static let changed = Notification.Name("FileTrailUndoHistoryChanged")

    /// Tells every menu what the history says now (`undoHistory.onChange` → `setUndoHistory`).
    @MainActor
    static func post(_ labels: UndoMenuLabels) {
        NotificationCenter.default.post(name: changed, object: nil, userInfo: ["menu": UndoHistoryMenu(labels)])
    }
}

/// A built menu's items by id, for the states to be applied to.
@MainActor
final class MenuItemIndex {
    let built: BuiltApplicationMenu
    private let router: MenuCommandRouter

    init(_ built: BuiltApplicationMenu, router: MenuCommandRouter) {
        self.built = built
        self.router = router
    }

    func item(_ id: String) -> NSMenuItem? { built.itemsByID[id] }

    /// The `ApplicationMenu.ItemControl` of the item with this id.
    nonisolated func control(_ id: String) -> Control? {
        MainActor.assumeIsolated {
            guard let item = built.itemsByID[id] else { return nil }
            return Control(item: item, id: id, router: router)
        }
    }

    /// One item as `ApplicationMenu.apply` sets it. Everything here runs on the main actor: the menu is only ever
    /// synced from there.
    final class Control: ApplicationMenu.ItemControl, @unchecked Sendable {
        private nonisolated(unsafe) let item: NSMenuItem
        private let router: MenuCommandRouter
        private let id: String

        init(item: NSMenuItem, id: String, router: MenuCommandRouter) {
            self.item = item
            self.id = id
            self.router = router
        }

        var isEnabled: Bool {
            get { MainActor.assumeIsolated { !router.disabledItemIDs.contains(id) } }
            set {
                MainActor.assumeIsolated {
                    router.setItem(id, enabled: newValue)
                    item.isEnabled = newValue
                }
            }
        }

        var isChecked: Bool {
            get { MainActor.assumeIsolated { item.state == .on } }
            set { MainActor.assumeIsolated { item.state = newValue ? .on : .off } }
        }

        var title: String {
            get { MainActor.assumeIsolated { item.title } }
            set { MainActor.assumeIsolated { item.title = newValue } }
        }

        var subtitle: String {
            get { MainActor.assumeIsolated { item.subtitle ?? "" } }
            set { MainActor.assumeIsolated { item.subtitle = newValue.isEmpty ? nil : newValue } }
        }
    }
}

/// What the application menu shows: the state of the explorer window it acts on (the focused one, the one in front
/// while another window has the keyboard, or with no window focused the one in front while it is on screen), and what
/// Undo and Redo would do. The menu is one for the whole app and is built by the host.
@MainActor
final class ApplicationMenuSync {
    struct Dependencies {
        var windows: any ExplorerWindowListing
        /// The window that has the keyboard, of any kind; nil when the app has none.
        var focusedWindow: () -> NSWindow?
        /// The menu as it is now, or none before it has been built.
        var menu: () -> MenuItemIndex?
        /// Runs `work` once the task that asked for it is done.
        var afterCurrentTask: (@escaping @MainActor () -> Void) -> Void = { work in
            DispatchQueue.main.async { MainActor.assumeIsolated { work() } }
        }
        /// Told the state the menu was just brought up to date with.
        var afterSync: (ApplicationMenuState) -> Void = { _ in }
    }

    private let dependencies: Dependencies
    /// What each explorer window last said the menu should show, by window id.
    private var states: [Int: ApplicationMenuState] = [:]
    /// What the history says Undo and Redo would do.
    private var undoHistory = UndoHistoryMenu()
    /// Whether the menu is to be brought up to date with the history once the task that changed it is done.
    private var undoRefreshQueued = false
    private var historyObserver: (any NSObjectProtocol)?

    init(_ dependencies: Dependencies) {
        self.dependencies = dependencies
        // The file history's labels, as it changes.
        historyObserver = NotificationCenter.default.addObserver(
            forName: UndoHistoryMenu.changed, object: nil, queue: .main
        ) { [weak self] notification in
            guard let menu = notification.userInfo?["menu"] as? UndoHistoryMenu else { return }
            MainActor.assumeIsolated { self?.setUndoHistory(menu) }
        }
    }

    isolated deinit {
        if let historyObserver { NotificationCenter.default.removeObserver(historyObserver) }
    }

    /// What an explorer window says the menu should show; other windows are not heard.
    func setWindowState(windowID: Int?, _ state: ApplicationMenuState) {
        guard let windowID, dependencies.windows.handle(windowID: windowID) != nil, states[windowID] != state else {
            return
        }
        states[windowID] = state
        sync()
    }

    /// The menu is about to be used: what the window it acts on can do now, and which window has the keyboard,
    /// whatever has changed without saying so (a dialog, a sheet, the keyboard back in an explorer window the menu
    /// last saw as another).
    func readWindowState() {
        let current = currentExplorer()
        var changed = current.focus != appliedFocus
        if let entry = current.entry, let state = entry.currentMenuState, states[entry.windowID] != state {
            states[entry.windowID] = state
            changed = true
        }
        if changed { sync() }
    }

    /// The state an explorer window last reported (`.initial` before it has).
    func state(of target: ExplorerCommandTarget) -> ApplicationMenuState {
        states[target.handle.windowID] ?? .initial
    }

    /// A window opened or closed: what a closed one said is let go of. With the last one closed, Undo and Redo are no
    /// longer the files' and stop naming what they would do.
    func windowsChanged() {
        for windowID in Array(states.keys) where dependencies.windows.handle(windowID: windowID) == nil {
            states[windowID] = nil
        }
        sync()
    }

    /// The history changes as an operation ends, just before its window is told: the menu is brought up to date after
    /// that, once for all the changes made in the meantime.
    func setUndoHistory(_ history: UndoHistoryMenu) {
        undoHistory = history
        guard !undoRefreshQueued else { return }
        undoRefreshQueued = true
        dependencies.afterCurrentTask { [weak self] in
            self?.undoRefreshQueued = false
            self?.sync()
        }
    }

    /// The explorer window a menu command goes to: the focused window when it is one, else the one in front while
    /// Settings has the keyboard. With no window focused (every window minimized, say) it is the one in front only
    /// while it is on screen: a command must not act unseen on a minimized window's selection.
    func explorerFor(_ focusedWindow: NSWindow?) -> ExplorerCommandTarget? {
        if let focusedWindow, let entry = dependencies.windows.handle(for: focusedWindow) {
            return ExplorerCommandTarget(handle: entry, focused: true)
        }
        guard let front = dependencies.windows.front else { return nil }
        if focusedWindow == nil, !front.isOnScreen { return nil }
        return ExplorerCommandTarget(handle: front, focused: focusedWindow == nil)
    }

    /// Dims, checks and names the menu's items for the state the explorer window the menu acts on last reported,
    /// and for what Undo and Redo would do.
    func sync() {
        guard let menu = dependencies.menu() else { return }
        let current = currentExplorer()
        let facts = windowFacts(
            explorerFocused: current.focus.explorerFocused, otherWindowFocused: current.focus.otherWindowFocused)
        let state = current.entry.flatMap { states[$0.windowID] } ?? .initial
        ApplicationMenu.apply(ApplicationMenu.itemStates(state, window: facts)) { menu.control($0) }
        appliedFocus = current.focus
        dependencies.afterSync(state)
    }

    /// What the menu's items would show for `target` with the keyboard in it, as it is now: the command palette's
    /// list, read before the palette opens, as a dialog dims every command.
    func itemStates(for target: ExplorerCommandTarget) -> [ApplicationMenuItemState] {
        let state = target.handle.currentMenuState ?? states[target.handle.windowID] ?? .initial
        return ApplicationMenu.itemStates(state, window: windowFacts(explorerFocused: true, otherWindowFocused: false))
    }

    private func windowFacts(explorerFocused: Bool, otherWindowFocused: Bool) -> ApplicationMenu.WindowFacts {
        ApplicationMenu.WindowFacts(
            explorerFocused: explorerFocused, explorerWindowCount: dependencies.windows.count,
            otherWindowFocused: otherWindowFocused,
            // "Can't Undo" stays on: choosing it says which operation can't be undone, and why.
            undoAvailable: (undo: undoHistory.undo != nil || undoHistory.cantUndo, redo: undoHistory.redo != nil),
            undoLabels: ApplicationMenu.undoLabels(
                undo: undoHistory.undo, redo: undoHistory.redo, cantUndo: undoHistory.cantUndo))
    }

    /// Which explorer window the menu acts on and where the keyboard is, as the menu was last brought up to date for.
    private struct Focus: Equatable {
        var windowID: Int?
        var explorerFocused: Bool
        var otherWindowFocused: Bool
    }

    /// What the last `sync` applied; nil before the first.
    private var appliedFocus: Focus?

    /// The explorer window the menu shows, and whether it has the keyboard. With no window focused (the app is in the
    /// background) the front window's state stays while it is on screen; with every explorer window minimized or none
    /// open there is none to act on.
    private func currentExplorer() -> (entry: (any ExplorerWindowHandle)?, focus: Focus) {
        let focused = dependencies.focusedWindow()
        let focusedEntry = focused.flatMap { dependencies.windows.handle(for: $0) }
        let front = dependencies.windows.front
        let entry = focusedEntry ?? front
        let frontOnScreen = front?.isOnScreen ?? false
        return (
            entry,
            Focus(
                windowID: entry?.windowID,
                explorerFocused: focusedEntry != nil || (focused == nil && frontOnScreen),
                otherWindowFocused: focused != nil && focusedEntry == nil)
        )
    }
}
