import AppKit
import FTFoundation

/// Where an explorer command goes: the explorer window that has the keyboard, or the one in front while another
/// window (Settings) has it. `focused` says which of the two it is.
struct ExplorerCommandTarget {
    var handle: any ExplorerWindowHandle
    var focused: Bool
}

/// The target of every menu item of the application menu. A chosen item is sent to the explorer window it acts on, or
/// handled natively by the window that has the keyboard.
@MainActor
final class MenuCommandRouter: NSObject, NSMenuItemValidation {
    /// The explorer window a menu command goes to; see `ApplicationMenuSync.explorerFor`.
    var explorerFor: (NSWindow?) -> ExplorerCommandTarget? = { _ in nil }
    /// The window that has the keyboard.
    var focusedWindow: () -> NSWindow? = { NSApp.keyWindow }
    /// Whether a text field of the explorer window has the keyboard: the edit commands are then its own.
    var isTextEditing: (ExplorerCommandTarget) -> Bool = { _ in false }
    /// The event that chose the item: a held key's repeat says so.
    var currentEvent: () -> NSEvent? = { NSApp.currentEvent }
    /// Asked before the items are looked at, once for each event: the window says what it can do now.
    var beforeValidating: (() -> Void)?
    /// Asks the window that has the keyboard to do an edit command itself, through the responder chain: its own, for an
    /// action with no target goes to the key window, and the system may name none as the app comes to the front.
    var performNativeEdit: (Selector, NSWindow) -> Void = { selector, window in
        if window.firstResponder?.tryToPerform(selector, with: nil) != true {
            NSApp.sendAction(selector, to: nil, from: nil)
        }
    }

    /// About and Settings are windows of their own; the host opens them when it provides these.
    var onOpenAbout: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    /// Help's window, on a topic, opened from whichever window has the focus (Keyboard Shortcuts).
    var onOpenHelp: ((HelpTopicID?) -> Void)?
    /// File Trail Help: the guide on the web, in the browser.
    var onOpenOnlineHelp: (() -> Void)?
    /// A command chosen with no explorer window open (`ApplicationMenu.commandsWithoutExplorerWindow`).
    var onCommandWithoutExplorerWindow: ((AppCommand) -> Void)?
    /// New Window chosen while another window (Settings) has the keyboard: the host opens it beside the explorer window
    /// in front, which may not be able to take the command.
    var onNewWindowFromOtherWindow: (() -> Void)?
    /// A window view chosen in Layout, by its id: in a window of its own, or in place of the explorer window given
    /// (the item ⌥ shows), which has the keyboard. It opens with no explorer window open too.
    var onOpenWindowView: ((String, (any ExplorerWindowHandle)?) -> Void)?
    /// Manage Folder Views…, Manage Tab Views… or Manage Window Views…: the Views window, on that pane.
    var onManageViews: ((ViewsWindowPane) -> Void)?
    /// View ▸ Command Palette…: the menu opens it over the explorer window, or closes it when it is up.
    var onShowCommandPalette: (() -> Void)?

    /// The ids of the items the explorer window's state dims. AppKit asks `validateMenuItem` for each as it opens.
    private(set) var disabledItemIDs: Set<String> = []

    func setItem(_ id: String, enabled: Bool) {
        if enabled { disabledItemIDs.remove(id) } else { disabledItemIDs.insert(id) }
    }

