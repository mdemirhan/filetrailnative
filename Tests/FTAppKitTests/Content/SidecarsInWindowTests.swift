// Sidecar files shown as files or folded into their pictures: the views, the viewer's steps, the mark, the status bar's
// toggle and View ▸ Sidecar Files, kept as the pane's, and every write carrying a picture's sidecars while folded
import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor @Suite struct SidecarsInWindowTests {
        /// A folder "Shoot" of pictures with sidecars of both forms, a RAW and JPEG pair sharing one, a sidecar of no
        /// picture and a document; with the app's file operations.
        private func open() async throws -> WritingWindow {
            let harness = try ExplorerHarness.windowless()
            let shoot = harness.folder.appending("Shoot")
            try FileManager.default.createDirectory(at: shoot, withIntermediateDirectories: true)
            for name in [
                "IMG_0001.JPG", "IMG_0001.xmp", "IMG_0002.JPG", "IMG_0002.JPG.xmp", "IMG_0003.ARW", "IMG_0003.JPG",
                "IMG_0003.xmp", "IMG_0004.JPG", "orphan.xmp", "notes.txt",
            ] {
                try "x".write(to: shoot.appendingPathComponent(name), atomically: true, encoding: .utf8)
            }
            let window = try await WritingWindow.open(shoot.path, in: harness)
            #expect(await waitUntil { window.tab.content.entries.count == 10 })
            return window
        }

        private func names(_ tab: MainWindowController) -> [String] { tab.content.entries.map(\.name).sorted() }

        private static let sidecars: Set<String> = ["IMG_0001.xmp", "IMG_0002.JPG.xmp", "IMG_0003.xmp"]

        private func checked(_ tab: MainWindowController, _ command: AppCommand) -> Bool? {
            ApplicationMenu.itemStates(tab.menuState, window: .init(explorerFocused: true))
                .first { $0.id == command.rawValue }?.checked
        }

        private func fold(_ window: WritingWindow) async {
            window.tab.perform(.sidecarsFolded)
            #expect(await waitUntil { window.tab.content.entries.count == 7 })
        }

        // Show as Files at first: every sidecar is an item, the status bar offers the choice, and the menu checks it.
        @Test func sidecarsShowAsFilesAtFirst() async throws {
            let window = try await open()
            let tab = window.tab
            #expect(tab.preferences.sidecars == .files)
            #expect(Set(names(tab)).isSuperset(of: Self.sidecars))
            #expect(checked(tab, .sidecarsAsFiles) == true && checked(tab, .sidecarsFolded) == false)
            let bar = tab.content.contentShell.pathBarRow
            #expect(bar.sidecarMode == .files && !bar.sidecarControl.isHidden)
            #expect(bar.sidecarControl.segments.selectedSegment == 0)
            #expect(tab.content.contentShell.pathBarRow.status.stringValue == "10 items")
            #expect(
                tab.content.sidecarMark(for: DiskPath(window.folder.appendingPathComponent("IMG_0001.JPG").path)) == nil
            )
            await window.close()
        }

        // Folded, the sidecars leave every view and the viewer's steps; the orphan stays; the pictures carry the mark,
        // and the status bar counts them.
        @Test func foldedSidecarsLeaveEveryViewAndTheViewersSteps() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            let expected = [
                "IMG_0001.JPG", "IMG_0002.JPG", "IMG_0003.ARW", "IMG_0003.JPG", "IMG_0004.JPG", "notes.txt",
                "orphan.xmp",
            ]
            let views: [(AppCommand, ExplorerViewMode)] = [
                (.viewAsIcons, .icons), (.viewAsList, .list), (.viewAsPreviews, .previews), (.viewAsDetails, .details),
            ]
            for (view, mode) in views {
                tab.perform(view)
                #expect(await waitUntil { tab.content.mode == mode })
                #expect(names(tab) == expected, "\(view)")
            }
            #expect(tab.content.contentShell.pathBarRow.status.stringValue == "7 items · 4 with sidecars")
            #expect(checked(tab, .sidecarsFolded) == true && checked(tab, .sidecarsAsFiles) == false)
            #expect(tab.content.contentShell.pathBarRow.sidecarControl.segments.selectedSegment == 1)
            // The viewer steps through the files shown.
            let steps = tab.viewableFiles(of: tab.activePane).map { NodePath.basename($0) }.sorted()
            #expect(steps == expected)
            // The mark: the first sidecar's extension; the shared one marks both of its pictures.
            func mark(_ name: String) -> String? {
                tab.content.sidecarMark(for: DiskPath(window.folder.appendingPathComponent(name).path))
            }
            #expect(mark("IMG_0001.JPG") == "XMP" && mark("IMG_0002.JPG") == "XMP")
            #expect(mark("IMG_0003.ARW") == "XMP" && mark("IMG_0003.JPG") == "XMP")
            #expect(mark("IMG_0004.JPG") == nil && mark("notes.txt") == nil && mark("orphan.xmp") == nil)
            // Back to files from the status bar: they come back.
            let control = tab.content.contentShell.pathBarRow.sidecarControl.segments
            control.selectedSegment = 0
            control.sendAction(control.action, to: control.target)
            #expect(await waitUntil { tab.content.entries.count == 10 })
            #expect(tab.preferences.sidecars == .files)
            #expect(mark("IMG_0001.JPG") == nil)
            await window.close()
        }

        // The mark is drawn on the picture in Previews and in the Icons view, at its bottom right.
        @Test func theMarkIsDrawnOnThePicture() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            tab.perform(.viewAsPreviews)
            let probe = GridProbe(tab: tab)
            #expect(await waitUntil { probe.pane is PreviewsViewController })
            window.harness.layout(tab)
            probe.layout()
            let item = try #require(probe.previewItems["IMG_0001.JPG"])
            #expect(!item.sidecarMark.isHidden && item.sidecarMark.stringValue == "XMP")
            #expect(probe.previewItems["IMG_0004.JPG"]?.sidecarMark.isHidden == true)
            tab.perform(.viewAsIcons)
            #expect(await waitUntil { probe.pane is IconViewController && !(probe.pane is PreviewsViewController) })
            window.harness.layout(tab)
            probe.layout()
            let icon = try #require(probe.iconItems["IMG_0001.JPG"])
            #expect(icon.sidecarMark.superview != nil && icon.sidecarMark.stringValue == "XMP")
            #expect(probe.iconItems["IMG_0004.JPG"]?.sidecarMark.superview == nil)
            await window.close()
        }

        // The choice is the pane's: the other pane keeps its own, a new tab takes it, and it comes back at launch.
        @Test func theChoiceIsThePanesAndIsKept() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            #expect(tab.activePane.viewSizes?.sidecars == .fold)
            let other = tab.openSecondPane(at: window.folder.path)
            #expect(await waitUntil { other.content.loadState == .loaded && !other.content.listedWhole.isEmpty })
            // A pane opened from another takes its settings.
            #expect(other.content.columnState.sidecars == .fold)
            tab.activePane.content.sidecarModeChanged(.files)
            #expect(tab.activePane.viewSizes?.sidecars == .files)
            #expect(other.content.columnState.sidecars == .fold)
            #expect(other.content.entries.count == 7)
            await window.close()
        }

        @Test func theChoiceComesBackAtLaunch() async throws {
            let window = try await open()
            await fold(window)
            window.tab.group?.saveSession()
            window.harness.store.flush()
            let again = try ExplorerHarness(onScreen: false, startingAgainOn: window.harness.folder)
            again.windows.home = window.harness.windows.home
            let restored = try await again.openWhatWasKept()
            #expect(await waitUntil { restored.content.loadState == .loaded && !restored.content.listedWhole.isEmpty })
            #expect(restored.content.columnState.sidecars == .fold)
            #expect(await waitUntil { restored.content.entries.count == 7 })
            for each in again.windows.allTabs { each.window?.close() }
            await settle()
            await window.close()
        }

        // Search results show sidecars as files: the choice waits.
        @Test func theChoiceWaitsOverSearchResults() {
            let context = CommandAvailabilityContext(isSearchMode: true)
            #expect(!CommandAvailability.canRun(.sidecarsFolded, context))
            #expect(!CommandAvailability.canRun(.sidecarsAsFiles, context))
            #expect(CommandAvailability.canRun(.sidecarsFolded, CommandAvailabilityContext()))
        }

        // MARK: Writes

        private func path(_ window: WritingWindow, _ name: String) -> String {
            window.folder.appendingPathComponent(name).path
        }

        // Move to Trash takes the picture's sidecar, and one Undo puts both back.
        @Test func trashCarriesTheSidecarAndOneUndoPutsBothBack() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            window.select(["IMG_0001.JPG"])
            tab.perform(.trashSelection)
            #expect(await waitUntil { !window.exists("IMG_0001.JPG") && !window.exists("IMG_0001.xmp") })
            #expect(await waitUntil { !tab.isWriteLocked })
            tab.perform(.undo)
            #expect(await waitUntil { window.exists("IMG_0001.JPG") && window.exists("IMG_0001.xmp") })
            await window.close()
        }

        // A sidecar a RAW and its JPEG share goes to the Trash only with the last of them.
        @Test func aSharedSidecarGoesOnlyWithTheLastOfItsPictures() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            window.select(["IMG_0003.JPG"])
            tab.perform(.trashSelection)
            #expect(await waitUntil { !window.exists("IMG_0003.JPG") })
            #expect(await waitUntil { !tab.isWriteLocked })
            #expect(window.exists("IMG_0003.xmp") && window.exists("IMG_0003.ARW"))
            #expect(await waitUntil { tab.content.entries.count == 6 })
            window.select(["IMG_0003.ARW"])
            tab.perform(.trashSelection)
            #expect(await waitUntil { !window.exists("IMG_0003.ARW") && !window.exists("IMG_0003.xmp") })
            await window.close()
        }

        // Rename gives the sidecars the picture's new name, each in its own form, in one step of Undo.
        @Test func renameRenamesTheSidecarsInOneUndo() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            let picture = path(window, "IMG_0002.JPG")
            tab.content.select(paths: [picture])
            tab.content.beginRename(path: picture)
            tab.content.renameSubmitted("Trip.JPG")
            #expect(await waitUntil { window.exists("Trip.JPG") && window.exists("Trip.JPG.xmp") })
            #expect(!window.exists("IMG_0002.JPG.xmp"))
            #expect(await waitUntil { !tab.isWriteLocked })
            let other = path(window, "IMG_0001.JPG")
            tab.content.select(paths: [other])
            tab.content.beginRename(path: other)
            tab.content.renameSubmitted("Beach.jpg")
            #expect(await waitUntil { window.exists("Beach.jpg") && window.exists("Beach.xmp") })
            #expect(await waitUntil { !tab.isWriteLocked })
            tab.perform(.undo)
            #expect(await waitUntil { window.exists("IMG_0001.JPG") && window.exists("IMG_0001.xmp") })
            #expect(!window.exists("Beach.jpg") && !window.exists("Beach.xmp"))
            await window.close()
        }

        // A name a sidecar would take is taken: the rename is refused as a rename of one item is, and nothing moves.
        @Test func aNameTakenByASidecarsNewNameRefusesTheRename() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            let picture = path(window, "IMG_0001.JPG")
            let outcome = await tab.writeActions?.rename(picture, to: "orphan.JPG")
            #expect(outcome == .error(message: "An item named \u{201C}orphan.xmp\u{201D} already exists."))
            #expect(window.exists("IMG_0001.JPG") && window.exists("IMG_0001.xmp") && !window.exists("orphan.JPG"))
            await window.close()
        }

        // Copy, Move and Duplicate take the sidecars along.
        @Test func copyMoveAndDuplicateCarryTheSidecars() async throws {
            let window = try await open()
            let tab = window.tab
            await fold(window)
            let alpha = window.harness.folder.appending("Alpha").path
            let beta = window.harness.folder.appending("Beta").path
            let actions = try #require(tab.writeActions)
            _ = await actions.copyTo([path(window, "IMG_0001.JPG")], destination: alpha)
            #expect(await waitUntil { FileManager.default.fileExists(atPath: alpha + "/IMG_0001.xmp") })
            #expect(FileManager.default.fileExists(atPath: alpha + "/IMG_0001.JPG"))
            #expect(await waitUntil { !tab.isWriteLocked })
            _ = await actions.moveTo([path(window, "IMG_0002.JPG")], destination: beta)
            #expect(await waitUntil { FileManager.default.fileExists(atPath: beta + "/IMG_0002.JPG.xmp") })
            #expect(!window.exists("IMG_0002.JPG") && !window.exists("IMG_0002.JPG.xmp"))
            #expect(await waitUntil { !tab.isWriteLocked })
            window.select(["IMG_0001.JPG"])
            tab.perform(.duplicateSelection)
            #expect(await waitUntil { window.exists("IMG_0001 copy.JPG") && window.exists("IMG_0001 copy.xmp") })
            await window.close()
        }

        // Shown as files, nothing is carried, and a sidecar selected is acted on alone.
        @Test func asFilesNothingIsCarried() async throws {
            let window = try await open()
            let tab = window.tab
            window.select(["IMG_0001.JPG"])
            tab.perform(.trashSelection)
            #expect(await waitUntil { !window.exists("IMG_0001.JPG") })
            #expect(await waitUntil { !tab.isWriteLocked })
            #expect(window.exists("IMG_0001.xmp"))
            #expect(await waitUntil { tab.content.entries.count == 9 })
            window.select(["IMG_0002.JPG.xmp"])
            tab.perform(.trashSelection)
            #expect(await waitUntil { !window.exists("IMG_0002.JPG.xmp") })
            #expect(window.exists("IMG_0002.JPG"))
            await window.close()
        }
    }
}
