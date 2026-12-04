// Tag keys in a window: a key puts its tag on the selection, never taking it off, one Undo a press, the next item after it
// when Settings says so or the filters come to hide what was tagged, the file a viewer shows, the viewer's own keys of
// the tag keys and of Remove All Tags, and the Tags menus' keys and line to Settings
import AppKit
import FTFileSystem
import FTFoundation
import FTOperations
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct TagKeyPressTests {
        static let green = TagKeyTag(name: "Green", color: FinderTagColor.green.rawValue)
        /// A tag no item on this Mac has: its key still puts it on, in the color saved.
        static let gone = TagKeyTag(name: "Kept By Key Only", color: FinderTagColor.purple.rawValue)

        /// The harness's folder with three more files to tag, beside its note, and the app's file operations.
        func opened(_ harness: ExplorerHarness) async throws -> MainWindowController {
            for name in ["a.txt", "b.txt", "c.txt"] {
                try "x".write(to: harness.folder.appending(name), atomically: true, encoding: .utf8)
            }
            let tab = try await harness.open()
            #expect(await waitUntil { tab.content.entries.filter { !$0.kind.isDirectoryKind }.count >= 4 })
            try harness.keepWriteOperations()
            tab.content.focusList()
            return tab
        }

        func files(_ tab: MainWindowController) -> [String] {
            tab.content.entries.filter { !$0.kind.isDirectoryKind }.map(\.path)
        }

        /// Tag Key 1 puts on Green with ⌥1, Tag Key 2 the tag no item has with ⌥2, Tag Key 3 has a key and no tag, and 4 and
        /// 5 have none.
        func setKeys(_ tab: MainWindowController, selectNext: Bool = false) {
            tab.updatePreferences {
                $0.tagKeys = ["tagKey1": Self.green, "tagKey2": Self.gone]
                // The others set to None, as Settings saves them: no default of theirs comes in.
                $0.tagKeysCleared = ["tagKey3", "tagKey4", "tagKey5"]
                $0.shortcutOverrides = ["tagKey1": ["Option+1"], "tagKey2": ["Option+2"], "tagKey3": ["Option+3"]]
                $0.selectNextAfterTagKey = selectNext
            }
        }

        /// ⌥ and a digit, as the keyboard sends it to the window.
        func option(_ digit: Int, _ tab: MainWindowController, repeating: Bool = false) throws -> NSEvent {
            let codes: [Int: UInt16] = [1: 18, 2: 19, 3: 20]
            return try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [.option], timestamp: 0,
                    windowNumber: tab.window?.windowNumber ?? 0, context: nil, characters: "¡",
                    charactersIgnoringModifiers: String(digit), isARepeat: repeating, keyCode: codes[digit] ?? 18))
        }

        /// Every tag key pressed so far, written.
        func written(_ tab: MainWindowController) async {
            #expect(await waitUntil { tab.tagKeyWriting == nil && !tab.isWriteLocked })
        }

        func read(_ path: String) -> [FinderTag] { (try? FinderTags.read(path)) ?? [] }

        func undoTitle() -> String? { AppWriteOperations.current?.undoHistory.menu().undo }

        // The key puts its tag on the selected items that don't have it, in its color, and never takes it off: pressed
        // again, with all of them having it, nothing changes. Each press that changes something is one Undo, named for
        // what it changed, and Undo puts the tags back.
        @Test func aTagKeyPutsItsTagOnAndNeverTakesItOff() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await opened(harness)
            let paths = Array(files(tab).prefix(2))
            defer { for path in paths { try? FinderTags.write([], to: path) } }
            let work = FinderTag(name: "Work", color: nil)
            let green = FinderTag(name: "Green", color: .green)
            try FinderTags.write([work, green], to: paths[0])
            setKeys(tab)
            tab.content.select(paths: paths)

            // The Icons view's own keys and the window's both reach it.
            let icons = try #require(tab.content.pane as? ItemGridPane)
            #expect(icons.handleKeyDown(try option(1, tab)))
            await written(tab)
            #expect(read(paths[0]) == [work, green])
            #expect(read(paths[1]) == [green])
            // Only the item that didn't have it changed.
            let added = "Tags of \u{201C}\(NodePath.basename(paths[1]))\u{201D}"
            #expect(undoTitle() == added)
            // Selected as before: moving on is off at first.
            #expect(tab.content.selection.paths == paths)

            // Again, every item having it: it stays on every one, and nothing is written.
            #expect(tab.windowKeyDown(try option(1, tab)))
            await written(tab)
            #expect(read(paths[0]) == [work, green])
            #expect(read(paths[1]) == [green])
            #expect(undoTitle() == added)
            // A key held down tags once a press.
            #expect(tab.windowKeyDown(try option(1, tab, repeating: true)))
            await written(tab)
            #expect(read(paths[1]) == [green])

            tab.perform(.undo)
            #expect(await waitUntil { self.read(paths[1]).isEmpty })
            #expect(read(paths[0]) == [work, green])
            await written(tab)

            // The List's keys too.
            tab.perform(.viewAsDetails)
            tab.content.focusList()
            let list = try #require(tab.content.pane as? ListViewController)
            tab.content.select(paths: paths)
            #expect(list.handleKeyDown(try option(1, tab)))
            await written(tab)
            #expect(read(paths[1]) == [green])
            #expect(read(paths[0]) == [work, green])
            await harness.close()
        }

        // A tag no item has any more is still put on, in the color it was chosen in; a key with no tag, or nothing to
        // act on, does nothing.
        @Test func aTagNoItemHasIsPutOnInItsColor() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await opened(harness)
            let path = try #require(files(tab).first)
            defer { try? FinderTags.write([], to: path) }
            setKeys(tab)
            tab.content.select(paths: [path])
            #expect(tab.windowKeyDown(try option(2, tab)))
            await written(tab)
            #expect(read(path) == [FinderTag(name: Self.gone.name, color: .purple)])
            #expect(undoTitle() == "Tags of \u{201C}\(NodePath.basename(path))\u{201D}")

            // Tag Key 3 has a key and no tag: the key is its own, and nothing is written.
            #expect(tab.windowKeyDown(try option(3, tab)))
            await written(tab)
            #expect(read(path) == [FinderTag(name: Self.gone.name, color: .purple)])
            // Nothing selected: nothing to tag.
            tab.content.applySelection(.empty)
            #expect(tab.pressTagKey(.tagKey1))
            await written(tab)
            #expect(!files(tab).contains { !self.read($0).isEmpty && $0 != path })
            #expect(!tab.pressTagKey(.editTags))
            await harness.close()
        }

        // A tag key on its default puts on its color's tag by the name macOS gives it: on a Mac in German ⌥1 puts on
        // "Rot", the tag Finder's red is, not a second tag "Red" beside it, and Tags… shows ⌥1 on "Rot".
        @Test func aDefaultTagKeyPutsOnTheColorByTheMacsName() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await opened(harness)
            let path = try #require(files(tab).first)
            defer { try? FinderTags.write([], to: path) }
            tab.tagColorNames = { TestTagColorNames.german }
            #expect(tab.preferences.tagKeys.isEmpty && tab.preferences.tagKeysCleared.isEmpty)
            try FinderTags.write([FinderTag(name: "Rot", color: .red)], to: path)
            tab.content.select(paths: [path])
            #expect(tab.windowKeyDown(try option(1, tab)))
            #expect(tab.windowKeyDown(try option(3, tab)))
            await written(tab)
            #expect(read(path) == [FinderTag(name: "Rot", color: .red), FinderTag(name: "Gelb", color: .yellow)])

            var made: TagsPopover?
            tab.shownTagsPopover = { made = $0 }
            tab.editTags([path])
            #expect(await waitUntil { made != nil })
            let popover = try #require(made)
            #expect(popover.keys["rot"] == "⌥1" && popover.keys["gelb"] == "⌥3" && popover.keys["red"] == nil)
            popover.close()
            await harness.close()
        }

        // Showing the next file after a tag key is the viewer's setting: in a list the selection stays, whatever it
        // says.
        @Test func aListKeepsItsSelectionAfterATagKey() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await opened(harness)
            let paths = files(tab)
            defer { for path in paths { try? FinderTags.write([], to: path) } }
            setKeys(tab, selectNext: true)
            tab.content.select(paths: [paths[0]])
            #expect(tab.windowKeyDown(try option(1, tab)))
            #expect(tab.content.selection.paths == [paths[0]])
            await written(tab)
            #expect(read(paths[0]) == [FinderTag(name: "Green", color: .green)])
            #expect(read(paths[1]).isEmpty)
            await harness.close()
        }

        // The filter bar showing only items without tags: an item a tag key tags is left, and the next one selected,
        // with moving on off; the last one left selects the one before it.
        @Test func anItemTheFiltersComeToHideIsLeftForTheNext() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await opened(harness)
            defer { for path in files(tab) { try? FinderTags.write([], to: path) } }
            setKeys(tab)
            tab.perform(.toggleFilterBar)
            #expect(await waitUntil { tab.content.listed.allSatisfy { $0.tagNames != nil } })
            tab.content.toggleFilterValue(FilterValue.noTags.id, in: .tags)
            let paths = files(tab)
            #expect(paths.count >= 4)
            tab.content.select(paths: [paths[1]])
            #expect(tab.windowKeyDown(try option(1, tab)))
            await written(tab)
            #expect(read(paths[1]) == [FinderTag(name: "Green", color: .green)])
            #expect(tab.content.selection.paths == [paths[2]])
            // The last item shown: the one before it.
            let last = try #require(tab.content.entries.last?.path)
            let before = try #require(tab.content.entries.dropLast().last?.path)
            tab.content.select(paths: [last])
            #expect(tab.windowKeyDown(try option(1, tab)))
            await written(tab)
            #expect(tab.content.selection.paths == [before])
            // The filters stay as they were.
            #expect(tab.content.paneFilters.isFiltering)
            await harness.close()
        }

        // Showing only items without tags, an item a tag key tags leaves the list once its tags are read again, with no
        // word from the disk (some servers send none; the harness has no folder watch).
        @Test func anItemTaggedLeavesAListFilteredByTagsWithoutTheFolderReadAgain() async throws {
            let harness = try ExplorerHarness.windowless()
            let folder = try harness.makeFolder(named: "Shots", files: 0)
            for name in ["a.txt", "b.txt", "c.txt"] {
                try "x".write(to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8)
            }
            let tab = try await harness.open(folder.path)
            try harness.keepWriteOperations()
            tab.content.focusList()
            #expect(await waitUntil { tab.content.entries.count == 3 })
            setKeys(tab)
            tab.perform(.toggleFilterBar)
            #expect(await waitUntil { tab.content.listed.allSatisfy { $0.tagNames != nil } })
            tab.content.toggleFilterValue(FilterValue.noTags.id, in: .tags)
            let paths = tab.content.entries.map(\.path)
            tab.content.select(paths: [paths[0]])
            #expect(tab.windowKeyDown(try option(1, tab)))
            await written(tab)
            #expect(await waitUntil { tab.content.entries.map(\.path) == Array(paths.dropFirst()) })
            #expect(tab.content.selection.paths == [paths[1]])
            // With the filter taken off, it shows again.
            tab.content.toggleFilterValue(FilterValue.noTags.id, in: .tags)
            #expect(await waitUntil { tab.content.entries.count == 3 })
            await harness.close()
        }

        // Showing only items without tags, items tagged another way than a tag key (Tags…, the colors) leave the list
        // and the selection with it, so Move to Trash can't act on them out of sight.
        @Test func itemsTaggedByTagsLeaveTheSelectionAsTheyLeaveTheList() async throws {
            let harness = try ExplorerHarness.windowless()
            let folder = try harness.makeFolder(named: "Picks", files: 0)
            for name in ["a.txt", "b.txt", "c.txt"] {
                try "x".write(to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8)
            }
            let tab = try await harness.open(folder.path)
            tab.content.focusList()
            #expect(await waitUntil { tab.content.entries.count == 3 })
            tab.perform(.toggleFilterBar)
            #expect(await waitUntil { tab.content.listed.allSatisfy { $0.tagNames != nil } })
            tab.content.toggleFilterValue(FilterValue.noTags.id, in: .tags)
            let paths = tab.content.entries.map(\.path)
            defer { for path in paths { try? FinderTags.write([], to: path) } }
            let tagged = Array(paths.prefix(2))
            tab.content.select(paths: tagged)
            for path in tagged { try FinderTags.write([FinderTag(name: "Green", color: .green)], to: path) }
            tab.content.tagsChanged(tagged)
            #expect(await waitUntil { tab.content.entries.map(\.path) == [paths[2]] })
            #expect(tab.content.selection.paths.allSatisfy { !tagged.contains($0) })
            #expect(!tab.canPerform(.trashSelection))
            await harness.close()
        }

        // In a folder of files only, showing those without tags: every one tagged at once leaves nothing shown after
        // or before them, and the list lets go of them, so nothing out of sight is left for ⌘⌫ or another key.
        @Test func everyItemTheFiltersComeToHideIsLetGo() async throws {
            let harness = try ExplorerHarness.windowless()
            let folder = try harness.makeFolder(named: "Cull", files: 0)
            for name in ["a.txt", "b.txt", "c.txt"] {
                try "x".write(to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8)
            }
            let tab = try await harness.open(folder.path)
            try harness.keepWriteOperations()
            tab.content.focusList()
            #expect(await waitUntil { tab.content.entries.count == 3 })
            setKeys(tab)
            tab.perform(.toggleFilterBar)
            #expect(await waitUntil { tab.content.listed.allSatisfy { $0.tagNames != nil } })
            tab.content.toggleFilterValue(FilterValue.noTags.id, in: .tags)
            let paths = tab.content.entries.map(\.path)
            tab.content.select(paths: paths)
            #expect(tab.windowKeyDown(try option(1, tab)))
            await written(tab)
            #expect(paths.allSatisfy { read($0) == [FinderTag(name: "Green", color: .green)] })
            #expect(tab.content.selection.isEmpty)
            await harness.close()
        }

        // The command palette runs a tag key that has a tag, by its tag's name.
        @Test func thePaletteRunsATagKey() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await opened(harness)
            let path = try #require(files(tab).first)
            defer { try? FinderTags.write([], to: path) }
            setKeys(tab)
            // On where the key would act: with nothing selected, nothing to tag.
            tab.content.select(paths: [])
            #expect(!tab.tagKeyCanRun)
            tab.content.select(paths: [path])
            #expect(tab.tagKeyCanRun)
            #expect(tab.runPaletteKeyCommand(.tagKey1))
            await written(tab)
            #expect(read(path) == [FinderTag(name: "Green", color: .green)])
            await harness.close()
        }

        // In the viewer that shows a file in place of its folder, the key tags that file, and with moving on on, the
        // next file is shown.
        @Test func aTagKeyTagsTheFileTheViewerShows() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await opened(harness)
            let paths = files(tab)
            defer { for path in paths { try? FinderTags.write([], to: path) } }
            setKeys(tab, selectNext: true)
            let pane = tab.activePane
            tab.content.select(paths: [paths[0]])
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.path == paths[0] && viewer.isText })
            tab.focusPane(pane)
            #expect(await waitUntil { viewer.hasKeyboard })
            // The palette's tag keys are on for the file shown.
            #expect(tab.tagKeyCanRun)
            #expect(tab.viewerPagesKey(try option(1, tab)))
            #expect(await waitUntil { viewer.path == paths[1] })
            await written(tab)
            #expect(read(paths[0]) == [FinderTag(name: "Green", color: .green)])
            #expect(read(paths[1]).isEmpty)
            // Tag Key 3 has no tag: its key is still its own, and nothing is written.
            #expect(tab.viewerPagesKey(try option(3, tab)))
            await written(tab)
            #expect(read(paths[1]).isEmpty)
            await harness.close()
        }

        // The viewer's own key of a tag key, a letter on its own, tags the file the viewer shows while it has the
        // keyboard, as the slot's key does: one Undo, and the next file shown when the viewer's setting says so. In the
        // list the letter is no command's: it types the filter, and nothing is tagged. Remove All Tags in Viewer takes
        // every tag off the file shown. Text being edited keeps the letter, and not a function key, which types nothing.
        @Test func theViewersOwnKeyTagsTheFileShownAndTheListFiltersByIt() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await opened(harness)
            let paths = files(tab)
            defer { for path in paths { try? FinderTags.write([], to: path) } }
            setKeys(tab, selectNext: true)
            tab.updatePreferences {
                $0.shortcutOverrides["viewerTagKey1"] = ["G", "F7"]
                $0.shortcutOverrides["viewerRemoveAllTags"] = ["X", "F8"]
            }
            let g = SettingsTestKit.letter("g", window: tab.window)
            let x = SettingsTestKit.letter("x", window: tab.window)

            // In the list: the letter types the filter, and tags nothing.
            tab.content.select(paths: [paths[0]])
            #expect(!tab.viewerPagesKey(g))
            #expect(!tab.windowKeyDown(g))
            let icons = try #require(tab.content.pane as? ItemGridPane)
            #expect(icons.handleKeyDown(g))
            #expect(tab.content.filter == "g")
            await written(tab)
            #expect(paths.allSatisfy { self.read($0).isEmpty })
            tab.content.clearFilter()
            #expect(tab.content.filter.isEmpty)

            // In the viewer: the file shown is tagged, and the next one shown.
            let pane = tab.activePane
            tab.content.select(paths: [paths[0]])
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.path == paths[0] && viewer.isText })
            tab.focusPane(pane)
            #expect(await waitUntil { viewer.hasKeyboard })
            #expect(tab.viewerPagesKey(g))
            #expect(await waitUntil { viewer.path == paths[1] })
            await written(tab)
            #expect(read(paths[0]) == [FinderTag(name: "Green", color: .green)])
            #expect(read(paths[1]).isEmpty)
            #expect(undoTitle() == "Tags of \u{201C}\(NodePath.basename(paths[0]))\u{201D}")
            // Held down, it tags once a press.
            #expect(tab.viewerPagesKey(SettingsTestKit.key("g", code: 5, repeat: true, window: tab.window)))
            await written(tab)
            #expect(read(paths[1]).isEmpty)
            #expect(viewer.path == paths[1])

            // Remove All Tags in Viewer, with moving on off: every tag comes off the file shown, which stays.
            tab.updatePreferences { $0.selectNextAfterTagKey = false }
            try FinderTags.write(
                [FinderTag(name: "Work", color: nil), FinderTag(name: "Red", color: .red)], to: paths[1])
            #expect(tab.viewerPagesKey(x))
            await written(tab)
            #expect(read(paths[1]).isEmpty)
            #expect(viewer.path == paths[1])
            #expect(undoTitle() == "Tags of \u{201C}\(NodePath.basename(paths[1]))\u{201D}")

            // Text being edited types the letter: the key isn't the viewer's there.
            viewer.setEditing(true)
            tab.window?.makeFirstResponder(viewer.textView)
            #expect(await waitUntil { viewer.textView.isEditable && viewer.hasKeyboard })
            #expect(!tab.viewerPagesKey(g))
            await written(tab)
            #expect(read(paths[1]).isEmpty)
            // A function key types nothing there: it tags, and Remove All Tags' takes them off.
            func functionKey(_ number: Int, _ code: UInt16) -> NSEvent {
                SettingsTestKit.key(
                    String(UnicodeScalar(UInt16(NSF1FunctionKey + number - 1))!), code: code, modifiers: [.function],
                    window: tab.window)
            }
            let text = viewer.textView.string
            #expect(tab.viewerPagesKey(functionKey(7, 98)))
            await written(tab)
            #expect(read(paths[1]) == [FinderTag(name: "Green", color: .green)])
            #expect(tab.viewerPagesKey(functionKey(8, 100)))
            await written(tab)
            #expect(read(paths[1]).isEmpty)
            #expect(viewer.textView.string == text && viewer.path == paths[1])
            viewer.setEditing(false)
            await harness.close()
        }

        // + on its own, as Settings records ⇧=, is the viewer's key of a tag key: ⇧= pressed tags the file shown, and the
        // viewer's bar says the file's tags after its name, as they change.
        @Test func shiftEqualsIsTheViewersPlusAndTheBarSaysTheTags() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await opened(harness)
            let paths = files(tab)
            defer { for path in paths { try? FinderTags.write([], to: path) } }
            setKeys(tab)
            tab.updatePreferences { $0.shortcutOverrides["viewerTagKey1"] = ["+"] }
            let pane = tab.activePane
            tab.content.select(paths: [paths[0]])
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.path == paths[0] && viewer.isText })
            tab.focusPane(pane)
            #expect(await waitUntil { viewer.hasKeyboard })
            #expect(viewer.tagsShown.isEmpty)
            let shiftEquals = SettingsTestKit.key("+", code: 24, modifiers: [.shift], ignoring: "=", window: tab.window)
            #expect(tab.viewerPagesKey(shiftEquals))
            await written(tab)
            #expect(read(paths[0]) == [FinderTag(name: "Green", color: .green)])
            #expect(await waitUntil { viewer.tagsShown == "Green" })
            // Pressed again, the tag stays: a tag key never takes it off. Remove All Tags does, and the bar says none.
            #expect(tab.viewerPagesKey(shiftEquals))
            await written(tab)
            #expect(read(paths[0]) == [FinderTag(name: "Green", color: .green)])
            tab.removeAllTagsByKey()
            await written(tab)
            #expect(read(paths[0]).isEmpty)
            #expect(await waitUntil { viewer.tagsShown.isEmpty })
            await harness.close()
        }

        // The viewer's key of a slot with no tag is still its own, and writes nothing; one given ⌥ and a letter acts
        // in the viewer as a letter does, and runs nothing in the list.
        @Test func theViewersOwnKeyOfASlotWithNoTagWritesNothing() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await opened(harness)
            let paths = files(tab)
            defer { for path in paths { try? FinderTags.write([], to: path) } }
            setKeys(tab)
            tab.updatePreferences {
                $0.shortcutOverrides["viewerTagKey3"] = ["N"]
                $0.shortcutOverrides["viewerTagKey2"] = ["Option+P"]
            }
            let optionP = SettingsTestKit.letter("p", .option, window: tab.window)
            tab.content.select(paths: [paths[0]])
            // In the list the window keeps ⌥P, as any command's key, and tags nothing.
            #expect(tab.windowKeyDown(optionP))
            await written(tab)
            #expect(read(paths[0]).isEmpty)

            let pane = tab.activePane
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.path == paths[0] && viewer.isText })
            tab.focusPane(pane)
            #expect(await waitUntil { viewer.hasKeyboard })
            #expect(tab.viewerPagesKey(SettingsTestKit.letter("n", window: tab.window)))
            await written(tab)
            #expect(read(paths[0]).isEmpty)
            #expect(tab.viewerPagesKey(optionP))
            await written(tab)
            #expect(read(paths[0]) == [FinderTag(name: Self.gone.name, color: .purple)])
            await harness.close()
        }

        // The Tags… popover shows each tag's key on its row, as the filter bar's Tags does, and the File menu's colors
        // name their keys.
        @Test func theTagsMenusShowTheKeys() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await opened(harness)
            let path = try #require(files(tab).first)
            setKeys(tab)
            var made: TagsPopover?
            tab.shownTagsPopover = { made = $0 }
            tab.editTags([path])
            #expect(await waitUntil { made != nil })
            let popover = try #require(made)
            #expect(popover.keys == ["green": "⌥1", Self.gone.key: "⌥2"])

            tab.perform(.toggleFilterBar)
            let bar = tab.content.container.filterBar
            #expect(bar.tagKeyLabels() == ["green": "⌥1", Self.gone.key: "⌥2"])
            let choices = FilterChoicesPopover(
                group: .tags, rows: { [] }, onToggle: { _ in }, onClearGroup: {}, keys: bar.tagKeyLabels())
            #expect(choices.key(of: FilterValue.tag("Green")) == "⌥1")
            #expect(choices.key(of: FilterValue.tag("Red")) == nil)
            #expect(choices.key(of: FilterValue.noTags) == nil)
            let kinds = FilterChoicesPopover(group: .category, rows: { [] }, onToggle: { _ in }, onClearGroup: {})
            #expect(kinds.key(of: FilterValue.tag("Green")) == nil)

            // The colors named as a Mac in English names them, whatever this Mac's language.
            tab.tagColorNames = { TestTagColorNames.english }
            let row = TagColorsMenuRow { _ in }
            let names = tab.tagColorNames()
            row.showKeys(TagKeyLabel.labels(tab.preferences, colorNames: names), names: names)
            let greenButton = try #require(row.buttons.first { $0.color == .green })
            #expect(greenButton.toolTip == "Green (⌥1)")
            #expect(row.buttons.first { $0.color == .red }?.toolTip == "Red")
            // On a Mac in German the green tag is "Grün": the key puts on "Green", another tag, and the color has none.
            row.showKeys(
                TagKeyLabel.labels(tab.preferences, colorNames: TestTagColorNames.german),
                names: TestTagColorNames.german)
            #expect(greenButton.toolTip == "Grün" && greenButton.key == nil)
            popover.close()
            await harness.close()
        }
    }
}
