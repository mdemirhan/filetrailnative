// Settings → Shortcuts → Tags: each tag key's tag picker and key, the note over them, "Not in use", the setting under
// them, Settings opened at them, and each tag key's row under Viewer, which names its slot's tag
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

    // The group: its note, then Tag Key 1 to 5, each with a picker on None and an empty key. The picker lists None,
    // the tags in use by name, then the seven colors.
    @Test func theTagsGroupHasFiveTagKeys() async throws {
        let (controller, recorder, view) = try make()
        let tags = try group(view)
        #expect(tags.titleText.stringValue == "Tags")
        #expect(tags.groupNote?.stringValue == ShortcutSettingsText.tagsGroupNote)
        #expect(tags.rows.map(\.label) == (1...5).map { "Tag Key \($0)" })
        #expect(tags.rows.allSatisfy { $0.tagPicker?.chosenTag == nil && $0.slots.map(\.stringValue) == ["+"] })
        #expect(view.rows.filter { $0.tagPicker != nil }.count == 5)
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

    // Choosing a tag saves it with its color, by its tag key; None takes it away.
    @Test func aTagChosenIsSavedWithItsColor() async throws {
        let (_, recorder, view) = try make()
        view.tagsInUseRead([FinderTag(name: "Print", color: .blue)])
        let first = try picker(.tagKey1, view)
        first.choose("Print")
        #expect(recorder.current.tagKeys == ["tagKey1": TagKeyTag(name: "Print", color: FinderTagColor.blue.rawValue)])
        let green = FinderTagColor.green.systemName
        try picker(.tagKey5, view).choose(green)
        #expect(recorder.current.tagKeys["tagKey5"] == TagKeyTag(name: green, color: FinderTagColor.green.rawValue))
        first.choose(nil)
        #expect(recorder.current.tagKeys == ["tagKey5": TagKeyTag(name: green, color: FinderTagColor.green.rawValue)])
        // The search finds a tag key by its tag, and its row under Viewer.
        view.setQuery(green)
        #expect(view.groups.map(\.group) == [.tags, .viewer])
        #expect(view.rows.map(\.command.id) == [.tagKey5, .viewerTagKey5])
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

    // Under Viewer, each tag key's row names its slot's tag, which only the Tags group chooses: no picker of its own.
    // A slot with no tag dims its row and says where to choose one; a tag no item has says "Not in use" on both rows.
    // A tag chosen under Tags shows at once; Remove All Tags in Viewer is a row beside them.
    @Test func theViewerRowsShowTheirSlotsTags() async throws {
        var preferences = AppPreferences.defaults(theme: .light)
        let gone = TagKeyTag(name: "Old Project", color: FinderTagColor.purple.rawValue)
        let green = TagKeyTag(name: FinderTagColor.green.systemName, color: FinderTagColor.green.rawValue)
        preferences.tagKeys = ["tagKey1": green, "tagKey3": gone]
        let (controller, _, view) = try make(preferences)
        let viewer = try #require(view.groups.first { $0.group == .viewer })
        let ids = viewer.rows.map(\.command.id)
        #expect(Array(ids.suffix(6)) == TagKeys.viewerCommands + [.viewerRemoveAllTags])
        for id in TagKeys.viewerCommands + [.viewerRemoveAllTags] {
            #expect(view.row(id)?.tagPicker == nil, "\(id)")
        }
        let first = try #require(view.row(.viewerTagKey1))
        #expect(first.labelText.stringValue == "Tag Key 1 (\(green.name)) in Viewer")
        #expect(!first.labelDimmed)
        #expect(first.hintText?.stringValue == ShortcutSettingsText.hint(.viewerZoom, returnKeyAction: .rename))
        let second = try #require(view.row(.viewerTagKey2))
        #expect(second.labelText.stringValue == "Tag Key 2 in Viewer")
        #expect(second.labelDimmed)
        #expect(second.hintText?.stringValue == "No tag: choose one for Tag Key 2 under Tags.")
        let remove = try #require(view.row(.viewerRemoveAllTags))
        #expect(remove.labelText.stringValue == "Remove All Tags in Viewer" && !remove.labelDimmed)

        // Not in use, once Spotlight has answered, as on the slot's own row.
        #expect(view.row(.viewerTagKey3)?.labelText.stringValue == "Tag Key 3 (Old Project) in Viewer")
        view.tagsInUseRead([FinderTag(name: "Print", color: nil)])
        #expect(view.row(.viewerTagKey3)?.hintText?.stringValue == ShortcutSettingsText.tagNotInUse)
        #expect(view.row(.tagKey3)?.hintText?.stringValue == ShortcutSettingsText.tagNotInUse)

        // A tag chosen for the slot names it on the viewer's row at once; None dims it again.
        try picker(.tagKey2, view).choose("Print")
        #expect(view.row(.viewerTagKey2)?.labelText.stringValue == "Tag Key 2 (Print) in Viewer")
        #expect(view.row(.viewerTagKey2)?.labelDimmed == false)
        try picker(.tagKey2, view).choose(nil)
        #expect(view.row(.viewerTagKey2)?.labelText.stringValue == "Tag Key 2 in Viewer")
        #expect(view.row(.viewerTagKey2)?.labelDimmed == true)
        Kit.layout(controller)
        #expect(first.labelText.frame.width > 0 && first.labelText.frame.maxX <= first.slots[0].frame.minX)
    }

    // A viewer's row takes a letter on its own, which the Tags rows refuse; a letter the viewer uses is another
    // command's, named, and taken only on Reassign.
    @Test func aViewerRowTakesALetterAndNamesTheCommandThatHasOne() async throws {
        let (controller, recorder, view) = try make()
        let place = try #require(view.slotView(ShortcutSlot(id: .viewerTagKey1, index: 0)))
        place.perform()
        _ = place.record(Kit.letter("g", window: controller.window))
        #expect(try #require(view.slotView(ShortcutSlot(id: .viewerTagKey1, index: 0))).stringValue == "G")
        #expect(recorder.saved["shortcutOverrides"] == .object(["viewerTagKey1": .array([.string("G")])]))

        let other = try #require(view.slotView(ShortcutSlot(id: .viewerTagKey2, index: 0)))
        other.perform()
        _ = other.record(Kit.letter("z", window: controller.window))
        #expect(texts("settings.shortcuts.note", in: view) == ["Z is already used by Zoom to 100% or to Fit."])
        #expect(recorder.saved["shortcutOverrides"] == .object(["viewerTagKey1": .array([.string("G")])]))

        let remove = try #require(view.slotView(ShortcutSlot(id: .viewerRemoveAllTags, index: 0)))
        remove.perform()
        _ = remove.record(Kit.letter("x", window: controller.window))
        #expect(try #require(view.slotView(ShortcutSlot(id: .viewerRemoveAllTags, index: 0))).stringValue == "X")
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
