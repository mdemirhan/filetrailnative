// Fuzzy or Contains for typing in the folder tree is the tab's: saved with it, and chosen last in any tree for a new one
import AppKit
import FTFileSystem
import FTFoundation
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct TreeFilterModeTests {
        @Test func theTreesModeIsSavedWithTheTabAndNewTabsStartWithTheOneChosenLast() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let sidebar = tab.sidebarController
            #expect(sidebar.model.filterMode == .fuzzy)
            #expect(tab.preferences.treeFilterMatch == .fuzzy)

            // Chosen in the bar while a text filters the tree.
            sidebar.model.typeInFilter("a")
            sidebar.filterBar.chooseMode(.contains)
            #expect(sidebar.model.filterMode == .contains)
            #expect(await waitUntil { tab.preferences.treeFilterMatch == .contains })
            #expect(tab.openTab.treeFilterMode == .contains)
            #expect(tab.snapshot.treeFilterMode == .contains)
            sidebar.model.endFilter()

            // As the next launch or a workspace opens it, and as Reopen Closed Tab or Duplicate Tab does.
            let home = FileManager.default.homeDirectoryForCurrentUser.path
            let relaunched = MainWindowController(tab: StartupTabs.startupTab(tab.openTab, homePath: home), frame: nil)
            let copy = MainWindowController(snapshot: tab.snapshot, frame: nil)
            for restored in [relaunched, copy] {
                #expect(restored.sidebarController.model.filterMode == .contains)
            }
            // A tab saved in Fuzzy comes back in Fuzzy, whatever was chosen last.
            var saved = tab.openTab
            saved.treeFilterMode = .fuzzy
            let fuzzy = MainWindowController(tab: StartupTabs.startupTab(saved, homePath: home), frame: nil)
            #expect(fuzzy.sidebarController.model.filterMode == .fuzzy)

            // A new tab and a new window from it carry no mode, and start with the one chosen last.
            #expect(tab.startupTab.treeFilterMode == nil)
            #expect(tab.activePaneTab.treeFilterMode == nil)
            #expect(ExplorerTabs.newTab(from: tab.snapshot).treeFilterMode == nil)
            let fresh = MainWindowController(tab: tab.startupTab, frame: nil)
            #expect(fresh.sidebarController.model.filterMode == fresh.preferences.treeFilterMatch)
            await harness.close()
        }

        /// Another tab of the window coming in front ends the filter typed in this one's tree, as the keyboard has left
        /// it; the tab coming back shows its tree whole.
        @Test func anotherTabInFrontEndsTheFilter() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let group = try #require(tab.group)
            tab.sidebarController.model.typeInFilter("a")
            #expect(tab.sidebarController.model.isFiltering)
            group.openTab(path: harness.folder.path, from: tab)
            let other = try #require(group.tabs.last)
            #expect(other !== tab)
            other.windowDidBecomeKey(Notification(name: NSWindow.didBecomeKeyNotification))
            #expect(!tab.sidebarController.model.isFiltering)
            #expect(!other.sidebarController.model.isFiltering)
            await harness.close()
        }

        /// The saved tab writes the mode in the app's state file and reads it back.
        @Test func theModeGoesThroughTheStateFile() throws {
            var tab = OpenTabPreference(
                path: "/Users/demo/src", treeRootPath: "/Users/demo", favoritePath: nil, viewMode: .details,
                searchViewMode: .details, sortBy: .name, sortDirection: .asc, includeHidden: false, foldersFirst: true,
                favoritesExpanded: true, locationsExpanded: true, treeFilterMode: .contains)
            var preferences = AppPreferences.defaults()
            preferences.openTabs = [tab]
            preferences.treeFilterMatch = .contains
            let node = try JSONNode.of(preferences)
            let read = PreferencesSanitizer.sanitize(node, defaults: .defaults())
            #expect(read.openTabs.first?.treeFilterMode == .contains)
            #expect(read.treeFilterMatch == .contains)
            tab.treeFilterMode = nil
            preferences.openTabs = [tab]
            let none = PreferencesSanitizer.sanitize(try JSONNode.of(preferences), defaults: .defaults())
            #expect(none.openTabs.first?.treeFilterMode == nil)
        }
    }
}
