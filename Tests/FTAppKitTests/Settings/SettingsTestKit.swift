// The Settings window built for a test: never shown, its writes recorded, its pickers answered by the test
import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Testing

@testable import FTAppKit

/// What a Settings window under test changed and asked for.
@MainActor
final class SettingsRecorder {
    /// The app's preferences, as Settings changes them.
    var current = AppPreferences.defaults()
    /// Each change Settings made: the keys it set, with their values as the file holds them.
    var patches: [[String: JSONNode]] = []
    var pickedApplication: ApplicationSelection?
    var pickerFails = false
    var missing: Set<String> = []
    var pickedColor: String?
    /// The color the color picker was opened on, each time.
    var colorPickerStarts: [String] = []
    /// The tags Spotlight answers are in use on this Mac, for the tag keys' pickers.
    var tagsInUse: [FinderTag] = []

    /// Every change so far, merged.
    var saved: [String: JSONNode] { patches.reduce(into: [:]) { $0.merge($1) { _, new in new } } }

    /// Changes the app's preferences as the app does for Settings.
    func update(_ change: (inout AppPreferences) -> Void) {
        var edited = EditedPreferences(current)
        edited.apply(change)
        current = edited.preferences
        patches.append(
            Dictionary(uniqueKeysWithValues: edited.written.map { ($0.rawValue, edited.preferences.node($0)) }))
    }
}

/// The error a picker that could not be shown throws.
struct PickerFailed: Error {}

@MainActor
enum SettingsTestKit {
    /// A Settings window on `tab`, laid out at its size and never put on screen. The colors' tags are named by
    /// `colorNames`, as on a Mac in English unless a test gives others, whatever this Mac's language.
    static func make(
        tab: SettingsTab = .general, preferences: AppPreferences = .defaults(theme: .light), loads: Bool = true,
        model: AppearanceModel = AppearanceModel(), colorNames: TagColorNames = TestTagColorNames.english
    ) -> (SettingsWindowController, SettingsRecorder) {
        _ = NSApplication.shared
        let recorder = SettingsRecorder()
        recorder.current = preferences
        var services = SettingsServices()
        services.pickApplication = { _ in
            if recorder.pickerFails { throw PickerFailed() }
            return recorder.pickedApplication
        }
        services.missingApps = { _ in recorder.missing }
        // No tag is known before Spotlight answers, as at the app's first start.
        services.knownTags = { [] }
        services.tagsInUse = { recorder.tagsInUse }
        services.tagColorNames = { colorNames }
        let controller = SettingsWindowController(
            tab: tab,
            load: {
                guard loads else { throw PickerFailed() }
                return recorder.current
            }, update: { recorder.update($0) }, services: services, model: model)
        controller.openColorPicker = { start, picked in
            recorder.colorPickerStarts.append(start)
            if let color = recorder.pickedColor { picked(color) }
        }
        layout(controller)
        return (controller, recorder)
    }

    static func layout(_ controller: SettingsWindowController) {
        controller.window?.layoutIfNeeded()
        controller.settingsView.layoutSubtreeIfNeeded()
        controller.settingsView.layout()
        controller.settingsView.layoutSubtreeIfNeeded()
    }

    /// Lets the tasks the window started (pickers, the check for missing apps) finish.
    static func settle() async {
        for _ in 0..<5 { await Task.yield() }
    }

    static func view(_ controller: SettingsWindowController) -> NSView { controller.settingsView }

    static func page(_ controller: SettingsWindowController) throws -> SettingsPageView {
        try #require(controller.settingsView.page)
    }

    /// The control of the row titled `title`.
    static func control<T: NSView>(_ title: String, _ type: T.Type, in controller: SettingsWindowController) throws -> T
    {
        let rows = views("settings.row", in: controller.settingsView).compactMap { $0 as? SettingsRowView }
        let row = try #require(rows.first { $0.titleText.stringValue == title }, "no row \(title)")
        return try #require(row.control as? T)
    }

