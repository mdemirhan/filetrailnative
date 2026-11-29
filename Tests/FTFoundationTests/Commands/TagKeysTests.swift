// The tag keys: their places in the table, the keys they take, the tags they keep, where the selection goes after one,
// and how the palette and Settings → Shortcuts name them
import Foundation
import Testing

@testable import FTFoundation

struct TagKeysTests {
    // Nine places, Tag Key 1 to 9, in the Tags group, with no key to begin with.
    @Test func theTableHasNineTagKeysWithoutKeys() {
        #expect(TagKeys.slotCommands.count == 9)
        for (index, command) in TagKeys.slotCommands.enumerated() {
            let definition = ShortcutCommands.definition(command)
            #expect(definition.label == "Tag Key \(index + 1)")
            #expect(definition.group == .tags)
            #expect(definition.defaults.isEmpty)
            #expect(definition.menuPath == nil)
            #expect(definition.optionIsEnough)
            #expect(TagKeys.slot(of: command) == index)
        }
        #expect(TagKeys.slot(of: .editTags) == nil)
        // Remove All Tags, beside them, takes ⌥ and a letter too.
        #expect(ShortcutCommands.all.filter(\.optionIsEnough).map(\.id) == [.removeAllTags] + TagKeys.slotCommands)
        #expect(ShortcutGroup.tags.label == "Tags")
    }

