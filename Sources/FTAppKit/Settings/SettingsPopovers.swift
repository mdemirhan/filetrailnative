// The app pop-up and the icons it shows
import AppKit
import FTFoundation

/// The icon of an app at a path, as macOS draws it.
@MainActor
enum SettingsAppIcon {
    static func image(_ path: String) -> NSImage { NSWorkspace.shared.icon(forFile: path) }
}

// MARK: App pop-up

/// An app chosen in Settings: the system's pop-up button, its menu the app in use and the default (each with its
/// icon), then Choose….
final class SettingsAppPopup: NSPopUpButton, SettingsSized {
    /// What a choice in the menu asks for.
    enum Pick {
        /// The default app, chosen while another is in use.
        case defaultApplication
        /// Choose…: another app, from a picker.
        case other
    }

    private(set) var application: ApplicationSelection
    let defaultApplication: ApplicationSelection
    /// The icons of the app in use and of the default, looked up when the app changes rather than on each draw.
    private var icon = NSImage()
    private let defaultIcon: NSImage
    var onPick: (Pick) -> Void = { _ in }

    init(label: String, application: ApplicationSelection, defaultApplication: ApplicationSelection) {
        self.application = application
        self.defaultApplication = defaultApplication
        defaultIcon = Self.menuIcon(defaultApplication.appPath)
        super.init(frame: .zero, pullsDown: false)
        autoenablesItems = false
        font = ThemeFonts.sans(DesignTokens.typeScale.body)
        target = self
        action = #selector(chose(_:))
        setAccessibilityLabel(label)
        setAccessibilityIdentifier("settings.appPopup")
        icon = Self.menuIcon(application.appPath)
        rebuild()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Tab comes here whatever the system's keyboard navigation setting says.
    override var acceptsFirstResponder: Bool { isEnabled }
    override var canBecomeKeyView: Bool { acceptsFirstResponder }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private static func menuIcon(_ path: String) -> NSImage {
        let image = (SettingsAppIcon.image(path).copy() as? NSImage) ?? NSImage()
        image.size = NSSize(width: SettingsMetrics.appIconSize, height: SettingsMetrics.appIconSize)
        return image
    }

    func update(_ application: ApplicationSelection) {
        if application.appPath != self.application.appPath { icon = Self.menuIcon(application.appPath) }
        self.application = application
        rebuild()
    }

    var isDefault: Bool { application.appPath == defaultApplication.appPath }

    /// The apps the menu offers: the one in use, then the default when it is another.
    var choices: [(application: ApplicationSelection, isDefault: Bool)] {
        isDefault ? [(defaultApplication, true)] : [(application, false), (defaultApplication, true)]
    }

    /// The menu's items: the apps, a separator and Choose…, the app in use chosen.
    private func rebuild() {
        removeAllItems()
        for choice in choices {
            let item = NSMenuItem(title: MenuName.shortened(choice.application.appName), action: nil, keyEquivalent: "")
            item.image = choice.isDefault && !isDefault ? defaultIcon : icon
            item.toolTip = choice.application.appPath
            item.representedObject = choice.isDefault
            menu?.addItem(item)
        }
        menu?.addItem(.separator())
        menu?.addItem(NSMenuItem(title: "Choose…", action: nil, keyEquivalent: ""))
        selectItem(at: 0)
    }

    var preferredSize: NSSize {
        let size = cell?.cellSize ?? intrinsicContentSize
        return NSSize(
            width: min(SettingsMetrics.appPopupMaxWidth, max(SettingsMetrics.popupMinWidth, ceil(size.width))),
            height: ceil(size.height))
    }

    /// Chooses the item at `index` of the menu, as the menu does.
    func choose(at index: Int) {
        guard itemArray.indices.contains(index), !itemArray[index].isSeparatorItem else { return }
        selectItem(at: index)
        chose(self)
    }

    @objc private func chose(_ sender: Any?) {
        let index = indexOfSelectedItem
        // The button goes on showing the app in use until the preferences say otherwise.
        selectItem(at: 0)
        if index == numberOfItems - 1 {
            onPick(.other)
        } else if index > 0, !isDefault {
            onPick(.defaultApplication)
        }
    }

    override func keyDown(with event: NSEvent) {
        // Return and the up and down arrows open the menu, as Space does.
        if event.keyCode == 36 || event.keyCode == 125 || event.keyCode == 126 {
            performClick(nil)
        } else {
            super.keyDown(with: event)
        }
    }
}
