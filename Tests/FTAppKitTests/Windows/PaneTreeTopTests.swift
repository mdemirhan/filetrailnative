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
