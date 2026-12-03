// Checks that a scenario's key step gives the Shortcuts recorder a menu key before the menu bar, windowless
import AppKit
import FTFoundation
import Testing

@testable import FTAppKit

@MainActor
@Suite struct ReviewRunnerOrderTests {
    // ⌘D in a key step while the recorder records, with the app's menu claiming ⌘D (Duplicate, dimmed):
    // the step offers it to the window first, as NSApplication does, so the recorder shows the conflict.
    @Test func automationKeyStepGivesTheRecorderCommandD() throws {
        let (settings, _) = SettingsTestKit.make(tab: .shortcuts)
        let view = try #require(settings.settingsView.page?.shortcuts)
        let place = try #require(view.slotView(ShortcutSlot(id: .newFolder, index: 1)))
        place.perform()
        let window = try #require(settings.window)
        let commandD = SettingsTestKit.letter("d", .command, window: window)
        let router = MenuCommandRouter()
        router.setItem(AppCommand.duplicateSelection.rawValue, enabled: false)
        let mainMenu: NSMenu? = ApplicationMenuBuilder.build(target: router).menu
        #expect(KeyEvents.performKeyEquivalent(commandD, window: window, menu: mainMenu))
        #expect(view.model.note != nil)
    }
}

@MainActor
@Suite struct ReviewExpectTextTests {
    // An expect step reads a pop-up's text from its label ("Open disk images and archives in"), not the value it shows
    // ("New Tab").
    @Test func expectReadsAPopupByItsLabel() throws {
        let preferences = AppPreferences.defaults(theme: .light).with { $0.diskImageOpensIn = .tab }
        let (controller, _) = SettingsTestKit.make(tab: .files, preferences: preferences)
        let popup = try SettingsTestKit.control("Open disk images and archives in", SettingsPopup.self, in: controller)
        #expect(ElementFinder.text(of: popup) == "New Tab")
        let spec = Data(
            """
            {"elements": {
              "settings popup": {"swift": "settings.popup", "labelled": true},
              "settings row title": {"swift": "settings.row.title"}}}
            """.utf8)
        let elements = try AutomationElements.parse(spec)
        #expect(elements.labelled == ["settings popup"])
        #expect(
            ElementFinder.text(of: popup, named: "settings popup", elements: elements)
                == "Open disk images and archives in")
        let title = try SettingsTestKit.row("Open disk images and archives in", in: controller).titleText
        #expect(
            ElementFinder.text(of: title, named: "settings row title", elements: elements)
                == "Open disk images and archives in")
    }
}
