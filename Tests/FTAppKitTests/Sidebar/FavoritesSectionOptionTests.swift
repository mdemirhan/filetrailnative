// Favorites in Their Own Section, among the folder tree's options: where Favorites and Locations show
import AppKit
import FTFoundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct FavoritesSectionOptionTests {
        // View ▸ Folder Tree ▸ Favorites in Their Own Section, or its switch in the options panel, gives Favorites and
        // Locations a list of their own above the tree, and the menu's check and the switch follow; again, they are
        // at the tree's top.
        @Test func theOptionPutsFavoritesInTheirOwnSectionAndBack() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let sidebar = tab.sidebarController
            let toggle = try #require(sidebar.optionsPanel.toggle(for: .favoritesApart))
            #expect(sidebar.model.placement == .integrated && toggle.state == .off)
            tab.perform(.toggleTreeFavoritesApart)
            #expect(tab.preferences.favoritesPlacement == .separate)
            #expect(sidebar.model.placement == .separate && toggle.state == .on)
            #expect(FolderTreeOption.favoritesApart.isOn(in: tab.preferences))
            sidebar.optionsPanel.onToggle?(.favoritesApart)
            #expect(tab.preferences.favoritesPlacement == .integrated)
            #expect(sidebar.model.placement == .integrated && toggle.state == .off)
            // The other options are as they were.
            #expect(tab.preferences.folderTree == .defaults && !tab.preferences.singleClickExpandTreeItems)
            await harness.close()
        }
    }
}
