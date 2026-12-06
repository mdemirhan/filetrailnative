import FTTestSupport
import Foundation
import Testing

@testable import FTFoundation

struct ShortcutsTests {
    static func keyEvent(
        key: String = "", code: String = "", meta: Bool = false, ctrl: Bool = false, alt: Bool = false,
        shift: Bool = false
    ) -> ShortcutKeyEvent {
        ShortcutKeyEvent(key: key, code: code, metaKey: meta, ctrlKey: ctrl, altKey: alt, shiftKey: shift)
    }

    static let defaults = ShortcutCommands.defaultBindings

    // MARK: Shortcut commands

    // ⇧= types + on most keyboards: a key given as ⌘⇧= clashes with Make Bigger's ⌘+, however either is written.
    @Test func takesShiftEqualsAsThePlusKeyWhenAKeyIsGiven() {
        #expect(Shortcuts.plusForShiftEquals("Cmd+Shift+=") == "Cmd+Plus")
        #expect(Shortcuts.plusForShiftEquals("Ctrl+Shift+=") == "Ctrl+Plus")
        // ⌥ types another character.
        #expect(Shortcuts.plusForShiftEquals("Cmd+Option+Shift+=") == "Cmd+Option+Shift+=")
        #expect(Shortcuts.plusForShiftEquals("Cmd+=") == "Cmd+=")
        #expect(ShortcutCommands.checkAssignment(Self.defaults, .newFolder, "Cmd+Shift+=") == .conflict(.increaseSize))
        #expect(ShortcutCommands.checkAssignment(Self.defaults, .increaseSize, "Cmd+Shift+=") == .unchanged)
        let moved = ShortcutCommands.assign(Self.defaults, .newFolder, slot: 1, "Cmd+Shift+=")
        #expect(moved[.increaseSize] == ["Cmd+="])
    }

    // A key recorded as ⌘+ runs its command when ⌘⇧= is pressed, which is how most keyboards type it; a command that
    // has ⌘⇧= itself keeps it.
    @Test func aPressOfCommandShiftEqualsRunsTheCommandThatHasCommandPlus() {
        let moved = ShortcutCommands.resolve(
            .object(["newFolder": .array([.string("Cmd+Shift+N"), .string("Cmd+Plus")])]))
        #expect(moved.commandByShortcut["Cmd+Shift+="] == nil)
        #expect(moved.command(pressed: "Cmd+Shift+=") == .newFolder)
        #expect(moved.command(pressed: "Cmd+Plus") == .newFolder)
        let own = ShortcutCommands.resolve(.object(["newFolder": .array([.string("Cmd+Shift+=")])]))
        #expect(own.command(pressed: "Cmd+Shift+=") == .newFolder)
        #expect(own.command(pressed: "Cmd+Plus") == .increaseSize)
    }

    // The one Previews view became two: ⌘4 is Preview Grid, ⌘5 Preview Rows, and a key saved for View as Previews or
    // Previews in a Grid is Preview Grid's, one for Previews in Rows Preview Rows', where those have none of their own.
    @Test func keysOfTheOnePreviewsViewGoToThePreviewViews() {
        let defaults = ShortcutCommands.resolve(ShortcutOverrides())
        #expect(defaults.command(pressed: "Cmd+4") == .viewAsPreviewGrid)
        #expect(defaults.command(pressed: "Cmd+5") == .viewAsPreviewRows)
        let earlier = ShortcutCommands.resolve(
            JSONNode.object([
                "viewAsPreviews": .array([.string("Ctrl+Cmd+G")]), "previewLayoutRows": .array([.string("Ctrl+Cmd+R")]),
            ]))
        #expect(earlier.command(pressed: "Ctrl+Cmd+G") == .viewAsPreviewGrid)
        #expect(earlier.command(pressed: "Ctrl+Cmd+R") == .viewAsPreviewRows)
        let own = ShortcutCommands.resolve(
            JSONNode.object([
                "viewAsPreviews": .array([.string("Ctrl+Cmd+G")]),
                "viewAsPreviewGrid": .array([.string("Ctrl+Cmd+H")]),
            ]))
        #expect(own.command(pressed: "Ctrl+Cmd+H") == .viewAsPreviewGrid)
        #expect(own.command(pressed: "Ctrl+Cmd+G") == nil)
    }

    @Test func namesEveryCommandOnceAndGivesNoKeyToTwoCommands() {
        let ids = ShortcutCommands.all.map(\.id)
        #expect(Set(ids).count == ids.count)

        let keys = ShortcutCommands.all.flatMap { Self.defaults[$0.id] ?? [] }
        #expect(Set(keys).count == keys.count)
        for command in ShortcutCommands.all {
            // Every default is written the one way shortcuts are written, and none was dropped.
            #expect(Self.defaults[command.id] == command.defaults, "\(command.id)")
            #expect(ShortcutCommands.defaultResolved.bindings[command.id] == command.defaults, "\(command.id)")
        }
    }

