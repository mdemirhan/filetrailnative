// Settings → Shortcuts → Tags: each tag key's tag picker and key, the note over them, "Not in use", the setting under
// them, and Settings opened at them
import AppKit
import FTFileSystem
import FTFoundation
import Testing

@testable import FTAppKit

@MainActor
@Suite struct TagKeySettingsTests {
    typealias Kit = SettingsTestKit

    private func make(_ preferences: AppPreferences = .defaults(theme: .light)) throws
        -> (SettingsWindowController, SettingsRecorder, ShortcutSettingsView)
    {
        let (controller, recorder) = Kit.make(tab: .shortcuts, preferences: preferences)
        let view = try #require(controller.settingsView.page?.shortcuts)
        return (controller, recorder, view)
    }

    private func group(_ view: ShortcutSettingsView) throws -> ShortcutGroupView {
        try #require(view.groups.first { $0.group == .tags })
    }

    private func picker(_ id: ShortcutCommandID, _ view: ShortcutSettingsView) throws -> TagKeyPicker {
        try #require(view.row(id)?.tagPicker)
    }

    private func titles(_ picker: TagKeyPicker) -> [String] {
        picker.itemArray.map { $0.isSeparatorItem ? "—" : $0.title }
    }

    // The group: its note, Tag Key 1 to 9 each with a picker on None and an empty key, then the setting under them,
    // off. The picker lists None, the tags in use by name, then the seven colors.
    @Test func theTagsGroupHasNineTagKeysAndTheSettingUnderThem() async throws {
        let (controller, recorder, view) = try make()
        let tags = try group(view)
        #expect(tags.titleText.stringValue == "Tags")
        #expect(tags.groupNote?.stringValue == ShortcutSettingsText.tagsGroupNote)
        #expect(tags.rows.map(\.label) == (1...9).map { "Tag Key \($0)" })
        #expect(tags.rows.allSatisfy { $0.tagPicker?.chosenTag == nil && $0.slots.map(\.stringValue) == ["+"] })
        #expect(view.rows.filter { $0.tagPicker != nil }.count == 9)
        #expect(!view.selectNextSwitch.isOn)
        #expect(tags.settingsCard != nil)
        let first = try picker(.tagKey1, view)
        let colors = FinderTagColor.menuOrder.map(\.systemName)
        #expect(titles(first) == [ShortcutSettingsText.noTag, "—"] + colors)
        #expect(first.titleOfSelectedItem == ShortcutSettingsText.noTag)

        // Spotlight answers: one's own tags come first, by name.
        recorder.tagsInUse = [FinderTag(name: "Print", color: nil), FinderTag(name: "Family", color: .orange)]
        view.tagsInUseRead(recorder.tagsInUse)
        #expect(titles(first) == [ShortcutSettingsText.noTag, "—", "Family", "Print", "—"] + colors)
        // The pickers line up after their labels, before the keys.
        Kit.layout(controller)
        let rows = tags.rows
        #expect(Set(rows.compactMap { $0.tagPicker?.frame.minX }).count == 1)
        #expect(Set(rows.compactMap { $0.tagPicker?.frame.width }) == [TagKeyPicker.width])
        for row in rows {
            let picker = try #require(row.tagPicker)
            #expect(picker.frame.minX >= row.labelText.frame.maxX)
            #expect(row.slots.allSatisfy { $0.frame.minX >= picker.frame.maxX })
        }
    }

