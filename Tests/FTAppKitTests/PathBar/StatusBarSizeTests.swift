// What the status bar says of a folder's size the moment it is selected
import AppKit
import FTFoundation
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct StatusBarSizeTests {
        // Measuring a folder stores the sizes of the folders in it: one of them selected says its size in the same
        // change as the selection, never Calculate size for a moment while the window fetches it (the owner,
        // 2026-12-03: the text was reset and set back on each click).
        @Test func aSubfolderOfAMeasuredFolderShowsItsSizeAtOnce() async throws {
            let harness = try ExplorerHarness.windowless()
            let topURL = harness.folder.appending("Top")
            let innerURL = topURL.appendingPathComponent("Inner")
            try FileManager.default.createDirectory(at: innerURL, withIntermediateDirectories: true)
            try Data(count: 4000).write(to: innerURL.appendingPathComponent("a.bin"))
            let top = topURL.path
            let inner = innerURL.path
            let tab = try await harness.open()
            tab.content.folderSizes.calculate(top)
            #expect(await waitUntil { tab.content.folderSizes.readySize(top) != nil })
            await tab.navigate(to: top)
            #expect(await waitUntil { tab.content.entries.contains { $0.name == "Inner" } })
            let bar = tab.content.contentShell.pathBarRow
            var seen: [StatusSizeSlot?] = []
            tab.content.select(paths: [inner])
            seen.append(bar.statusLine.size)
            #expect(await waitUntil { bar.statusLine.size != nil })
            seen.append(bar.statusLine.size)
            guard case .size(let bytes, _)? = seen.first else {
                Issue.record("the first status said \(String(describing: seen.first))")
                await harness.close()
                return
            }
            #expect(bytes == 4000)
            await harness.close()
        }
    }
}
