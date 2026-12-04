// The recorder is driven with key events as the window hands them over (performKeyEquivalent, keyDown)
import AppKit
import FTFoundation
import Testing

@testable import FTAppKit

@MainActor
@Suite struct ShortcutSettingsTests {
    typealias Kit = SettingsTestKit

    private func make(_ preferences: AppPreferences = .defaults(theme: .light)) throws -> (
        SettingsWindowController, SettingsRecorder, ShortcutSettingsView
    ) {
        let (controller, recorder) = Kit.make(tab: .shortcuts, preferences: preferences)
        let view = try #require(controller.settingsView.page?.shortcuts)
        return (controller, recorder, view)
    }

    private func slot(_ id: ShortcutCommandID, _ index: Int, in view: ShortcutSettingsView) throws -> ShortcutSlotView {
        try #require(view.slotView(ShortcutSlot(id: id, index: index)), "no slot \(id) \(index)")
    }

    /// The key as the window hands it over: first as a key equivalent (where the menu would take it), then as a key.
    @discardableResult
    private func press(_ event: NSEvent, in controller: SettingsWindowController) -> Bool {
        guard let window = controller.window else { return false }
        if window.performKeyEquivalent(with: event) { return true }
        window.firstResponder?.keyDown(with: event)
        return false
    }

    private func notes(_ view: ShortcutSettingsView) -> [String] { texts("settings.shortcuts.note", in: view) }

    // Compare's row has the viewer's key on a second line, ⌃⌘Y for the app and C in the viewer, as the tag keys' rows
    // have; the Viewer group has no Compare of its own.
    @Test func compareHasItsViewerKeyOnASecondLine() throws {
        let (_, _, view) = try make()
        let row = try #require(view.row(.compare))
        #expect(view.row(.viewerCompare) === row)
        #expect(row.viewerCommand?.id == .viewerCompare)
        #expect(row.slots.map(\.stringValue) == ["⌃⌘Y", "Key 2"])
        #expect(row.viewerSlots.map(\.stringValue) == ["C", "Key 2"])
        #expect((row.appCaption?.stringValue, row.viewerCaption?.stringValue) == ("App", "Viewer"))
        let viewer = try #require(view.groups.first { $0.group == .viewer })
        #expect(!viewer.rows.contains { $0.command.id == .viewerCompare })
    }