    /// A new menu starts with every item on.
    func resetEnabled() { disabledItemIDs = [] }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        let event = NSApp.currentEvent
        if event == nil || event !== lastValidatedEvent {
            lastValidatedEvent = event
            beforeValidating?()
        }
        guard let id = menuItem.identifier?.rawValue else { return true }
        // A template's item is on where New File ▸ Text File is: the folder on screen takes a new file.
        if ApplicationMenu.templateItem(id) != nil {
            return !disabledItemIDs.contains(AppCommand.newTextFile.rawValue)
        }
        return !disabledItemIDs.contains(id)
    }

    private weak var lastValidatedEvent: NSEvent?

    // MARK: Choosing

    /// The action of every item of the application menu.
    @objc func chooseMenuItem(_ sender: NSMenuItem) {
        choose(itemID: sender.identifier?.rawValue ?? "")
    }

    /// Carries out the item with this id, as a click on it does.
    func choose(itemID: String) {
        switch itemID {
        case ApplicationMenuBuilder.aboutItemID:
            if let onOpenAbout { onOpenAbout() } else { NSApp.orderFrontStandardAboutPanel(nil) }
        case ApplicationMenuBuilder.settingsItemID:
            if let onOpenSettings { onOpenSettings() } else { send(.openSettings, focusedWindow: focusedWindow()) }
        case ApplicationMenu.manageTabViewsItemID:
            onManageViews?(.tabViews)
        case ApplicationMenu.manageWindowViewsItemID:
            onManageViews?(.windowViews)
        case ApplicationMenuBuilder.commandPaletteItemID:
            onShowCommandPalette?()
        default:
            if let view = ApplicationMenu.windowViewItem(itemID) {
                openWindowView(view.windowViewID, inThisWindow: view.inThisWindow)
                return
            }
            if let id = ApplicationMenu.tabViewItem(itemID) {
                // To the tab of the explorer window that has the keyboard.
                guard let target = explorerFor(focusedWindow()), target.focused,
                    let controller = target.handle.window?.windowController as? MainWindowController
                else {
                    NSSound.beep()
                    return
                }
                controller.applyTabView(id: id)
                return
            }
            if let template = ApplicationMenu.templateItem(itemID) {
                // In the explorer window that has the keyboard, as New File ▸ Text File.
                guard let target = explorerFor(focusedWindow()), target.focused,
                    let controller = target.handle.window?.windowController as? MainWindowController
                else { return }
                controller.newFileFromTemplate(named: template)
                return
            }
            guard let command = AppCommand(rawValue: itemID) else { return }
            send(command, focusedWindow: focusedWindow())
        }
    }

    private func openWindowView(_ id: String, inThisWindow: Bool) {
        // A held key opens it once.
        if let event = currentEvent(), event.type == .keyDown, event.isARepeat { return }
        // In this window only when an explorer window has the keyboard: not one behind Settings.
        let target = explorerFor(focusedWindow())
        let window = inThisWindow && target?.focused == true ? target?.handle : nil
        if inThisWindow, window == nil {
            NSSound.beep()
            return
        }
        onOpenWindowView?(id, window)
    }

    static func nativeEditSelector(_ command: AppCommand) -> Selector? {
        switch command {
        case .undo: Selector(("undo:"))
        case .redo: Selector(("redo:"))
        case .editCut: #selector(NSText.cut(_:))
        case .editCopy: #selector(NSText.copy(_:))
        case .editPaste: #selector(NSText.paste(_:))
        case .editSelectAll: #selector(NSResponder.selectAll(_:))
        default: nil
        }
    }

    func send(_ command: AppCommand, focusedWindow focused: NSWindow?) {
        if command == .openHelp, let onOpenOnlineHelp {
            onOpenOnlineHelp()
            return
        }
        if command == .openKeyboardShortcuts, let onOpenHelp {
            onOpenHelp(.shortcuts)
            return
        }
        // The menu is shared by every window. When another window (Settings) is focused, edit commands act on its
        // focused text field natively and explorer commands do not apply.
        let target = explorerFor(focused)
        if target == nil, ApplicationMenu.commandsWithoutExplorerWindow.contains(command) {
            onCommandWithoutExplorerWindow?(command)
            return
        }
        if let focused, !(target?.focused ?? false) {
            if let selector = Self.nativeEditSelector(command) {
                performNativeEdit(selector, focused)
            }
            // Only the explorer has tabs; ⌘W in any other window closes that window.
            if command == .closePane || command == .closeTab {
                focused.performClose(nil)
            }
            if command == .newWindow {
                onNewWindowFromOtherWindow?()
            }
            return
        }
        guard let target else { return }
        // A text field of the explorer window has the keyboard: Cut, Copy, Paste, Undo and the like are its own.
        // In the tab's own window, or a window that is part of it (the Info panel's, a popover's) that has the keyboard.
        if isTextEditing(target), let selector = Self.nativeEditSelector(command),
            let window = focused ?? target.handle.window
        {
            performNativeEdit(selector, window)
            return
        }
        // A held shortcut key repeats the menu item; the ones that start a write run once per press. Only
        // here: a text field keeps repeating its own Paste, above.
        if let event = currentEvent(), event.type == .keyDown,
            !WriteStartingShortcuts.runs(command.rawValue, isRepeat: event.isARepeat)
        {
            return
        }
        target.handle.perform(command)
    }
}
