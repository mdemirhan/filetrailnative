import AppKit
import FTFoundation

/// The menu bar of the app: builds it from the command table and the shortcuts chosen in Settings, keeps it in step
/// with the explorer window it acts on and with what Undo and Redo would do, and builds it again when the shortcuts or
/// the text editor change.
@MainActor
public final class MainMenu {
    let router = MenuCommandRouter()
    private(set) var sync: ApplicationMenuSync!
    private(set) var built: BuiltApplicationMenu?
    private var index: MenuItemIndex?
    private var observers: [any NSObjectProtocol] = []

    /// The keys chosen in Settings → Shortcuts, and the text editor Settings → Files names. Read at every build.
    var shortcuts: () -> ShortcutBindings = { ShortcutCommands.defaultBindings }
    var textEditorName: () -> String? = { nil }
    /// What Return does in each view: Rename shows ↩ while Return renames in the view the window in front shows.
    var returnKeyAction: (OpeningViews) -> ReturnKeyAction = { _ in .rename }
    /// The view the menu was last built for, the window in front's; the file views before any window followed.
    private var builtMode = ExplorerViewMode.list
    /// What the startup disk is called, which Go names; the menu is built again when it is renamed.
    var startupDiskName: () -> String = { StartupDisk.shared.name }
    /// The tab views and window views Layout lists; the menu is built again when they change.
    var tabViews: () -> [SavedViewMenuEntry] = { [] }
    var windowViews: () -> [SavedViewMenuEntry] = { [] }
    /// The files of the Templates folder File ▸ New File lists; the menu is built again when they change.
    var templates: () -> [String] = { [] }
    /// The tag each tag key puts on, which the palette lists them by.
    var tagKeys: () -> TagKeyTags = { [:] }
    /// The commands run from the command palette, the last first, and what to do when one is run (the app's state
    /// file keeps them).
    var recentCommands: () -> [String] = { [] }
    var recordCommand: (String) -> Void = { _ in }
    private var renameObserver: (any NSObjectProtocol)?

    /// `focusedWindow` is the window that has the keyboard; a test whose windows are never shown names its own.
    init(windows: any ExplorerWindowListing, focusedWindow: @escaping () -> NSWindow? = { NSApp.keyWindow }) {
        sync = ApplicationMenuSync(
            .init(
                windows: windows, focusedWindow: focusedWindow, menu: { [weak self] in self?.index },
                afterSync: { [weak self] state in self?.follow(state.viewMode) }))
        router.focusedWindow = focusedWindow
        router.explorerFor = { [weak sync] window in sync?.explorerFor(window) }
        router.isTextEditing = { [weak sync] target in sync?.state(of: target).textEditing ?? false }
        router.beforeValidating = { [weak sync] in sync?.readWindowState() }
        router.onShowCommandPalette = { [weak self] in self?.toggleCommandPalette() }
        // A key of the palette's that the menu doesn't listen for (a second key, one with no ⌘ or ⌃) comes by the window.
        MainWindowController.showCommandPalette = { [weak self] in self?.toggleCommandPalette() }
    }

    // MARK: Command palette

