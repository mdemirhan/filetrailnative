// Change Icon… on a favorite: the picker of the system's symbols, its filter and keys, and the icon it saves
import AppKit
import FTFoundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct FavoriteIconPopoverTests {
        /// The harness's folder, made a favorite.
        func favorite(_ harness: ExplorerHarness) async throws -> (MainWindowController, String) {
            let tab = try await harness.open()
            let path = tab.folderPath
            tab.sidebarController.toggleFavorite(path)
            #expect(tab.preferences.favorites.contains { $0.path == path })
            return (tab, path)
        }

        /// Change Icon… from the favorite's right-click menu.
        func changeIcon(_ tab: MainWindowController, _ path: String) throws -> FavoriteIconPopover {
            var made: FavoriteIconPopover?
            tab.sidebarController.shownIconPopover = { made = $0 }
            let subject = ContextMenuSubject(surface: .favorite, paths: [path], targetPath: path, entries: [])
            tab.contextMenus.contextMenu(perform: .changeIcon, subject: subject)
            return try #require(made)
        }

        /// A key pressed in the filter, as its field editor sends it.
        func press(_ selector: Selector, in popover: FavoriteIconPopover) {
            _ = popover.view.control(popover.view.filter, textView: NSTextView(), doCommandBy: selector)
        }

        func type(_ text: String, in popover: FavoriteIconPopover) {
            popover.view.filter.stringValue = text
            popover.filterChanged()
        }

        func icon(_ tab: MainWindowController, _ path: String) -> FavoriteIconID? {
            tab.preferences.favorites.first { $0.path == path }?.icon
        }

        // The picker opens on the favorite's own icon, marked and highlighted, among every symbol; a word typed narrows
        // them, the first highlighted, and Return gives the favorite that one, in the preferences and the tree.
        @Test func aSymbolFoundByAWordIsTheFavoritesIcon() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, path) = try await favorite(harness)
            let popover = try changeIcon(tab, path)
            let name = (path as NSString).lastPathComponent
            #expect(popover.view.title.stringValue == "Icon for \u{201C}\(name)\u{201D}")
            #expect(popover.current == .folder)
            let grid = popover.view.grid
            #expect(grid.cells.count == FavoriteSymbols.all.count)
            #expect(grid.cells.filter(\.isCurrent).map(\.symbol.icon) == [.folder])
            #expect(grid.highlighted == FavoriteSymbols.all.firstIndex { $0.icon == .folder })
            #expect(popover.view.name.stringValue == "Folder")
            #expect(!popover.closed)
            type("docu", in: popover)
            #expect(popover.symbols.first?.icon.symbolName == "doc")
            #expect(grid.highlighted == 0 && popover.view.name.stringValue == "Documents")
            type("dog", in: popover)
            #expect(popover.symbols.map(\.icon.symbolName) == ["dog"])
            press(#selector(NSResponder.insertNewline(_:)), in: popover)
            #expect(icon(tab, path) == FavoriteIconID("dog"))
            #expect(tab.sidebarController.model.favorites.first { $0.path == path }?.icon == FavoriteIconID("dog"))
            #expect(popover.closed)
            await harness.close()
        }

        // The arrows move the highlight across the grid and down its rows, staying at its edges; ↓ over the gap a
        // short last row leaves goes to the last symbol. With nothing found Return does nothing. Esc clears the filter,
        // the favorite's icon highlighted again, then closes the picker.
        @Test func theArrowsMoveTheHighlightAndEscClearsTheFilterThenCloses() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, path) = try await favorite(harness)
            let popover = try changeIcon(tab, path)
            let grid = popover.view.grid
            let start = try #require(grid.highlighted)
            press(#selector(NSResponder.moveRight(_:)), in: popover)
            #expect(grid.highlighted == start + 1)
            press(#selector(NSResponder.moveDown(_:)), in: popover)
            #expect(grid.highlighted == start + 1 + FavoriteIconGridView.columns)
            press(#selector(NSResponder.moveUp(_:)), in: popover)
            press(#selector(NSResponder.moveUp(_:)), in: popover)
            #expect(grid.highlighted == start + 1)
            press(#selector(NSResponder.moveLeft(_:)), in: popover)
            press(#selector(NSResponder.moveLeft(_:)), in: popover)
            #expect(grid.highlighted == 0)
            #expect(popover.view.name.stringValue == FavoriteSymbols.all[0].title)
            // Nine found: a row of eight and one of one.
            type("bo", in: popover)
            let found = popover.symbols.count
            #expect(found > FavoriteIconGridView.columns && found < 2 * FavoriteIconGridView.columns)
            press(#selector(NSResponder.moveRight(_:)), in: popover)
            press(#selector(NSResponder.moveRight(_:)), in: popover)
            press(#selector(NSResponder.moveRight(_:)), in: popover)
            press(#selector(NSResponder.moveRight(_:)), in: popover)
            press(#selector(NSResponder.moveDown(_:)), in: popover)
            #expect(grid.highlighted == found - 1)
            press(#selector(NSResponder.moveDown(_:)), in: popover)
            #expect(grid.highlighted == found - 1)
            type("zzz", in: popover)
            #expect(popover.symbols.isEmpty && grid.highlighted == nil)
            #expect(popover.view.name.stringValue == "No Matching Symbols")
            press(#selector(NSResponder.insertNewline(_:)), in: popover)
            #expect(icon(tab, path) == .folder)
            press(#selector(NSResponder.cancelOperation(_:)), in: popover)
            #expect(popover.view.filter.stringValue.isEmpty && popover.symbols == FavoriteSymbols.all)
            #expect(!popover.closed)
            #expect(grid.highlighted == start)
            press(#selector(NSResponder.cancelOperation(_:)), in: popover)
            #expect(popover.closed)
            #expect(icon(tab, path) == .folder)
            await harness.close()
        }

        // A symbol clicked is the favorite's icon; the favorite's own icon chosen again changes nothing.
        @Test func aSymbolClickedIsTheIconAndItsOwnChangesNothing() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, path) = try await favorite(harness)
            var popover = try changeIcon(tab, path)
            let leaf = try #require(popover.view.grid.cells.first { $0.symbol.icon.symbolName == "leaf" })
            #expect(leaf.accessibilityLabel() == "Leaf" && leaf.toolTip == "Leaf")
            #expect(leaf.accessibilityPerformPress())
            #expect(icon(tab, path) == FavoriteIconID("leaf") && popover.closed)
            let favorites = tab.preferences.favorites
            popover = try changeIcon(tab, path)
            #expect(popover.current == FavoriteIconID("leaf"))
            let own = try #require(popover.view.grid.cells.first { $0.isCurrent })
            #expect(own.accessibilityValue() as? String == "Current")
            #expect(own.accessibilityPerformPress())
            #expect(tab.preferences.favorites == favorites)
            // A folder that is no favorite has no picker.
            var made: FavoriteIconPopover?
            tab.sidebarController.shownIconPopover = { made = $0 }
            tab.sidebarController.changeIcon(ofFavorite: "/no/such/favorite")
            #expect(made == nil)
            await harness.close()
        }
    }
}
