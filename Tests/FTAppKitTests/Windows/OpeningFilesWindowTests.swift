// Checks what a double-click and Return do as Settings → Files → Opening Files says, in the file views and in
// Previews, for a picture, a folder, an app and an installer; ⌥-double-click; and the viewer stepping through a
// selection of several items, the list's selection kept. Double-clicks are made by calling the code a click runs,
// never by posting events.
import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct OpeningFilesWindowTests {
        /// The item called `name` in the harness's folder, as the tab names the folder.
        private func real(_ harness: ExplorerHarness, _ name: String) -> String {
            guard let resolved = realpath(harness.folder.path, nil) else { return harness.folder.path + "/" + name }
            defer { free(resolved) }
            return String(cString: resolved) + "/" + name
        }

        /// A tab on the harness's folder (Alpha, Beta, Gamma, note.txt) with two pictures, an app, an installer and a
        /// text file, read; what it hands macOS to open is recorded.
        private func opened(_ harness: ExplorerHarness) async throws -> (MainWindowController, Box) {
            let folder = harness.folder
            for name in ["a.jpg", "d.jpg"] {
                try TestPictures.writeJPEG(width: 40, height: 30, color: .blue, to: folder.appending(name))
            }
            try "text\n".write(to: folder.appending("b.txt"), atomically: true, encoding: .utf8)
            try Data([0, 1, 2, 3]).write(to: folder.appending("c.pkg"))
            try FileManager.default.createDirectory(
                at: folder.appending("Tool.app/Contents"), withIntermediateDirectories: true)
            let tab = try await harness.open()
            tab.perform(.refreshOrApplySearchSort)
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: real(harness, "Tool.app")) != nil })
            let box = Box()
            tab.openFile = { box.opened.append($0.path) }
            return (tab, box)
        }

        private final class Box {
            var opened: [String] = []
        }

        private func entry(_ name: String, _ harness: ExplorerHarness, _ tab: MainWindowController) throws
            -> DirectoryEntry
        {
            try #require(tab.activePane.content.listedEntry(at: real(harness, name)))
        }

        /// A double-click on `name` alone, as the list runs one, ⌥ held or not.
        private func doubleClick(
            _ name: String, _ harness: ExplorerHarness, _ tab: MainWindowController, option: Bool = false
        ) throws {
            let item = try entry(name, harness, tab)
            tab.activePane.content.select(paths: [item.path])
            tab.activePane.content.doubleClicked(item, newTab: false, option: option)
        }

        /// The viewer shows nothing any more, and the pane is back on the harness's folder.
        private func reset(_ harness: ExplorerHarness, _ tab: MainWindowController) async {
            if tab.activePane.viewer != nil { _ = await tab.closeViewer(in: tab.activePane) }
            if tab.activePane.folderPath != real(harness, "").dropLast() {
                await tab.navigate(to: String(real(harness, "").dropLast()))
            }
        }

        // In Icons a double-click opens a picture in its app; in Previews it shows it in the viewer. A folder goes in,
        // an app and an installer open, in both.
        @Test func aDoubleClickDoesWhatEachViewSays() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, box) = try await opened(harness)
            for mode in [AppCommand.viewAsIcons, .viewAsPreviewGrid] {
                tab.perform(mode)
                let previews = mode == .viewAsPreviewGrid
                #expect(tab.openingViews == (previews ? .previews : .files))
                box.opened = []
                try doubleClick("a.jpg", harness, tab)
                if previews {
                    #expect(await waitUntil { tab.activePane.viewer?.path == real(harness, "a.jpg") })
                    #expect(box.opened.isEmpty)
                    await reset(harness, tab)
                } else {
                    #expect(box.opened == [real(harness, "a.jpg")])
                    #expect(tab.activePane.viewer == nil)
                }
                for name in ["Tool.app", "c.pkg"] {
                    try doubleClick(name, harness, tab)
                    #expect(await waitUntil { box.opened.last == real(harness, name) }, "\(name) in \(mode)")
                    #expect(tab.activePane.viewer == nil)
                }
                try doubleClick("Alpha", harness, tab)
                #expect(await waitUntil { tab.activePane.folderPath == real(harness, "Alpha") })
                #expect(tab.activePane.viewer == nil)
                await reset(harness, tab)
            }
        }

        // Set to Show in Viewer everywhere, Return shows a picture and a text file in the viewer, opens an app and
        // an installer, and goes into a folder.
        @Test func returnShowsInTheViewerWhatItShowsAndOpensTheRest() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, box) = try await opened(harness)
            tab.updatePreferences {
                $0.returnKeyAction = .viewer
                $0.previewsReturnKeyAction = .viewer
            }
            for name in ["a.jpg", "b.txt"] {
                tab.activePane.content.select(paths: [real(harness, name)])
                tab.pressedReturn()
                #expect(await waitUntil { tab.activePane.viewer?.path == real(harness, name) }, "\(name)")
                await reset(harness, tab)
            }
            for name in ["Tool.app", "c.pkg"] {
                tab.activePane.content.select(paths: [real(harness, name)])
                tab.pressedReturn()
                #expect(await waitUntil { box.opened.last == real(harness, name) }, "\(name)")
                #expect(tab.activePane.viewer == nil)
            }
            tab.activePane.content.select(paths: [real(harness, "Beta")])
            tab.pressedReturn()
            #expect(await waitUntil { tab.activePane.folderPath == real(harness, "Beta") })
        }

        // ⌥-double-click makes the other choice once: in Icons a picture shows in the viewer, in Previews it opens in
        // its app. What always opens opens.
        @Test func optionDoubleClickMakesTheOtherChoice() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, box) = try await opened(harness)
            tab.perform(.viewAsIcons)
            try doubleClick("a.jpg", harness, tab, option: true)
            #expect(await waitUntil { tab.activePane.viewer?.path == real(harness, "a.jpg") })
            #expect(box.opened.isEmpty)
            await reset(harness, tab)
            try doubleClick("Tool.app", harness, tab, option: true)
            #expect(await waitUntil { box.opened == [real(harness, "Tool.app")] })
            tab.perform(.viewAsPreviewGrid)
            try doubleClick("a.jpg", harness, tab, option: true)
            #expect(await waitUntil { box.opened.last == real(harness, "a.jpg") })
            #expect(tab.activePane.viewer == nil)
        }

        // A double-click on one of several selected items: the first click narrowed the selection to it, and the
        // second gives it back. Set to open, they all open; in Previews the pane shows them in the Viewer view, the
        // one double-clicked leading.
        @Test func aDoubleClickOnOneOfSeveralActsOnThemAll() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, box) = try await opened(harness)
            let content = tab.activePane.content
            let names = ["a.jpg", "b.txt", "d.jpg"]
            let paths = names.map { real(harness, $0) }
            tab.perform(.viewAsIcons)
            content.select(paths: paths)
            let b = try entry("b.txt", harness, tab)
            content.clickBegan()
            content.narrowSelection(to: b)
            #expect(content.selection.paths == [b.path])
            content.doubleClicked(b, newTab: false, option: false)
            #expect(content.selection.paths == paths && content.selection.leadPath == b.path)
            #expect(await waitUntil { Set(box.opened) == Set(paths) })

            tab.perform(.viewAsPreviewGrid)
            content.select(paths: paths)
            content.clickBegan()
            content.narrowSelection(to: b)
            content.doubleClicked(b, newTab: false, option: false)
            let viewer = try #require(await waitUntil { tab.activePane.viewer != nil } ? tab.activePane.viewer : nil)
            #expect(tab.shownViewMode == .viewer)
            #expect(viewer.path == b.path && viewer.positionIsOfSelection)
            #expect(content.selection.paths == paths && content.selection.leadPath == b.path)
            // A click of its own in between forgets the selection narrowed: a double-click then acts on one.
            await reset(harness, tab)
            tab.perform(.viewAsIcons)
            box.opened = []
            content.select(paths: paths)
            content.narrowSelection(to: b)
            content.clickBegan()
            content.doubleClicked(b, newTab: false, option: false)
            #expect(await waitUntil { box.opened == [b.path] })
        }

        // Space (Open in Viewer) on several items: the Viewer view opens on the first selected file, steps through the
        // selected files only (the folder among them passed over, the installer a card), says "of 4 selected", keeps
        // the selection while it steps, the file shown leading, and leaves it so when the view goes.
        @Test func theViewerStepsThroughTheSelection() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, _) = try await opened(harness)
            let pane = tab.activePane
            let names = ["Alpha", "a.jpg", "b.txt", "c.pkg", "d.jpg"]
            let selected = names.map { real(harness, $0) }
            pane.content.select(paths: selected)
            // The folder leading, as when it was clicked last: the first selected file shows.
            pane.content.selectionChanged(
                ContentSelection(paths: selected, anchorPath: selected[0], leadPath: selected[0]))
            let before = pane.content.selection
            #expect(tab.commandAvailability()(.viewFile))
            #expect(tab.viewFile())
            let viewer = try #require(pane.viewer)
            #expect(tab.shownViewMode == .viewer)
            #expect(viewer.path == real(harness, "a.jpg"))
            let files = ["a.jpg", "b.txt", "c.pkg", "d.jpg"].map { real(harness, $0) }
            #expect(tab.viewerStrip(of: pane).files(among: pane.content.selection.paths, in: pane.content) == files)
            for (index, path) in files.enumerated() {
                #expect(await waitUntil { viewer.path == path && viewer.file != nil })
                #expect(viewer.position.map { $0.index == index && $0.count == 4 } == true)
                #expect(viewer.positionIsOfSelection)
                #expect(pane.content.selection.paths == before.paths, "the selection stays while stepping")
                #expect(pane.content.selection.leadPath == path, "the file shown leads it")
                if index < files.count - 1 { #expect(tab.stepFile(by: 1, beeps: false)) }
            }
            #expect(viewer.shownCard == nil)
            #expect(!tab.stepFile(by: 1, beeps: false), "the steps stop at the last selected file")
            #expect(tab.stepFile(by: -1, beeps: false))
            #expect(await waitUntil { viewer.shownCard == .installer })
            // Cut and Copy act on the selection, as in any view.
            #expect(tab.clipboardSourcePaths == selected)
            // The strip is the list: every item, the folder among them.
            #expect(viewer.filmstripItems?.count == pane.content.entries.count)
            #expect(await tab.closeViewer(in: pane))
            #expect(tab.shownViewMode != .viewer && pane.viewer == nil)
            #expect(pane.content.selection.paths == before.paths)
            #expect(pane.content.selection.leadPath == real(harness, "c.pkg"))
        }

        // With only folders selected there is nothing to show: Open in Viewer can't run, and nothing opens.
        @Test func onlyFoldersSelectedShowNothing() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let (tab, _) = try await opened(harness)
            tab.activePane.content.select(paths: ["Alpha", "Beta"].map { real(harness, $0) })
            #expect(!tab.commandAvailability()(.viewFile))
            #expect(!tab.viewFile())
            #expect(tab.activePane.viewer == nil)
        }

        // In the Viewer view on several items, a tag key tags them all, as in any view, and stays on the file shown;
        // on one file it goes on to the next with Show Next File After a Tag Key on.
        @Test func aTagKeyInTheViewerTagsTheSelection() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _) = try await opened(harness)
            try harness.keepWriteOperations()
            let pane = tab.activePane
            let (a, b, d) = (real(harness, "a.jpg"), real(harness, "b.txt"), real(harness, "d.jpg"))
            defer { for path in [a, b, d] { try? FinderTags.write([], to: path) } }
            tab.updatePreferences {
                $0.tagKeys = ["tagKey1": TagKeyTag(name: "Green", color: FinderTagColor.green.rawValue)]
                $0.selectNextAfterTagKey = true
            }
            pane.content.select(paths: [a, d])
            pane.content.selectionChanged(ContentSelection(paths: [a, d], anchorPath: a, leadPath: a))
            #expect(tab.viewFile())
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.path == a && viewer.file != nil })
            tab.focusPane(pane)
            #expect(await waitUntil { viewer.hasKeyboard })
            #expect(tab.pressTagKey(.tagKey1))
            #expect(await waitUntil { tab.tagKeyWriting == nil && !tab.isWriteLocked })
            let green = [FinderTag(name: "Green", color: .green)]
            #expect(((try? FinderTags.read(a)) ?? []) == green)
            #expect(((try? FinderTags.read(d)) ?? []) == green)
            #expect(((try? FinderTags.read(b)) ?? []).isEmpty)
            #expect(viewer.path == a && pane.content.selection.paths == [a, d], "several tagged: the Viewer stays")
            // One file: tagged, and on to the next file of the folder.
            pane.content.select(paths: [a])
            #expect(await waitUntil { viewer.path == a })
            try FinderTags.write([], to: a)
            #expect(tab.pressTagKey(.tagKey1))
            #expect(await waitUntil { pane.content.selection.paths == [b] && viewer.path == b })
            #expect(await waitUntil { tab.tagKeyWriting == nil && !tab.isWriteLocked })
            #expect(((try? FinderTags.read(a)) ?? []) == green)
            await harness.close()
        }
    }
}
