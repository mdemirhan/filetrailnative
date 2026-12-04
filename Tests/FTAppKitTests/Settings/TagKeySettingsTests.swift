// Settings → Shortcuts → Tags: Tags… and Remove All Tags, each tag key's tag picker and keys, the note over them, "Not in
// use", Settings opened at them, and each row's second line of keys for the viewer
import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Testing

@testable import FTAppKit

@MainActor
@Suite struct TagKeySettingsTests {
    typealias Kit = SettingsTestKit

    /// The colors' names the window is given, as on a Mac in English, whatever this Mac's language.
    private let names = TestTagColorNames.english

    private func name(_ color: FinderTagColor) -> String { names[color.rawValue] ?? "" }

    private func make(
        _ preferences: AppPreferences = .defaults(theme: .light), colorNames: TagColorNames = TestTagColorNames.english
    ) throws -> (SettingsWindowController, SettingsRecorder, ShortcutSettingsView) {
        let (controller, recorder) = Kit.make(tab: .shortcuts, preferences: preferences, colorNames: colorNames)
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

    // The group: its note, Tags… and Remove All Tags, then Tag Key 1 to 5, each with a picker on its default color
    // and its default key, ⌥1 to ⌥5. The picker lists None, the tags in use by name, then the seven colors.
    @Test func theTagsGroupHasFiveTagKeys() async throws {
        let (controller, recorder, view) = try make()
        let tags = try group(view)
        #expect(tags.titleText.stringValue == "Tags")
        #expect(tags.groupNote?.stringValue == ShortcutSettingsText.tagsGroupNote)
        #expect(tags.rows.map(\.label) == ["Tags", "Remove All Tags"] + (1...5).map { "Tag Key \($0)" })
        #expect(view.groups.first { $0.group == .files }?.rows.contains { $0.command.id == .editTags } == false)
        let keys = tags.rows.filter { $0.tagPicker != nil }
        #expect(keys.map { $0.tagPicker?.chosenTag?.name } == ["Red", "Orange", "Yellow", "Green", "Blue"])
        #expect(keys.map { $0.slots.map(\.stringValue) } == (1...5).map { ["⌥\($0)", "Key 2"] })
        #expect(view.rows.filter { $0.tagPicker != nil }.count == 5)
        let first = try picker(.tagKey1, view)
        let colors = FinderTagColor.menuOrder.map(name)
        #expect(titles(first) == [ShortcutSettingsText.noTag, "—"] + colors)
        #expect(first.titleOfSelectedItem == name(.red))

        // Spotlight answers: one's own tags come first, by name.
        recorder.tagsInUse = [FinderTag(name: "Print", color: nil), FinderTag(name: "Family", color: .orange)]
        view.tagsInUseRead(recorder.tagsInUse)
        #expect(titles(first) == [ShortcutSettingsText.noTag, "—", "Family", "Print", "—"] + colors)
        // The pickers line up after their labels, before the keys.
        Kit.layout(controller)
        let rows = keys
        #expect(Set(rows.compactMap { $0.tagPicker?.frame.minX }).count == 1)
        #expect(Set(rows.compactMap { $0.tagPicker?.frame.width }) == [TagKeyPicker.width])
        for row in rows {
            let picker = try #require(row.tagPicker)
            #expect(picker.frame.minX >= row.labelText.frame.maxX)
            #expect(row.slots.allSatisfy { $0.frame.minX >= picker.frame.maxX })
        }
    }

    // Choosing a tag saves it with its color, by its tag key, and only it: the others, on their defaults, stay unsaved
    // and follow the names macOS gives the colors. None saves the slot as set to None, so its default doesn't come back.
    @Test func aTagChosenIsSavedWithItsColor() async throws {
        let (_, recorder, view) = try make()
        view.tagsInUseRead([FinderTag(name: "Print", color: .blue)])
        let first = try picker(.tagKey1, view)
        first.choose("Print")
        #expect(recorder.current.tagKeys == ["tagKey1": TagKeyTag(name: "Print", color: FinderTagColor.blue.rawValue)])
        #expect(recorder.current.tagKeysInUse(colorNames: names)["tagKey2"]?.name == "Orange")
        #expect(recorder.current.tagKeysCleared.isEmpty)
        let purple = name(.purple)
        try picker(.tagKey5, view).choose(purple)
        #expect(recorder.current.tagKeys["tagKey5"] == TagKeyTag(name: purple, color: FinderTagColor.purple.rawValue))
        first.choose(nil)
        #expect(recorder.current.tagKeys["tagKey1"] == nil && recorder.current.tagKeysCleared == ["tagKey1"])
        #expect(recorder.current.tagKeysInUse(colorNames: names)["tagKey1"] == nil)
        #expect(first.titleOfSelectedItem == ShortcutSettingsText.noTag)
        // The search finds a tag key by its tag.
        view.setQuery(purple)
        #expect(view.groups.map(\.group) == [.tags])
        #expect(view.rows.map(\.command.id) == [.tagKey5])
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
        let red = TagKeyTag(name: name(.red), color: FinderTagColor.red.rawValue)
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

    // Each tag key, and Remove All Tags, has a second line of keys for the viewer, under its own: "App" and "Viewer"
    // before them, the keys of both lines in one column, the same on every such row. The Viewer group has no rows of
    // them. Restore Default restores both lines.
    @Test func eachRowHasItsViewerKeysOnASecondLine() async throws {
        var preferences = AppPreferences.defaults(theme: .light)
        preferences.tagKeys = ["tagKey1": TagKeyTag(name: "Green", color: FinderTagColor.green.rawValue)]
        preferences.shortcutOverrides = ["tagKey1": ["Option+1"], "viewerTagKey1": ["P"], "viewerRemoveAllTags": ["0"]]
        let (controller, recorder, view) = try make(preferences)
        let viewer = try #require(view.groups.first { $0.group == .viewer })
        #expect(!viewer.rows.contains { ViewerKeyRows.isShownOnItsCommandsRow($0.command.id) })
        let tags = try group(view)
        for row in tags.rows {
            let hasViewer = row.command.id == .removeAllTags || row.tagPicker != nil
            #expect((row.viewerCommand != nil) == hasViewer, "\(row.label)")
            #expect(
                (row.appCaption?.stringValue, row.viewerCaption?.stringValue) == (
                    hasViewer ? "App" : nil, hasViewer ? "Viewer" : nil
                ))
        }
        let first = try #require(view.row(.tagKey1))
        #expect(view.row(.viewerTagKey1) === first)
        #expect(first.slots.map(\.stringValue) == ["⌥1", "Key 2"])
        #expect(first.viewerSlots.map(\.stringValue) == ["P", "Key 2"])
        #expect(view.row(.removeAllTags)?.viewerSlots.map(\.stringValue) == ["0", "Key 2"])
        #expect(view.row(.tagKey2)?.viewerSlots.map(\.stringValue) == ["Key 1", "Key 2"])

        Kit.layout(controller)
        let second = try #require(view.row(.tagKey2))
        for row in [first, second] {
            let app = try #require(row.appCaption)
            let inViewer = try #require(row.viewerCaption)
            #expect(app.frame.maxX == inViewer.frame.maxX)
            #expect(row.slots[0].frame.minX == row.viewerSlots[0].frame.minX)
            #expect(row.viewerSlots[0].frame.minY > row.slots[0].frame.maxY)
            #expect(row.slots[0].frame.minX > app.frame.maxX)
            #expect(row.labelText.frame.maxX <= (row.tagPicker?.frame.minX ?? .infinity))
        }
        #expect(first.slots[0].frame.minX == second.slots[0].frame.minX)
        // One ↺ for both lines, between the captions and the keys, in the middle of the two lines; the picker keeps its
        // width; Tag Key 2, at its defaults, has none.
        let picker = try #require(first.tagPicker)
        #expect(picker.frame.width == TagKeyPicker.width)
        let restore = first.restoreButton.frame
        #expect(first.restoreButton.toolTip == "Restore Default")
        #expect(restore.minX > (first.appCaption?.frame.maxX ?? .infinity))
        #expect(restore.maxX < first.slots[0].frame.minX)
        #expect(abs(restore.midY - (first.slots[0].frame.minY + first.viewerSlots[0].frame.maxY) / 2) <= 1)
        #expect(second.restoreButton.isHidden)
        #expect(first.slots[0].frame.minX == view.row(.editTags)?.slots[0].frame.minX)

        // Restore Default takes both lines back to their defaults, ⌥1 and none on the viewer's, and the tag to Red.
        #expect(!first.restoreButton.isHidden)
        Kit.click(first.restoreButton)
        #expect(view.row(.tagKey1)?.slots.map(\.stringValue) == ["⌥1", "Key 2"])
        #expect(view.row(.tagKey1)?.viewerSlots.map(\.stringValue) == ["Key 1", "Key 2"])
        #expect(view.row(.tagKey1)?.tagPicker?.chosenTag == TagKeys.defaultTag(of: .tagKey1, colorNames: names))
        #expect(recorder.saved["shortcutOverrides"] == .object(["viewerRemoveAllTags": .array([.string("0")])]))
        #expect(recorder.current.tagKeysInUse(colorNames: names) == TagKeys.defaultsInUse(colorNames: names))
        #expect(view.row(.tagKey1)?.restoreButton.isHidden == true)
    }

    // A tag key whose tag is not its default is customized, its keys as they were: its row has ↺, and Restore
    // Defaults is on. ↺ puts its default tag back, and a slot set to None is no longer saved as None.
    @Test func aTagChangedIsCustomizedAndRestoreDefaultPutsItsTagBack() async throws {
        let (_, recorder, view) = try make()
        #expect(!view.restoreAllButton.isEnabled)
        #expect(view.rows.filter { $0.tagPicker != nil }.allSatisfy { $0.restoreButton.isHidden })
        try picker(.tagKey1, view).choose(nil)
        try picker(.tagKey3, view).choose(name(.purple))
        #expect(recorder.current.tagKeysCleared == ["tagKey1"])
        #expect(view.restoreAllButton.isEnabled)
        #expect(view.rows.filter { !$0.restoreButton.isHidden }.map(\.command.id) == [.tagKey1, .tagKey3])
        #expect(recorder.current.shortcutOverrides.isEmpty)

        // ↺ on Tag Key 1: Red again, out of the slots set to None; Tag Key 3 keeps its purple.
        Kit.click(try #require(view.row(.tagKey1)).restoreButton)
        #expect(view.row(.tagKey1)?.tagPicker?.chosenTag == TagKeys.defaultTag(of: .tagKey1, colorNames: names))
        #expect(view.row(.tagKey1)?.restoreButton.isHidden == true)
        #expect(recorder.current.tagKeysCleared.isEmpty)
        let inUse = recorder.current.tagKeysInUse(colorNames: names)
        #expect(inUse["tagKey1"] == TagKeys.defaultTag(of: .tagKey1, colorNames: names))
        #expect(recorder.current.tagKeysInUse(colorNames: names)["tagKey3"]?.name == name(.purple))
        #expect(view.restoreAllButton.isEnabled)
        #expect(recorder.current.shortcutOverrides.isEmpty)
    }

    // Restore Defaults puts back every tag key's default tag with the keys: nothing saved as chosen or as None.
    @Test func restoreDefaultsPutsBackEveryTagKeysTag() async throws {
        var preferences = AppPreferences.defaults(theme: .light)
        preferences.tagKeys = ["tagKey2": TagKeyTag(name: "Print", color: 0)]
        preferences.tagKeysCleared = ["tagKey4", "tagKey5"]
        preferences.shortcutOverrides = ["tagKey1": ["Option+P"]]
        let (_, recorder, view) = try make(preferences)
        #expect(view.restoreAllButton.isEnabled)
        #expect(
            view.rows.filter { !$0.restoreButton.isHidden }.map(\.command.id) == [
                .tagKey1, .tagKey2, .tagKey4, .tagKey5,
            ])
        Kit.click(view.restoreAllButton)
        #expect(recorder.current.tagKeys.isEmpty && recorder.current.tagKeysCleared.isEmpty)
        #expect(recorder.current.shortcutOverrides.isEmpty)
        #expect(recorder.saved["tagKeys"] == .object([:]) && recorder.saved["tagKeysCleared"] == .array([]))
        let pickers = view.rows.compactMap(\.tagPicker)
        #expect(pickers.map { $0.chosenTag?.name } == ["Red", "Orange", "Yellow", "Green", "Blue"])
        #expect(view.row(.tagKey1)?.slots.map(\.stringValue) == ["⌥1", "Key 2"])
        #expect(view.rows.allSatisfy { $0.restoreButton.isHidden })
        #expect(!view.restoreAllButton.isEnabled)

        // Only a tag changed: Restore Defaults is on, and puts it back.
        try picker(.tagKey5, view).choose(nil)
        #expect(view.restoreAllButton.isEnabled)
        Kit.click(view.restoreAllButton)
        #expect(recorder.current.tagKeys.isEmpty && recorder.current.tagKeysCleared.isEmpty)
        #expect(!view.restoreAllButton.isEnabled)
    }

    // On a Mac in German the defaults are the colors' own tags by their German names: chosen in their pickers, never
    // "Not in use", not customized; ↺ and Restore Defaults put back "Rot" and save nothing, so the defaults go on
    // following the Mac's language.
    @Test func theDefaultsTakeTheNamesMacOSGivesTheColors() async throws {
        let german = TestTagColorNames.german
        let (_, recorder, view) = try make(colorNames: german)
        let pickers = view.rows.compactMap(\.tagPicker)
        #expect(pickers.map { $0.chosenTag?.name } == ["Rot", "Orange", "Gelb", "Grün", "Blau"])
        #expect(pickers.first?.titleOfSelectedItem == "Rot")
        #expect(titles(try picker(.tagKey1, view)).suffix(7) == FinderTagColor.menuOrder.map { german[$0.rawValue] })
        #expect(view.rows.allSatisfy { $0.restoreButton.isHidden })
        #expect(!view.restoreAllButton.isEnabled)
        // Spotlight answers with no item tagged with any of them: the colors are always in use.
        view.tagsInUseRead([FinderTag(name: "Print", color: nil)])
        #expect(view.rows.filter { $0.tagPicker != nil }.allSatisfy { $0.hintText == nil })

        // Another tag on Tag Key 1 saves only it; ↺ puts "Rot" back and saves nothing.
        try picker(.tagKey1, view).choose("Print")
        #expect(recorder.current.tagKeys == ["tagKey1": TagKeyTag(name: "Print", color: 0)])
        Kit.click(try #require(view.row(.tagKey1)).restoreButton)
        #expect(view.row(.tagKey1)?.tagPicker?.chosenTag == TagKeyTag(name: "Rot", color: FinderTagColor.red.rawValue))
        #expect(recorder.current.tagKeys.isEmpty && recorder.current.tagKeysCleared.isEmpty)
        // Restore Defaults after a slot set to None.
        try picker(.tagKey4, view).choose(nil)
        #expect(view.restoreAllButton.isEnabled)
        Kit.click(view.restoreAllButton)
        #expect(recorder.current.tagKeys.isEmpty && recorder.current.tagKeysCleared.isEmpty)
        #expect(view.rows.compactMap { $0.tagPicker?.chosenTag?.name } == ["Rot", "Orange", "Gelb", "Grün", "Blau"])
        #expect(!view.restoreAllButton.isEnabled)
    }

    // A tag key saved in English on a Mac now in German keeps the tag chosen: "Red" stays "Red", customized.
    @Test func aTagChosenByNameStaysWhenTheLanguageChanges() async throws {
        var preferences = AppPreferences.defaults(theme: .light)
        preferences.tagKeys = ["tagKey2": TagKeyTag(name: "Red", color: FinderTagColor.red.rawValue)]
        let (_, _, view) = try make(preferences, colorNames: TestTagColorNames.german)
        #expect(view.row(.tagKey2)?.tagPicker?.chosenTag?.name == "Red")
        #expect(view.rows.filter { !$0.restoreButton.isHidden }.map(\.command.id) == [.tagKey2])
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
        #expect(texts("settings.shortcuts.note", in: view) == ["Z is already used by Zoom to Fit or Last Zoom."])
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

    // A search by keys is cleared too, found or still taking keys: the Tags group shows, every command with it, and
    // the field takes typing again.
    @Test func settingsOpenedAtTheTagKeysLeavesASearchByKeys() async throws {
        let (controller, _) = Kit.make(tab: .shortcuts)
        let view = try #require(controller.settingsView.page?.shortcuts)
        let all = view.rows.count
        // Keys found (⌘N: no row of the Tags group has it), the button no longer taking keys.
        view.keySearchPressed()
        view.keySearchPressed("Cmd+N")
        view.keySearchLeft()
        #expect(view.model.keyQuery != nil && !view.groups.contains { $0.group == .tags })
        controller.show(shortcutGroup: .tags)
        #expect(view.model.keyQuery == nil && view.model.query.isEmpty)
        #expect(view.groups.contains { $0.group == .tags } && view.rows.count == all)
        #expect(view.searchField.text.isEmpty && view.searchField.input.isEditable)

        // The button still taking keys, with ⌥ held: it stops, and nothing is searched.
        view.keySearchPressed()
        view.keySearchModifiers(control: false, option: true, shift: false, command: false)
        #expect(view.keySearchButton.isListening && view.model.keyQuery != nil)
        controller.show(shortcutGroup: .tags)
        #expect(!view.keySearchButton.isListening && view.model.keyQuery == nil)
        #expect(view.rows.count == all && view.searchField.input.isEditable)
        #expect(view.searchField.placeholder == ShortcutSettingsText.searchPlaceholder)
    }
}