    // ⌥ and a letter or a digit is enough of a key for a tag key, not for another command; a key on its own, or with ⇧
    // alone, is refused for both, as typing filters the list.
    @Test func aTagKeyTakesOptionWithALetterOrADigit() {
        let none = ShortcutCommands.defaultBindings
        for key in ["Option+G", "Option+1", "Option+Shift+P", "Option+;", "Ctrl+G", "Cmd+Option+J"] {
            #expect(ShortcutCommands.checkAssignment(none, .tagKey1, key) == .ok, "\(key)")
        }
        #expect(ShortcutCommands.checkAssignment(none, .newTab, "Option+G") == .refused(.needsCommandOrControl))
        for key in ["G", "1", "Shift+G", "Space"] {
            #expect(
                ShortcutCommands.checkAssignment(none, .tagKey1, key) == .refused(.needsCommandOrControl), "\(key)")
        }
        #expect(ShortcutCommands.refusal(for: "Option+G") == .needsCommandOrControl)
        #expect(ShortcutCommands.refusal(for: "Option+G", optionIsEnough: true) == nil)
        // What macOS or the fixed commands keep stays refused.
        #expect(ShortcutCommands.checkAssignment(none, .tagKey1, "Cmd+Q") == .refused(.fixedCommand(.quit)))
        // A key another command has is a conflict, as for any command.
        #expect(ShortcutCommands.checkAssignment(none, .tagKey1, "Cmd+T") == .conflict(.newTab))
    }

    // Saved, a tag key keeps its key; one ⌥ and a letter given to another command is dropped.
    @Test func savedKeysAreKeptForTagKeysOnly() {
        let resolved = ShortcutCommands.resolve(["tagKey3": ["Option+P"], "goBack": ["Option+B"]])
        #expect(resolved.bindings[.tagKey3] == ["Option+P"])
        #expect(resolved.command(pressed: "Option+P") == .tagKey3)
        #expect(resolved.bindings[.goBack] == [])
        #expect(resolved.command(pressed: "Option+B") == nil)
    }

    // Settings says why a plain letter is refused, and what a tag key takes.
    @Test func settingsSaysWhatATagKeyNeeds() {
        #expect(
            ShortcutSettingsText.refusal(.needsCommandOrControl, "G", for: .tagKey1)
                == "Typing G in the list filters it. Add ⌥, ⌃ or ⌘ to use it as a tag key.")
        #expect(
            ShortcutSettingsText.refusal(.needsCommandOrControl, "G", for: .newTab)
                == "Typing G in the list filters it. Add ⌘ or ⌃ to use it as a shortcut.")
        #expect(
            ShortcutSettingsText.refusal(.needsCommandOrControl, "Space", for: .tagKey2)
                == "Only Quick Look or Open in Viewer can have Space on its own. Add ⌥, ⌃ or ⌘ to use it for Tag Key 2."
        )
        #expect(ShortcutSettingsText.groupNote(.tags) == ShortcutSettingsText.tagsGroupNote)
        #expect(ShortcutSettingsText.groupNote(.standard) == ShortcutSettingsText.standardGroupNote)
        #expect(ShortcutSettingsText.groupNote(.files) == nil)
    }

    // The search of Settings → Shortcuts finds a tag key by its tag.
    @Test func settingsFindsATagKeyByItsTag() {
        var model = ShortcutSettingsModel(overrides: [:])
        model.tagNames = [.tagKey4: "Portfolio"]
        model.query = "portf"
        #expect(model.groups.map(\.group) == [.tags])
        #expect(model.groups.first?.commands.map(\.id) == [.tagKey4])
        model.query = "tag key"
        #expect(model.groups.first?.commands.count == 9)
    }

    // A tag key is kept by its command with its name and color; what isn't a tag key, has no name or a color that
    // isn't Finder's is dropped or made none.
    @Test func savedTagsAreReadAsTheAppUsesThem() throws {
        let node = try JSONNode.parse(
            Data(
                """
                {"tagKey1": {"name": "Green", "color": 2}, "tagKey2": {"name": "Print"},
                 "tagKey3": {"name": "Odd", "color": 12}, "tagKey4": {"name": "  ", "color": 1},
                 "tagKey5": {"color": 3}, "tagKey6": "Red", "tagKey10": {"name": "Gone", "color": 1}}
                """.utf8))
        #expect(
            TagKeys.sanitize(node) == [
                "tagKey1": TagKeyTag(name: "Green", color: 2), "tagKey2": TagKeyTag(name: "Print", color: 0),
                "tagKey3": TagKeyTag(name: "Odd", color: 0),
            ])
        #expect(TagKeys.sanitize(.array([])) == [:])
        #expect(TagKeys.sanitize(nil) == [:])
        let read = PreferencesSanitizer.sanitize(
            .object(["tagKeys": node, "selectNextAfterTagKey": .bool(true)]), defaults: .defaults())
        #expect(read.tagKeys[ShortcutCommandID.tagKey2.rawValue] == TagKeyTag(name: "Print", color: 0))
        #expect(read.selectNextAfterTagKey)
        #expect(AppPreferences.defaults().tagKeys.isEmpty)
        #expect(!AppPreferences.defaults().selectNextAfterTagKey)
    }

    // A tag's key in the Tags menus is its first tag key's main key, by its name, case aside; a tag key with no key
    // shows none.
    @Test func eachTagShowsTheKeyOfItsFirstTagKey() {
        let tags: TagKeyTags = [
            "tagKey1": TagKeyTag(name: "Green", color: 2), "tagKey2": TagKeyTag(name: "green", color: 2),
            "tagKey3": TagKeyTag(name: "Print", color: 0), "tagKey4": TagKeyTag(name: "Family", color: 6),
        ]
        var bindings = ShortcutCommands.defaultBindings
        bindings[.tagKey1] = []
        bindings[.tagKey2] = ["Option+2", "Option+Shift+2"]
        bindings[.tagKey3] = ["Option+P"]
        bindings[.tagKey5] = ["Option+5"]
        #expect(TagKeys.shortcuts(tags: tags, bindings: bindings) == ["green": "Option+2", "print": "Option+P"])
    }

    // After a tag key, the item after the last one selected; with none after, the one before the first, when asked.
    @Test func theNextItemIsTheOneAfterTheLastSelected() {
        #expect(TagKeys.nextIndex(selected: [2], count: 5, orBefore: false) == 3)
        #expect(TagKeys.nextIndex(selected: [3, 1], count: 5, orBefore: false) == 4)
        #expect(TagKeys.nextIndex(selected: [4], count: 5, orBefore: false) == nil)
        #expect(TagKeys.nextIndex(selected: [4], count: 5, orBefore: true) == 3)
        #expect(TagKeys.nextIndex(selected: [2, 4], count: 5, orBefore: true) == 1)
        #expect(TagKeys.nextIndex(selected: [0], count: 1, orBefore: true) == nil)
        #expect(TagKeys.nextIndex(selected: [], count: 5, orBefore: true) == nil)
        #expect(TagKeys.nextIndex(selected: [7], count: 5, orBefore: true) == nil)
    }

    // The palette lists a tag key that has a tag by its tag, with its key, and none that has no tag; it runs where
    // Tags… can.
    @Test func thePaletteListsEachTagKeyByItsTag() throws {
        var bindings = ShortcutCommands.defaultBindings
        bindings[.tagKey2] = ["Option+1"]
        let tags: TagKeyTags = [
            "tagKey2": TagKeyTag(name: "Green", color: 2), "tagKey5": TagKeyTag(name: "Print", color: 0),
        ]
        let states = CommandPaletteTests.states()
        let entries = CommandPalette.entries(bindings: bindings, states: states, tagKeys: tags)
        let green = try #require(entries.first { $0.id == "tagKey2" })
        #expect(green.title == "Toggle Tag: Green")
        #expect(green.keys == ["⌥", "1"])
        #expect(green.group == .tags)
        #expect(green.run == .windowKey(.tagKey2))
        #expect(green.place == nil)
        #expect(green.icon == .tags)
        #expect(!green.help.isEmpty && green.help.count <= 80 && !green.help.hasSuffix("."))
        #expect(entries.first { $0.id == "tagKey5" }?.title == "Toggle Tag: Print")
        #expect(entries.first { $0.id == "tagKey5" }?.keys == [])
        #expect(!entries.contains { $0.id == "tagKey1" })
        #expect(CommandPalette.entries(bindings: bindings, states: states).allSatisfy { $0.group != .tags })
        // Dimmed where Remove All Tags is; on where only Tags… is dimmed (a file the viewer shows in place).
        var locked = ApplicationMenuState.initial
        locked.disabledCommands = [.removeAllTags]
        let dimmed = CommandPalette.entries(
            bindings: bindings, states: CommandPaletteTests.states(locked), tagKeys: tags)
        #expect(dimmed.first { $0.id == "tagKey2" }?.enabled == false)
        var viewer = ApplicationMenuState.initial
        viewer.disabledCommands = [.editTags]
        let shown = CommandPalette.entries(
            bindings: bindings, states: CommandPaletteTests.states(viewer), tagKeys: tags)
        #expect(shown.first { $0.id == "tagKey2" }?.enabled == true)
    }

    // Help has a line for each tag key, shown once it has a key, and the topic says what they do.
    @Test func helpNamesTheTagKeys() {
        for command in TagKeys.slotCommands {
            #expect(HelpContent.line(of: command) != nil)
        }
        var bindings = ShortcutCommands.defaultBindings
        bindings[.tagKey1] = ["Option+1"]
        let display = ShortcutDisplay(
            shortcuts: ResolvedShortcuts(
                bindings: bindings, commandByShortcut: ["Option+1": .tagKey1], shortcutOrder: ["Option+1"]))
        #expect(HelpContent.listShortcuts(display).contains { $0.shortcut == "Option+1" })
        #expect(!HelpContent.listShortcuts().contains { $0.description.contains("tag key") })
        let rows = HelpContent.topic(.files).sections.flatMap(\.rows)
        #expect(rows.contains { $0.label == "Tag keys" && $0.description.contains("Settings → Shortcuts → Tags") })
    }
}
