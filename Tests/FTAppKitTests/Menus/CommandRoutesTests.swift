// The built application menu, its keys and the toolbar: the commands they run and when each is available
import AppKit
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct CommandRoutesTests {
        /// The application menu, built as the app builds it, over a tab of the harness that is never shown.
        @MainActor
        private final class RealMenu {
            let router = MenuCommandRouter()
            let built: BuiltApplicationMenu
            var index: MenuItemIndex?
            var sync: ApplicationMenuSync!
            let tab: MainWindowController

            init(_ harness: ExplorerHarness, _ tab: MainWindowController) {
                self.tab = tab
                built = ApplicationMenuBuilder.build(target: router, options: .init())
                index = MenuItemIndex(built, router: router)
                let window = tab.window
                sync = ApplicationMenuSync(
                    .init(windows: harness.windows, focusedWindow: { window }, menu: { [unowned self] in index }))
                router.focusedWindow = { window }
                router.beforeValidating = { [unowned self] in sync.readWindowState() }
                router.explorerFor = { [unowned self] in sync.explorerFor($0) }
                router.isTextEditing = { [unowned self] in sync.state(of: $0).textEditing }
                router.performNativeEdit = { selector, window in
                    _ = window.firstResponder?.tryToPerform(selector, with: nil)
                }
                harness.windows.onMenuState = { [unowned self] id, state in sync.setWindowState(windowID: id, state) }
                sync.sync()
                report()
            }

            func report() { sync.setWindowState(windowID: tab.windowID, tab.menuState) }

            func item(_ id: String) -> NSMenuItem {
                guard let found = built.itemsByID[id] else { preconditionFailure("no item \(id)") }
                return found
            }

            /// Whether the item can be chosen, as the system asks as it opens the menu or matches a key.
            func isEnabled(_ id: String) -> Bool { router.validateMenuItem(item(id)) }

            func choose(_ id: String) { router.choose(itemID: id) }
        }

        private func key(
            _ name: String, _ modifiers: NSEvent.ModifierFlags = [], in tab: MainWindowController
        ) throws -> NSEvent {
            let found = try #require(KeyEvents.key(named: name))
            let window = try #require(tab.window)
            return try #require(KeyEvents.events(found, modifiers: modifiers, window: window).first)
        }

        private func path(_ name: String, _ tab: MainWindowController) throws -> String {
            try #require(tab.content.listed.first { $0.name == name }?.path)
        }

        private func select(_ names: [String], _ tab: MainWindowController) throws {
            tab.content.select(paths: try names.map { try path($0, tab) })
            tab.content.focusList()
        }

        private func spy(_ tab: MainWindowController) -> OpenSpy {
            let spy = OpenSpy()
            tab.opener = spy.opener
            tab.contextMenus.opener = spy.opener
            return spy
        }

        // MARK: Commands with no route

        // Open in Terminal, Show in Finder and Copy Path, chosen from the menu bar.
        @Test func terminalFinderAndCopyPathRunFromTheMenu() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _) = try await harness.openList()
            let menu = RealMenu(harness, tab)
            let spy = spy(tab)
            try select(["note.txt"], tab)
            let note = try path("note.txt", tab)
            menu.report()
            menu.choose("showInFinder")
            menu.choose("openInTerminal")
            #expect(await waitUntil { spy.all.count == 2 })
            #expect(spy.all.contains { $0.hasSuffix(note) })
            #expect(spy.all.contains { $0.contains("Terminal") })
            menu.choose("copyPath")
            #expect(await waitUntil { harness.pasteboard.string(forType: .string) == note })
            await harness.close()
        }

        // Help opens from its commands: File Trail Help the guide on the web, Keyboard Shortcuts the Help window on its
        // page. ? on its own is no command's key: in the list or the tree it is typed, as any other character is.
        @Test func helpOpensFromItsCommandsAndQuestionMarkIsTyped() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, list) = try await harness.openList()
            var opened: [HelpTopicID?] = []
            var online = 0
            tab.openHelp = { opened.append($0) }
            tab.openOnlineHelp = { online += 1 }
            tab.perform(.openHelp)
            #expect(online == 1)
            #expect(opened.isEmpty)
            tab.perform(.openKeyboardShortcuts)
            #expect(opened == [.shortcuts])
            tab.content.focusList()
            let question = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [.shift], timestamp: 0,
                    windowNumber: tab.window?.windowNumber ?? 0, context: nil, characters: "?",
                    charactersIgnoringModifiers: "?", isARepeat: false, keyCode: 44))
            list.table?.keyDown(with: question)
            tab.perform(.focusTreePane)
            #expect(tab.focusedPane == .tree)
            tab.window?.firstResponder?.keyDown(with: question)
            #expect(opened.count == 1)
            #expect(online == 1)
            await harness.close()
        }

        // MARK: Dimming

        // Every command that can't run is dimmed, from the same state as the toolbar's. The state goes to the menu
        // whenever the selection changes it, and comes from the window at the moment the menu is asked: a dialog that
        // just came up dims it all.
        @Test func theMenuDimsWhatCantRunAsTheWindowIsWhenAsked() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _) = try await harness.openList()
            let menu = RealMenu(harness, tab)
            let alpha = try path("Alpha", tab)
            tab.sidebarController.toggleFavorite(alpha)
            tab.content.select(paths: [])
            tab.content.focusList()
            menu.report()
            for id in ["trashSelection", "renameSelection", "copyPath", "clearClipboard", "showClipboard"] {
                #expect(!menu.isEnabled(id), "\(id)")
            }
            #expect(menu.isEnabled("newTab"))
            #expect(menu.item("toggleFavorite").title == "Add to Favorites")
            try select(["note.txt"], tab)
            menu.report()
            for id in ["trashSelection", "renameSelection", "copyPath"] { #expect(menu.isEnabled(id), "\(id)") }

            // Favorites follow the selection.
            try select(["Alpha"], tab)
            #expect(await waitUntil { menu.item("toggleFavorite").title == "Remove from Favorites" })

            menu.report()
            #expect(menu.isEnabled("trashSelection"))
            tab.openLocationSheet()
            #expect(tab.goToBox != nil)
            #expect(!menu.isEnabled("trashSelection"))
            #expect(!menu.isEnabled("newTab"))
            await harness.close()
        }

        // The menu's items add the selected folder and take it away.
        @Test func theMenuAddsTheSelectedFolderToFavoritesAndTakesItAway() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _) = try await harness.openList()
            let menu = RealMenu(harness, tab)
            let alpha = try path("Alpha", tab)
            let sidebar = tab.sidebarController
            try select(["Alpha"], tab)
            menu.report()
            #expect(!sidebar.isFavorite(alpha))
            #expect(menu.item("toggleFavorite").title == "Add to Favorites")
            #expect(menu.isEnabled("toggleFavorite"))
            menu.choose("toggleFavorite")
            #expect(sidebar.isFavorite(alpha))
            menu.report()
            #expect(await waitUntil { menu.item("toggleFavorite").title == "Remove from Favorites" })
            #expect(menu.isEnabled("toggleFavorite"))
            menu.choose("toggleFavorite")
            #expect(!sidebar.isFavorite(alpha))
            menu.report()
            #expect(await waitUntil { menu.item("toggleFavorite").title == "Add to Favorites" })
            await harness.close()
        }

        // The radio shows the view on screen, the search results' own while they show.
        @Test func theViewRadioShowsTheViewOnScreen() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _) = try await harness.openList()
            tab.setSearchViewMode(.icons)
            tab.search.session.engine = FakeSearchEngine()
            tab.search.session.timers = ManualTimers()
            let field = try #require(tab.searchField)
            field.stringValue = "note"
            tab.search.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))
            _ = tab.search.session.submit("note")
            #expect(await waitUntil { tab.search.showsResults })
            #expect(tab.menuState.viewMode == .icons)
            #expect(tab.viewMode != .icons)
            // The » menu's entries too.
            let entry = try #require(tab.explorerToolbar.overflowEntry(.view)?.submenu)
            #expect(entry.items.first { $0.title == "as Icons" }?.state == .on)
            // The order isn't the folder's to change while results show.
            let order = (tab.sortBy, tab.sortDirection, tab.foldersFirst)
            tab.perform(.sortBySize)
            tab.perform(.toggleFoldersFirst)
            #expect(tab.sortBy == order.0 && tab.sortDirection == order.1 && tab.foldersFirst == order.2)
            await harness.close()
        }

        // MARK: Checkmarks

        /// The checkmarks of the View menu and its Sort By, by item id, as `state` says they should show.
        private func marks(_ state: ApplicationMenuState) -> [String: Bool] {
            [
                "viewAsIcons": state.viewMode == .icons, "viewAsDetails": state.viewMode == .details,
                "viewAsList": state.viewMode == .list, "sortByName": state.sortBy == .name,
                "sortByKind": state.sortBy == .kind, "sortByCategory": state.sortBy == .category,
                "sortByModified": state.sortBy == .modified,
                "sortBySize": state.sortBy == .size, "toggleFoldersFirst": state.foldersFirst,
                "toggleHiddenFiles": state.hiddenFilesShown,
            ]
        }

        private func shown(_ menu: MainMenu) throws -> [String: Bool] {
            let built = try #require(menu.built)
            var shown: [String: Bool] = [:]
            for id in marks(.initial).keys { shown[id] = built.itemsByID[id]?.state == .on }
            return shown
        }

        // Each view, each order, Folders First and Hidden Files chosen from the menu bar as the app has it: every mark
        // shows what the window last said, the moment the item is chosen and once the window has said what it is now.
        @Test func theMarksShowTheWindowAfterEachItemIsChosen() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _) = try await harness.openList()
            // The tab's window has the keyboard, as it would on screen.
            let menu = MainMenu(windows: harness.windows, focusedWindow: { tab.window })
            menu.build()
            defer { NSApp.mainMenu = nil }
            harness.windows.onMenuState = { [weak menu] id, state in menu?.sync.setWindowState(windowID: id, state) }
            let target = ExplorerCommandTarget(handle: tab, focused: true)
            harness.windows.reportMenuState(tab)
            #expect(try shown(menu) == marks(tab.menuState))

            let chosen = [
                "viewAsIcons", "viewAsList", "viewAsDetails", "sortBySize", "sortByKind", "sortByCategory",
                "sortByModified",
                "sortByName", "toggleFoldersFirst", "toggleFoldersFirst", "toggleHiddenFiles", "toggleHiddenFiles",
            ]
            for id in chosen {
                let before = tab.menuState
                let built = try #require(menu.built)
                let item = try #require(built.itemsByID[id])
                let owner = try #require(item.menu)
                // As AppKit carries out an item the user picks: it is on, and the menu sends its action.
                #expect(item.isEnabled, "\(id)")
                owner.performActionForItem(at: owner.index(of: item))
                #expect(try shown(menu) == marks(menu.sync.state(of: target)), "\(id), as chosen")
                // (Only the marks: what can run may change without the window saying so until it is asked.)
                #expect(
                    await waitUntil {
                        marks(tab.menuState) != marks(before)
                            && marks(menu.sync.state(of: target)) == marks(tab.menuState)
                    })
                let now = tab.menuState
                #expect(try shown(menu) == marks(now), "\(id), once the window has said")
                #expect(now.viewMode == tab.viewMode && now.sortBy == tab.sortBy, "\(id)")
                #expect(now.foldersFirst == tab.foldersFirst && now.hiddenFilesShown == tab.includeHidden, "\(id)")
            }
            #expect(tab.viewMode == .details && tab.sortBy == .name)
            await harness.close()
        }

        // MARK: Text fields

        // While a field has the keyboard Undo and Redo are its own, always on and plainly named, with no file operation
        // to undo.
        @Test func aFieldsUndoIsItsOwn() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _) = try await harness.openList()
            let menu = RealMenu(harness, tab)
            let field = try #require(tab.searchField)
            #expect(tab.window?.makeFirstResponder(field) == true)
            #expect(tab.isTextFieldEditing)
            menu.report()
            #expect(tab.menuState.textEditing)
            #expect(menu.item("undo").title == "Undo")
            #expect(menu.isEnabled("undo"))
            #expect(menu.isEnabled("redo"))
            let editor = try #require(tab.window?.firstResponder as? NSTextView)
            #expect(editor.allowsUndo)
            editor.insertText("note", replacementRange: editor.selectedRange())
            editor.breakUndoCoalescing()
            #expect(field.stringValue == "note")
            menu.choose("undo")
            #expect(field.stringValue.isEmpty)
            menu.choose("redo")
            #expect(field.stringValue == "note")
            // The same through the key, offered as the system offers it: to the window, then to the menu bar.
            let window = try #require(tab.window)
            let undo = try key("z", [.command], in: tab)
            #expect(KeyEvents.performKeyEquivalent(undo, window: window, menu: menu.built.menu))
            #expect(field.stringValue.isEmpty)
            tab.window?.makeFirstResponder(nil)
            await harness.close()
        }

        // ⌘W through the menu bar closes the pane it is in while the tab shows two, and ⌥⌘W the whole tab.
        @Test func cmdWClosesThePaneItIsInAndOptionCmdWTheTab() async throws {
            let harness = try ExplorerHarness.windowless()
            let first = try await harness.open()
            let group = try #require(first.group)
            group.openNewTab(from: first)
            #expect(await waitUntil { group.tabs.count == 2 })
            let tab = try #require(group.tabs.last)
            tab.servicesOverride = first.servicesOverride
            #expect(await waitUntil { tab.panes.allSatisfy { $0.loaded && !$0.isNavigating } })
            let menu = RealMenu(harness, tab)
            let window = try #require(tab.window)
            #expect(menu.item("closePane").title == "Close Tab")

            let right = tab.openSecondPane()
            #expect(await waitUntil { right.loaded && !right.isNavigating })
            menu.report()
            #expect(menu.item("closePane").title == "Close Pane")
            #expect(menu.isEnabled("closePane"))
            tab.focusPane(right)
            #expect(
                KeyEvents.performKeyEquivalent(try key("w", [.command], in: tab), window: window, menu: menu.built.menu)
            )
            #expect(tab.panes.count == 1)
            #expect(group.tabs.count == 2)
            menu.report()
            #expect(menu.item("closePane").title == "Close Tab")

            let again = tab.openSecondPane()
            #expect(await waitUntil { again.loaded && !again.isNavigating })
            menu.report()
            #expect(
                KeyEvents.performKeyEquivalent(
                    try key("w", [.command, .option], in: tab), window: window, menu: menu.built.menu))
            #expect(await waitUntil { group.tabs.count == 1 })
            #expect(group.tabs.first === first)
            await harness.close()
        }

        // ⌘↑ and ⌘⌫ stay with a field that has the keyboard: the menu leaves them.
        @Test func aFieldKeepsTheKeysItEditsWith() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _) = try await harness.openList()
            let menu = RealMenu(harness, tab)
            try select(["note.txt"], tab)
            let before = tab.folderPath
            tab.content.contentShell.pathBarRow.beginEditing()
            harness.layout(tab)
            #expect(tab.isTextFieldEditing)
            #expect(tab.focusedPane == nil)
            #expect(!tab.canPerform(.trashSelection))
            menu.report()
            let window = try #require(tab.window)
            let editor = try #require(window.firstResponder as? NSTextView)
            editor.string = "/one/two"
            editor.setSelectedRange(NSRange(location: 8, length: 0))
            let up = try key("ArrowUp", [.command], in: tab)
            #expect(KeyEvents.performKeyEquivalent(up, window: window, menu: menu.built.menu))
            #expect(tab.folderPath == before)
            #expect(editor.selectedRange().location == 0)
            editor.setSelectedRange(NSRange(location: 8, length: 0))
            let delete = try key("Backspace", [.command], in: tab)
            #expect(KeyEvents.performKeyEquivalent(delete, window: window, menu: menu.built.menu))
            #expect(editor.string.isEmpty)
            // A click on the item still acts.
            #expect(menu.isEnabled("goEnclosingFolder"))
            await harness.close()
        }

        // MARK: Keys of the window

        // One table serves every pane.
        @Test func theWindowsKeysWorkWithTheTreeFocused() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _) = try await harness.openList()
            let start = tab.folderPath
            let alpha = try path("Alpha", tab)
            tab.go(to: alpha)
            #expect(await waitUntil { tab.folderPath == alpha })
            tab.perform(.focusTreePane)
            #expect(tab.focusedPane == .tree)
            // ⌘← and ⌘→ are Back and Forward.
            tab.window?.firstResponder?.keyDown(with: try key("ArrowLeft", [.command], in: tab))
            #expect(await waitUntil { tab.folderPath == start })
            tab.perform(.focusTreePane)
            tab.window?.firstResponder?.keyDown(with: try key("ArrowRight", [.command], in: tab))
            #expect(await waitUntil { tab.folderPath == alpha })
            await harness.close()
        }

        // A key without ⌘ or ⌃ chosen in Settings runs from the tree too, and isn't type-ahead.
        @Test func aPlainKeyChosenInSettingsRunsFromTheTree() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _) = try await harness.openList()
            tab.updatePreferences { $0.shortcutOverrides = ["toggleInfoPanel": ["F6"]] }
            #expect(tab.preferences.shortcutOverrides["toggleInfoPanel"] == ["F6"])
            tab.perform(.focusTreePane)
            let open = tab.panels.propertiesOpen
            tab.window?.firstResponder?.keyDown(with: try key("F6", in: tab))
            #expect(tab.panels.propertiesOpen != open)
            #expect(tab.sidebarController.model.typeaheadQuery.isEmpty)
            await harness.close()
        }

        // MARK: Quick Look

        // Quick Look is on whatever key it has, Space too once it is given it; without, Space opens the viewer.
        @Test func quickLookGoesWithItsKey() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, list) = try await harness.openList()
            var shown: [String] = []
            tab.showQuickLook = { shown.append($0) }
            try select(["note.txt"], tab)
            let window = try #require(tab.window)
            func press(_ name: String) throws {
                let event = try key(name, in: tab)
                if !WindowEventRouting.intercept(event, in: window) { list.table?.keyDown(with: event) }
            }
            tab.updatePreferences { $0.shortcutOverrides = ["quickLookSelection": ["Cmd+Y", "Space"]] }
            try press("Space")
            #expect(shown.count == 1)
            tab.updatePreferences { $0.shortcutOverrides = ["quickLookSelection": ["F2"]] }
            try press("F2")
            #expect(shown.count == 2)
            try press("Space")
            #expect(shown.count == 2)
            #expect(tab.activePane.viewer?.mode == .inPlace)
            await harness.close()
        }

        // MARK: Opening

        // ⌘↓ over the limit says so, whatever the limit is.
        @Test func commandDownOverTheLimitTellsOfIt() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, list) = try await harness.openList()
            tab.updatePreferences { $0.openItemLimit = 1 }
            try select(["Alpha", "Beta"], tab)
            list.table?.keyDown(with: try key("ArrowDown", [.command], in: tab))
            #expect(await waitUntil { tab.frontAlert != nil })
            tab.dialogs.last?.dismiss()
            await harness.close()
        }

        // MARK: What the keys of the write commands take

        /// A row clicked as the press reaches the list, in the folder of a window with the app's file operations.
        private func clicked(
            _ name: String, _ window: WritingWindow, menu: RealMenu
        ) async -> ListProbe {
            let list = ListProbe(tab: window.tab)
            await list.click(name: name)
            #expect(list.selectedNames == [name])
            #expect(list.table?.selectedRowIndexes.map { list.rowNames[$0] } == [name])
            menu.report()
            return list
        }

        // ⌘⌫ takes the row the click selected and nothing else, and ⌘Z puts it back; also when a
        // new item moved the rows between the click and the key.
        @Test func theTrashKeyTakesTheClickedRowAndUndoPutsItBack() async throws {
            let window = try await WritingWindow.open()
            let tab = window.tab
            let menu = RealMenu(window.harness, tab)
            let list = await clicked("note.txt", window, menu: menu)
            try press("Backspace", .command, in: tab, menu: menu)
            #expect(await waitUntil { !window.exists("note.txt") })
            #expect(await waitUntil { !list.rowNames.contains("note.txt") })
            #expect(list.rowNames == ["Alpha", "Beta", "Gamma"])
            let session = window.operations.session(for: try #require(tab.group))
            #expect(await waitUntil { session.card == nil })
            tab.perform(.undo)
            #expect(await waitUntil { window.exists("note.txt") })
            #expect(await waitUntil { list.rowNames.contains("note.txt") })
            #expect(await waitUntil { session.card == nil })

            _ = await clicked("Gamma", window, menu: menu)
            try FileManager.default.createDirectory(
                at: window.folder.appendingPathComponent("Aardvark"), withIntermediateDirectories: false)
            tab.refresh()
            #expect(await waitUntil { list.rowNames.first == "Aardvark" })
            #expect(list.selectedNames == ["Gamma"])
            #expect(list.table?.selectedRowIndexes.map { list.rowNames[$0] } == ["Gamma"])
            menu.report()
            try press("Backspace", .command, in: tab, menu: menu)
            #expect(await waitUntil { !window.exists("Gamma") })
            #expect(window.exists("Aardvark") && window.exists("Beta") && window.exists("note.txt"))
            #expect(await waitUntil { session.card == nil })
            tab.perform(.undo)
            #expect(await waitUntil { window.exists("Gamma") })
            await window.close()
        }

        // File ▸ New File ▸ a template's item makes a file from it in the window that has the keyboard, named in its
        // row; the item is on where Text File is.
        @Test(.restoresWindowSeams) func aTemplatesMenuItemMakesAFileFromIt() async throws {
            let window = try await WritingWindow.open()
            let tab = window.tab
            let home = try TemporaryDirectory(prefix: "filetrail-templates")
            let folder = home.path + "/Templates"
            try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: false)
            try "Dear reader".write(toFile: folder + "/Letter.txt", atomically: true, encoding: .utf8)
            MainWindowController.templatesFolderPath = folder
            let menu = RealMenu(window.harness, tab)
            let item = NSMenuItem(title: "Letter.txt", action: nil, keyEquivalent: "")
            item.identifier = NSUserInterfaceItemIdentifier(ApplicationMenu.templateItemID("Letter.txt"))
            #expect(menu.isEnabled("newTextFile"))
            #expect(menu.router.validateMenuItem(item))

            menu.choose(ApplicationMenu.templateItemID("Letter.txt"))
            #expect(await waitUntil { tab.content.inlineRename != nil && !tab.isWriteLocked })
            #expect(tab.content.inlineRename.map { NodePath.basename($0.path) } == "Letter.txt")
            let made = try String(contentsOf: window.folder.appendingPathComponent("Letter.txt"), encoding: .utf8)
            #expect(made == "Dear reader")
            #expect(window.recorder.shown.isEmpty)
            tab.content.renameCancelled()
            await window.close()
            home.remove()
        }

        // Rename, duplicate and move, reached by the same keys, take the clicked row too.
        @Test func theOtherWriteKeysTakeTheClickedRow() async throws {
            let window = try await WritingWindow.open()
            let tab = window.tab
            let menu = RealMenu(window.harness, tab)
            _ = await clicked("Beta", window, menu: menu)
            try press("F2", in: tab, menu: menu)
            #expect(tab.content.inlineRename?.path == window.folder.appendingPathComponent("Beta").path)
            tab.content.renameCancelled()
            #expect(await waitUntil { tab.content.inlineRename == nil })

            _ = await clicked("note.txt", window, menu: menu)
            try press("d", .command, in: tab, menu: menu)
            #expect(await waitUntil { window.exists("note copy.txt") })
            #expect(!window.exists("Alpha copy") && !window.exists("Beta copy") && !window.exists("Gamma copy"))
            let session = window.operations.session(for: try #require(tab.group))
            #expect(await waitUntil { session.card == nil })

            _ = await clicked("note.txt", window, menu: menu)
            // The menu's item: a made-up ⇧ chord doesn't match its key (the capture's driver goes by the item too).
            menu.choose("moveSelection")
            let box = try #require(tab.goToBox)
            tab.window?.contentView?.layoutSubtreeIfNeeded()
            DialogKeys.type(window.folder.appendingPathComponent("Alpha").path, into: box)
            DialogKeys.press(36, "\r", in: tab.window)
            #expect(await waitUntil { window.exists("Alpha/note.txt") })
            #expect(!window.exists("note.txt"))
            #expect(window.exists("note copy.txt") && window.exists("Beta") && window.exists("Gamma"))
            await window.close()
        }

        // Copy and Cut from the menu take what is selected: the folder on screen is no implicit selection.
        @Test func copyAndCutWithNothingSelectedTakeNothing() async throws {
            let window = try await WritingWindow.open()
            let tab = window.tab
            let menu = RealMenu(window.harness, tab)
            for item in ["editCopy", "editCut"] {
                tab.services.clipboard.set(.empty, from: nil)
                tab.content.select(paths: [])
                tab.content.focusList()
                menu.report()
                #expect(tab.selectedPaths.isEmpty)
                let toasts = tab.notifications?.toasts.entries.count
                menu.choose(item)
                await settle()
                #expect(tab.services.clipboard.contents == .empty, "\(item)")
                #expect(tab.notifications?.toasts.entries.count == toasts, "\(item)")
                #expect(window.recorder.shown.isEmpty, "\(item)")
                // With something selected, the same item does take it.
                try select(["note.txt"], tab)
                menu.report()
                menu.choose(item)
                #expect(tab.services.clipboard.contents.sourcePaths == [try path("note.txt", tab)], "\(item)")
            }
            tab.services.clipboard.set(.empty, from: nil)
            await window.close()
        }

        // Select All from the menu with a field editing selects its text: the Go To box's, the path bar's and
        // a name being typed in its row; the files stay as they were.
        @Test func selectAllFromTheMenuStaysWithTheFieldEditing() async throws {
            let window = try await WritingWindow.open()
            let tab = window.tab
            let menu = RealMenu(window.harness, tab)
            let appWindow = try #require(tab.window)
            let note = try path("note.txt", tab)
            tab.services.clipboard.set(ClipboardRules.set(.copy, [note], capturedAt: "t"), from: nil)
            let clipboard = tab.services.clipboard.contents
            func selectsItsText(_ field: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
                window.harness.layout(tab)
                menu.report()
                let editor = try #require(appWindow.firstResponder as? NSTextView, sourceLocation: sourceLocation)
                editor.string = "typed text"
                editor.setSelectedRange(NSRange(location: 3, length: 0))
                menu.choose("editSelectAll")
                #expect(
                    editor.selectedRange() == NSRange(location: 0, length: 10), "\(field)",
                    sourceLocation: sourceLocation)
                #expect(tab.content.selection.paths == [note], "\(field)", sourceLocation: sourceLocation)
                #expect(tab.services.clipboard.contents == clipboard, "\(field)", sourceLocation: sourceLocation)
            }

            try select(["note.txt"], tab)
            tab.renameSelected()
            try selectsItsText("rename")
            tab.content.renameCancelled()
            #expect(await waitUntil { tab.content.inlineRename == nil })

            tab.content.contentShell.pathBarRow.beginEditing()
            try selectsItsText("pathBar")
            tab.content.focusList()

            tab.openLocationSheet()
            try selectsItsText("goTo")
            tab.services.clipboard.set(.empty, from: nil)
            await window.close()
        }

        // MARK: Keys of a command that can't run

        /// The key as the system offers it: to the window, then to the menu bar, then down the responder chain.
        private func press(
            _ name: String, _ modifiers: NSEvent.ModifierFlags = [], in tab: MainWindowController, menu: RealMenu
        ) throws {
            let event = try key(name, modifiers, in: tab)
            let window = try #require(tab.window)
            if !KeyEvents.performKeyEquivalent(event, window: window, menu: menu.built.menu) {
                window.firstResponder?.keyDown(with: event)
            }
        }

        // The keys don't go by what dims the menu. A write's key during another write reaches the command, which says
        // why it can't start.
        @Test func theKeysOfWritesSayAnotherIsRunning() async throws {
            let harness = try ExplorerHarness.windowless()
            let writes = try harness.writeOperations()
            defer { withExtendedLifetime(writes) {} }
            let (tab, _) = try await harness.openList()
            let menu = RealMenu(harness, tab)
            try select(["note.txt"], tab)
            writes.session(for: try #require(tab.group))
                .applyCard(WriteOperationCardState(action: .copyTo, stage: .running, targetPath: "/x"))
            menu.report()
            let keys: [(String, NSEvent.ModifierFlags)] = [
                ("Backspace", .command), ("d", .command), ("m", [.command, .shift]), ("F2", []),
                ("n", [.command, .shift]), ("Backspace", [.command, .shift]),
            ]
            for (name, modifiers) in keys {
                try press(name, modifiers, in: tab, menu: menu)
                #expect(await waitUntil { tab.frontAlert != nil }, "\(name) \(modifiers)")
                tab.dialogs.last?.dismiss()
                #expect(await waitUntil { tab.frontAlert == nil })
            }
            // A fixed command is not in the window's table, so ⌘Z and ⇧⌘Z are the menu's alone: its dimmed item keeps
            // them.
            for modifiers: NSEvent.ModifierFlags in [.command, [.command, .shift]] {
                try press("z", modifiers, in: tab, menu: menu)
                try? await Task.sleep(for: .milliseconds(25))
                #expect(tab.frontAlert == nil)
            }
            await harness.close()
        }

        // Open and Edit go by the limit in Settings: ⌘O and ⌘E over "Ask before opening more than" say so; only the
        // toolbar's button and the menu's item dim.
        @Test func openAndEditKeysOverTheLimitTellOfIt() async throws {
            let harness = try ExplorerHarness.windowless()
            try Data().write(to: harness.folder.appending("second.txt"))
            let (tab, _) = try await harness.openList()
            let menu = RealMenu(harness, tab)
            try select(["Alpha", "Beta"], tab)
            menu.report()
            #expect(menu.isEnabled("openSelection"))
            tab.updatePreferences { $0.openItemLimit = 1 }
            #expect(tab.preferences.openItemLimit == 1)
            menu.report()
            #expect(!menu.isEnabled("openSelection"))
            try press("o", .command, in: tab, menu: menu)
            #expect(await waitUntil { tab.frontAlert != nil })
            tab.dialogs.last?.dismiss()
            #expect(await waitUntil { tab.frontAlert == nil })
            try select(["note.txt", "second.txt"], tab)
            // Edit in Text Editor's own key, ⌘E.
            menu.report()
            #expect(!menu.isEnabled("editSelection"))
            try press("e", .command, in: tab, menu: menu)
            #expect(await waitUntil { tab.frontAlert != nil })
            tab.dialogs.last?.dismiss()
            await harness.close()
        }

        // Edit: anything but files among the items and it does nothing at all, over the limit too.
        @Test func theEditKeyLeavesFoldersAlone() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _) = try await harness.openList()
            let menu = RealMenu(harness, tab)
            let spy = spy(tab)
            tab.updatePreferences { $0.openItemLimit = 1 }
            try select(["Alpha", "Beta"], tab)
            menu.report()
            try press("e", .command, in: tab, menu: menu)
            try? await Task.sleep(for: .milliseconds(25))
            #expect(tab.frontAlert == nil)
            #expect(spy.all.isEmpty)
            await harness.close()
        }

        // ⌘D on search results from several folders says why.
        @Test func theDuplicateKeyOnResultsOfSeveralFoldersTellsOfIt() async throws {
            let harness = try ExplorerHarness.windowless()
            let writes = try harness.writeOperations()
            defer { withExtendedLifetime(writes) {} }
            let (tab, _) = try await harness.openList()
            let engine = FakeSearchEngine()
            engine.finds = { _ in (["Alpha/one.txt", "Beta/two.txt"], false, false) }
            tab.search.session.engine = engine
            tab.search.session.timers = ManualTimers()
            let field = try #require(tab.searchField)
            field.stringValue = "t"
            tab.search.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))
            _ = tab.search.session.submit("t")
            #expect(await waitUntil { tab.search.showsResults && tab.content.listed.count == 2 })
            let menu = RealMenu(harness, tab)
            tab.content.select(paths: tab.content.listed.map(\.path))
            tab.content.focusList()
            menu.report()
            #expect(!menu.isEnabled("duplicateSelection"))
            try press("d", .command, in: tab, menu: menu)
            #expect(tab.notifications?.toasts.entries.map(\.title) == ["Duplicate items from one folder at a time"])
            #expect(tab.frontAlert == nil)
            await harness.close()
        }

        // ⌘⇧⌫ asks to empty the Trash, whatever is known of what is in it.
        @Test func theEmptyTrashKeyAsksOfAnEmptyTrash() async throws {
            let harness = try ExplorerHarness.windowless()
            let writes = try harness.writeOperations()
            defer { withExtendedLifetime(writes) {} }
            var asked: [String] = []
            writes.dialogs.confirm = { question, _ in
                asked.append(question.title)
                return false
            }
            let (tab, _) = try await harness.openList()
            let menu = RealMenu(harness, tab)
            tab.trashIsEmpty = true
            menu.report()
            #expect(!menu.isEnabled("emptyTrash"))
            try press("Backspace", [.command, .shift], in: tab, menu: menu)
            #expect(await waitUntil { asked == [LocalWriteRules.emptyTrashQuestion.title] })
            await harness.close()
        }

        // What the tree doesn't take stays dropped; the dimmed item keeps the key.
        @Test func aKeyTheTreeDoesNotTakeStaysDropped() async throws {
            let harness = try ExplorerHarness.windowless()
            let writes = try harness.writeOperations()
            defer { withExtendedLifetime(writes) {} }
            let (tab, _) = try await harness.openList()
            let menu = RealMenu(harness, tab)
            writes.session(for: try #require(tab.group))
                .applyCard(WriteOperationCardState(action: .copyTo, stage: .running, targetPath: "/x"))
            tab.perform(.focusTreePane)
            menu.report()
            try press("Backspace", .command, in: tab, menu: menu)
            try? await Task.sleep(for: .milliseconds(25))
            #expect(tab.frontAlert == nil)
            await harness.close()
        }

        // Nothing is made in the Trash, which comes before the busy notice.
        @Test func nothingIsDuplicatedInTheTrash() {
            let home = "/Users/me"
            #expect(
                MainWindowController.duplicatesInTrash(["/Users/me/.Trash/a"], destination: "/x", homePath: home))
            #expect(MainWindowController.duplicatesInTrash(["/x/a"], destination: "/Users/me/.Trash", homePath: home))
            #expect(!MainWindowController.duplicatesInTrash(["/x/a"], destination: "/x", homePath: home))
        }
    }
}