    @Test func listsEveryCommandWithItsKeysGroupedAndTheStandardOnesAsFixed() throws {
        let (_, _, view) = try make()
        #expect(
            view.groups.map { $0.titleText.stringValue } == [
                "Navigation", "Windows, Tabs and Panes", "Files", "Tags", "Search", "View", "Viewer",
                "Standard Shortcuts",
            ])
        // Every command has a row, but the viewer’s keys of the tag keys, Remove All Tags and Compare, which are on
        // theirs, and the choices that are never given a key (the columns, the captions), which the menus and the palette
        // have.
        let listed = ShortcutCommands.all.filter { !$0.keyless }
        #expect(view.rows.count == listed.filter { !ViewerKeyRows.isShownOnItsCommandsRow($0.id) }.count)
        #expect(
            view.rows.flatMap { [$0.command.id] + ($0.viewerCommand.map { [$0.id] } ?? []) }.count == listed.count)
        #expect(view.row(.showSizeColumn) == nil && view.row(.customizeToolbar) == nil)
        #expect(texts("settings.shortcuts.intro", in: view) == [ShortcutSettingsText.intro])
        let standard = try #require(view.groups.last)
        #expect(
            standard.groupNote?.stringValue
                == "These are the same in every Mac app or shared with text fields, so they can’t be changed.")
        #expect(standard.rows.allSatisfy { $0.slots.isEmpty && !$0.fixedKeys.isEmpty })
        #expect(views("settings.shortcuts.fixedKey", in: standard).count > 0)
        // A command with one key has a second, empty place; the keys are written ⌃⌥⇧⌘ then the key.
        let newFolder = try #require(view.row(.newFolder))
        #expect(newFolder.slots.map(\.stringValue) == ["⇧⌘N", "Key 2"])
        #expect(newFolder.slots[1].accessibilityLabel() == "Add an alternate shortcut for New Folder")
        // A command with no key: either empty place adds its first key, as a click on Key 2 records Key 1.
        let duplicate = try #require(view.row(.duplicatePane))
        #expect(duplicate.slots.map(\.stringValue) == ["Key 1", "Key 2"])
        #expect(
            duplicate.slots.map { $0.accessibilityLabel() }
                == Array(repeating: "Add a shortcut for Duplicate Pane", count: 2))
        #expect(newFolder.slots.allSatisfy { $0.frame.width >= 52 && $0.frame.height == 20 })
        #expect(view.row(.renameSelection)?.hintText?.stringValue == "Return renames too: Settings → Files.")
        #expect(
            view.row(.openSelectedItem)?.hintText?.stringValue
                == "Opens the selected items in their apps, whatever a double-click does.")
        #expect(
            view.row(.toggleFavorite)?.hintText?.stringValue == "Removes the folder when it is a favorite already.")
        #expect(!view.restoreAllButton.isEnabled)
    }

    @Test func recordsANewKeyForACommandAndSavesOnlyWhatDiffersFromTheDefaults() throws {
        let (controller, recorder, view) = try make()
        let place = try slot(.newFolder, 1, in: view)
        place.perform()
        #expect(place.isRecording)
        #expect(place.stringValue == "Press keys…")
        #expect(place.accessibilityLabel() == "Press the alternate shortcut for New Folder")
        #expect(controller.window?.firstResponder === place)
        // ⌘D would be Duplicate's in the menu: the recorder has it first.
        #expect(press(Kit.letter("j", [.command, .option], window: controller.window), in: controller))
        #expect(!place.isRecording)
        #expect(try slot(.newFolder, 1, in: view).stringValue == "⌥⌘J")
        #expect(
            recorder.saved["shortcutOverrides"]
                == .object(["newFolder": .array([.string("Cmd+Shift+N"), .string("Cmd+Option+J")])]))
        #expect(view.restoreAllButton.isEnabled)
        #expect(view.row(.newFolder)?.restoreButton.isHidden == false)
    }

    @Test func waitsForAKeyWhileOnlyModifiersAreDownAndEscCancels() throws {
        let (controller, recorder, view) = try make()
        let place = try slot(.newFolder, 1, in: view)
        place.perform()
        // A modifier on its own is no key down; a repeat is ignored.
        #expect(
            press(
                Kit.letter("k", .command, window: controller.window).withRepeat(window: controller.window),
                in: controller))
        #expect(place.isRecording)
        // Esc is the answer, and doesn't reach the window: recording ends with nothing saved.
        #expect(press(Kit.key(Kit.escape.0, code: Kit.escape.1, window: controller.window), in: controller))
        #expect(!place.isRecording)
        #expect(place.stringValue == "Key 2")
        // Clicking it again while recording stops recording.
        place.perform()
        place.perform()
        #expect(!place.isRecording)
        // Tab leaves the key, as it leaves any control: the window has it.
        place.perform()
        #expect(!place.record(Kit.key(Kit.tab.0, code: Kit.tab.1, window: controller.window)))
        _ = controller.window?.makeFirstResponder(nil)
        #expect(!place.isRecording)
        #expect(recorder.patches.isEmpty)
    }

    @Test func saysWhyAKeyCanNotBeUsedAndGoesOnRecording() throws {
        let (controller, _, view) = try make()
        let place = try slot(.newFolder, 1, in: view)
        place.perform()
        press(Kit.letter("k", window: controller.window), in: controller)
        #expect(notes(view) == ["Typing K in the list filters it. Add ⌘ or ⌃ to use it as a shortcut."])
        #expect(place.isRecording)
        let note = try #require(view.row(.newFolder)?.noteText)
        // A key that can't be used is said in the danger colour.
        #expect(note.textColor == NSColor(AppearanceModel.shared.theme.palette.dangerText))
        // ⌘Q goes to the recorder too, and is Quit's for good.
        press(Kit.letter("q", .command, window: controller.window), in: controller)
        #expect(notes(view) == ["⌘Q is always Quit File Trail. Choose another key."])
        press(Kit.letter(".", .command, window: controller.window), in: controller)
        #expect(notes(view) == ["⌘. cancels dialogs, as Esc does. Choose another key."])
        press(Kit.key(Kit.space.0, code: Kit.space.1, window: controller.window), in: controller)
        // Space on its own is kept for the commands that may have it, and the note names those.
        #expect(
            notes(view) == [
                "Only Quick Look or Open in Viewer can have Space on its own. Add ⌘ or ⌃ to use it for New Folder."
            ])
        press(Kit.key("?", code: 44, modifiers: .shift, window: controller.window), in: controller)
        #expect(notes(view) == ["Typing ? in the list filters it. Add ⌘ or ⌃ to use it as a shortcut."])
        #expect(place.isRecording)
        // Open in Viewer has Space by default, its only key, and can have it back; Quick Look can be
        // given it, though no other command can have it.
        let viewer = try slot(.viewFile, 0, in: view)
        controller.window?.makeFirstResponder(viewer)
        viewer.keyDown(with: Kit.key(Kit.backspace.0, code: Kit.backspace.1, window: controller.window))
        #expect(try slot(.viewFile, 0, in: view).stringValue == "Key 1")
        try slot(.quickLookSelection, 1, in: view).perform()
        press(Kit.key(Kit.space.0, code: Kit.space.1, window: controller.window), in: controller)
        #expect(try slot(.quickLookSelection, 1, in: view).stringValue == "Space")
        #expect(notes(view).isEmpty)
        try slot(.viewFile, 0, in: view).perform()
        press(Kit.key(Kit.space.0, code: Kit.space.1, window: controller.window), in: controller)
        #expect(notes(view) == ["Space is already used by Quick Look."])
        Kit.click(view.row(.viewFile)?.reassignButton)
        #expect(try slot(.viewFile, 0, in: view).stringValue == "Space")
        #expect(try slot(.quickLookSelection, 1, in: view).stringValue == "Key 2")
    }

    // A key the command has already, in either place, ends the recording with no change and no note.
    @Test func aKeyTheCommandAlreadyHasEndsTheRecordingWithNoChange() throws {
        let (controller, recorder, view) = try make()
        // New Folder's ⌘⇧N is its main key: from the alternate place the key is its own.
        let place = try slot(.newFolder, 1, in: view)
        place.perform()
        #expect(place.isRecording)
        press(Kit.letter("n", [.command, .shift], window: controller.window), in: controller)
        #expect(try !slot(.newFolder, 1, in: view).isRecording)
        #expect(notes(view).isEmpty)
        #expect(try slot(.newFolder, 1, in: view).stringValue == "Key 2")
        // And a note a refused key left goes with it.
        let again = try slot(.newFolder, 1, in: view)
        again.perform()
        press(Kit.letter("n", window: controller.window), in: controller)
        #expect(!notes(view).isEmpty)
        press(Kit.letter("n", [.command, .shift], window: controller.window), in: controller)
        #expect(try !slot(.newFolder, 1, in: view).isRecording)
        #expect(notes(view).isEmpty)
        #expect(recorder.saved["shortcutOverrides"] == nil)
        #expect(!view.restoreAllButton.isEnabled)
    }

    @Test func asksBeforeTakingAKeyFromAnotherCommand() throws {
        let (controller, recorder, view) = try make()
        try slot(.newFolder, 1, in: view).perform()
        press(Kit.letter("d", .command, window: controller.window), in: controller)
        #expect(notes(view) == ["⌘D is already used by Duplicate."])
        let row = try #require(view.row(.newFolder))
        #expect(row.reassignButton?.title == "Reassign")
        #expect(row.reassignButton?.isDefault == true)
        #expect(row.cancelButton?.title == "Cancel")
        // Cancel changes nothing.
        Kit.click(row.cancelButton)
        #expect(notes(view).isEmpty)
        #expect(recorder.patches.isEmpty)
        // Reassign moves the key here: Duplicate loses it.
        try slot(.newFolder, 1, in: view).perform()
        press(Kit.letter("d", .command, window: controller.window), in: controller)
        Kit.click(view.row(.newFolder)?.reassignButton)
        #expect(view.row(.newFolder)?.slots.map(\.stringValue) == ["⇧⌘N", "⌘D"])
        #expect(view.row(.duplicateSelection)?.slots.first?.stringValue != "⌘D")
    }

    // ⌘⇧= types ⌘+ on most keyboards: it is Make Bigger's key, shown as the default shows it.
    @Test func takesCommandShiftEqualsAsMakeBiggersCommandPlus() throws {
        let (controller, _, view) = try make()
        try slot(.newFolder, 1, in: view).perform()
        press(Kit.key("+", code: 24, modifiers: [.command, .shift], window: controller.window), in: controller)
        #expect(notes(view) == ["⌘+ is already used by Make Bigger."])
        Kit.click(view.row(.newFolder)?.reassignButton)
        #expect(view.row(.newFolder)?.slots.map(\.stringValue) == ["⇧⌘N", "⌘+"])
        #expect(view.row(.increaseSize)?.slots.map(\.stringValue).contains("⌘+") == false)
    }

    // The conflict: after a refusal, the recorder still takes ⌘D before the menu would; the row grows to 60 with the
    // note and its buttons on one line under the keys.
    @Test func drawsTheConflictUnderTheKeysWithReassignAndCancelAtTheEnd() throws {
        let (controller, _, view) = try make()
        view.setQuery("Move to Trash")
        let place = try slot(.trashSelection, 1, in: view)
        place.perform()
        press(Kit.letter("k", window: controller.window), in: controller)
        #expect(notes(view) == ["Typing K in the list filters it. Add ⌘ or ⌃ to use it as a shortcut."])
        #expect(press(Kit.letter("d", .command, window: controller.window), in: controller))
        #expect(notes(view) == ["⌘D is already used by Duplicate."])
        Kit.layout(controller)
        let row = try #require(view.row(.trashSelection))
        let width = row.frame.width
        #expect(width == 540)
        #expect(row.arrange(width: width) == 60)
        let note = try #require(row.noteText)
        let reassign = try #require(row.reassignButton)
        let cancel = try #require(row.cancelButton)
        // 5 of padding, the line of 22, 6, then the buttons' 22 with the note centred on them.
        #expect(reassign.frame.minY == 33 && cancel.frame.minY == 33 && reassign.frame.height == 22)
        #expect(abs(note.frame.midY - reassign.frame.midY) < 0.01)
        #expect(cancel.frame.maxX == width)
        #expect(cancel.frame.minX - reassign.frame.maxX == 6)
        #expect(reassign.frame.minX - note.frame.maxX == 10)
        // Cancel takes the note away and the row back to its one line.
        Kit.click(cancel)
        #expect(notes(view).isEmpty)
        #expect(view.row(.trashSelection)?.arrange(width: width) == 32)
    }

    // Every row has the same fixed columns, so nothing moves: ↺ (only on a changed row), Key 1 and Key 2, each key as
    // wide on every row. An empty key is named; an empty Key 2 is fainter. A click on an empty Key 2 of a command
    // with no key records Key 1, where its key goes.
    @Test func everyRowHasKeyOneAndKeyTwoInFixedColumns() throws {
        let preferences = AppPreferences.defaults(theme: .light).with {
            $0.shortcutOverrides = ["openLocationSheet": ["Cmd+K", "Ctrl+Option+Shift+Cmd+Space"]]
        }
        let (controller, _, view) = try make(preferences)
        Kit.layout(controller)
        let rows = try [.goBack, .goHomeRootTree, .goLibrary, .openLocationSheet].map {
            try #require(view.row($0))
        }
        #expect(
            rows.map { $0.slots.map(\.stringValue) } == [
                ["⌘[", "⌘←"], ["⇧⌘H", "Key 2"], ["Key 1", "Key 2"], ["⌘K", "⌃⌥⇧⌘Space"],
            ])
        for index in 0..<2 {
            #expect(Set(rows.map { $0.slots[index].frame.minX }).count == 1)
            #expect(rows.allSatisfy { $0.slots[index].frame.width == ShortcutSlotView.width })
        }
        #expect(rows.map(\.restoreButton.isHidden) == [true, true, true, false])
        let restore = rows[3].restoreButton
        #expect(restore.toolTip == "Restore Default")
        #expect(restore.frame.maxX < rows[3].slots[0].frame.minX)
        let emptyKey1 = rows[2].slots[0].textColor?.alphaComponent ?? 0
        let emptyKey2 = rows[2].slots[1].textColor?.alphaComponent ?? 0
        #expect(emptyKey2 < emptyKey1)
        // A click on Library's Key 2 records its Key 1.
        rows[2].slots[1].perform()
        #expect(view.model.recording == ShortcutSlot(id: .goLibrary, index: 0))
        #expect(try slot(.goLibrary, 0, in: view).stringValue == "Press keys…")
        #expect(controller.window?.firstResponder === (try slot(.goLibrary, 0, in: view)))
    }

    // The conflict's "+" and the key's badge under the pointer, left where it clicked: the slot under it is filled
    // (10% of the text color, #e2e2e2 on the page's #f8f8f8), and the row under it shows the badge.
    @Test func aRowUnderThePointerShowsTheBadgeAndTheSlotItsFill() throws {
        let (controller, _, view) = try make()
        let window = try #require(controller.window)
        let row = try #require(view.row(.newFolder))
        let place = row.slots[1]
        place.perform()
        press(Kit.letter("d", .command, window: window), in: controller)
        #expect(notes(view) == ["⌘D is already used by Duplicate."])
        #expect(row.clearButtons[0].isHidden)
        let entered = try #require(
            NSEvent.enterExitEvent(
                with: .mouseEntered, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil))
        // Between the border and the "+", on a transparent bitmap.
        func fillAlpha() throws -> CGFloat {
            let bitmap = try #require(place.bitmapImageRepForCachingDisplay(in: place.bounds))
            place.cacheDisplay(in: place.bounds, to: bitmap)
            return try #require(bitmap.colorAt(x: bitmap.pixelsWide / 4, y: bitmap.pixelsHigh / 2)).alphaComponent
        }
        // The pointer on the row's name, then on the place; the page scrolls the place in sight as it draws.
        var under: NSView = row.labelText
        view.pointerLocation = { under.convert(NSPoint(x: under.bounds.midX, y: under.bounds.midY), to: nil) }
        row.mouseEntered(with: entered)
        #expect(!row.clearButtons[0].isHidden)
        #expect(row.clearButtons[1].isHidden)
        #expect(try fillAlpha() == 0)
        under = place
        place.mouseEntered(with: entered)
        #expect(try fillAlpha() > 0)
    }

    // A scroll moves the rows under a pointer that stays put: the row scrolled away from under it hides its badges
    // and its key's fill, the row scrolled under it shows them, and a pointer off the window leaves none hovered.
    @Test func aScrollUnderAStillPointerMovesTheHoverToTheRowUnderIt() throws {
        let (controller, _, view) = try make()
        let window = try #require(controller.window)
        let scroll = controller.settingsView.scroll
        let document = try #require(scroll.documentView)
        // The first row on screen with a key.
        let first = try #require(
            view.rows.first {
                $0.slots.first?.shortcut != nil
                    && scroll.contentView.bounds.contains($0.convert($0.bounds, to: document))
            })
        func center(_ slot: ShortcutSlotView) -> NSPoint {
            slot.convert(NSPoint(x: slot.bounds.midX, y: slot.bounds.midY), to: document)
        }
        // A row further down whose first key sits under the same x.
        let rows = view.rows
        let start = try #require(rows.firstIndex { $0 === first })
        let second = try #require(
            rows[(start + 1)...].first {
                $0.slots.first?.shortcut != nil && abs(center($0.slots[0]).x - center(first.slots[0]).x) < 1
            })
        var pointer: NSPoint? = first.slots[0].convert(
            NSPoint(x: first.slots[0].bounds.midX, y: first.slots[0].bounds.midY), to: nil)
        view.pointerLocation = { pointer }
        let entered = try #require(
            NSEvent.enterExitEvent(
                with: .mouseEntered, location: pointer ?? .zero, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil))
        first.mouseEntered(with: entered)
        first.slots[0].mouseEntered(with: entered)
        #expect(!first.clearButtons[0].isHidden)
        #expect(second.clearButtons[0].isHidden)

        func scrollPage(by delta: CGFloat) {
            scroll.contentView.scroll(to: NSPoint(x: 0, y: scroll.contentView.bounds.minY + delta))
            scroll.reflectScrolledClipView(scroll.contentView)
        }
        let delta = center(second.slots[0]).y - center(first.slots[0]).y
        scrollPage(by: delta)
        #expect(first.clearButtons[0].isHidden)
        #expect(!first.slots[0].isHovering)
        #expect(!second.clearButtons[0].isHidden)
        #expect(second.slots[0].isHovering)
        #expect(rows.filter { !$0.clearButtons.allSatisfy(\.isHidden) }.map(\.command.id) == [second.command.id])

        // A row the scroll passed over that was told the pointer came, and was told no more: the next row the
        // pointer comes onto takes the hover from it.
        first.mouseEntered(with: entered)
        #expect(!first.clearButtons[0].isHidden)
        second.mouseEntered(with: entered)
        #expect(first.clearButtons[0].isHidden)
        #expect(!second.clearButtons[0].isHidden)

        scrollPage(by: -delta)
        #expect(!first.clearButtons[0].isHidden)
        #expect(second.clearButtons[0].isHidden)

        pointer = nil
        scrollPage(by: 1)
        #expect(rows.allSatisfy { $0.clearButtons.allSatisfy(\.isHidden) && !$0.slots.contains(where: \.isHovering) })
    }

    // A place's remove badge comes with the keyboard, with no pointer on the row, and goes with it.
    @Test func aKeysRemoveBadgeShowsWhileTheKeyboardIsOnIt() throws {
        let (controller, _, view) = try make()
        let window = try #require(controller.window)
        let row = try #require(view.row(.newFolder))
        let badge = try #require(row.clearButtons.first)
        #expect(row.slots[0].shortcut != nil)
        #expect(badge.isHidden)
        window.makeFirstResponder(row.slots[0])
        #expect(!badge.isHidden)
        // On to the next place, which has no key and so no badge.
        window.makeFirstResponder(row.slots[1])
        #expect(badge.isHidden)
        #expect(row.clearButtons[1].isHidden)
        window.makeFirstResponder(row.slots[0])
        #expect(!badge.isHidden)
        window.makeFirstResponder(nil)
        #expect(badge.isHidden)
    }

    @Test func removesAKeyWithBackspaceOrItsClearButtonAndTheAlternateBecomesTheMainKey() throws {
        let preferences = AppPreferences.defaults(theme: .light).with {
            $0.shortcutOverrides = ["newFolder": ["Cmd+Shift+N", "Cmd+Option+J"]]
        }
        let (controller, _, view) = try make(preferences)
        let main = try slot(.newFolder, 0, in: view)
        controller.window?.makeFirstResponder(main)
        main.keyDown(with: Kit.key(Kit.backspace.0, code: Kit.backspace.1, window: controller.window))
        #expect(view.row(.newFolder)?.slots.map(\.stringValue) == ["⌥⌘J", "Key 2"])
        let row = try #require(view.row(.newFolder))
        #expect(row.clearButtons.first?.accessibilityLabel() == "Remove ⌥⌘J from New Folder")
        row.clearButtons.first?.perform()
        #expect(view.row(.newFolder)?.slots.map(\.stringValue) == ["Key 1", "Key 2"])
        // ⌫ while recording an empty place cancels.
        let empty = try slot(.newFolder, 0, in: view)
        empty.perform()
        press(Kit.key(Kit.backspace.0, code: Kit.backspace.1, window: controller.window), in: controller)
        #expect(!empty.isRecording)
    }

    // ⌘D while the recorder records, with the app's menu. AppKit offers a key equivalent to the
    // key window before the menu bar; the menu would claim ⌘D (Duplicate), even dimmed, so the recorder only has it when
    // the window goes first.
    @Test func theRecorderHasAMenuKeyBeforeTheMenuDoes() throws {
        let (controller, _, view) = try make()
        let place = try slot(.newFolder, 1, in: view)
        place.perform()
        #expect(controller.window?.firstResponder === place)
        let commandD = Kit.letter("d", .command, window: controller.window)
        let router = MenuCommandRouter()
        router.setItem(AppCommand.duplicateSelection.rawValue, enabled: false)
        let built = ApplicationMenuBuilder.build(target: router)
        #expect(built.menu.performKeyEquivalent(with: commandD))
        #expect(view.model.note == nil)
        #expect(controller.window?.performKeyEquivalent(with: commandD) == true)
        #expect(notes(view) == ["⌘D is already used by Duplicate."])
    }

    @Test func resetsOneCommandTakingItsDefaultKeyBackOrAllOfThem() throws {
        let (controller, recorder, view) = try make()
        // Duplicate's ⌘D goes to New Folder.
        try slot(.newFolder, 1, in: view).perform()
        press(Kit.letter("d", .command, window: controller.window), in: controller)
        Kit.click(view.row(.newFolder)?.reassignButton)
        let duplicate = try #require(view.row(.duplicateSelection))
        #expect(duplicate.restoreButton.accessibilityLabel() == "Restore Default for Duplicate")
        Kit.click(duplicate.restoreButton)
        #expect(notes(view) == ["New Folder had its default key, and no longer has it."])
        #expect(view.row(.duplicateSelection)?.slots.first?.stringValue == "⌘D")
        // Back where they started: nothing differs.
        #expect(recorder.current.shortcutOverrides.isEmpty)
        // Restore Defaults clears everything.
        try slot(.newFolder, 1, in: view).perform()
        press(Kit.letter("j", [.command, .option], window: controller.window), in: controller)
        #expect(recorder.saved["shortcutOverrides"]?["newFolder"] != nil)
        #expect(view.restoreAllButton.accessibilityLabel() == "Restore Default Shortcuts")
        Kit.click(view.restoreAllButton)
        #expect(recorder.saved["shortcutOverrides"] == .object([:]))
        #expect(!view.restoreAllButton.isEnabled)
    }

    @Test func warnsWhenMacOSMayTakeTheKeyFirst() throws {
        let (controller, _, view) = try make()
        try slot(.newFolder, 1, in: view).perform()
        let up = Kit.key(
            Kit.up.0, code: Kit.up.1, modifiers: [.control, .function, .numericPad], window: controller.window)
        press(up, in: controller)
        #expect(
            notes(view) == [
                "macOS may use ⌃↑ for Mission Control. To use it here, turn it off in System Settings → Keyboard → Keyboard Shortcuts → Mission Control."
            ])
        #expect(view.row(.newFolder)?.slots.map(\.stringValue) == ["⇧⌘N", "⌃↑"])
    }

    @Test func findsCommandsByNameOrByKey() throws {
        let (controller, _, view) = try make()
        view.setQuery("new folder")
        #expect(texts("settings.shortcuts.label", in: view) == ["New Folder", "New Folder with Selection"])
        view.setQuery("⇧⌘N")
        #expect(texts("settings.shortcuts.label", in: view).contains("New Folder"))
        view.setQuery("cmd+shift+n")
        #expect(texts("settings.shortcuts.label", in: view).contains("New Folder"))
        view.setQuery("windows, tabs and panes")
        #expect(view.groups.map(\.group) == [.tabs])
        view.setQuery("zzz")
        #expect(texts("settings.shortcuts.empty", in: view) == ["No command or key matches “zzz”."])
        // Escape clears the search first; with nothing to clear it goes on to the window.
        let field = view.searchField
        #expect(
            field.control(field.input, textView: NSTextView(), doCommandBy: #selector(NSResponder.cancelOperation(_:))))
        #expect(field.text.isEmpty)
        #expect(
            !field.control(field.input, textView: NSTextView(), doCommandBy: #selector(NSResponder.cancelOperation(_:)))
        )
        _ = controller
    }

    // The button beside the search takes the keys pressed next: a shortcut finds what has it, or says none does;
    // modifiers alone find every key with just those, and letting go after a key keeps what it found. Esc goes back
    // to the words searched, and typing leaves the keys for words.
    @Test func searchesByTheKeysPressed() throws {
        let (controller, _, view) = try make()
        let window = try #require(controller.window)
        let button = view.keySearchButton
        #expect(button.accessibilityLabel() == "Search by Keys")
        view.setQuery("home")
        button.performClick(nil)
        #expect(button.isListening && button.state == .on && window.firstResponder === button)
        #expect(view.searchField.placeholder == "Press keys…" && !view.searchField.input.isEditable)
        #expect(press(Kit.letter("h", [.command, .shift], window: window), in: controller))
        #expect(view.searchField.text == "⇧⌘H")
        #expect(texts("settings.shortcuts.label", in: view) == ["Home"])
        // Letting go of the modifiers doesn't search again; holding them before a key does.
        view.keySearchModifiers(control: false, option: false, shift: false, command: true)
        #expect(view.searchField.text == "⇧⌘H")
        view.keySearchModifiers(control: false, option: false, shift: false, command: false)
        view.keySearchModifiers(control: true, option: false, shift: false, command: false)
        #expect(view.searchField.text == "⌃")
        #expect(texts("settings.shortcuts.label", in: view).contains("Move Half a Page Down"))
        #expect(!texts("settings.shortcuts.label", in: view).contains("Home"))
        #expect(press(Kit.letter("j", [.command, .option], window: window), in: controller))
        #expect(texts("settings.shortcuts.empty", in: view) == ["No command has ⌥⌘J."])
        // Esc: back to the words searched before, and the window isn't closed.
        let closed = Flag()
        let observer = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: nil
        ) { _ in closed.isSet = true }
        defer { NotificationCenter.default.removeObserver(observer) }
        _ = press(Kit.key(Kit.escape.0, code: Kit.escape.1, window: window), in: controller)
        #expect(!button.isListening && button.state == .off && !closed.isSet)
        #expect(view.searchField.text == "home" && view.searchField.input.isEditable)
        #expect(texts("settings.shortcuts.label", in: view) == ["Home"])
        // Keys found stay when the keyboard goes elsewhere; typing then searches words.
        button.performClick(nil)
        _ = press(Kit.letter("k", .command, window: window), in: controller)
        window.makeFirstResponder(nil)
        #expect(!button.isListening && view.searchField.text == "⌘K" && view.searchField.input.isEditable)
        #expect(texts("settings.shortcuts.label", in: view) == ["Go to Folder"])
        view.setQuery("trash")
        #expect(view.model.keyQuery == nil)
        #expect(texts("settings.shortcuts.label", in: view).contains("Move to Trash"))
    }

    // Listening for keys, with words searched before: the keyboard going elsewhere before any key (Tab, a click on a
    // key's place) puts the words back in the field, as the list still shows what they find.
    @Test func theWordsComeBackWhenTheKeyboardLeavesBeforeAnyKey() throws {
        let (controller, _, view) = try make()
        let window = try #require(controller.window)
        view.setQuery("home")
        view.keySearchButton.performClick(nil)
        #expect(view.keySearchButton.isListening && view.searchField.text.isEmpty)
        let place = try #require(view.rows.first?.slots.first)
        window.makeFirstResponder(place)
        #expect(!view.keySearchButton.isListening)
        #expect(view.searchField.text == "home" && view.model.query == "home")
        #expect(texts("settings.shortcuts.label", in: view) == ["Home"])
    }

    // A click in the search field while the button listens ends the listening, and the field takes the typing.
    @Test func aClickInTheFieldWhileListeningTypesThere() throws {
        let (controller, _, view) = try make()
        let window = try #require(controller.window)
        view.keySearchButton.performClick(nil)
        #expect(view.keySearchButton.isListening)
        let input = view.searchField.input
        Kit.layout(controller)
        // A click on the text is the field's, not the text's, which can't be edited while it listens.
        let field = view.searchField
        let inText = field.convert(NSPoint(x: input.frame.midX, y: input.frame.midY), to: field.superview)
        #expect(field.hitTest(inText) === field)
        let click = try #require(
            NSEvent.mouseEvent(
                with: .leftMouseDown, location: input.convert(NSPoint(x: 4, y: 4), to: nil), modifierFlags: [],
                timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
                pressure: 1))
        view.searchField.mouseDown(with: click)
        #expect(!view.keySearchButton.isListening)
        #expect(input.isEditable && window.firstResponder === input.currentEditor())
        #expect(view.searchField.placeholder == ShortcutSettingsText.searchPlaceholder)
    }
}

/// Set from a notification's block.
private final class Flag: @unchecked Sendable {
    var isSet = false
}

extension NSEvent {
    /// The same key, held down (auto-repeat).
    @MainActor
    func withRepeat(window: NSWindow?) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifierFlags, timestamp: 0,
            windowNumber: window?.windowNumber ?? 0, context: nil, characters: characters ?? "",
            charactersIgnoringModifiers: charactersIgnoringModifiers ?? "", isARepeat: true, keyCode: keyCode)!
    }
}