    // Choosing a tag saves it with its color, by its tag key; None takes it away. The setting under them saves too.
    @Test func aTagChosenIsSavedWithItsColor() async throws {
        let (_, recorder, view) = try make()
        view.tagsInUseRead([FinderTag(name: "Print", color: .blue)])
        let first = try picker(.tagKey1, view)
        first.choose("Print")
        #expect(recorder.current.tagKeys == ["tagKey1": TagKeyTag(name: "Print", color: FinderTagColor.blue.rawValue)])
        let green = FinderTagColor.green.systemName
        try picker(.tagKey9, view).choose(green)
        #expect(recorder.current.tagKeys["tagKey9"] == TagKeyTag(name: green, color: FinderTagColor.green.rawValue))
        first.choose(nil)
        #expect(recorder.current.tagKeys == ["tagKey9": TagKeyTag(name: green, color: FinderTagColor.green.rawValue)])
        view.selectNextSwitch.press()
        #expect(recorder.current.selectNextAfterTagKey)
        // The search finds a tag key by its tag.
        view.setQuery(green)
        #expect(view.groups.map(\.group) == [.tags])
        #expect(view.rows.map(\.command.id) == [.tagKey9])
    }

    // A tag key takes ⌥ and a letter; a letter on its own is refused, saying why, and recording goes on.
    @Test func aKeyNeedsOptionControlOrCommand() async throws {
        let (controller, recorder, view) = try make()
        let place = try #require(view.slotView(ShortcutSlot(id: .tagKey2, index: 0)))
        place.perform()
        #expect(place.isRecording)
        _ = place.record(Kit.letter("g", window: controller.window))
        #expect(
            texts("settings.shortcuts.note", in: view)
                == ["Typing G in the list filters it. Add ⌥, ⌃ or ⌘ to use it as a tag key."])
        #expect(place.isRecording)
        _ = place.record(Kit.letter("g", .option, window: controller.window))
        #expect(try #require(view.slotView(ShortcutSlot(id: .tagKey2, index: 0))).stringValue == "⌥G")
        #expect(recorder.saved["shortcutOverrides"] == .object(["tagKey2": .array([.string("Option+G")])]))
    }

    // A tag key's tag that no item on this Mac has any more says "Not in use", once Spotlight has answered; a color
    // never does, and the tag stays chosen in its picker.
    @Test func aTagNoItemHasSaysNotInUse() async throws {
        var preferences = AppPreferences.defaults(theme: .light)
        let gone = TagKeyTag(name: "Old Project", color: FinderTagColor.purple.rawValue)
        let red = TagKeyTag(name: FinderTagColor.red.systemName, color: FinderTagColor.red.rawValue)
        preferences.tagKeys = ["tagKey1": gone, "tagKey2": red]
        let (_, _, view) = try make(preferences)
        #expect(view.row(.tagKey1)?.hintText == nil)
        view.tagsInUseRead([FinderTag(name: "Print", color: nil)])
        #expect(view.row(.tagKey1)?.hintText?.stringValue == ShortcutSettingsText.tagNotInUse)
        #expect(view.row(.tagKey2)?.hintText == nil)
        let first = try picker(.tagKey1, view)
        #expect(first.titleOfSelectedItem == "Old Project")
        #expect(first.chosenTag == gone)
        // In use again: the note goes.
        view.tagsInUseRead([FinderTag(name: "old project", color: .purple)])
        #expect(view.row(.tagKey1)?.hintText == nil)
    }

    // The line in the Tags menus opens Settings → Shortcuts with the Tags group at the top, its search cleared.
    @Test func settingsOpensAtTheTagKeys() async throws {
        let (controller, _) = Kit.make(tab: .general)
        controller.show(shortcutGroup: .tags)
        #expect(controller.activeTab == .shortcuts)
        let view = try #require(controller.settingsView.page?.shortcuts)
        let tags = try group(view)
        Kit.layout(controller)
        let clip = try #require(tags.enclosingScrollView?.contentView)
        let top = tags.convert(tags.bounds, to: clip.documentView).minY
        #expect(clip.bounds.minY > 0)
        #expect(abs(clip.bounds.minY - (top - SettingsMetrics.pagePaddingTop)) < 1)
        // Searched for something else, the search is cleared to show the group.
        view.setQuery("zzzz")
        controller.settingsView.reveal(shortcutGroup: .tags)
        #expect(view.model.query.isEmpty)
        #expect(view.groups.contains { $0.group == .tags })
    }
}