    static func row(_ title: String, in controller: SettingsWindowController) throws -> SettingsRowView {
        let rows = views("settings.row", in: controller.settingsView).compactMap { $0 as? SettingsRowView }
        return try #require(rows.first { $0.titleText.stringValue == title }, "no row \(title)")
    }

    static func lists(in controller: SettingsWindowController) -> [SettingsListView] {
        views("settings.list", in: controller.settingsView).compactMap { $0 as? SettingsListView }
    }

    static func list(_ label: String, in controller: SettingsWindowController) throws -> SettingsListView {
        try #require(lists(in: controller).first { $0.label == label }, "no list \(label)")
    }

    static func button(_ label: String, in root: NSView) -> NSView? {
        func walk(_ view: NSView) -> NSView? {
            if view.accessibilityLabel() == label,
                view is SettingsControlView || view is SystemButton || view is SettingsSwitch
            {
                return view
            }
            for child in view.subviews { if let found = walk(child) { return found } }
            return nil
        }
        return walk(root)
    }

    /// The button of a list's bar that says `label`, in any list under `root`.
    static func barButton(_ label: String, in root: NSView) -> SettingsListBarButton? {
        func walk(_ view: NSView) -> SettingsListBarButton? {
            if let list = view as? SettingsListView, let found = list.barButtons.first(where: { $0.label == label }) {
                return found
            }
            for child in view.subviews { if let found = walk(child) { return found } }
            return nil
        }
        return walk(root)
    }

    /// Clicks a button of a list's bar.
    static func click(_ button: SettingsListBarButton?) { button?.press() }

    /// Clicks a Settings control or push button.
    static func click(_ view: NSView?) {
        if let control = view as? SettingsControlView { control.press() }
        if let checkbox = view as? SettingsCheckbox { checkbox.performClick(nil) }
        if let settingsSwitch = view as? SettingsSwitch { settingsSwitch.press() }
        if let button = view as? SystemButton { button.perform() }
        if let text = view as? TextControl { text.perform() }
        if let restore = view as? RestoreDefaultButton { restore.performClick(nil) }
    }

    static func names(_ list: SettingsListView) -> [String] { list.rows.map(\.spec.name) }

    /// A key press made into an event for `window`.
    static func key(
        _ characters: String, code: UInt16, modifiers: NSEvent.ModifierFlags = [], repeat isRepeat: Bool = false,
        ignoring: String? = nil, window: NSWindow?
    ) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
            windowNumber: window?.windowNumber ?? 0, context: nil, characters: characters,
            charactersIgnoringModifiers: ignoring ?? characters, isARepeat: isRepeat, keyCode: code)!
    }

    static let escape: (String, UInt16) = ("\u{1b}", 53)
    static let tab: (String, UInt16) = ("\t", 48)
    static let backspace: (String, UInt16) = ("\u{7f}", 51)
    static let returnKey: (String, UInt16) = ("\r", 36)
    static let space: (String, UInt16) = (" ", 49)
    static let up: (String, UInt16) = (String(UnicodeScalar(NSUpArrowFunctionKey)!), 126)
    static let down: (String, UInt16) = (String(UnicodeScalar(NSDownArrowFunctionKey)!), 125)

    static let letterCodes: [Character: UInt16] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13,
        "e": 14, "r": 15, "y": 16, "t": 17, "o": 31, "u": 32, "i": 34, "p": 35, "l": 37, "j": 38, "k": 40, "n": 45,
        "m": 46, ".": 47, "/": 44,
    ]

    /// A letter with modifiers, as the keyboard sends it.
    static func letter(_ letter: Character, _ modifiers: NSEvent.ModifierFlags = [], window: NSWindow?) -> NSEvent {
        let plain = String(letter)
        let typed = modifiers.contains(.shift) ? plain.uppercased() : plain
        return key(typed, code: letterCodes[letter] ?? 0, modifiers: modifiers, ignoring: plain, window: window)
    }
}