    /// ⇧⌘P: the palette over the explorer window that has the keyboard, or closed when it is up there. From another
    /// window (Settings, Help) the explorer window in front comes forward and opens it; with none, or with a dialog
    /// up, it beeps.
    func toggleCommandPalette() {
        let focused = router.focusedWindow()
        guard let target = sync.explorerFor(focused) ?? sync.explorerFor(nil),
            let window = target.handle.window, let controller = window.windowController as? MainWindowController
        else {
            NSSound.beep()
            return
        }
        if let box = controller.commandPaletteBox {
            box.onClose()
            return
        }
        if !target.focused || focused !== window {
            window.makeKeyAndOrderFront(nil)
        }
        let bindings = shortcuts()
        let entries = commandPaletteEntries(for: ExplorerCommandTarget(handle: target.handle, focused: true), bindings)
        let ownKeys = bindings[.showCommandPalette] ?? []
        let opened = controller.presentCommandPalette(entries, recent: recentCommands(), ownKeys: ownKeys) {
            [weak self, weak controller] entry in
            guard let self, let controller else { return }
            self.recordCommand(entry.id)
            // Once the key that chose it is done with, as a menu item runs after its menu has closed.
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.runPaletteCommand(entry, in: controller) }
            }
        }
        if opened == nil { NSSound.beep() }
    }

    /// Every command as the palette lists it for `target`: what the menu would show with the keyboard there, the menu's
    /// titles, the keys and the workspaces.
    func commandPaletteEntries(for target: ExplorerCommandTarget, _ bindings: ShortcutBindings)
        -> [CommandPaletteEntry]
    {
        let states = sync.itemStates(for: target)
        var titles = (built?.itemsByID ?? [:]).mapValues(\.title)
        for state in states {
            if let title = state.title { titles[state.id] = title }
        }
        var entries = CommandPalette.entries(
            bindings: bindings, states: Dictionary(states.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }),
            menuTitles: titles,
            tabViews: tabViews().map { CommandPaletteSavedView(id: $0.id, name: $0.name) },
            windowViews: windowViews().map { CommandPaletteSavedView(id: $0.id, name: $0.name) },
            templates: templates(), tagKeys: tagKeys())
        // A tag key is on where its key acts: what the window says it would tag now (the Viewer view's candidate or
        // active picture, which no menu item's state covers, among them).
        if let tab = target.handle as? MainWindowController {
            let canTag = tab.tagKeyCanRun
            let slots = Set(TagKeys.slotCommands.map(\.rawValue))
            for index in entries.indices where slots.contains(entries[index].id) { entries[index].enabled = canTag }
            // A viewer's command is on where a viewer would act on it now: J over a RAW, Save with edits.
            for index in entries.indices {
                guard case .windowKey(let id) = entries[index].run, let can = tab.paletteKeyCommandCanRun(id) else {
                    continue
                }
                entries[index].enabled = can
            }
        }
        return entries
    }

    /// Runs a command chosen in the palette, as its menu item, its key or the system's own item would.
    func runPaletteCommand(_ entry: CommandPaletteEntry, in controller: MainWindowController) {
        let window = controller.window
        switch entry.run {
        case .menuItem(let id): router.choose(itemID: id)
        case .windowKey(let id):
            // Nothing selected to open, or the keyboard in neither pane: it says so, as a dimmed row does.
            if !controller.runPaletteKeyCommand(id) { NSSound.beep() }
        case .system(let item):
            switch item {
            // The window with every tab of it, as File ▸ Close Window: a plain close would close the tab in front.
            case .closeWindow:
                if let group = controller.group { group.closeAsCloseButton() } else { window?.performClose(nil) }
            case .minimize: window?.performMiniaturize(nil)
            case .zoom: window?.performZoom(nil)
            case .fullScreen: window?.toggleFullScreen(nil)
            case .bringAllToFront: NSApp.arrangeInFront(nil)
            case .hide: NSApp.hide(nil)
            case .hideOthers: NSApp.hideOtherApplications(nil)
            case .showAll: NSApp.unhideAllApplications(nil)
            case .quit: NSApp.terminate(nil)
            }
        }
    }

    /// The window actions of the menu: About, Settings, Help and the windows the Go menu and New Window open with
    /// none open. The Settings, Help and About windows and the window controller plug in here.
    func connect(
        openAbout: (() -> Void)? = nil, openSettings: (() -> Void)? = nil, openHelp: ((HelpTopicID?) -> Void)? = nil,
        openOnlineHelp: (() -> Void)? = nil,
        openWindowFor: @escaping (AppCommand) -> Void, openNewWindowFromFront: @escaping () -> Void,
        openWindowView: ((String, (any ExplorerWindowHandle)?) -> Void)? = nil,
        manageViews: ((ViewsWindowPane) -> Void)? = nil
    ) {
        router.onOpenWindowView = openWindowView
        router.onManageViews = manageViews
        router.onOpenAbout = openAbout
        router.onOpenSettings = openSettings
        router.onOpenHelp = openHelp
        router.onOpenOnlineHelp = openOnlineHelp
        // With no window open or on screen, the Go menu's places open one. New Window opens one on the front window's
        // folder, a minimized window's too.
        router.onCommandWithoutExplorerWindow = { command in
            if command == .newWindow { openNewWindowFromFront() } else { openWindowFor(command) }
        }
        router.onNewWindowFromOtherWindow = openNewWindowFromFront
    }

    /// The window in front shows `mode`: built again if Return does something else there, so Rename shows ↩ only
    /// where Return renames. Settings sets Return apart for Previews; in the Viewer view Return is the file's.
    private func follow(_ mode: ExplorerViewMode) {
        let before = shownReturn
        builtMode = mode
        guard shownReturn != before else { return }
        DispatchQueue.main.async { [weak self] in MainActor.assumeIsolated { self?.build() } }
    }

    /// What Return does in the view the menu is built for: Settings' choice for its views, the file's in the Viewer
    /// view.
    private var shownReturn: ReturnKeyAction {
        builtMode == .viewer ? .viewer : returnKeyAction(OpeningViews(builtMode))
    }

    /// Builds the menu with the shortcuts and the text editor chosen in Settings and sets it as the menu bar; called
    /// again when they change.
    func build() {
        let result = ApplicationMenuBuilder.build(
            target: router,
            options: ApplicationMenuOptions(
                shortcuts: shortcuts(), textEditorName: textEditorName(), returnKeyAction: shownReturn,
                startupDiskName: startupDiskName(),
                tabViews: tabViews(), windowViews: windowViews(), templates: templates()))
        built = result
        index = MenuItemIndex(result, router: router)
        // The enabled flags belong to the old items; the new ones start on.
        router.resetEnabled()
        NSApp.mainMenu = result.menu
        NSApp.servicesMenu = result.servicesMenu
        NSApp.windowsMenu = result.windowsMenu
        NSApp.helpMenu = result.helpMenu
        sync.sync()
        if renameObserver == nil {
            renameObserver = NotificationCenter.default.addObserver(
                forName: StartupDisk.nameChanged, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.build() }
            }
        }
    }

    /// While Settings has the keyboard the explorer's commands do not apply, and its Undo is its text fields'. A
    /// window that loses the keyboard may leave none with it (Settings closed, a window minimized): the menu then acts
    /// on the window in front only while it is on screen.
    func observeFocus() {
        let center = NotificationCenter.default
        func refresh(_ name: Notification.Name, later: Bool) -> any NSObjectProtocol {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    if later {
                        // The focus has moved on once this notification's turn is over.
                        DispatchQueue.main.async { MainActor.assumeIsolated { self?.sync.sync() } }
                    } else {
                        self?.sync.sync()
                    }
                }
            }
        }
        observers = [
            refresh(NSWindow.didBecomeKeyNotification, later: false),
            refresh(NSWindow.didResignKeyNotification, later: true),
            refresh(NSWindow.didMiniaturizeNotification, later: true),
            refresh(NSWindow.didDeminiaturizeNotification, later: true),
        ]
    }
}
