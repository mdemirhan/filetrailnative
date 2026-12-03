// Where the status bar says the room left on the disk
import AppKit
import FTFoundation
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct StatusBarAvailableSpaceTests {
        private func available(_ tab: MainWindowController) -> String? {
            tab.content.contentShell.pathBarRow.statusLine.available
        }

        // Off at first: a folder says no room left on its disk, a disk's top folder does. With Show available space
        // in every folder, every folder says it, a selection or not; turned off again, it goes.
        @Test func theRoomLeftShowsAtADisksTopFolderOrEverywhereWhenAsked() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            #expect(!tab.preferences.showAvailableSpace)
            #expect(available(tab) == nil)
            tab.updatePreferences { $0.showAvailableSpace = true }
            #expect(await waitUntil { available(tab)?.hasSuffix(" available") == true })
            let note = try #require(tab.content.entries.first { $0.name == "note.txt" })
            tab.content.select(paths: [note.path])
            #expect(await waitUntil { tab.content.selection.paths.count == 1 })
            #expect(available(tab)?.hasSuffix(" available") == true)
            tab.updatePreferences { $0.showAvailableSpace = false }
            #expect(await waitUntil { available(tab) == nil })
            await tab.navigate(to: "/")
            #expect(await waitUntil { available(tab)?.hasSuffix(" available") == true })
            // What the automation reads of the bar says it too, once laid out.
            let bar = tab.content.contentShell.pathBarRow
            bar.setFrameSize(NSSize(width: 900, height: 28))
            bar.layoutSubtreeIfNeeded()
            #expect(bar.shownStatusText.hasSuffix(" available"))
            await harness.close()
        }

        // A disk that is the one item selected says its own room left, the setting off; another item, none.
        @Test func aDiskSelectedSaysItsRoomLeft() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            await tab.navigate(to: "/Volumes")
            #expect(await waitUntil { !tab.content.entries.isEmpty })
            let disk = try #require(tab.content.entries.first { VolumePaths.isVolumeRootPath($0.path) })
            #expect(available(tab) == nil)
            tab.content.select(paths: [disk.path])
            #expect(await waitUntil { available(tab)?.hasSuffix(" available") == true })
            tab.content.select(paths: [])
            #expect(await waitUntil { available(tab) == nil })
            await harness.close()
        }
    }
}
