// Checks window views opened and saved, Tab View Options and Window View Options saving, and the Views window's tab
// views and window views, on the app's own windows, never shown
import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct WindowViewTests {
        private func real(_ harness: ExplorerHarness, _ name: String = "") -> String {
            let path = name.isEmpty ? harness.folder.path : harness.folder.path + "/" + name
            guard let resolved = realpath(path, nil) else { return path }
            defer { free(resolved) }
            return String(cString: resolved)
        }

        private func opens(_ harness: ExplorerHarness, _ name: String) -> TabView {
            TabView(
                id: "tab-\(name)", name: "Open \(name)",
                keeps: TabViewKeeps(pane: PaneKeeps(folder: real(harness, name), view: FolderViewKeeps(view: .details)))
            )
        }

        // MARK: Opening

        @Test func aSlotPastTheEndOpensNothingAndOneInItOpensItsWindowViewsTabs() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            let alpha = opens(harness, "Alpha")
            let beta = opens(harness, "Beta")
            tab.updatePreferences {
                $0.tabViews = [alpha, beta]
                $0.windowViews = [WindowView(id: "w1", name: "Work", tabs: [alpha.id, nil, beta.id])]
            }
            harness.windows.openWindowView(slot: 1)
            harness.windows.openWindowView(slot: 4, inPlaceOf: tab)
            await settle()
            #expect(harness.windows.count == 1)

            harness.windows.openWindowView(slot: 0)
            #expect(await waitUntil { harness.windows.count == 2 })
            let opened = try #require(harness.windows.newestGroup)
            #expect(opened.tabs.count == 3)
            // The tab in front takes its tab view once its first folder is read.
            let front = try #require(opened.selected)
            #expect(await waitUntil { front.activePane.folderPath == real(harness, "Alpha") })
            #expect(front.activePane.viewMode == .details)
            #expect(front.lastTabViewID == alpha.id)
            // A tab with no tab view opens where the window it was opened from is.
            #expect(opened.tabs[1].panes[0].folderPath == tab.activePane.folderPath)
            // The others take theirs as they are first shown.
            opened.select(opened.tabs[2])
            opened.tabs[2].ensureLoaded()
            #expect(await waitUntil { opened.tabs[2].activePane.folderPath == real(harness, "Beta") })
        }

        @Test func theFrontTabThePanelsAndTheSizeAreTheWindowViewsWhereKept() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            #expect(tab.preferences.folderTreeOpen)
            tab.updatePreferences {
                $0.windowViews = [
                    WindowView(
                        id: "w1", name: "Work", tabs: [nil, nil], frontTab: 1, size: .init(width: 900, height: 620),
                        folderTreeOpen: false)
                ]
            }
            harness.windows.openWindowView(id: "w1")
            #expect(await waitUntil { harness.windows.count == 2 })
            let opened = try #require(harness.windows.newestGroup)
            #expect(opened.selected === opened.tabs[1])
            let front = try #require(opened.selected)
            #expect(!opened.session.panels.folderTreeOpen)
            // Not kept: as in the window it was opened from.
            #expect(opened.session.panels.propertiesOpen == tab.preferences.propertiesOpen)
            let frame = try #require(front.window?.frame)
            #expect(abs(frame.width - 900) < 2 && abs(frame.height - 620) < 2)
        }

        @Test func inThisWindowTakesTheWindowsPlace() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            let first = try #require(tab.group)
            tab.updatePreferences { $0.windowViews = [WindowView(id: "w1", name: "Work", tabs: [nil, nil, nil])] }
            harness.windows.openWindowView(id: "w1", inPlaceOf: tab)
            #expect(await waitUntil { harness.windows.newestGroup !== first && harness.windows.count == 1 })
            #expect(harness.windows.newestGroup?.tabs.count == 3)
        }

        @Test func aTabViewRemovedSinceOpensItsTabAsANewTab() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            tab.updatePreferences { $0.windowViews = [WindowView(id: "w1", name: "Work", tabs: ["gone"])] }
            harness.windows.openWindowView(id: "w1")
            #expect(await waitUntil { harness.windows.count == 2 })
            let front = try #require(harness.windows.newestGroup?.selected)
            #expect(await waitUntil { front.loaded && !front.isNavigating })
            #expect(front.activePane.folderPath == tab.activePane.folderPath)
            #expect(front.lastTabViewID == nil)
        }

        // MARK: Saving a tab view

        private func tabSheet(_ tab: MainWindowController) throws -> TabViewOptionsSheet {
            try #require(tab.dialogs.lazy.compactMap { $0.panel as? TabViewOptionsSheet }.first)
        }

        @Test func saveTabViewKeepsWhatTheSheetKeepsAndATakenNameIsSavedOver() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            let other = TabView(id: "other", name: "Compare", keeps: TabViewKeeps(panes: 2))
            tab.updatePreferences {
                $0.tabViews = [other]
                $0.windowViews = [WindowView(id: "w1", name: "Work", tabs: ["other"])]
                $0.newTabViewID = "other"
            }
            tab.perform(.saveTabView)
            var draft = try tabSheet(tab).draft
            // It starts from the tab: one pane kept, with its view.
            #expect(draft.keeps.panes == 1)
            #expect(draft.keeps.pane?.view.view == tab.activePane.viewMode)
            draft.name = "  compare "
            try tabSheet(tab).onSave(draft)
            #expect(await waitUntil { tab.dialogs.isEmpty })
            let kept = tab.preferences.tabViews
            // Saved over the one with its name, which keeps its id: what uses it uses what was saved now.
            #expect(kept.count == 1 && kept[0].name == "compare" && kept[0].id == "other")
            #expect(kept[0].keeps == draft.keeps)
            #expect(tab.preferences.windowViews[0].tabs == ["other"])
            #expect(tab.preferences.newTabViewID == "other")
            #expect(tab.lastTabViewID == "other")
        }

        @Test func editingATabViewKeepsItsPlaceAndItsId() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            let views = [
                TabView(id: "a", name: "A", keeps: TabViewKeeps(panes: 1)),
                TabView(id: "b", name: "B", keeps: TabViewKeeps(panes: 2)),
            ]
            tab.updatePreferences { $0.tabViews = views }
            tab.presentTabViewOptions(editing: views[0])
            var draft = try tabSheet(tab).draft
            #expect(draft.editingID == "a" && draft.name == "A")
            draft.name = "A2"
            draft.keepsHidden = true
            try tabSheet(tab).onSave(draft)
            #expect(await waitUntil { tab.dialogs.isEmpty })
            #expect(tab.preferences.tabViews.map(\.id) == ["a", "b"])
            #expect(tab.preferences.tabViews[0].name == "A2")
            #expect(tab.preferences.tabViews[0].keeps.includeHidden == tab.includeHidden)
        }

        @Test func noTabViewIsSavedPastTheLimitAndANoticeSaysSo() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            let full = (0..<SavedViewNames.limit).map {
                TabView(id: "t\($0)", name: "Kept \($0)", keeps: TabViewKeeps(panes: 1))
            }
            tab.updatePreferences { $0.tabViews = full }
            tab.perform(.saveTabView)
            var draft = try tabSheet(tab).draft
            draft.name = "One More"
            try tabSheet(tab).onSave(draft)
            #expect(await waitUntil { tab.frontAlert != nil })
            let alert = try #require(tab.frontAlert)
            #expect(alert.titleLabel.stringValue == "Too Many Tab Views")
            #expect(
                alert.messageLabel?.stringValue
                    == "File Trail keeps up to 20 tab views, and you have 20. To save \u{201C}One More\u{201D}, remove "
                    + "one you no longer use, or save over one by choosing its name from the list.")
            #expect(alert.buttons.map(\.title) == ["Manage Tab Views\u{2026}", "OK"])
            #expect(tab.preferences.tabViews == full)
            // OK goes back to the sheet, still up, where a name kept can be chosen to save over.
            alert.buttons[1].performClick(nil)
            #expect(await waitUntil { tab.frontAlert == nil })
            draft = try tabSheet(tab).draft
            draft.name = "kept 3"
            try tabSheet(tab).onSave(draft)
            #expect(await waitUntil { tab.dialogs.isEmpty })
            #expect(tab.preferences.tabViews.count == SavedViewNames.limit)
            #expect(tab.preferences.tabViews[3].id == "t3" && tab.preferences.tabViews[3].name == "kept 3")
        }

        // Several rows are selected at once: Duplicate copies each after its own, a drag moves them together in their
        // order, and Remove takes them all; Apply and Edit… act on one alone, and are dimmed for several.
        @Test func severalTabViewsAreDuplicatedMovedAndRemovedAtOnce() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            tab.updatePreferences {
                $0.tabViews = ["A", "B", "C", "D"].map {
                    TabView(id: $0.lowercased(), name: $0, keeps: TabViewKeeps(panes: 1))
                }
            }
            let views = ViewsWindowController(views: SharedFolderViews(), open: { _ in })
            defer { views.close() }
            views.present(.tabViews, explorer: tab)
            let pane: SavedViewsPane = views.tabViewsPane
            pane.reload()
            let table = pane.tableView
            #expect(table.allowsMultipleSelection)
            func button(_ name: String) throws -> NSButton {
                try #require(SheetInput.control("tabViews.\(name)", in: pane, as: NSButton.self))
            }
            table.selectRowIndexes([0, 2], byExtendingSelection: false)
            #expect(try !button("apply").isEnabled && !button("edit").isEnabled)
            #expect(try button("duplicate").isEnabled && button("remove").isEnabled)

            try SheetInput.click("tabViews.duplicate", in: pane)
            #expect(tab.preferences.tabViews.map(\.name) == ["A", "A copy", "B", "C", "C copy", "D"])
            // The copies are left selected.
            #expect(table.selectedRowIndexes == [1, 4])

            pane.move(rows: [1, 4], to: 6)
            #expect(tab.preferences.tabViews.map(\.name) == ["A", "B", "C", "D", "A copy", "C copy"])
            #expect(table.selectedRowIndexes == [4, 5])
            pane.move(rows: [0, 3], to: 2)
            #expect(tab.preferences.tabViews.map(\.name) == ["B", "A", "D", "C", "A copy", "C copy"])
            #expect(table.selectedRowIndexes == [1, 2])

            table.selectRowIndexes([0, 4, 5], byExtendingSelection: false)
            try SheetInput.click("tabViews.remove", in: pane)
            #expect(tab.preferences.tabViews.map(\.name) == ["A", "D", "C"])
        }

        // Duplicate past the limit adds nothing.
        @Test func severalCopiesPastTheLimitAddNothing() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            let kept = (0..<(SavedViewNames.limit - 2)).map {
                WindowView(id: "w\($0)", name: "Kept \($0)", tabs: [nil])
            }
            tab.updatePreferences { $0.windowViews = kept }
            let views = ViewsWindowController(views: SharedFolderViews(), open: { _ in })
            defer { views.close() }
            views.present(.windowViews, explorer: tab)
            let pane: SavedViewsPane = views.windowViewsPane
            pane.reload()
            pane.tableView.selectRowIndexes([0, 1, 2], byExtendingSelection: false)
            pane.duplicateSelected()
            #expect(tab.preferences.windowViews == kept)
            pane.tableView.selectRowIndexes([0, 1], byExtendingSelection: false)
            pane.duplicateSelected()
            #expect(tab.preferences.windowViews.count == SavedViewNames.limit)
        }

        // MARK: Saving a window view

        @Test func saveWindowViewStartsFromTheWindowsTabsAndTheTabViewsLastAppliedToThem() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            let alpha = opens(harness, "Alpha")
            tab.updatePreferences { $0.tabViews = [alpha] }
            tab.applyTabView(id: alpha.id)
            #expect(await waitUntil { tab.activePane.folderPath == real(harness, "Alpha") })
            tab.perform(.saveWindowView)
            let sheet = try #require(tab.dialogs.lazy.compactMap { $0.panel as? WindowViewOptionsSheet }.first)
            var draft = sheet.draft
            #expect(draft.tabs == [alpha.id])
            #expect(draft.front == 0)
            #expect(!draft.keepsSize && !draft.keepsFolderTree && !draft.keepsInfoPanel)
            draft.name = "Research"
            draft.setTabCount(3)
            draft.keepsFolderTree = true
            sheet.onSave(draft)
            #expect(await waitUntil { !tab.preferences.windowViews.isEmpty })
            let saved = try #require(tab.preferences.windowViews.first)
            #expect(saved.name == "Research")
            #expect(saved.tabs == [alpha.id, nil, nil])
            #expect(saved.folderTreeOpen == tab.preferences.folderTreeOpen)
            #expect(saved.size == nil)
        }

        // MARK: The Views window

        @Test func theViewsWindowOpensOnEachPaneWithItsTitle() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            let views = ViewsWindowController(views: SharedFolderViews(), open: { _ in })
            defer { views.close() }
            for pane in ViewsWindowPane.allCases {
                views.present(pane, explorer: tab)
                #expect(views.pane == pane)
                #expect(views.window?.title == pane.title)
                #expect(views.tabViewsPane.isHidden == (pane != .tabViews))
                #expect(views.windowViewsPane.isHidden == (pane != .windowViews))
            }
        }

        @Test func tabViewsAreReorderedRenamedDuplicatedAndRemovedThere() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            let saved = ["A", "B", "C"].map { TabView(id: $0.lowercased(), name: $0, keeps: TabViewKeeps(panes: 1)) }
            tab.updatePreferences {
                $0.tabViews = saved
                $0.windowViews = [WindowView(id: "w1", name: "Work", tabs: ["b", "c"])]
            }
            let views = ViewsWindowController(views: SharedFolderViews(), open: { _ in })
            defer { views.close() }
            views.present(.tabViews, explorer: tab)
            let pane: SavedViewsPane = views.tabViewsPane
            pane.reload()
            #expect(pane.rows.map(\.name) == ["A", "B", "C"])
            // The keys go by the order: the first five can be given them, ⌥⌘1 to ⌥⌘5 to begin with.
            #expect(pane.rows.map(\.key) == ["⌥⌘1", "⌥⌘2", "⌥⌘3"])

            pane.move(from: 2, to: 0)
            #expect(tab.preferences.tabViews.map(\.id) == ["c", "a", "b"])
            #expect(pane.rows.map(\.name) == ["C", "A", "B"])

            // A name another has is refused; a new one is kept.
            pane.rename("a", to: "c")
            #expect(tab.preferences.tabViews.map(\.name) == ["C", "A", "B"])
            pane.rename("a", to: "  Alpha ")
            #expect(tab.preferences.tabViews.map(\.name) == ["C", "Alpha", "B"])

            pane.tableView.selectRowIndexes([1], byExtendingSelection: false)
            pane.duplicateSelected()
            #expect(tab.preferences.tabViews.map(\.name) == ["C", "Alpha", "Alpha copy", "B"])

            // A tab view a window view uses leaves it a plain tab, and the new-tab view as none.
            tab.updatePreferences { $0.newTabViewID = "c" }
            pane.forget(["c"])
            #expect(tab.preferences.tabViews.map(\.name) == ["Alpha", "Alpha copy", "B"])
            #expect(tab.preferences.windowViews[0].tabs == ["b", nil])
            #expect(tab.preferences.newTabViewID == nil)
        }

        @Test func theNewTabViewIsChosenInTheTabViewsPane() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            tab.updatePreferences {
                $0.tabViews = [
                    TabView(id: "a", name: "A", keeps: TabViewKeeps(panes: 1)),
                    TabView(id: "b", name: "B", keeps: TabViewKeeps(panes: 2)),
                ]
            }
            let views = ViewsWindowController(views: SharedFolderViews(), open: { _ in })
            defer { views.close() }
            views.present(.tabViews, explorer: tab)
            let pane: SavedViewsPane = views.tabViewsPane
            pane.reload()
            #expect(pane.newTabsPopUp.itemTitles == ["None", "A", "B"])
            pane.chooseNewTabView(at: 2)
            #expect(tab.preferences.newTabViewID == "b")
            #expect(pane.rows[1].keeps.hasPrefix("New tabs"))
            pane.chooseNewTabView(at: 0)
            #expect(tab.preferences.newTabViewID == nil)
        }

        @Test func windowViewsListTheirTabsTabViewsByName() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            tab.updatePreferences {
                $0.tabViews = [TabView(id: "a", name: "Compare", keeps: TabViewKeeps(panes: 2))]
                $0.windowViews = [WindowView(id: "w1", name: "Work", tabs: ["a", nil], frontTab: 1)]
                // Window views have no keys to begin with; the list shows the one given.
                $0.shortcutOverrides = ["openWindowView1": ["Ctrl+Cmd+1"]]
            }
            let views = ViewsWindowController(views: SharedFolderViews(), open: { _ in })
            defer { views.close() }
            views.present(.windowViews, explorer: tab)
            let pane: SavedViewsPane = views.windowViewsPane
            pane.reload()
            #expect(pane.rows.map(\.key) == ["⌃⌘1"])
            #expect(pane.rows[0].keeps == "2 tabs \u{00B7} 1: Compare \u{00B7} 2: New tab \u{00B7} Tab 2 in front")
        }

        // A click on a tab view's name selects its row, so Edit… and Apply can act on it; its name is edited only
        // once double-clicked, and Edit… opens the sheet over the window.
        @Test func aNameInTheListIsEditedOnlyOnceDoubleClicked() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            tab.updatePreferences { $0.tabViews = [TabView(id: "a", name: "A", keeps: TabViewKeeps(panes: 1))] }
            let views = ViewsWindowController(views: SharedFolderViews(), open: { _ in })
            defer { views.close() }
            views.present(.tabViews, explorer: tab)
            let pane: SavedViewsPane = views.tabViewsPane
            pane.reload()
            let table = pane.tableView
            let column = table.column(withIdentifier: NSUserInterfaceItemIdentifier("name"))
            let name = try #require(table.view(atColumn: column, row: 0, makeIfNecessary: true) as? NSTextField)
            #expect(!name.isEditable)
            pane.startRenaming(row: 0)
            #expect(name.isEditable && table.selectedRow == 0)
            views.window?.makeFirstResponder(table)
            #expect(!name.isEditable)
            let edit = try #require(SheetInput.control("tabViews.edit", in: pane, as: NSButton.self))
            #expect(edit.isEnabled)
            edit.performClick(nil)
            #expect(try SheetInput.tabSheet(tab).draft.editingID == "a")
        }

        // Window views are reordered, renamed, duplicated and removed in their pane as tab views are, and Edit…
        // opens Window View Options on the one selected.
        @Test func windowViewsAreReorderedRenamedDuplicatedRemovedAndEditedThere() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            tab.updatePreferences {
                $0.windowViews = ["Work", "Home", "Play"].map {
                    WindowView(id: $0.lowercased(), name: $0, tabs: [nil])
                }
            }
            let views = ViewsWindowController(views: SharedFolderViews(), open: { _ in })
            defer { views.close() }
            views.present(.windowViews, explorer: tab)
            let pane: SavedViewsPane = views.windowViewsPane
            pane.reload()
            // No keys to begin with.
            #expect(pane.rows.map(\.key) == ["", "", ""])
            pane.move(from: 2, to: 0)
            #expect(tab.preferences.windowViews.map(\.id) == ["play", "work", "home"])
            pane.rename("work", to: "home")
            #expect(tab.preferences.windowViews.map(\.name) == ["Play", "Work", "Home"])
            pane.rename("work", to: " Office ")
            #expect(tab.preferences.windowViews.map(\.name) == ["Play", "Office", "Home"])
            pane.tableView.selectRowIndexes([1], byExtendingSelection: false)
            try SheetInput.click("windowViews.duplicate", in: pane)
            #expect(tab.preferences.windowViews.map(\.name) == ["Play", "Office", "Office copy", "Home"])
            pane.tableView.selectRowIndexes([0], byExtendingSelection: false)
            try SheetInput.click("windowViews.edit", in: pane)
            #expect(try SheetInput.windowSheet(tab).draft.editingID == "play")
            try SheetInput.windowSheet(tab).onCancel()
            pane.tableView.selectRowIndexes([3], byExtendingSelection: false)
            try SheetInput.click("windowViews.remove", in: pane)
            #expect(tab.preferences.windowViews.map(\.name) == ["Play", "Office", "Office copy"])
        }

        // Maximized holds in place of a window too; a window view with a size of its own opened in place of a zoomed
        // window isn't zoomed; a size kept on a larger screen is held to the room this one gives.
        @Test func maximizedInPlaceAndASizeHeldToTheScreen() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            tab.updatePreferences {
                $0.windowViews = [
                    WindowView(id: "m", name: "Max", tabs: [nil], sizing: .maximized),
                    WindowView(id: "big", name: "Big", tabs: [nil], size: .init(width: 9000, height: 9000)),
                ]
            }
            harness.windows.openWindowView(id: "m", inPlaceOf: tab)
            #expect(await waitUntil { harness.windows.count == 1 && harness.windows.newestGroup?.tabs.first !== tab })
            let maximized = try #require(harness.windows.newestGroup)
            #expect(maximized.isMaximized)
            let front = try #require(maximized.selected)
            harness.windows.openWindowView(id: "big", inPlaceOf: front)
            #expect(await waitUntil { harness.windows.count == 1 && harness.windows.newestGroup !== maximized })
            let sized = try #require(harness.windows.newestGroup)
            #expect(!sized.isMaximized)
            let room = try #require(WindowView.room(on: sized.selected?.window))
            let frame = try #require(sized.selected?.window?.frame)
            #expect(Int(frame.width) <= room.width && Int(frame.height) <= room.height)
        }
    }
}