    // The standard commands' keys stay fixed; the others can be changed.
    @Test func keepsTheStandardCommandsFixed() {
        let fixed = ShortcutCommands.all.filter(\.fixed)
        #expect(
            fixed.map(\.id) == [
                .undo, .redo, .cut, .copy, .paste, .selectAll, .settings, .closeWindow, .minimize, .fullScreen, .hide,
                .hideOthers, .quit,
            ])
        #expect(fixed.allSatisfy { $0.group == .standard })
    }

    // The choices made once and left are never given a key: none to begin with, and one saved for them is dropped, so
    // the key stays with the command that has it.
    @Test func neverGivesAKeyToTheChoicesMadeOnceAndLeft() {
        let keyless = ShortcutCommands.all.filter(\.keyless)
        #expect(
            keyless.map(\.id) == [
                .previewCaptionNone, .previewCaptionName, .previewCaptionDetails, .previewCaptionsUnder,
                .previewCaptionsOver, .pictureBackgroundWindow, .pictureBackgroundNeutralGrey, .pictureBackgroundBlack,
                .toggleFoldersFirst, .sidecarsAsFiles, .sidecarsFolded, .showFolderColumn, .showModifiedColumn,
                .showCreatedColumn, .showLastOpenedColumn, .showAddedColumn, .showDateTakenColumn, .showSizeColumn,
                .showKindColumn, .showCategoryColumn, .showTagsColumn, .showPermissionsColumn, .updateFolderView,
                .revertFolderView, .manageFolderViews, .toggleTreePinnedParents, .toggleTreeBackButton,
                .toggleTreeSingleClickExpand, .toggleTreeFavoritesApart, .customizeToolbar, .openKeyboardShortcuts,
            ])
        #expect(keyless.allSatisfy { $0.defaults.isEmpty && !$0.fixed })
        let resolved = ShortcutCommands.resolve(["showSizeColumn": ["Cmd+Shift+J"], "customizeToolbar": ["Cmd+K"]])
        #expect(resolved.bindings[.showSizeColumn] == [])
        #expect(resolved.commandByShortcut["Cmd+Shift+J"] == nil)
        #expect(resolved.bindings[.openLocationSheet] == ["Cmd+K", "Cmd+Shift+G"])
        #expect(
            ShortcutCommands.sanitizeOverrides(.object(["showSizeColumn": .array([.string("Cmd+Shift+J")])])) == [:])
    }

    @Test func coversEveryCommandTheMenusAndToolbarsCanSend() {
        // These have a fixed key of their own (⌘C, ⌘,) under another name.
        let fixedElsewhere: Set<AppCommand> = [
            .editCut, .editCopy, .editPaste, .editSelectAll, .openSettings, .copySelection, .cutSelection,
            .pasteSelection,
        ]
        let ids = Set(ShortcutCommands.all.map(\.id.rawValue))
        for command in AppCommand.allCases {
            #expect(ids.contains(command.rawValue) || fixedElsewhere.contains(command), "\(command)")
        }
    }

    // MARK: Normalizing a shortcut

    @Test func writesAShortcutOneWayWhateverOrderAndNamesItCameIn() {
        #expect(Shortcuts.normalize("shift+cmd+g") == "Cmd+Shift+G")
        #expect(Shortcuts.normalize("Alt+CommandOrControl+T") == "Cmd+Option+T")
        #expect(Shortcuts.normalize("Shift+Option+Cmd+Ctrl+F5") == "Ctrl+Cmd+Option+Shift+F5")
        #expect(Shortcuts.normalize("Cmd++") == "Cmd+Plus")
        #expect(Shortcuts.normalize("Cmd+-") == "Cmd+-")
        #expect(Shortcuts.normalize("cmd+escape") == "Cmd+Esc")
        #expect(Shortcuts.normalize("Ctrl+Enter") == "Ctrl+Return")
        #expect(Shortcuts.normalize("space") == "Space")
        #expect(Shortcuts.normalize("Shift+?") == "?")
    }

    @Test func refusesTextThatNamesNoShortcut() {
        for value in ["", "Cmd", "Cmd+", "Cmd+Shift", "Hyper+K", "Cmd+F25", "Cmd+?", "Cmd+ab"] {
            #expect(Shortcuts.normalize(value) == nil, "\(value)")
        }
    }

    // MARK: Page keys

    @Test func movesHalfAPageWithCtrlDAndCtrlUAndAPageWithThePageKeysAnyOfThemChangeable() {
        #expect(Self.defaults[.halfPageDown] == ["Ctrl+D"])
        #expect(Self.defaults[.halfPageUp] == ["Ctrl+U"])
        #expect(Self.defaults[.pageDown] == ["PageDown"])
        #expect(Self.defaults[.pageUp] == ["PageUp"])
        for id in [ShortcutCommandID.halfPageDown, .halfPageUp, .pageDown, .pageUp] {
            #expect(!ShortcutCommands.definition(id).fixed, "\(id)")
            #expect(ShortcutCommands.checkAssignment(Self.defaults, id, "Ctrl+Option+J") == .ok)
        }
    }

    @Test func letsGoOfShiftInAShortcutForShiftWithAPageKeyToExtendTheSelection() {
        #expect(Shortcuts.withoutShift("Ctrl+Shift+D") == "Ctrl+D")
        #expect(Shortcuts.withoutShift("Shift+PageDown") == "PageDown")
        #expect(Shortcuts.withoutShift("Ctrl+Cmd+Option+Shift+Up") == "Ctrl+Cmd+Option+Up")
        #expect(Shortcuts.withoutShift("Ctrl+D") == nil)
        #expect(Shortcuts.withoutShift("not a shortcut") == nil)
    }

    // MARK: A shortcut from a key press

    @Test func readsLettersFromTheCharacterSoTheKeyboardLayoutIsFollowed() {
        #expect(Shortcuts.fromKeyboardEvent(Self.keyEvent(key: "d", code: "KeyD", meta: true)) == "Cmd+D")
        // Dvorak: the key at the QWERTY "D" position types "e".
        #expect(Shortcuts.fromKeyboardEvent(Self.keyEvent(key: "e", code: "KeyD", meta: true)) == "Cmd+E")
        #expect(
            Shortcuts.fromKeyboardEvent(Self.keyEvent(key: "N", code: "KeyN", meta: true, shift: true))
                == "Cmd+Shift+N")
        #expect(Shortcuts.fromKeyboardEvent(Self.keyEvent(key: "u", code: "KeyU", ctrl: true)) == "Ctrl+U")
    }

    @Test func readsTheKeyItselfWhenOptionOrShiftChangesTheCharacter() {
        #expect(
            Shortcuts.fromKeyboardEvent(Self.keyEvent(key: "ç", code: "KeyC", meta: true, alt: true))
                == "Cmd+Option+C")
        #expect(
            Shortcuts.fromKeyboardEvent(Self.keyEvent(key: ">", code: "Period", meta: true, shift: true))
                == "Cmd+Shift+.")
        #expect(
            Shortcuts.fromKeyboardEvent(Self.keyEvent(key: "}", code: "BracketRight", meta: true, shift: true))
                == "Cmd+Shift+]")
        #expect(Shortcuts.fromKeyboardEvent(Self.keyEvent(key: " ", code: "Space", alt: true)) == "Option+Space")
    }

    @Test func namesTheKeysThatHaveNoCharacter() {
        #expect(Shortcuts.fromKeyboardEvent(Self.keyEvent(key: "ArrowUp", meta: true)) == "Cmd+Up")
        #expect(Shortcuts.fromKeyboardEvent(Self.keyEvent(key: "Backspace", meta: true)) == "Cmd+Backspace")
        #expect(Shortcuts.fromKeyboardEvent(Self.keyEvent(key: "Tab", ctrl: true, shift: true)) == "Ctrl+Shift+Tab")
        #expect(Shortcuts.fromKeyboardEvent(Self.keyEvent(key: "F2")) == "F2")
        #expect(Shortcuts.fromKeyboardEvent(Self.keyEvent(key: " ", code: "Space")) == "Space")
        #expect(Shortcuts.fromKeyboardEvent(Self.keyEvent(key: "Enter")) == "Return")
        #expect(Shortcuts.fromKeyboardEvent(Self.keyEvent(key: "Escape")) == "Esc")
        #expect(Shortcuts.fromKeyboardEvent(Self.keyEvent(key: "+", code: "NumpadAdd", meta: true)) == "Cmd+Plus")
    }

    @Test func takesAQuestionMarkAsTheCharacterHoweverItIsTyped() {
        #expect(Shortcuts.fromKeyboardEvent(Self.keyEvent(key: "?", code: "Slash", shift: true)) == "?")
        #expect(
            Shortcuts.fromKeyboardEvent(Self.keyEvent(key: "?", code: "Slash", meta: true, shift: true))
                == "Cmd+Shift+/")
    }

    @Test func isNothingWhileOnlyModifiersAreDownOrForAKeyItHasNoNameFor() {
        #expect(Shortcuts.fromKeyboardEvent(Self.keyEvent(key: "Meta", code: "MetaLeft", meta: true)) == nil)
        #expect(Shortcuts.fromKeyboardEvent(Self.keyEvent(key: "Shift", code: "ShiftLeft", shift: true)) == nil)
        #expect(Shortcuts.fromKeyboardEvent(Self.keyEvent(key: "ö", code: "", meta: true)) == nil)
    }

    // MARK: Refused shortcuts

    @Test func needsCommandOrControlOnAKeyThatTypes() {
        for shortcut in ["D", "Shift+D", "Option+D", "7", "Space", "Shift+Space", "/"] {
            #expect(ShortcutCommands.refusal(for: shortcut) == .needsCommandOrControl, "\(shortcut)")
        }
        for shortcut in ["Cmd+D", "Ctrl+D", "Ctrl+Option+7", "Cmd+Shift+Space"] {
            #expect(ShortcutCommands.refusal(for: shortcut) == nil, "\(shortcut)")
        }
    }

    @Test func needsAModifierOnAKeyThatMovesAroundOrEditsTheList() {
        for shortcut in ["Up", "Shift+Down", "Home", "Tab", "Return", "Esc", "Backspace"] {
            #expect(ShortcutCommands.refusal(for: shortcut) == .needsModifier, "\(shortcut)")
        }
        for shortcut in ["Option+Left", "Cmd+Return", "Ctrl+Tab", "Option+Backspace"] {
            #expect(ShortcutCommands.refusal(for: shortcut) == nil, "\(shortcut)")
        }
    }

    @Test func allowsFunctionKeysForwardDeleteAndThePageKeysOnTheirOwn() {
        for shortcut in ["F2", "F12", "Shift+F5", "Delete", "PageUp", "PageDown"] {
            #expect(ShortcutCommands.refusal(for: shortcut) == nil, "\(shortcut)")
        }
    }

    @Test func keepsTheKeysOfTheFixedCommandsOfCancellingAndOfMacOS() {
        #expect(ShortcutCommands.refusal(for: "Cmd+C") == .fixedCommand(.copy))
        #expect(ShortcutCommands.refusal(for: "Cmd+Shift+Z") == .fixedCommand(.redo))
        #expect(ShortcutCommands.refusal(for: "Cmd+Q") == .fixedCommand(.quit))
        #expect(ShortcutCommands.refusal(for: "Cmd+,") == .fixedCommand(.settings))
        #expect(ShortcutCommands.refusal(for: "Ctrl+Cmd+F") == .fixedCommand(.fullScreen))
        #expect(ShortcutCommands.refusal(for: "Cmd+.") == .cancelsDialogs)
        for shortcut in ["Cmd+Tab", "Cmd+Space", "Cmd+`", "Cmd+Shift+4", "Cmd+Option+Esc"] {
            #expect(ShortcutCommands.refusal(for: shortcut) == .macOS, "\(shortcut)")
        }
    }

    @Test func warnsAboutButAllowsKeysMacOSUsesUntilTheyAreSwitchedOff() {
        #expect(ShortcutCommands.refusal(for: "Ctrl+Up") == nil)
        #expect(ShortcutCommands.isUsedByMacOSByDefault("Ctrl+Up"))
        #expect(ShortcutCommands.isUsedByMacOSByDefault("F11"))
        #expect(!ShortcutCommands.isUsedByMacOSByDefault("Cmd+Up"))
    }

    // MARK: Resolving the shortcuts

    @Test func givesEveryCommandItsDefaultKeysWhenNothingWasSaved() {
        let saved: [JSONNode?] = [nil, .null, .string("x"), .array([]), .object([:])]
        for value in saved {
            #expect(ShortcutCommands.resolve(value).bindings == Self.defaults)
        }
        let resolved = ShortcutCommands.defaultResolved
        #expect(resolved.commandByShortcut["Cmd+D"] == .duplicateSelection)
        #expect(resolved.commandByShortcut["Cmd+Left"] == .goBack)
        #expect(resolved.commandByShortcut["Space"] == .viewFile)
        #expect(resolved.commandByShortcut["Cmd+Shift+D"] == .goDesktop)
        // Fixed commands have handlers of their own.
        #expect(resolved.commandByShortcut["Cmd+C"] == nil)
    }

    @Test func replacesTheKeysOfTheCommandsThatWereChangedAndLeavesTheRest() {
        let resolved = ShortcutCommands.resolve([
            "newTab": ["Cmd+Option+N"], "showInFinder": ["Cmd+Shift+J", "F5"], "duplicateSelection": [],
        ])
        #expect(resolved.bindings[.newTab] == ["Cmd+Option+N"])
        #expect(resolved.bindings[.showInFinder] == ["Cmd+Shift+J", "F5"])
        #expect(resolved.bindings[.duplicateSelection] == [])
        #expect(resolved.bindings[.closePane] == ["Cmd+W"])
        #expect(resolved.commandByShortcut["Cmd+T"] == nil)
        #expect(resolved.commandByShortcut["Cmd+D"] == nil)
        #expect(resolved.commandByShortcut["F5"] == .showInFinder)
    }

    @Test func givesAKeyTwoCommandsClaimToTheOneThatWasGivenIt() {
        // New Folder was given ⌘D; Duplicate only has it by default.
        let given = ShortcutCommands.resolve(["newFolder": ["Cmd+Shift+N", "Cmd+D"]]).bindings
        #expect(given[.newFolder] == ["Cmd+Shift+N", "Cmd+D"])
        #expect(given[.duplicateSelection] == [])

        // Both were given it: the first command in the list keeps it.
        let both = ShortcutCommands.resolve(["newTab": ["Cmd+J"], "closeTab": ["Cmd+J", "Cmd+W"]]).bindings
        #expect(both[.newTab] == ["Cmd+J"])
        #expect(both[.closeTab] == ["Cmd+W"])
    }

    @Test func aTabGivenCmdWBeforeClosePaneKeepsItAndClosePaneHasNone() {
        let bindings = ShortcutCommands.resolve(["closeTab": ["Cmd+W"]]).bindings
        #expect(bindings[.closeTab] == ["Cmd+W"])
        #expect(bindings[.closePane] == [])
    }

    // Close Pane keeps ⌘W whatever Close Tab is given, but ⌘W itself: Close Tab left with no key, by hand or because
    // another command took ⌥⌘W in Settings, leaves ⌘W closing the pane, then and after the keys are saved and read.
    @Test func closePaneKeepsCmdWWhateverCloseTabIsGiven() {
        #expect(ShortcutCommands.resolve(.object([:])).bindings[.closePane] == ["Cmd+W"])
        let saved: [JSONNode] = [
            .object(["closeTab": .array([])]), .object(["closeTab": .array([.string("Ctrl+W")])]),
            .object(["newWindow": .array([.string("Cmd+Option+W")])]),
        ]
        for keys in saved {
            let resolved = ShortcutCommands.resolve(keys)
            #expect(resolved.bindings[.closePane] == ["Cmd+W"], "\(keys)")
            #expect(resolved.commandByShortcut["Cmd+W"] == .closePane, "\(keys)")
            let again = ShortcutCommands.resolve(ShortcutCommands.overrides(for: resolved.bindings))
            #expect(again.bindings[.closePane] == ["Cmd+W"], "\(keys) saved and read")
        }
    }

    // Settings says under Close Pane and Close Tab what each closes, as their names alone don't.
    @Test func settingsSaysWhatClosePaneAndCloseTabClose() {
        #expect(
            ShortcutSettingsText.hint(.closePane, returnRenamesIn: []) == "Closes the tab when it has one pane.")
        #expect(ShortcutSettingsText.hint(.closeTab, returnRenamesIn: []) == "Closes the tab with both its panes.")
    }

    @Test func dropsWhatMakesNoSenseUnknownCommandsUnusableKeysAThirdKey() {
        let bindings = ShortcutCommands.resolve(
            .object([
                "noSuchCommand": .array([.string("Cmd+J")]),
                "copy": .array([.string("Cmd+J")]),
                "newTab": .array(
                    [
                        "Cmd+C", "D", "Cmd+Tab", nil, "cmd+shift+y", "Cmd+Shift+Y", "Cmd+U", "Cmd+Y",
                    ].map { $0.map(JSONNode.string) ?? .number(7) }),
                "closePane": .string("Cmd+J"),
            ])
        ).bindings
        #expect(bindings[.copy] == ["Cmd+C"])
        #expect(bindings[.newTab] == ["Cmd+Shift+Y", "Cmd+U"])
        #expect(bindings[.closePane] == ["Cmd+W"])
    }

    @Test func letsACommandKeepAKeyOfItsOwnThatCouldNotBeGivenOutToday() {
        #expect(
            ShortcutCommands.resolve(["viewFile": ["Space", "Cmd+Shift+E"]]).bindings[.viewFile]
                == ["Space", "Cmd+Shift+E"])
        // ? is no command's own now: Help, which had it, can't be given it back.
        #expect(ShortcutCommands.resolve(["openHelp": ["F1", "?"]]).bindings[.openHelp] == ["F1"])
        // Quick Look given Space has it, and Open in Viewer is left with no key.
        let quickLook = ShortcutCommands.resolve(["quickLookSelection": ["Cmd+Y", "Space"]])
        #expect(quickLook.bindings[.quickLookSelection] == ["Cmd+Y", "Space"])
        #expect(quickLook.bindings[.viewFile] == [])
        #expect(quickLook.commandByShortcut["Space"] == .quickLookSelection)
        // Space is Open in Viewer's or Quick Look's alone.
        #expect(ShortcutCommands.resolve(["newTab": ["Space"]]).bindings[.newTab] == [])
    }

    // MARK: Saving shortcuts

    @Test func savesOnlyTheCommandsThatDifferFromTheirDefaults() {
        #expect(ShortcutCommands.overrides(for: Self.defaults) == [:])
        let saved = ShortcutCommands.sanitizeOverrides(
            .object([
                "newTab": .array([.string("option+cmd+n")]), "closePane": .array([.string("Cmd+W")]),
                "duplicateSelection": .array([]), "noSuchCommand": .array([.string("Cmd+J")]),
            ]))
        #expect(saved == ["newTab": ["Cmd+Option+N"], "duplicateSelection": []])
    }

    @Test func writesDownTheKeyACommandLostToAnotherSoItStaysLost() {
        let saved = ShortcutCommands.sanitizeOverrides(.object(["newFolder": .array([.string("Cmd+D")])]))
        #expect(saved == ["newFolder": ["Cmd+D"], "duplicateSelection": []])
    }

    // MARK: Changing shortcuts

    @Test func saysWhetherAKeyCanBeGivenToACommand() {
        let bindings = Self.defaults
        #expect(ShortcutCommands.checkAssignment(bindings, .showInFinder, "Cmd+Shift+J") == .ok)
        #expect(ShortcutCommands.checkAssignment(bindings, .goBack, "Cmd+Left") == .unchanged)
        #expect(ShortcutCommands.checkAssignment(bindings, .newFolder, "Cmd+D") == .conflict(.duplicateSelection))
        #expect(ShortcutCommands.checkAssignment(bindings, .newFolder, "Cmd+V") == .refused(.fixedCommand(.paste)))
        #expect(ShortcutCommands.checkAssignment(bindings, .newFolder, "N") == .refused(.needsCommandOrControl))
        // Open in Viewer can have Space back, Quick Look can be given it, and nothing else can have it.
        #expect(ShortcutCommands.checkAssignment(bindings, .quickLookSelection, "Space") == .conflict(.viewFile))
        let withoutSpace = ShortcutCommands.remove(bindings, .viewFile, slot: 0)
        #expect(ShortcutCommands.checkAssignment(withoutSpace, .viewFile, "Space") == .ok)
        #expect(ShortcutCommands.checkAssignment(withoutSpace, .quickLookSelection, "Space") == .ok)
        let other = ShortcutCommands.checkAssignment(withoutSpace, .newTab, "Space")
        if case .refused = other {} else { Issue.record("Space should be refused for New Tab") }
    }

    @Test func putsAKeyInTheMainOrTheAlternatePlace() {
        let bindings = Self.defaults
        let main = ShortcutCommands.assign(bindings, .duplicateSelection, slot: 0, "Cmd+Shift+D")
        #expect(main[.duplicateSelection] == ["Cmd+Shift+D"])

        let alternate = ShortcutCommands.assign(bindings, .duplicateSelection, slot: 1, "Cmd+Shift+D")
        #expect(alternate[.duplicateSelection] == ["Cmd+D", "Cmd+Shift+D"])

        // The alternate place of a command without keys is its main place.
        #expect(ShortcutCommands.assign(bindings, .showInFinder, slot: 1, "F5")[.showInFinder] == ["F5"])
        // Replacing the main key keeps the alternate.
        #expect(ShortcutCommands.assign(bindings, .goBack, slot: 0, "Cmd+J")[.goBack] == ["Cmd+J", "Cmd+Left"])
        #expect(ShortcutCommands.isCustomized(main, .duplicateSelection))
        #expect(!ShortcutCommands.isCustomized(main, .newFolder))
    }

    @Test func takesAReassignedKeyAwayFromTheCommandThatHadIt() {
        let next = ShortcutCommands.assign(Self.defaults, .newFolder, slot: 1, "Cmd+D")
        #expect(next[.newFolder] == ["Cmd+Shift+N", "Cmd+D"])
        #expect(next[.duplicateSelection] == [])
        #expect(
            ShortcutCommands.overrides(for: next) == ["newFolder": ["Cmd+Shift+N", "Cmd+D"], "duplicateSelection": []])
    }

    @Test func makesTheAlternateTheMainKeyWhenTheMainKeyIsRemoved() {
        #expect(ShortcutCommands.remove(Self.defaults, .goBack, slot: 0)[.goBack] == ["Cmd+Left"])
        #expect(ShortcutCommands.remove(Self.defaults, .goBack, slot: 1)[.goBack] == ["Cmd+["])
    }

    @Test func resetsACommandToItsDefaultsTakingThemBackFromACommandGivenOneSince() {
        let reassigned = ShortcutCommands.assign(Self.defaults, .newFolder, slot: 1, "Cmd+D")
        let result = ShortcutCommands.reset(reassigned, .duplicateSelection)
        #expect(result.takenFrom == [.newFolder])
        #expect(result.bindings == Self.defaults)
        let untouched = ShortcutCommands.reset(Self.defaults, .goBack)
        #expect(untouched.bindings == Self.defaults)
        #expect(untouched.takenFrom == [])
    }

    // MARK: Shortcuts in the application menu

    @Test func givesTheMenuTheFirstKeyThatHasCommandOrControl() {
        #expect(Shortcuts.menuShortcut(["Cmd+[", "Cmd+Left"]) == "Cmd+[")
        #expect(Shortcuts.menuShortcut(["Space", "Cmd+Y"]) == "Cmd+Y")
        #expect(Shortcuts.menuShortcut(["F2"]) == nil)
        #expect(Shortcuts.menuShortcut(["?"]) == nil)
        #expect(Shortcuts.menuShortcut([]) == nil)
    }

    @Test func writesAShortcutAsAMenuAccelerator() {
        #expect(Shortcuts.menuAccelerator("Cmd+Option+T") == "Command+Alt+T")
        #expect(Shortcuts.menuAccelerator("Ctrl+Shift+Tab") == "Control+Shift+Tab")
        #expect(Shortcuts.menuAccelerator("Cmd+Plus") == "Command+Plus")
        #expect(Shortcuts.menuAccelerator("Cmd+Esc") == "Command+Escape")
        #expect(Shortcuts.menuAccelerator("Cmd+Backspace") == "Command+Backspace")
        #expect(Shortcuts.menuAccelerator("?") == nil)
        #expect(Shortcuts.menuAccelerator("nonsense") == nil)
    }

    @Test func knowsTheKeysATextFieldUsesForItself() {
        for shortcut in ["Cmd+Up", "Cmd+Backspace", "Option+Left", "Ctrl+A", "Delete"] {
            #expect(Shortcuts.isTextEditingShortcut(shortcut), "\(shortcut)")
        }
        for shortcut in ["Cmd+D", "Cmd+[", "Ctrl+Cmd+A", "F2"] {
            #expect(!Shortcuts.isTextEditingShortcut(shortcut), "\(shortcut)")
        }
    }

    // MARK: Default keys of the table (the Settings list)

    // A preferences file of v2.3.1, before Go ▸ Desktop had ⇧⌘D, that gave ⇧⌘D to another command: that command
    // keeps it, and Desktop, whose default it is now, has none; Documents keeps its new ⇧⌘O, which the file left free.
    @Test func aKeySavedBeforeItWasADefaultStaysWithTheCommandItWasGiven() throws {
        let file = #"""
            {"theme": "light", "shortcutOverrides": {"duplicatePane": ["Cmd+Shift+D"], "newFolder": ["Cmd+Shift+N"]}}
            """#
        let preferences = PreferencesSanitizer.sanitize(try JSONNode.parse(Data(file.utf8)), defaults: .defaults())
        #expect(preferences.shortcutOverrides["duplicatePane"] == ["Cmd+Shift+D"])
        let resolved = ShortcutCommands.resolve(preferences.shortcutOverrides)
        #expect(resolved.bindings[.duplicatePane] == ["Cmd+Shift+D"])
        #expect(resolved.bindings[.goDesktop] == [])
        #expect(resolved.commandByShortcut["Cmd+Shift+D"] == .duplicatePane)
        #expect(resolved.bindings[.goDocuments] == ["Cmd+Shift+O"])
    }

    @Test func theTableHoldsTheDocumentedDefaultKeys() {
        let expected: [(ShortcutCommandID, [String])] = [
            (.goBack, ["Cmd+[", "Cmd+Left"]), (.goForward, ["Cmd+]", "Cmd+Right"]), (.goEnclosingFolder, ["Cmd+Up"]),
            (.goHomeRootTree, ["Cmd+Shift+H"]), (.openLocationSheet, ["Cmd+K", "Cmd+Shift+G"]),
            (.goToPage, ["Cmd+Option+G"]),
            (.rootTreeAtSelection, ["Cmd+Shift+R"]), (.refreshOrApplySearchSort, ["Cmd+R"]),
            // Finder's keys for the places it has keys for.
            (.goDocuments, ["Cmd+Shift+O"]), (.goDesktop, ["Cmd+Shift+D"]), (.goDownloads, ["Cmd+Option+L"]),
            (.goLibrary, []), (.goMacintoshHD, []), (.goApplications, ["Cmd+Shift+A"]), (.goTrash, []),
            (.focusTreePane, []), (.focusContentPane, []),
            (.newWindow, ["Cmd+N"]), (.newTab, ["Cmd+T"]), (.duplicateTab, []), (.closePane, ["Cmd+W"]),
            (.closeTab, ["Cmd+Option+W"]), (.reopenClosedTab, ["Cmd+Shift+T"]),
            (.selectNextTab, ["Ctrl+Tab", "Cmd+Shift+]"]), (.selectPreviousTab, ["Ctrl+Shift+Tab", "Cmd+Shift+["]),
            (.openSelectionInNewTab, []), (.openSelectionInNewWindow, []), (.moveTabToNewWindow, []),
            (.mergeAllWindows, []), (.saveTabView, []),
            (.applyTabView1, ["Cmd+Option+1"]), (.applyTabView2, ["Cmd+Option+2"]), (.applyTabView3, ["Cmd+Option+3"]),
            (.applyTabView4, ["Cmd+Option+4"]), (.applyTabView5, ["Cmd+Option+5"]), (.saveWindowView, []),
            // The window views start with no keys, unlike the tab views.
            (.openWindowView1, []), (.openWindowView2, []), (.openWindowView3, []), (.openWindowView4, []),
            (.openWindowView5, []),
            (.openWindowView1InThisWindow, []), (.openWindowView2InThisWindow, []), (.openWindowView3InThisWindow, []),
            (.openWindowView4InThisWindow, []), (.openWindowView5InThisWindow, []),
            (.toggleTwoPanes, ["Cmd+\\"]), (.duplicatePane, []), (.switchToOtherPane, []),
            (.openSelectionInOtherPane, ["Cmd+Option+Down"]), (.copyToOtherPane, ["F5"]),
            (.moveToOtherPane, ["F6"]), (.swapPanes, ["Cmd+U"]), (.closeOtherPane, []), (.showFolderInOtherPane, []),
            (.goToOtherPaneFolder, []), (.equalizePanes, []),
            (.openSelection, ["Cmd+O"]), (.openSelectedItem, ["Cmd+Down"]),
            (.editSelection, ["Cmd+E"]), (.quickLookSelection, ["Cmd+Y"]),
            (.viewFile, ["Space"]),
            (.deselectAll, ["Cmd+Option+A"]), (.invertSelection, []), (.renameSelection, ["F2"]),
            (.duplicateSelection, ["Cmd+D"]), (.makeAlias, ["Ctrl+Cmd+A"]), (.showOriginal, []), (.convertImages, []),
            (.moveSelection, ["Cmd+Shift+M"]),
            (.compressSelection, []), (.extractSelection, []), (.extractSelectionTo, []), (.newFolder, ["Cmd+Shift+N"]),
            (.newFolderWithSelection, ["Ctrl+Cmd+N"]), (.newTextFile, []), (.openTemplatesFolder, []),
            (.saveAsTemplate, []),
            (.pasteAsFile, ["Cmd+Shift+V"]), (.trashSelection, ["Cmd+Backspace"]),
            (.deleteImmediately, ["Cmd+Option+Backspace"]), (.ejectVolume, []),
            (.emptyTrash, ["Cmd+Shift+Backspace"]),
            (.copyPath, ["Cmd+Option+C"]), (.copyContents, ["Cmd+Shift+C"]), (.shareSelection, []),
            (.openInTerminal, ["Cmd+Option+T"]),
            (.calculateSize, []),
            (.addToCopied, ["Ctrl+Cmd+C"]), (.addToCut, ["Ctrl+Cmd+X"]), (.moveItemsHere, ["Cmd+Option+V"]),
            (.removeFromClipboard, []), (.showClipboard, []), (.clearClipboard, []), (.showInFinder, []),
            (.toggleFavorite, ["Ctrl+Cmd+T"]), (.editTags, []), (.removeAllTags, ["Option+0"]),
            // The tag keys start with ⌥1 to ⌥5, and Remove All Tags with ⌥0.
            (.tagKey1, ["Option+1"]), (.tagKey2, ["Option+2"]), (.tagKey3, ["Option+3"]), (.tagKey4, ["Option+4"]),
            (.tagKey5, ["Option+5"]),
            (.focusFileSearch, ["Cmd+F"]), (.showLastSearchResults, []),
            (.advancedSearch, ["Cmd+Option+F"]), (.clearSearchConditions, []), (.revealInFolder, []),
            (.viewAsIcons, ["Cmd+1"]), (.viewAsDetails, ["Cmd+2"]), (.viewAsList, ["Cmd+3"]),
            (.viewAsPreviewGrid, ["Cmd+4"]), (.viewAsPreviewRows, ["Cmd+5"]), (.viewAsViewer, ["Cmd+6"]),
            (.togglePreviewLayout, []), (.compare, ["Ctrl+Cmd+Y"]),
            (.previewCaptionNone, []), (.previewCaptionName, []), (.previewCaptionDetails, []),
            (.previewCaptionsUnder, []), (.previewCaptionsOver, []), (.pictureBackgroundWindow, []),
            (.pictureBackgroundNeutralGrey, []), (.pictureBackgroundBlack, []),
            (.increaseSize, ["Cmd+Plus", "Cmd+="]), (.decreaseSize, ["Cmd+-"]), (.resetSize, ["Cmd+0"]),
            (.zoomToFit, ["Cmd+9"]),
            (.toggleHiddenFiles, ["Cmd+Shift+."]), (.sidecarsAsFiles, []), (.sidecarsFolded, []),
            (.togglePinFilter, []), (.toggleFilterBar, ["Cmd+Shift+F"]),
            (.clearFilters, []), (.toggleFolderTree, ["Ctrl+Cmd+S"]),
            (.toggleInfoPanel, ["Cmd+I"]),
            (.openHelp, []),
            // Group By's items have no keys, as Sort By's.
            (.groupByNone, []), (.groupByName, []), (.groupByModified, []), (.groupByCreated, []),
            (.groupByLastOpened, []), (.groupByAdded, []), (.groupByDateTaken, []), (.groupBySize, []),
            (.groupByKind, []), (.groupByCategory, []),
            (.groupByTags, []), (.groupByFolder, []), (.reverseGroupOrder, []),
            (.sortByName, []), (.sortByFolder, []), (.sortByKind, []), (.sortByCategory, []),
            (.sortByModified, []), (.sortByCreated, []), (.sortByAdded, []), (.sortByLastOpened, []),
            (.sortByDateTaken, []),
            (.sortBySize, []), (.sortByTags, []), (.toggleFoldersFirst, []),
            (.showFolderColumn, []), (.showModifiedColumn, []), (.showSizeColumn, []), (.showKindColumn, []),
            (.showCategoryColumn, []),
            (.showTagsColumn, []), (.showCreatedColumn, []),
            (.showAddedColumn, []), (.showLastOpenedColumn, []), (.showDateTakenColumn, []),
            (.showPermissionsColumn, []),
            (.rememberFolderView, []), (.updateFolderView, []), (.revertFolderView, []),
            (.folderViewOptions, ["Cmd+J"]), (.resetFolderView, []), (.manageFolderViews, []),
            (.customizeToolbar, []),
            (.showCommandPalette, ["Cmd+Shift+P"]),
            (.openKeyboardShortcuts, []), (.saveViewerFile, ["Cmd+S"]),
            (.nextViewerFile, ["Right", "Cmd+Option+]"]),
            (.previousViewerFile, ["Left", "Cmd+Option+["]),
            // What the viewer's bar does, and its zooms, start with no key.
            (.firstViewerFile, []), (.lastViewerFile, []), (.closeViewer, []), (.viewerEditing, []),
            (.viewerFollow, []),
            (.viewerZoom25, []), (.viewerZoom50, []), (.viewerZoom200, []),
            (.viewerZoom, ["Z"]), (.viewerZoomActual, ["Ctrl+Z"]), (.viewerZoomToFace, ["Shift+Z"]),
            (.viewerZoomToPreviousFace, ["Option+Shift+Z"]), (.viewerZoomToFocusPoint, ["Shift+A"]),
            (.viewerRawPreview, ["J"]), (.viewerUseSavedEdits, []), (.viewerAutoAdjust, []),
            (.viewerHistogram, ["H"]), (.viewerExposureWarnings, ["E"]), (.viewerFocusPeaking, ["Ctrl+P"]),
            (.viewerFocusPoint, ["A"]), (.viewerScores, ["Q"]),
            (.viewerInfo, ["I"]), (.viewerZoomTool, []), (.viewerSelectArea, ["M"]), (.viewerLiveText, ["T"]),
            (.viewerNavigator, []),
            (.viewerCompare, ["C"]),
            (.viewerMakeSelect, ["S"]), (.viewerSwapCompare, ["Shift+S"]), (.viewerSyncPictures, ["L"]),
            (.viewerExtendSelectionRight, ["Shift+Right"]), (.viewerExtendSelectionLeft, ["Shift+Left"]),
            (.viewerFilmstrip, ["F"]), (.viewerRotateRight, ["R"]), (.viewerRotateLeft, ["Shift+R"]),
            // The viewer's rows of the tag keys and of Remove All Tags start with no key too.
            (.viewerTagKey1, []), (.viewerTagKey2, []), (.viewerTagKey3, []), (.viewerTagKey4, []),
            (.viewerTagKey5, []), (.viewerRemoveAllTags, []),
            // The folder tree's options start with no key.
            (.toggleTreeFolding, []), (.toggleTreeShortening, []), (.toggleTreePinnedParents, []),
            (.toggleTreeBackButton, []), (.toggleTreeSingleClickExpand, []), (.toggleTreeFavoritesApart, []),
            (.pageUp, ["PageUp"]), (.pageDown, ["PageDown"]),
            (.halfPageUp, ["Ctrl+U"]),
            (.halfPageDown, ["Ctrl+D"]), (.undo, ["Cmd+Z"]), (.redo, ["Cmd+Shift+Z"]), (.cut, ["Cmd+X"]),
            (.copy, ["Cmd+C"]), (.paste, ["Cmd+V"]), (.selectAll, ["Cmd+A"]), (.settings, ["Cmd+,"]),
            (.closeWindow, ["Cmd+Shift+W"]), (.minimize, ["Cmd+M"]), (.fullScreen, ["Ctrl+Cmd+F"]),
            (.hide, ["Cmd+H"]), (.hideOthers, ["Cmd+Option+H"]), (.quit, ["Cmd+Q"]),
        ]
        #expect(expected.count == ShortcutCommands.all.count)
        for (id, keys) in expected {
            #expect(Self.defaults[id] == keys, "\(id)")
        }
    }

    // There is no zoom of the whole window. ⌘+, ⌘- and ⌘0 change the size of the icons or the columns, or zoom a file a
    // pane shows; ⌘+ is pressed
    // as ⌘= on most keyboards, which is its other key.
    // Settings → Shortcuts searched by keys pressed: a whole shortcut finds the command that has it, however it is
    // written; modifiers alone find every key with just those; a key no command has says so.
    @Test func settingsFindsTheCommandThatHasTheKeysPressed() {
        var model = ShortcutSettingsModel(overrides: ["tagKey1": ["Alt+1"]])
        model.query = "nothing like this"
        model.keyQuery = .shortcut("Cmd+Shift+H")
        #expect(model.groups.map { $0.commands.map(\.id) } == [[.goHomeRootTree]])
        #expect(ShortcutKeyQuery.shortcut("Shift+Cmd+H").matches("Cmd+Shift+H"))
        model.keyQuery = .shortcut("Option+1")
        #expect(model.groups.map { $0.commands.map(\.id) } == [[.tagKey1]])
        model.keyQuery = .modifiers(control: false, option: true, shift: false, command: false)
        let withOption = model.groups.flatMap { $0.commands.map(\.id) }
        #expect(withOption.contains(.tagKey1))
        #expect(!withOption.contains(.goHomeRootTree))
        for id in withOption {
            #expect(
                model.shortcuts(id).contains { ShortcutKeyQuery.modifiers(of: $0) == model.keyQuery }, "\(id)")
        }
        #expect(model.keyQuery?.label == "⌥")
        #expect(ShortcutKeyQuery.modifiers(control: true, option: false, shift: true, command: true).label == "⌃⇧⌘")
        model.keyQuery = .shortcut("Option+9")
        #expect(model.groups.isEmpty)
        #expect(ShortcutSettingsText.noMatch(.shortcut("Option+9")) == "No command has ⌥9.")
        #expect(
            ShortcutSettingsText.noMatch(.modifiers(control: true, option: true, shift: true, command: true))
                == "No command has a key with ⌃⌥⇧⌘.")
        // Back to the words searched before.
        model.keyQuery = nil
        #expect(model.groups.isEmpty)
        model.query = ""
        #expect(!model.groups.isEmpty)
    }

    @Test func zoomHasNoCommandsAndItsKeysSizeTheView() {
        #expect(ShortcutCommandID(rawValue: "zoomIn") == nil)
        #expect(ShortcutCommandID(rawValue: "zoomOut") == nil)
        #expect(ShortcutCommandID(rawValue: "resetZoom") == nil)
        #expect(AppCommand(rawValue: "zoomIn") == nil)
        #expect(Shortcuts.normalize("Cmd+Plus") == "Cmd+Plus")
        let keys = ShortcutCommands.defaultResolved.commandByShortcut
        #expect(keys["Cmd+Plus"] == .increaseSize && keys["Cmd+="] == .increaseSize)
        #expect(keys["Cmd+-"] == .decreaseSize && keys["Cmd+0"] == .resetSize)
        // The menu shows and listens for ⌘+; the window takes ⌘=.
        #expect(Shortcuts.menuShortcut(ShortcutCommands.defaultBindings[.increaseSize] ?? []) == "Cmd+Plus")
        #expect(ShortcutDisplay.defaults.label(.increaseSize) == "⌘+")
        #expect(
            Shortcuts.fromKeyboardEvent(Self.keyEvent(key: "=", code: "Equal", meta: true)).flatMap { keys[$0] }
                == .increaseSize)
        #expect(
            Shortcuts.fromKeyboardEvent(Self.keyEvent(key: "-", code: "Minus", meta: true)).flatMap { keys[$0] }
                == .decreaseSize)
        #expect(
            Shortcuts.fromKeyboardEvent(Self.keyEvent(key: "0", code: "Digit0", meta: true)).flatMap { keys[$0] }
                == .resetSize)
        // A keyboard with + on a key of its own.
        #expect(
            Shortcuts.fromKeyboardEvent(Self.keyEvent(key: "+", code: "BracketRight", meta: true)).flatMap {
                keys[$0]
            } == .increaseSize)
    }

    // The table worked out from changed keys is kept while they stay the same, as it is asked on every key press: a
    // thousand presses with a tag key set take no time to speak of, and a change of keys is followed at once.
    @Test func changedKeysAreWorkedOutOnceWhileTheyStayTheSame() {
        let overrides: ShortcutOverrides = ["newFolder": ["Cmd+Shift+N", "Cmd+D"]]
        let first = ShortcutCommands.resolve(overrides)
        #expect(first.bindings[.newFolder] == ["Cmd+Shift+N", "Cmd+D"])
        let (same, seconds) = CPUTime.measureThread {
            (0..<1_000).allSatisfy { _ in ShortcutCommands.resolve(overrides) == first }
        }
        #expect(same)
        #expect(seconds < 0.1)
        let changed = ShortcutCommands.resolve(["newFolder": ["Cmd+Shift+N"]])
        #expect(changed.bindings[.newFolder] == ["Cmd+Shift+N"])
        #expect(ShortcutCommands.resolve(overrides) == first)
        #expect(ShortcutCommands.resolve([:]) == ShortcutCommands.defaultResolved)
    }
}
