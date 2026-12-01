import AppKit
import FTFoundation
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    /// The folder tree, and the bar under it that names where it starts, follow the active pane: each pane has the
    /// tree start where it had it, and each tab keeps its own.
    @MainActor
    @Suite struct PaneTreeTopTests {
        private func real(_ harness: ExplorerHarness, _ name: String) -> String {
            let path = name.isEmpty ? harness.folder.path : harness.folder.path + "/" + name
            guard let resolved = realpath(path, nil) else { return path }
            defer { free(resolved) }
            return String(cString: resolved)
        }

        private func arrived(_ pane: BrowserPane) async {
            #expect(await waitUntil { pane.loaded && pane.hasShownFolder && !pane.isNavigating })
            await settle()
        }

        private func top(_ tab: MainWindowController, is path: String, named name: String) async {
            let sidebar = tab.sidebarController
            #expect(await waitUntil { sidebar.treeRootPath == path })
            #expect(sidebar.optionsBar.rootButton.title == name)
        }

        /// The tree takes the other pane's folder from the window, not from the panes' folders and the one on screen:
        /// a folder opened in the active pane reaches the panes' folders a moment before the tree hears of it, and it
        /// isn't the other pane's for that moment.
        @Test func theOtherPanesFolderIsTheWindowsNotWorkedOut() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            let right = tab.openSecondPane(at: real(harness, "Alpha"))
            await arrived(right)
            let sidebar = tab.sidebarController
            #expect(await waitUntil { sidebar.model.otherPanePath == real(harness, "Alpha") })
            // The left pane's new folder, before the tree has heard of it.
            sidebar.paneFolders = [real(harness, "Beta"), real(harness, "Alpha")]
            #expect(sidebar.model.otherPanePath == real(harness, "Alpha"))
        }

        /// A folder renamed while its tab is behind another: what that tab's tree knows of how the folder was used,
        /// and the top a pane kept, go with it.
        @Test func aRenameReachesATabBehindAnother() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            let root = tab.sidebarController.treeRootPath
            await tab.activePane.navigate(to: real(harness, "Alpha"), cause: .command)
            await arrived(tab.activePane)
            await tab.activePane.navigate(to: root, cause: .command)
            await arrived(tab.activePane)
            #expect(tab.sidebarController.model.tidy.lastInside(root) == real(harness, "Alpha"))
            tab.activePane.treeRootPath = real(harness, "Alpha")
            let group = try #require(tab.group)
            let count = group.tabs.count
            group.openNewTab(from: tab)
            #expect(await waitUntil { group.tabs.count == count + 1 })
            #expect(group.selected !== tab)
            let moves = [PathMove(from: real(harness, "Alpha"), to: real(harness, "Alpha2"))]
            group.followMovedItems(moves)
            #expect(tab.sidebarController.model.tidy.lastInside(root) == real(harness, "Alpha2"))
            #expect(tab.activePane.treeRootPath == real(harness, "Alpha2"))
        }

        @Test func eachPaneHasTheTreeStartWhereItHadIt() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            let left = tab.activePane
            let start = tab.sidebarController.treeRootPath
            let right = tab.openSecondPane(at: real(harness, "Alpha"))
            await arrived(right)
            tab.focusPane(right)
            // The right pane roots the tree at Alpha.
            tab.sidebarController.rootTree(at: real(harness, "Alpha"))
            await arrived(right)
            await top(tab, is: real(harness, "Alpha"), named: "Alpha")
            // Back on the left pane, the tree starts where it did for it.
            tab.focusPane(left)
            await top(tab, is: start, named: (start as NSString).lastPathComponent)
            tab.focusPane(right)
            await top(tab, is: real(harness, "Alpha"), named: "Alpha")
        }
    }
}
