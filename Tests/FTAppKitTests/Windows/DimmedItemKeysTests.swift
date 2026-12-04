// The keys of menu items that are dimmed, and when File ▸ Compress, Extract and Extract To are on
import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor @Suite struct DimmedItemKeysTests {
        private func key(_ code: UInt16, _ characters: String, _ flags: NSEvent.ModifierFlags = []) throws -> NSEvent {
            try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                    characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code))
        }

        private func f5() throws -> NSEvent { try key(96, "\u{F708}", .function) }
        private func f6() throws -> NSEvent { try key(97, "\u{F709}", .function) }

        private func names(_ harness: ExplorerHarness) throws -> [String] {
            try FileManager.default.contentsOfDirectory(atPath: harness.folder.path).sorted()
        }

        // F5 and F6 with both panes on one folder: their items are dimmed, the window keeps the keys from the menu,
        // and nothing is copied or moved.
        @Test func copyAndMoveToTheOtherPaneDoNothingWithBothPanesOnOneFolder() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let operations = AppWriteOperations(
                userData: harness.folder.url, directoryService: harness.services.directoryService,
                windows: harness.windows, trash: .standIn, emptyTrash: { (true, nil) }, log: { _ in })
            let left = tab.activePane
            let right = tab.openSecondPane(at: harness.folder.path)
            #expect(await waitUntil { right.loaded && right.hasShownFolder && !right.isNavigating })
            tab.activate(left)
            let note = try #require(tab.content.entries.first { $0.name == "note.txt" }?.path)
            tab.content.select(paths: [note])
            let before = try names(harness)
            #expect(!tab.canPerform(.copyToOtherPane) && !tab.canPerform(.moveToOtherPane))

            #expect(tab.keyOfDimmedItem(try f5()))
            #expect(tab.keyOfDimmedItem(try f6()))
            await settle()
            for _ in 0..<20 { await Task.yield() }
            #expect(try names(harness) == before)
            #expect(tab.writeActions?.session.card == nil)
            withExtendedLifetime(operations) {}
            await harness.close()
        }

        // In the Viewer view Show Filters shows and hides the folder's bar, as in any view (the owner, 2026-12-04). A
        // viewer beside the other pane's list has no folder of its own on screen: there Show Filters, dimmed, takes its
        // key and beeps, rather than show or hide the bar of the folder it covers.
        @Test func showFiltersWorksInTheViewerAndWaitsBesideTheList() async throws {
            let harness = try ExplorerHarness.windowless()
            let folder = try harness.makeFolder(named: "Shots", files: 0)
            let picture = folder.appendingPathComponent("shot.jpg")
            try TestPictures.writeJPEG(width: 64, height: 48, color: .blue, to: picture)
            let tab = try await harness.open(folder.path)
            let pane = tab.activePane
            #expect(await waitUntil { tab.content.entries.count == 1 })
            tab.content.select(paths: [picture.path])
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.showsPicture })
            #expect(tab.canPerform(.toggleFilterBar))
            let shown = tab.content.paneFilters.isShown
            tab.perform(.toggleFilterBar)
            #expect(tab.content.paneFilters.isShown != shown)
            tab.perform(.toggleFilterBar)
            #expect(tab.content.paneFilters.isShown == shown)
            #expect(await tab.closeViewer(in: pane))

            tab.perform(.openSelectionInOtherPane)
            let beside = try #require(tab.otherPane)
            #expect(await waitUntil { beside.viewer?.showsPicture == true })
            tab.activate(beside)
            #expect(!tab.canPerform(.toggleFilterBar))
            let besideShown = beside.content.paneFilters.isShown
            #expect(tab.keyOfDimmedItem(try key(3, "f", [.command, .shift])))
            #expect(beside.content.paneFilters.isShown == besideShown)
            await harness.close()
        }

        // An item that is on keeps its own key: the window leaves it to the menu.
        @Test func theKeyOfAnItemThatIsOnIsLeftToTheMenu() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let right = tab.openSecondPane(at: harness.folder.appending("Alpha").path)
            #expect(await waitUntil { right.loaded && right.hasShownFolder && !right.isNavigating })
            tab.activate(tab.panes[0])
            let note = try #require(tab.content.entries.first { $0.name == "note.txt" }?.path)
            tab.content.select(paths: [note])
            #expect(tab.canPerform(.copyToOtherPane))
            #expect(!tab.keyOfDimmedItem(try f5()))
            // With nothing selected the item is dimmed again, and the key is the window's.
            tab.content.applySelection(.empty)
            #expect(!tab.canPerform(.copyToOtherPane))
            #expect(tab.keyOfDimmedItem(try f5()))
            await harness.close()
        }

        // Return in the list of the pane that is not the active one (a right-click there gives it the keyboard): it
        // becomes the active pane, and what is selected in it is renamed, not the other pane's selection.
        @Test func returnActsInTheListThatSentIt() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            tab.updatePreferences { $0.returnKeyAction = .rename }
            let left = tab.activePane
            let right = tab.openSecondPane(at: harness.folder.path)
            #expect(await waitUntil { right.loaded && right.hasShownFolder && !right.isNavigating })
            let note = try #require(right.content.entries.first { $0.name == "note.txt" }?.path)
            let alpha = try #require(left.content.entries.first { $0.name == "Alpha" }?.path)
            left.content.select(paths: [alpha])
            right.content.select(paths: [note])
            tab.activate(left)

            right.content.pressedReturn()
            #expect(tab.activePane === right)
            #expect(right.content.inlineRename?.path == note)
            #expect(left.content.inlineRename == nil)
            right.content.renameCancelled()
            await harness.close()
        }

        // Compress is on for a selection outside the Trash; Extract and Extract To for archives alone.
        @Test func compressAndExtractAreOnForWhatTheyCanActOn() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let archive = harness.folder.path + "/packed.zip"
            try "x".write(toFile: archive, atomically: true, encoding: .utf8)
            tab.services.directoryService.cache.clear()
            harness.windows.folderChanged(
                windowID: tab.windowID, FolderChange(path: tab.folderPath, changedPaths: [archive]))
            #expect(await waitUntil { tab.content.listedEntry(at: archive) != nil })
            let note = try #require(tab.content.entries.first { $0.name == "note.txt" }?.path)
            let commands: [AppCommand] = [.compressSelection, .extractSelection, .extractSelectionTo]
            func on() -> [Bool] { commands.map(tab.canPerform) }

            tab.content.applySelection(.empty)
            #expect(on() == [false, false, false])
            tab.content.select(paths: [note])
            #expect(on() == [true, false, false])
            tab.content.select(paths: [archive])
            #expect(on() == [true, true, true])
            // An archive among other items: nothing to extract them all from.
            tab.content.select(paths: [note, archive])
            #expect(on() == [true, false, false])
            await harness.close()
        }
    }
}
