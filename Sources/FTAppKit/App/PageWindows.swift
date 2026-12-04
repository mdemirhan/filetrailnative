import AppKit
import FTFileSystem
import FTFoundation

/// The windows of the app that are not explorer windows: Settings, Help, About and the first launch's Welcome. Each is
/// one at a time: asking again shows and focuses the one open.
@MainActor
public final class PageWindows {
    private let model: AppearanceModel
    private let preferences: () -> AppPreferences
    private var settings: SettingsWindowController?
    private var help: HelpWindowController?
    private var about: AboutWindowController?
    private var welcome: WelcomeWindowController?
    /// The topic Help was left on, for the next time it opens.
    public private(set) var lastHelpTopic: HelpTopicID?

    /// The tab Settings was left on, for this session only (`lastSettingsTab`).
    public private(set) var lastSettingsTab: SettingsTab?
    /// Opens Settings on the Shortcuts tab, for Help's "Customize…".
    public lazy var openSettingsOnShortcuts: () -> Void = { [weak self] in self?.openSettings(tab: .shortcuts) }
    /// Reads the preferences Settings shows; throws when they can't be read.
    public var loadPreferences: (() throws -> AppPreferences)?
    /// Changes the app's preferences as Settings edits them, and tells every window.
    public var updatePreferences: (_ change: (inout AppPreferences) -> Void) -> Void = { _ in }
    /// The pickers and checks Settings uses (tests replace them).
    var settingsServices = SettingsServices()
    /// The About window's links and clipboard.
    public var aboutActions = AboutActions()
    public var readAboutInfo: () -> AboutInfo? = { AboutInfoReader.read() }
    /// Opens a page in the browser: the guide on the web (tests put their own, so nothing opens).
    public var openURL: @MainActor (URL) -> Void = { NSWorkspace.shared.open($0) }
    /// Off, its windows are made and read but never go on screen (the windowless tests, as `ExplorerWindows`').
    var presentsWindows = true

    public init(model: AppearanceModel = .shared, preferences: @escaping () -> AppPreferences) {
        self.model = model
        self.preferences = preferences
    }

    // MARK: Windows on screen

    public var settingsWindow: SettingsWindowController? { settings }
    public var helpWindow: HelpWindowController? { help }
    public var aboutWindow: AboutWindowController? { about }
    public var welcomeWindow: WelcomeWindowController? { welcome }

    // MARK: Settings

    /// Settings opens on the tab asked for, or the one it was left on; one already open shows and focuses it, on the tab
    /// asked for if any. `shortcutGroup`: the group of Settings → Shortcuts scrolled to the top (Tags, from the Tags
    /// menus' line).
    public func openSettings(tab: SettingsTab? = nil, shortcutGroup: ShortcutGroup? = nil) {
        if let settings {
            if let tab { settings.show(tab: tab) }
            if let shortcutGroup { settings.show(shortcutGroup: shortcutGroup) }
            settings.present()
            return
        }
        let read = loadPreferences ?? { [preferences] in preferences() }
        let opening = tab ?? lastSettingsTab ?? .general
        let controller = SettingsWindowController(
            tab: opening, load: read,
            update: { [weak self] change in self?.updatePreferences(change) }, services: settingsServices,
            model: model)
        controller.onTabChange = { [weak self] in self?.lastSettingsTab = $0 }
        controller.onClose = { [weak self, weak controller] in
            if let controller { self?.lastSettingsTab = controller.activeTab }
            self?.settings = nil
        }
        lastSettingsTab = opening
        settings = controller
        controller.ordersWindow = presentsWindows
        if let shortcutGroup { controller.show(shortcutGroup: shortcutGroup) }
        controller.present()
    }

    // MARK: Help

    /// The keys the commands have now (Settings → Shortcuts), and what Return does.
    func shortcutDisplay(_ preferences: AppPreferences) -> ShortcutDisplay {
        ShortcutDisplay(
            shortcuts: ShortcutCommands.resolve(preferences.shortcutOverrides),
            returnKeyAction: preferences.returnKeyActionForHelp)
    }

    /// Help opens on the topic asked for, or the one it was left on; one already open shows and focuses it, on the
    /// topic asked for if any.
    public func openHelp(topic: HelpTopicID? = nil) {
        if let help {
            if let topic { help.show(topic: topic) }
            help.present()
            return
        }
        let controller = HelpWindowController(
            shortcuts: shortcutDisplay(preferences()), topic: topic ?? lastHelpTopic ?? .navigation,
            onTopicChange: { [weak self] in self?.lastHelpTopic = $0 },
            onCustomize: { [weak self] in
                self?.openSettingsOnShortcuts()
            }, model: model)
        controller.helpView.onOpenGuide = { [weak self] topic in self?.openURL(HelpSite.url(for: topic)) }
        controller.onClose = { [weak self] in self?.help = nil }
        help = controller
        controller.ordersWindow = presentsWindows
        controller.present()
    }

    /// File Trail Help: the guide on the web, in the browser.
    public func openOnlineHelp() {
        openURL(HelpSite.url)
    }

    // MARK: Welcome

    /// The window of the first launch: a few things to try, with the keys they have, and the way to the guide.
    public func openWelcome() {
        if let welcome {
            welcome.present()
            return
        }
        let controller = WelcomeWindowController(
            shortcuts: shortcutDisplay(preferences()),
            openGuide: { [weak self] in self?.openOnlineHelp() }, model: model)
        controller.onClose = { [weak self] in self?.welcome = nil }
        welcome = controller
        controller.ordersWindow = presentsWindows
        controller.present()
    }

    // MARK: About

    /// About File Trail: a small fixed window in place of the standard panel.
    public func openAbout() {
        if let about {
            about.present()
            return
        }
        let controller = AboutWindowController(info: readAboutInfo(), actions: aboutActions, model: model)
        controller.onClose = { [weak self] in self?.about = nil }
        about = controller
        controller.ordersWindow = presentsWindows
        controller.present()
    }

    // MARK: Preferences

    /// A preference changed: Settings shows a change made in another window, and Help the keys the commands have now.
    public func preferencesChanged(_ preferences: AppPreferences, _ change: PreferencesChange) {
        settings?.preferencesChanged(change)
        guard
            change.keys.contains(.shortcutOverrides) || change.keys.contains(.returnKeyAction)
                || change.keys.contains(.previewsReturnKeyAction)
        else { return }
        help?.helpView.shortcuts = shortcutDisplay(preferences)
    }
}
