import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

/// The disk, with one read of a folder, by its number among the reads of that folder, refused or held until the test
/// lets it go: a folder reached through a link is read twice, and the second read is the one to fail or to wait.
private final class NumberedReads: ExplorerFileSystem, @unchecked Sendable {
    private struct Refused: Error {}

    private let real = NativeFileSystem()
    private let condition = NSCondition()
    private var counts: [String: Int] = [:]
    private var refused: (path: String, read: Int)?
    private var held: (path: String, read: Int)?
    private var waiting = false

    func refuse(_ path: String, read: Int) { condition.withLock { refused = (path, read) } }
    func hold(_ path: String, read: Int) { condition.withLock { held = (path, read) } }

    func letGo() {
        condition.withLock {
            held = nil
            condition.broadcast()
        }
    }

    var isHolding: Bool { condition.withLock { waiting } }
    func reads(of path: String) -> Int { condition.withLock { counts[path] ?? 0 } }

    func readDirectory(_ path: String) throws -> [DirectoryRecord] {
        try condition.withLock {
            counts[path, default: 0] += 1
            let number = counts[path] ?? 0
            if let refused, refused.path == path, refused.read == number { throw Refused() }
            guard let held, held.path == path, held.read == number else { return }
            waiting = true
            while self.held != nil { condition.wait() }
            waiting = false
        }
        return try real.readDirectory(path)
    }

    func stat(_ path: String) throws -> FileStats { try real.stat(path) }
    func lstat(_ path: String) throws -> FileStats { try real.lstat(path) }
    func realpath(_ path: String) throws -> String { try real.realpath(path) }
}

extension ExplorerWindowlessTests {
    /// A folder's own view (View ▸ Folder View): laid over what the pane carries while it shows the folder, changed on
    /// screen until Update, and covering the folders inside when asked.
    @MainActor
    @Suite struct FolderViewTests {
        private func real(_ harness: ExplorerHarness, _ name: String) -> String {
            let path = name.isEmpty ? harness.folder.path : harness.folder.path + "/" + name
            guard let resolved = realpath(path, nil) else { return path }
            defer { free(resolved) }
            return String(cString: resolved)
        }

        private func go(_ tab: MainWindowController, _ harness: ExplorerHarness, _ name: String) async {
            await tab.navigate(to: real(harness, name))
            #expect(await waitUntil { !tab.isNavigating })
        }

        @Test func aRememberedFolderShowsItsViewAndLeavingItPutsBackWhatThePaneCarries() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            tab.setMode(.icons)
            await go(tab, harness, "Alpha")
            tab.setMode(.previewGrid)
            tab.perform(.rememberFolderView)
            #expect(pane.shownFolderView?.use.own == true)
            #expect(pane.content.contentShell.pathBarRow.folderViewMark?.whose == .own)

            // Leaving: Previews was chosen in Alpha before Alpha was customized, so it is Alpha's alone; the pane shows
            // what it carried as it came into Alpha.
            await go(tab, harness, "Beta")
            #expect(pane.viewMode == .icons)
            #expect(pane.content.mode == .icons)
            #expect(pane.shownFolderView == nil)
            // The symbol stays, faint, and opens the options.
            #expect(pane.content.contentShell.pathBarRow.folderViewMark?.whose == .noView)
            tab.setMode(.details)
            await go(tab, harness, "Alpha")
            #expect(pane.shownMode == .previewGrid)
            #expect(pane.content.mode == .previewGrid)
            await go(tab, harness, "Gamma")
            #expect(pane.content.mode == .details)
        }

        @Test func aChangeIsOnScreenUntilUpdateAndLeavingDropsIt() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            tab.setMode(.icons)
            await go(tab, harness, "Alpha")
            tab.perform(.rememberFolderView)
            tab.setMode(.details)
            #expect(pane.shownFolderView?.unsaved == [.view])
            #expect(pane.content.contentShell.pathBarRow.folderViewMark?.changed == true)
            #expect(tab.canPerform(.updateFolderView))
            // The pane carries nothing of it.
            #expect(pane.viewMode == .icons)
            #expect(pane.folderViews.views.own(real(harness, "Alpha"))?.keeps.view == .icons)

            // Changed back by hand: no change.
            tab.setMode(.icons)
            #expect(pane.shownFolderView?.hasUnsavedChanges == false)
            tab.setMode(.details)
            await go(tab, harness, "Beta")
            await go(tab, harness, "Alpha")
            #expect(pane.shownMode == .icons)
            #expect(pane.shownFolderView?.hasUnsavedChanges == false)

            tab.setMode(.details)
            tab.perform(.updateFolderView)
            #expect(pane.folderViews.views.own(real(harness, "Alpha"))?.keeps.view == .details)
            #expect(pane.shownFolderView?.hasUnsavedChanges == false)
            tab.setMode(.list)
            tab.perform(.revertFolderView)
            #expect(pane.shownMode == .details)
        }

        @Test func aViewCoversTheFoldersInsideAndKeepForThisFolderOnlyGivesOneItsOwn() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            tab.setMode(.icons)
            await go(tab, harness, "Alpha")
            tab.setMode(.previewGrid)
            tab.perform(.rememberFolderView)
            pane.setFolderViewSubfolders(true)
            #expect(pane.shownFolderView?.subfoldersUnsaved == true)
            tab.perform(.updateFolderView)

            await go(tab, harness, "Alpha/Inner")
            #expect(pane.shownFolderView?.use.own == false)
            #expect(pane.shownMode == .previewGrid)
            #expect(pane.content.contentShell.pathBarRow.folderViewMark?.whose == .above)
            // Reset does nothing in a folder with no view of its own.
            #expect(!tab.canPerform(.resetFolderView))

            // Apply to Subfolders is Alpha's: off here until changed. Nothing changed, Save does nothing.
            #expect(pane.shownFolderView?.shownSubfolders == false)
            pane.updateFolderView()
            #expect(pane.folderViews.views.own(real(harness, "Alpha/Inner")) == nil)
            // A change here is Inner's own once saved; Alpha is changed in Alpha.
            tab.setMode(.details)
            #expect(pane.shownFolderView?.hasUnsavedChanges == true)
            pane.updateFolderView()
            let inner = try #require(pane.folderViews.views.own(real(harness, "Alpha/Inner")))
            #expect(inner.keeps.view == .details)
            #expect(!inner.subfolders)
            // Alpha's own is as it was.
            #expect(pane.folderViews.views.own(real(harness, "Alpha"))?.keeps.view == .previewGrid)
            #expect(pane.shownFolderView?.use.own == true)

            // Reset: Inner uses Alpha's again.
            tab.perform(.resetFolderView)
            #expect(pane.shownFolderView?.use.own == false)
            #expect(pane.shownMode == .previewGrid)
        }

        @Test func aKeptOrderIsTheOrderTheFolderIsReadIn() async throws {
            let harness = try ExplorerHarness.windowless()
            for name in ["b.txt", "a.txt", "c.txt"] {
                try "x".write(to: harness.folder.appending("Beta/\(name)"), atomically: false, encoding: .utf8)
            }
            let tab = try await harness.open()
            let pane = tab.activePane
            await go(tab, harness, "Beta")
            pane.setFolderViewValue(.sort) { $0.sort = FolderViewSort(by: .name, direction: .desc) }
            pane.setFolderViewValue(.foldersFirst) { $0.foldersFirst = false }
            #expect(pane.shownFolderView?.isDraft == true)
            // Read again in that order.
            #expect(await waitUntil { pane.content.entries.map(\.name) == ["Inner", "c.txt", "b.txt", "a.txt"] })
            // The pane's own order is still Name, ascending.
            #expect(pane.sortBy == .name && pane.sortDirection == .asc)
            tab.perform(.updateFolderView)
            #expect(pane.shownFolderView?.isOwnSaved == true)
            await go(tab, harness, "Alpha")
            await go(tab, harness, "Beta")
            #expect(pane.content.entries.map(\.name) == ["Inner", "c.txt", "b.txt", "a.txt"])
        }

        @Test func aColumnShownInAFolderThatKeepsItsColumnsIsAChangeOfItsView() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            await go(tab, harness, "Alpha")
            #expect(!tab.preferences.detailColumns.permissions)
            tab.perform(.showPermissionsColumn)
            // No folder view here: every folder's columns change.
            #expect(tab.preferences.detailColumns.permissions)
            tab.perform(.showPermissionsColumn)

            pane.setFolderViewKeeps(.columns, true)
            tab.perform(.showPermissionsColumn)
            #expect(!tab.preferences.detailColumns.permissions)
            #expect(pane.shownFolderView?.unsaved == [.columns])
            #expect(tab.shownColumns.contains(.permissions))
            await go(tab, harness, "Beta")
            #expect(!tab.shownColumns.contains(.permissions))
        }

        @Test func sizesAndColumnWidthsSetInAFolderThatKeepsThemAreItsOwn() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            await go(tab, harness, "Alpha")
            pane.setFolderViewKeeps(.icons, true)
            pane.setFolderViewKeeps(.compactList, true)
            pane.setFolderViewKeeps(.columns, true)
            pane.content.onIconSizeChanged?(96)
            pane.content.onCompactListWidthChanged?(400)
            var widths = Dictionary(uniqueKeysWithValues: DetailColumn.allCases.map { ($0, 150.0) })
            widths[.name] = 333
            pane.content.onColumnWidthsChanged?(widths)
            #expect(Set(pane.shownFolderView?.unsaved ?? []) == [.icons, .compactList, .columns])
            // The app's and the pane's are as they were.
            #expect(tab.preferences.iconSize != 96)
            #expect(tab.preferences.detailColumnWidths[.name] != 333)
            tab.perform(.updateFolderView)

            let saved = try #require(pane.folderViews.views.own(real(harness, "Alpha")))
            #expect(saved.keeps.sizes.iconSize == 96)
            #expect(saved.keeps.sizes.compactListWidth == 400)
            // Only those: the preview views' follow the pane.
            #expect(saved.keeps.sizes.previewGrid == nil && saved.keeps.sizes.previewRows == nil)
            #expect(saved.keeps.columns?.widths[.name] == 333)
            await go(tab, harness, "Beta")
            #expect(pane.shownPreferences(tab.preferences).iconSize != 96)
            await go(tab, harness, "Alpha")
            let shown = pane.shownPreferences(tab.preferences)
            #expect(shown.iconSize == 96 && shown.compactListWidth == 400)
            #expect(shown.detailColumnWidths[.name] == 333)
        }

        @Test func aViewSavedInOneTabShowsInAnotherOnTheSameFolder() async throws {
            let harness = try ExplorerHarness.windowless()
            let first = try await harness.open()
            await go(first, harness, "Alpha")
            first.setMode(.icons)
            let group = try #require(first.group)
            group.duplicateTab(first)
            #expect(await waitUntil { group.tabs.count == 2 })
            let second = group.tabs[1]
            second.servicesOverride = first.servicesOverride
            #expect(await waitUntil { second.activePane.loaded && !second.isNavigating })
            harness.services.folderViews.onChanged = { [weak first, weak second] _ in
                first?.folderViewsChanged()
                second?.folderViewsChanged()
            }
            first.setMode(.previewGrid)
            first.perform(.rememberFolderView)
            #expect(second.activePane.shownFolderView?.use.own == true)
            #expect(second.activePane.shownMode == .previewGrid)
        }

        /// Search results over the pane's folder, as typing in the search field and Return bring them.
        private func search(_ tab: MainWindowController, for text: String) async throws {
            tab.search.session.engine = FakeSearchEngine()
            tab.search.session.timers = ManualTimers()
            let field = try #require(tab.searchField)
            field.stringValue = text
            tab.search.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))
            _ = tab.search.session.submit(text)
            #expect(await waitUntil { tab.search.showsResults })
        }

        /// The item of the List header's menu titled `title`, chosen as a click chooses it.
        private func choose(_ title: String, in menu: NSMenu) throws {
            let index = try #require(menu.items.firstIndex { $0.title == title }, "\(title) is in the menu")
            #expect(menu.items[index].isEnabled, "\(title) is on")
            menu.performActionForItem(at: index)
        }

        // A view is found by the path alone, so the path a folder is asked for by finds nothing where it isn't the
        // folder's real one; its listing gives that, and the view saved for it shows, in its order.
        @Test func aFolderOpenedThroughALinkShowsTheViewOfItsRealPath() async throws {
            let harness = try ExplorerHarness.windowless()
            for name in ["b.txt", "a.txt", "c.txt"] {
                try "x".write(to: harness.folder.appending("Beta/\(name)"), atomically: false, encoding: .utf8)
            }
            let tab = try await harness.open()
            let pane = tab.activePane
            let beta = real(harness, "Beta")
            let link = real(harness, "") + "/Link"
            try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: beta)
            pane.folderViews.update(from: nil) {
                $0.set(
                    FolderView(
                        path: beta,
                        keeps: FolderViewKeeps(
                            view: .icons, sort: FolderViewSort(by: .name, direction: .desc), foldersFirst: false)))
            }
            #expect(pane.folderViewUse(for: link) == nil)
            await tab.navigate(to: link)
            #expect(await waitUntil { !tab.isNavigating })
            #expect(pane.shownFolderPath == beta)
            #expect(pane.shownFolderView?.use.own == true)
            #expect(pane.content.mode == .icons)
            // Read in the order the view keeps, though the first read had only the pane's to go by.
            #expect(pane.content.entries.map(\.name) == ["Inner", "c.txt", "b.txt", "a.txt"])
            #expect(pane.sortBy == .name && pane.sortDirection == .asc)
        }

        /// A tab on the harness's folder that reads through `disk`, Beta holding three files and a view that keeps
        /// Icons and names from Z to A, and a link to Beta beside it.
        private func openBesideALink(_ harness: ExplorerHarness) async throws -> (
            tab: MainWindowController, disk: NumberedReads, beta: String, link: String
        ) {
            for name in ["b.txt", "a.txt", "c.txt"] {
                try "x".write(to: harness.folder.appending("Beta/\(name)"), atomically: false, encoding: .utf8)
            }
            let tab = try await harness.open()
            let disk = NumberedReads()
            tab.servicesOverride = ExplorerServices(
                directoryService: DirectoryService(fileSystem: disk), iconStore: TestServices.icons,
                clipboard: harness.windows.clipboard, preferences: harness.channel)
            let beta = real(harness, "Beta")
            let link = real(harness, "") + "/Link"
            try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: beta)
            tab.activePane.folderViews.update(from: nil) {
                $0.set(
                    FolderView(
                        path: beta,
                        keeps: FolderViewKeeps(
                            view: .icons, sort: FolderViewSort(by: .name, direction: .desc), foldersFirst: false)))
            }
            return (tab, disk, beta, link)
        }

        // The second read of a folder reached through a link can fail though the first one worked (the folder went
        // in between, a share stopped answering). The folder then didn't open, as when any read fails: the folder
        // before stays, with the read's message over it, nothing of the first read shows, and the next try opens it.
        @Test func aSecondReadThroughALinkThatFailsLeavesTheFolderBeforeAsAnyReadThatFails() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, disk, beta, link) = try await openBesideALink(harness)
            let pane = tab.activePane
            let root = pane.shownFolderPath
            let listed = tab.content.entries.map(\.name)
            let history = tab.navigationHistory.paths
            let mode = pane.content.mode
            disk.refuse(beta, read: 2)

            let opened = await pane.navigate(to: link, cause: .command)
            #expect(!opened && !tab.isNavigating)
            #expect(disk.reads(of: beta) == 2)
            #expect(pane.shownFolderPath == root && tab.content.entries.map(\.name) == listed)
            #expect(tab.content.readError != nil)
            #expect(pane.shownFolderView == nil && pane.content.mode == mode)
            #expect(tab.navigationHistory.paths == history)

            #expect(await pane.navigate(to: link, cause: .command))
            #expect(tab.content.readError == nil)
            #expect(pane.shownFolderPath == beta && pane.shownFolderView?.use.own == true)
            #expect(tab.content.entries.map(\.name) == ["Inner", "c.txt", "b.txt", "a.txt"])
            await harness.close()
        }

        // While the second read is under way the folder before is still on screen, as it was, in the pane's own view:
        // the first read's order never shows. A folder opened meanwhile takes its place, and the read that comes in
        // late changes nothing.
        @Test func theSecondReadThroughALinkShowsNothingUntilItEndsAndAnotherFolderOpenedMeanwhileWins() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, disk, beta, link) = try await openBesideALink(harness)
            let pane = tab.activePane
            let root = pane.shownFolderPath
            let listed = tab.content.entries.map(\.name)
            let mode = pane.content.mode
            disk.hold(beta, read: 2)
            pane.go(to: link, cause: .command)
            #expect(await waitUntil { disk.isHolding })
            #expect(pane.shownFolderPath == root && tab.content.entries.map(\.name) == listed)
            #expect(pane.folderView == nil && pane.content.mode == mode)
            #expect(tab.content.sortDirection == .asc)
            #expect(tab.isNavigating)

            let gamma = real(harness, "Gamma")
            #expect(await tab.navigate(to: gamma))
            disk.letGo()
            #expect(await waitUntil { !disk.isHolding && !tab.isNavigating })
            await settle()
            #expect(pane.shownFolderPath == gamma && tab.content.entries.map(\.name) == ["Inner"])
            #expect(pane.folderView == nil && pane.content.mode == mode && tab.content.readError == nil)
            #expect(tab.navigationHistory.paths == [root, gamma])
            await harness.close()
        }

        // A view is found by its folder's real path alone, and the app saves one under no other. One put under a
        // link's path by hand is no folder's: the folder shows the pane's settings by either path, and so do the
        // folders inside it.
        @Test func aViewPutUnderALinksPathByHandIsNoFoldersView() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _, beta, link) = try await openBesideALink(harness)
            let pane = tab.activePane
            let mode = pane.content.mode
            pane.folderViews.update(from: nil) {
                $0.remove(beta)
                $0.set(
                    FolderView(
                        path: link, subfolders: true,
                        keeps: FolderViewKeeps(
                            view: .previewGrid, sort: FolderViewSort(by: .name, direction: .desc), foldersFirst: false))
                )
            }
            for path in [link, beta] {
                #expect(await tab.navigate(to: path))
                #expect(pane.shownFolderPath == beta && pane.shownFolderView == nil && pane.content.mode == mode)
                #expect(tab.content.entries.map(\.name) == ["Inner", "a.txt", "b.txt", "c.txt"])
                await go(tab, harness, "Gamma")
            }
            #expect(await tab.navigate(to: link + "/Inner"))
            #expect(pane.shownFolderPath == beta + "/Inner" && pane.shownFolderView == nil)
            // Remember there saves the folder's view under its real path, where it is found.
            tab.perform(.rememberFolderView)
            #expect(pane.folderViews.views.own(beta + "/Inner") != nil)
            await harness.close()
        }

        // Nothing ties a view to a disk: a folder the app moves to another disk has its view there, and finding it
        // asks nothing of the disk (none of these folders is anywhere).
        @Test func aFolderMovedInTheAppToAnotherDiskTakesItsViewAlong() {
            let shared = SharedFolderViews()
            shared.update(from: nil) {
                $0.set(
                    FolderView(
                        path: "/Users/me/Pictures", subfolders: true, keeps: FolderViewKeeps(view: .previewGrid)))
                $0.set(FolderView(path: "/Users/me/Pictures/Scans", keeps: FolderViewKeeps(view: .details)))
            }
            shared.followMoves([PathMove(from: "/Users/me/Pictures", to: "/Volumes/Photos/Pictures")])
            #expect(shared.use(for: "/Volumes/Photos/Pictures")?.own == true)
            #expect(shared.use(for: "/Volumes/Photos/Pictures/Scans")?.view.keeps.view == .details)
            #expect(shared.use(for: "/Volumes/Photos/Pictures/Trips/2026")?.view.path == "/Volumes/Photos/Pictures")
            #expect(shared.use(for: "/Users/me/Pictures") == nil)
            #expect(shared.use(for: "/Users/me/Pictures/Scans") == nil)
        }

        @Test func aColumnMovedInSearchResultsMovesTheSearchsOwnColumnAndAFoldersStaysAsItWas() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _) = try await harness.openList()
            let pane = tab.activePane
            // In a folder, a title dragged moves the folder List's column.
            pane.content.columnMoved(.size, before: .modified)
            let folderOrder = tab.preferences.detailColumnOrder
            #expect(folderOrder.prefix(2) == [.size, .modified])
            let searchOrder = tab.preferences.searchColumnOrder
            #expect(searchOrder == AppPreferenceLimits.defaultSearchColumnOrder)

            try await search(tab, for: "note")
            // In search results it moves theirs: Size before Folder, right after Name.
            pane.content.columnMoved(.size, before: .folder)
            #expect(tab.preferences.detailColumnOrder == folderOrder)
            #expect(tab.preferences.searchColumnOrder.prefix(3) == [.size, .folder, .modified])
            #expect(pane.columns(from: tab.preferences).columns == [.name, .size, .folder, .modified])

            // The header's menu moves the title clicked.
            var menu = tab.headerMenu(for: .size, in: pane)
            #expect(menu.items.first { $0.title == "Move “Size” Left" }?.isEnabled == false)
            try choose("Move “Size” Right", in: menu)
            #expect(tab.preferences.searchColumnOrder.prefix(3) == [.folder, .size, .modified])
            menu = tab.headerMenu(for: .modified, in: pane)
            #expect(menu.items.first { $0.title == "Move “Date Modified” Right" }?.isEnabled == false)
            try choose("Move “Date Modified” Left", in: menu)
            #expect(tab.preferences.searchColumnOrder.prefix(3) == [.folder, .modified, .size])
            // Folder moves as any other; Name has no Move items.
            try choose("Move “Folder” Right", in: tab.headerMenu(for: .folder, in: pane))
            #expect(pane.columns(from: tab.preferences).columns == [.name, .modified, .folder, .size])
            #expect(!tab.headerMenu(for: .name, in: pane).items.contains { $0.title.hasPrefix("Move") })
            #expect(tab.preferences.detailColumnOrder == folderOrder)

            // Back in the folder, a drag is the folder's again.
            tab.search.session.hideResults()
            #expect(await waitUntil { !tab.search.showsResults })
            pane.content.columnMoved(.kind, before: .size)
            #expect(tab.preferences.detailColumnOrder.prefix(3) == [.kind, .size, .modified])
            #expect(tab.preferences.searchColumnOrder.prefix(3) == [.modified, .folder, .size])
            await harness.close()
        }

        // What a pane puts back once its folder keeps a setting is what it changed there itself: a column shown from
        // another tab meanwhile is that tab's own, and stays the app's, what a pane with nothing to copy starts from.
        @Test func rememberPutsBackOnlyWhatThePaneChangedItselfAndLeavesWhatAnotherTabChanged() async throws {
            let harness = try ExplorerHarness.windowless()
            let first = try await harness.open()
            await go(first, harness, "Alpha")
            let group = try #require(first.group)
            group.duplicateTab(first)
            #expect(await waitUntil { group.tabs.count == 2 })
            let second = group.tabs[1]
            second.servicesOverride = first.servicesOverride
            #expect(await waitUntil { second.activePane.loaded && !second.isNavigating })
            #expect(!first.preferences.detailColumns[.added] && !first.preferences.detailColumns[.permissions])

            // The first shows Permissions in Alpha; the second then shows Date Added, in its own pane only.
            first.toggleColumn(.permissions, in: first.activePane)
            second.toggleColumn(.added, in: second.activePane)
            #expect(first.preferences.detailColumns[.added] && first.preferences.detailColumns[.permissions])
            let shown = first.activePane.shownPreferences(first.preferences).detailColumns
            #expect(shown[.permissions] && !shown[.added])
            first.perform(.rememberFolderView)
            // Alpha keeps the columns that were on screen; the pane's own change goes back, the other tab's stays.
            let kept = try #require(first.activePane.folderViews.views.own(real(harness, "Alpha"))?.keeps.columns)
            #expect(kept.visibility.permissions && !kept.visibility.added)
            #expect(!first.preferences.detailColumns[.permissions])
            #expect(first.preferences.detailColumns[.added])
            #expect(first.preferences.detailColumnOrder.contains(.added))
        }

        // A size the pane set here goes back as the folder comes to keep it, unless it was set again elsewhere since.
        @Test func aSizeSetAgainElsewhereSinceThePaneSetItIsNotPutBack() {
            var changes = SharedSettingChanges()
            var before = AppPreferences.defaults()
            before.iconSize = 64
            var after = before
            after.iconSize = 96
            after.detailColumns.permissions = true
            changes.note(from: before, to: after)
            // Still as the pane left them: both go back.
            #expect(changes.sizePutBack(.icons, in: after).iconSize == 64)
            #expect(!changes.columnsPutBack(in: after).detailColumns.permissions)
            // Set again elsewhere, and another column shown there: neither is the pane's to undo.
            var elsewhere = after
            elsewhere.iconSize = 112
            elsewhere.detailColumns.added = true
            #expect(changes.sizePutBack(.icons, in: elsewhere).iconSize == 112)
            let columns = changes.columnsPutBack(in: elsewhere).detailColumns
            #expect(columns.added && !columns.permissions)
            // Heard of while it was set elsewhere, the size is forgotten, and stays when it is later set as the pane
            // had left it; the column nobody else touched still goes back.
            var heard = changes
            heard.forgetWhatChangedElsewhere(now: elsewhere)
            #expect(heard.sizePutBack(.icons, in: after).iconSize == 96)
            #expect(!heard.columnsPutBack(in: after).detailColumns.permissions)
            // Changed back by hand, it is no change of the pane's any more.
            changes.note(from: after, to: before)
            #expect(changes == SharedSettingChanges())
        }

        // A dimmed item's key still reaches the command: it does nothing where the item is dimmed. View ▸ Columns
        // over search results shows or hides their own columns, never a folder's.
        @Test func theFolderViewCommandsDoNothingOverSearchResultsAndColumnsAreTheResults() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _) = try await harness.openList()
            let pane = tab.activePane
            try await search(tab, for: "note")
            // Commands do arrive: the view is the results' own to change.
            tab.perform(.viewAsIcons)
            #expect(pane.searchViewMode == .icons)

            let columns = pane.shownPreferences(tab.preferences).detailColumns
            let results = pane.shownPreferences(tab.preferences).searchColumns
            #expect(!tab.canPerform(.folderViewOptions))
            // Icons shows no columns: they are dimmed there, and on once the results show as a List.
            #expect(!tab.canPerform(.showPermissionsColumn) && !tab.canPerform(.showFolderColumn))
            tab.perform(.viewAsDetails)
            #expect(tab.canPerform(.showPermissionsColumn) && tab.canPerform(.showFolderColumn))
            tab.perform(.folderViewOptions)
            #expect(tab.folderViewPopover == nil)
            tab.perform(.showPermissionsColumn)
            tab.perform(.showFolderColumn)
            let shown = pane.shownPreferences(tab.preferences)
            #expect(shown.detailColumns == columns)
            #expect(shown.searchColumns.permissions != results.permissions)
            #expect(shown.searchColumns.folder != results.folder)
            #expect(tab.menuState.shownSearchColumns?.contains(.permissions) == shown.searchColumns.permissions)
            // Back as they were, for what follows.
            tab.perform(.showPermissionsColumn)
            tab.perform(.showFolderColumn)
            tab.perform(.rememberFolderView)
            #expect(pane.folderViews.views.isEmpty)
            tab.perform(.updateFolderView)
            tab.perform(.revertFolderView)
            tab.perform(.resetFolderView)
            #expect(pane.folderViews.views.isEmpty && pane.folderView == nil)

            // With no folder on screen there is none to customize.
            tab.search.session.hideResults()
            #expect(await waitUntil { !tab.search.showsResults })
            pane.showNoFolder()
            #expect(!tab.canPerform(.folderViewOptions) && !tab.canPerform(.rememberFolderView))
            tab.perform(.folderViewOptions)
            #expect(tab.folderViewPopover == nil)
            tab.perform(.rememberFolderView)
            #expect(pane.folderViews.views.isEmpty)
            await harness.close()
        }

        // The header's menu starts with Name, always on, whatever view the folder has.
        @Test func theHeadersMenuStartsWithName() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            await go(tab, harness, "Beta")
            tab.perform(.viewAsDetails)
            var menu = tab.headerMenu(for: .size, in: pane)
            #expect(menu.items.first?.title == "Name" && menu.items.first?.state == .on)

            await go(tab, harness, "Alpha")
            tab.perform(.viewAsDetails)
            tab.perform(.rememberFolderView)
            pane.setFolderViewSubfolders(true)
            tab.perform(.updateFolderView)
            #expect(pane.folderViews.views.own(real(harness, "Alpha"))?.keeps.columns != nil)
            menu = tab.headerMenu(for: .size, in: pane)
            #expect(menu.items.first?.title == "Name")
            await harness.close()
        }

        @Test func folderCustomizationClosesWhenItsPaneIsClosedOrReplaced() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let left = tab.activePane
            var right = tab.openSecondPane(at: real(harness, "Alpha"))
            #expect(await waitUntil { right.loaded && !right.isNavigating })
            #expect(tab.activePane === left)
            // Open on the pane that stays, it stays.
            tab.folderViewPopover = FolderViewPopover(pane: left, tab: tab, dismiss: {})
            tab.toggleTwoPanes()
            #expect(!tab.showsTwoPanes && tab.folderViewPopover?.pane === left)

            // Open on the pane ⌘\ closes, it closes with it.
            right = tab.openSecondPane(at: real(harness, "Alpha"))
            #expect(await waitUntil { right.loaded && !right.isNavigating })
            tab.folderViewPopover = FolderViewPopover(pane: right, tab: tab, dismiss: {})
            tab.toggleTwoPanes()
            #expect(tab.folderViewPopover == nil)

            // Duplicate Pane puts a copy of the active pane in the other one's place: that one is gone too.
            right = tab.openSecondPane(at: real(harness, "Beta"))
            #expect(await waitUntil { right.loaded && !right.isNavigating })
            tab.folderViewPopover = FolderViewPopover(pane: right, tab: tab, dismiss: {})
            tab.duplicatePane()
            #expect(tab.showsTwoPanes && tab.otherPane !== right)
            #expect(tab.folderViewPopover == nil)
            #expect(await waitUntil { tab.panes.allSatisfy { $0.loaded && !$0.isNavigating } })
            await harness.close()
        }

        // A tab or a window closed takes its Folder View Options with it: each tab is a window, and closing one
        // tells it so.
        @Test func folderCustomizationClosesWhenItsTabOrWindowIsClosed() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            tab.folderViewPopover = FolderViewPopover(pane: tab.activePane, tab: tab, dismiss: {})
            tab.windowWillClose(Notification(name: NSWindow.willCloseNotification))
            #expect(tab.folderViewPopover == nil)
            await harness.close()
        }

        // Search results are no folder: over a customized folder they show in the search's own view and columns, the
        // Folder View commands are off, and the folder's view is back when they close.
        @Test func searchResultsOverACustomizedFolderUseTheSearchsOwnViewAndTheFoldersComesBack() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            tab.setMode(.icons)
            await go(tab, harness, "Alpha")
            tab.setMode(.details)
            tab.toggleColumn(.permissions, in: pane)
            tab.perform(.rememberFolderView)
            // The pane carries Icons, and Permissions is Alpha's alone.
            #expect(pane.viewMode == .icons && !tab.preferences.detailColumns.permissions)
            let folderColumns = pane.columns(from: tab.preferences).columns
            #expect(folderColumns.contains(.permissions) && !folderColumns.contains(.folder))
            tab.setSearchViewMode(.list)
            // Folder View Options, open as the results come up, closes: its folder is no longer on screen.
            tab.folderViewPopover = FolderViewPopover(pane: pane, tab: tab, dismiss: {})

            try await search(tab, for: "note")
            #expect(tab.folderViewPopover == nil)
            #expect(pane.content.mode == .list && tab.menuState.viewMode == .list)
            #expect(pane.columns(from: tab.preferences).columns == [.name, .folder, .modified, .size])
            #expect(pane.shownFolderView == nil)
            #expect(pane.content.contentShell.pathBarRow.folderViewMark == nil)
            for command: AppCommand in [
                .rememberFolderView, .updateFolderView, .revertFolderView, .folderViewOptions, .resetFolderView,
            ] {
                #expect(!tab.canPerform(command), "\(command)")
            }
            // View ▸ Columns is the results' own here: dimmed while they show as a Compact List, which has none, and
            // on in the List.
            #expect(!tab.canPerform(.showPermissionsColumn) && !tab.canPerform(.showFolderColumn))
            tab.setMode(.details)
            #expect(tab.canPerform(.showPermissionsColumn) && tab.canPerform(.showFolderColumn))
            // The view chosen over the results is theirs: Alpha's view isn't changed by it.
            tab.setMode(.previewGrid)
            #expect(pane.searchViewMode == .previewGrid && pane.folderView?.hasUnsavedChanges == false)

            tab.search.session.hideResults()
            #expect(await waitUntil { !tab.search.showsResults })
            #expect(pane.content.mode == .details)
            #expect(pane.shownFolderView?.isOwnSaved == true && pane.shownFolderView?.hasUnsavedChanges == false)
            #expect(pane.columns(from: tab.preferences).columns == folderColumns)
            #expect(pane.content.contentShell.pathBarRow.folderViewMark?.whose == .own)
            #expect(tab.canPerform(.folderViewOptions) && tab.canPerform(.resetFolderView))
            await harness.close()
        }

        @Test func aColumnShownTakesItsStandardPlaceAmongThoseShown() {
            // The order saved before the standard one changed: Date Created after Kind.
            let saved: [OptionalDetailColumnKey] = [
                .modified, .size, .kind, .created, .added, .lastOpened, .permissions,
            ]
            var shown: Set<OptionalDetailColumnKey> = [.modified, .size, .kind]
            func show(_ key: OptionalDetailColumnKey, in order: [OptionalDetailColumnKey]) -> [OptionalDetailColumnKey]
            {
                shown.insert(key)
                return ColumnOrder.showing(
                    key, in: order, isShown: { shown.contains($0) }, standard: OptionalDetailColumnKey.menuOrder)
            }
            var order = show(.created, in: saved)
            order = show(.lastOpened, in: order)
            order = show(.added, in: order)
            #expect(order.filter(shown.contains) == [.modified, .created, .lastOpened, .added, .size, .kind])
            // Moved by hand, Size stays first; a column shown later goes right after its standard neighbour.
            shown = [.modified, .size]
            order = ColumnOrder.placing(.size, before: .modified, in: OptionalDetailColumnKey.menuOrder)
            order = show(.kind, in: order)
            #expect(order.filter(shown.contains) == [.size, .kind, .modified])
            // With none before it shown, it comes first, after Name.
            shown = [.kind]
            #expect(show(.modified, in: [.kind, .modified]).filter(shown.contains) == [.modified, .kind])
        }

        @Test func aSettingTheFolderKeepsFromNowGoesBackToWhatThePaneCarriedAsItCameIn() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            tab.setMode(.icons)
            await go(tab, harness, "Alpha")
            // Changed here with no customization: the pane's, until Alpha keeps it.
            tab.setMode(.details)
            #expect(pane.viewMode == .details)
            pane.setFolderViewKeeps(.view, true)
            // Not saved yet: the pane still carries it.
            #expect(pane.viewMode == .details)
            tab.perform(.updateFolderView)
            // Alpha keeps List; the pane carries Icons again.
            #expect(pane.viewMode == .icons)
            #expect(pane.shownMode == .details)
            await go(tab, harness, "Beta")
            #expect(pane.content.mode == .icons)
        }

        @Test func columnOrderMovesAmongTheColumnsShownAndNameStaysFirst() {
            let order: [OptionalDetailColumnKey] = [.modified, .size, .kind, .created, .permissions]
            var visible = DetailColumnVisibility.defaults
            visible.permissions = true
            // Created is hidden: Kind and Permissions are neighbours.
            #expect(
                ColumnOrder.moving(.kind, by: 1, in: order, visible: visible)
                    == [.modified, .size, .permissions, .created, .kind])
            #expect(ColumnOrder.moving(.modified, by: -1, in: order, visible: visible) == nil)
            #expect(ColumnOrder.moving(.permissions, by: 1, in: order, visible: visible) == nil)
            #expect(
                ColumnOrder.placing(.kind, before: .modified, in: order) == [
                    .kind, .modified, .size, .created, .permissions,
                ])
            #expect(
                ColumnOrder.placing(.modified, before: nil, in: order) == [
                    .size, .kind, .created, .permissions, .modified,
                ])
        }

        @Test func theFolderViewsWindowListsEachFolderUnderTheOneAboveAndRemovesTheOnesSelected() throws {
            _ = NSApplication.shared
            let shared = SharedFolderViews()
            let home = NSHomeDirectory()
            let app = home + "/Projects/App"
            shared.update(from: nil) {
                $0.set(
                    FolderView(
                        path: home, subfolders: true,
                        keeps: FolderViewKeeps(
                            view: .previewGrid, sort: FolderViewSort(by: .modified, direction: .desc))))
                $0.set(FolderView(path: "/nowhere/Old Scans", keeps: FolderViewKeeps(foldersFirst: false)))
                $0.set(FolderView(path: app + "/Sources", keeps: FolderViewKeeps(view: .details)))
                $0.set(FolderView(path: app, keeps: FolderViewKeeps(view: .list)))
            }
            var opened: [String] = []
            let window = ViewsWindowController(views: shared, open: { opened.append($0) })
            window.reload()
            // Each under the nearest customized folder above it; the home folder's first.
            #expect(window.shownRows.map(\.path) == [home, app, app + "/Sources", "/nowhere/Old Scans"])
            #expect(window.shownLevels == [0, 1, 2, 0])
            let tree = FolderViewNode.tree(shared.views.all)
            let summaries = [
                ViewsWindowController.summary(tree[0].view),
                ViewsWindowController.summary(tree[0].children[0].view),
                ViewsWindowController.summary(tree[1].view),
            ]
            #expect(summaries[0].path == "~" && summaries[0].tags == ["View", "Sort"] && summaries[0].subfolders)
            #expect(summaries[0].missing == nil)
            #expect(summaries[1].name == "App" && summaries[1].path == "~/Projects/App")
            #expect(summaries[2].name == "Old Scans" && summaries[2].tags == ["Folders First"])
            // Each view's own options kept: a tag a view with all its lines, a line kept alone a tag of its own, or one
            // for them all.
            var some = FolderViewKeeps(view: .icons)
            some.sizes.iconSize = 64
            some.viewer = ViewerKeeps.first
            #expect(ViewsWindowController.tags(some) == ["View", "Icons", "Viewer"])
            some.viewer = ViewerKeeps(background: .black)
            some.sizes[.rows] = PreviewViewKeeps(sidecars: .fold)
            #expect(
                ViewsWindowController.tags(some)
                    == ["View", "Icons", "Preview Rows Sidecar Files", "Viewer Background"])
            let every = FolderViewKeeps(
                view: .icons, columns: FolderViewColumns(visibility: .defaults, order: [], widths: .defaults),
                sizes: ViewSizesKeeps(FolderViewSizes.defaults), viewer: ViewerKeeps.first)
            #expect(ViewsWindowController.tags(every) == ["View", "Each View\u{2019}s Options"])
            #expect(summaries[2].missing == "Not Found")
            #expect(!window.removeButton.isEnabled)

            window.tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            #expect(window.showButton.isEnabled)
            window.pressShow()
            #expect(opened == [home])
            // A folder that isn't there can't be shown, only removed.
            window.tableView.selectRowIndexes(IndexSet(integer: 3), byExtendingSelection: false)
            #expect(!window.showButton.isEnabled)
            window.pressRemove()
            #expect(shared.views.all.map(\.path) == [home, app, app + "/Sources"])
            // The window follows the views however they change: with the home folder's gone, App is at the top.
            window.tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            window.pressRemove()
            #expect(window.shownRows.map(\.path) == [app, app + "/Sources"])
            #expect(window.shownLevels == [0, 1])
        }

        @Test func removeLeavesTheFoldersInsideAndRemoveWithSubfoldersTakesOnlyThoseInsideTheSelected() throws {
            _ = NSApplication.shared
            let shared = SharedFolderViews()
            let paths = [
                "/nowhere/r1", "/nowhere/r1/a", "/nowhere/r1/a/b", "/nowhere/r1/z", "/nowhere/r1x", "/nowhere/r2",
                "/nowhere/r2/c", "/nowhere/r3",
            ]
            shared.update(from: nil) { views in
                for path in paths { views.set(FolderView(path: path, keeps: FolderViewKeeps(view: .list))) }
            }
            let window = ViewsWindowController(views: shared, open: { _ in })
            window.reload()
            func select(_ selected: [String]) {
                let rows = window.shownRows.enumerated().filter { selected.contains($0.element.path) }.map(\.offset)
                window.tableView.selectRowIndexes(IndexSet(rows), byExtendingSelection: false)
            }
            // A folder with nothing customized inside it: Remove with Subfolders has nothing more to do.
            select(["/nowhere/r3"])
            #expect(window.removeButton.isEnabled && !window.removeWithSubfoldersButton.isEnabled)

            // Remove: the folders inside keep theirs, and move up a level.
            select(["/nowhere/r2"])
            #expect(window.removeWithSubfoldersButton.isEnabled)
            window.pressRemove()
            #expect(shared.views.all.map(\.path).contains("/nowhere/r2/c"))
            #expect(!shared.views.all.map(\.path).contains("/nowhere/r2"))

            // Two selected under different roots: each with what is inside it, and nothing above, beside or merely
            // named alike (r1x is not inside r1).
            select(["/nowhere/r1/a", "/nowhere/r2/c"])
            window.pressRemoveWithSubfolders()
            #expect(
                shared.views.all.map(\.path) == ["/nowhere/r1", "/nowhere/r1/z", "/nowhere/r1x", "/nowhere/r3"])
        }

        @Test func escClosesTheFolderViewsWindow() throws {
            _ = NSApplication.shared
            let window = ViewsWindowController(views: SharedFolderViews(), open: { _ in })
            window.window?.orderFront(nil)
            #expect(window.window?.isVisible == true)
            window.window?.cancelOperation(nil)
            #expect(window.window?.isVisible == false)
            window.window?.orderFront(nil)
            let esc = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                    windowNumber: window.window?.windowNumber ?? 0, context: nil, characters: "\u{1b}",
                    charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53))
            window.tableView.keyDown(with: esc)
            #expect(window.window?.isVisible == false)
        }

        @Test func whatIsChangedInFolderCustomizationIsSavedOnlyWithSave() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            tab.setMode(.icons)
            await go(tab, harness, "Alpha")
            let alpha = real(harness, "Alpha")
            // A folder with no view: a Keep box makes one on screen, not saved.
            pane.setFolderViewKeeps(.view, true)
            pane.setFolderViewValue(.view) { $0.setView(.previewGrid) }
            #expect(pane.shownMode == .previewGrid)
            #expect(pane.shownFolderView?.isDraft == true)
            #expect(pane.content.contentShell.pathBarRow.folderViewMark?.changed == true)
            #expect(pane.folderViews.views.own(alpha) == nil)
            #expect(!tab.canPerform(.resetFolderView) && tab.canPerform(.updateFolderView))
            // Revert lets it go.
            tab.perform(.revertFolderView)
            #expect(pane.shownFolderView == nil)
            #expect(pane.shownMode == .icons)

            // Leaving drops it too.
            pane.setFolderViewValue(.view) { $0.setView(.previewGrid) }
            await go(tab, harness, "Beta")
            await go(tab, harness, "Alpha")
            #expect(pane.shownFolderView == nil && pane.shownMode == .icons)

            // Save saves it, Apply to Subfolders with it.
            pane.setFolderViewValue(.view) { $0.setView(.previewGrid) }
            pane.setFolderViewSubfolders(true)
            tab.perform(.updateFolderView)
            let saved = try #require(pane.folderViews.views.own(alpha))
            #expect(saved.keeps.view == .previewGrid && saved.subfolders)
            #expect(pane.shownFolderView?.isOwnSaved == true && pane.shownFolderView?.hasUnsavedChanges == false)

            // Unchecking every box and Apply to Subfolders, then Save, removes it.
            pane.setFolderViewKeeps(.view, false)
            pane.setFolderViewSubfolders(false)
            #expect(pane.folderViews.views.own(alpha) != nil)
            tab.perform(.updateFolderView)
            #expect(pane.folderViews.views.own(alpha) == nil)
            #expect(pane.shownFolderView == nil)
        }

        // Apply to Subfolders with nothing kept is a change only where the folders inside would look different: where
        // a view from above that keeps something is there for them to stop using.
        @Test func applyToSubfoldersWithNothingKeptIsAChangeOnlyUnderAViewFromAboveThatKeepsSomething() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            tab.setMode(.icons)
            await go(tab, harness, "Alpha")
            let alpha = real(harness, "Alpha")
            let inner = real(harness, "Alpha/Inner")

            // Nothing above, nothing kept: it can't be turned on, and trying changes nothing.
            #expect(!pane.canApplyToSubfolders)
            pane.setFolderViewSubfolders(true)
            #expect(pane.shownFolderView == nil)
            #expect(!tab.canPerform(.updateFolderView))

            // With a setting kept it can; unchecking the last setting takes it off again, and nothing is left to save.
            pane.setFolderViewValue(.view) { $0.setView(.previewGrid) }
            #expect(pane.canApplyToSubfolders)
            pane.setFolderViewSubfolders(true)
            #expect(pane.shownFolderView?.shownSubfolders == true)
            pane.setFolderViewKeeps(.view, false)
            #expect(pane.shownFolderView == nil)

            // Alpha keeps Previews for the folders inside: in Inner, keeping nothing and covering its own folders is
            // a change, as they would stop using Alpha's view.
            pane.setFolderViewValue(.view) { $0.setView(.previewGrid) }
            pane.setFolderViewSubfolders(true)
            tab.perform(.updateFolderView)
            #expect(pane.folderViews.views.own(alpha)?.subfolders == true)
            await go(tab, harness, "Alpha/Inner")
            #expect(pane.shownFolderView?.use.own == false)
            pane.setFolderViewKeeps(.view, false)
            #expect(pane.viewStoppedForSubfolders?.path == alpha && pane.canApplyToSubfolders)
            pane.setFolderViewSubfolders(true)
            #expect(pane.shownFolderView?.shownSubfolders == true)
            tab.perform(.updateFolderView)
            let stop = try #require(pane.folderViews.views.own(inner))
            #expect(stop.keeps.isEmpty && stop.subfolders)
            await harness.close()
        }

        @Test func folderCustomizationShowsEachChangeMadeInIt() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            await go(tab, harness, "Alpha")
            let popover = FolderViewPopover(pane: pane, tab: tab, dismiss: {})
            tab.folderViewPopover = popover
            defer { tab.folderViewPopover = nil }
            func control<T: NSView>(_ id: String, as type: T.Type) -> T? {
                func find(_ view: NSView) -> NSView? {
                    if view.accessibilityIdentifier() == id { return view }
                    return view.subviews.lazy.compactMap(find).first
                }
                return find(popover.contentView) as? T
            }
            func says(_ words: String) -> Bool {
                func find(_ view: NSView) -> Bool {
                    (view as? NSTextField)?.stringValue.contains(words) == true || view.subviews.contains(where: find)
                }
                return find(popover.contentView)
            }
            // Nothing kept: the View pop-up is dimmed until its box is checked, by a click as a person makes it; and
            // with nothing to apply, Apply to Subfolders is dimmed and says what it waits for.
            #expect(control("folderViewPopover.view", as: NSPopUpButton.self)?.isEnabled == false)
            #expect(control("folderViewPopover.subfolders", as: NSSwitch.self)?.isEnabled == false)
            #expect(says("Check a setting to have"))
            #expect(control("folderViewPopover.update", as: NSButton.self)?.isEnabled == false)
            let keepView = try #require(control("folderViewPopover.keep.view", as: NSButton.self))
            keepView.performClick(nil)
            #expect(control("folderViewPopover.view", as: NSPopUpButton.self)?.isEnabled == true)
            #expect(control("folderViewPopover.subfolders", as: NSSwitch.self)?.isEnabled == true)
            #expect(says("look the same, unless"))
            #expect(control("folderViewPopover.update", as: NSButton.self)?.isEnabled == true)
            // A value chosen there is shown, and Save saves it.
            let views = try #require(control("folderViewPopover.view", as: NSPopUpButton.self))
            views.selectItem(withTitle: ExplorerViewMode.previewGrid.menuName)
            _ = views.target?.perform(views.action, with: views)
            #expect(pane.shownMode == .previewGrid)
            #expect(
                control("folderViewPopover.view", as: NSPopUpButton.self)?.titleOfSelectedItem
                    == ExplorerViewMode.previewGrid.menuName)
            try #require(control("folderViewPopover.update", as: NSButton.self)).performClick(nil)
            #expect(pane.folderViews.views.own(real(harness, "Alpha"))?.keeps.view == .previewGrid)
            #expect(control("folderViewPopover.update", as: NSButton.self)?.isEnabled == false)
        }

        @Test func resetInFolderCustomizationWaitsForSave() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            tab.setMode(.icons)
            await go(tab, harness, "Alpha")
            tab.setMode(.previewGrid)
            tab.perform(.rememberFolderView)
            let alpha = real(harness, "Alpha")
            pane.clearFolderViewOnScreen()
            // The pane's settings show, and the customization is still saved.
            #expect(pane.shownMode == .icons)
            #expect(pane.folderViews.views.own(alpha) != nil)
            #expect(pane.shownFolderView?.hasUnsavedChanges == true)
            tab.perform(.revertFolderView)
            #expect(pane.shownMode == .previewGrid)
            pane.clearFolderViewOnScreen()
            tab.perform(.updateFolderView)
            #expect(pane.folderViews.views.own(alpha) == nil)
            #expect(pane.shownFolderView == nil && pane.shownMode == .icons)
        }

        // Choosing in Folder View Options the value already on screen is no change: it neither starts keeping the
        // setting nor lights Save, in a folder with a view or without; a value really changed, or a Keep box checked, is.
        @Test func choosingTheValueOnScreenAgainIsNoChange() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            await go(tab, harness, "Alpha")
            #expect(pane.folderView == nil && pane.shownGroupBy == GroupByPreference.none)
            pane.setFolderViewValue(.groupBy) { $0.groupBy = GroupByPreference.none }
            pane.setFolderViewValue(.view) { $0.setView(pane.shownMode) }
            pane.setFolderViewValue(.foldersFirst) { $0.foldersFirst = pane.shownFoldersFirst }
            #expect(pane.folderView == nil)
            // Kept already, the same value again changes nothing either.
            pane.setFolderViewKeeps(.groupBy, true)
            #expect(pane.folderView?.hasUnsavedChanges == true)
            tab.perform(.updateFolderView)
            #expect(pane.folderView?.hasUnsavedChanges == false)
            pane.setFolderViewValue(.groupBy) { $0.groupBy = GroupByPreference.none }
            #expect(pane.folderView?.hasUnsavedChanges == false)
            // Another value is a change.
            pane.setFolderViewValue(.groupBy) { $0.groupBy = .kind }
            #expect(pane.folderView?.hasUnsavedChanges == true)
        }

        /// Folder View Options' panel of each view's options.
        private func panel(_ popover: FolderViewPopover) throws -> ViewOptionsPanel {
            try #require(SheetInput.all(ViewOptionsPanel.self, in: popover.contentView).first)
        }

        // Each view's options show one view at a time, its icon among the six in the toolbar's order: the view on
        // screen's until one is chosen by its icon, then that one, whatever view is chosen after.
        @Test func theViewOnScreensOptionsShowUntilAViewIsChosen() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            await go(tab, harness, "Alpha")
            tab.perform(.rememberFolderView)
            let popover = FolderViewPopover(pane: pane, tab: tab, dismiss: {})
            #expect(FolderViewPopover.everyView == [.groupBy, .sort, .foldersFirst])
            for mode in ExplorerViewMode.menuOrder {
                #expect(
                    SheetInput.control(
                        "folderViewPopover.show.\(ViewOptionsPanel.name(of: mode))", in: popover.contentView) != nil)
            }
            for mode in ExplorerViewMode.menuOrder {
                pane.setFolderViewValue(.view) { $0.setView(mode) }
                popover.refresh()
                #expect(try panel(popover).shown == mode, "\(mode)")
            }
            // Its height is the same whichever view's options show.
            var heights: Set<Double> = []
            for mode in ExplorerViewMode.menuOrder {
                try panel(popover).choose(mode)
                #expect(try panel(popover).shown == mode)
                heights.insert(popover.contentView.frame.height)
            }
            #expect(heights.count == 1)
            // Each view's lines lie inside the panel.
            for setting in ExplorerViewMode.menuOrder {
                try panel(popover).choose(setting)
                let shown = try panel(popover)
                #expect(SheetInput.controlsOutside(shown).isEmpty, "\(setting): \(SheetInput.controlsOutside(shown))")
                // No line stretched over the room left by a view with fewer lines.
                popover.contentView.layoutSubtreeIfNeeded()
                for line in shown.linesForTesting {
                    #expect(abs(line.frame.height - ceil(line.fittingSize.height)) <= 1, "\(setting): \(line.frame)")
                }
            }
            // Chosen by its icon: it stays as the view changes.
            try panel(popover).choose(.previewGrid)
            pane.setFolderViewValue(.view) { $0.setView(.icons) }
            popover.refresh()
            #expect(try panel(popover).shown == .previewGrid)
            await harness.close()
        }

        // A control the keyboard is on is on its new self after the popover is made again: a view's icon, a checkbox.
        @Test func theKeyboardStaysOnItsControlAsThePopoverIsMadeAgain() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            let pane = tab.activePane
            await go(tab, harness, "Alpha")
            tab.perform(.rememberFolderView)
            let popover = FolderViewPopover(pane: pane, tab: tab, dismiss: {})
            // A window of its own, never shown, as the popover's.
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered,
                defer: true)
            window.isReleasedWhenClosed = false
            window.contentView = popover.contentView
            for id in [
                "folderViewPopover.show.previewRows", "folderViewPopover.keepView", "folderViewPopover.keep.view",
            ] {
                guard let control = SheetInput.control(id, in: popover.contentView, as: NSControl.self) else {
                    Issue.record("no \(id)")
                    continue
                }
                window.makeFirstResponder(control)
                control.performClick(nil)
                // As the window does on every change of the pane's folder view.
                popover.refresh()
                let now = try #require(window.firstResponder as? NSControl, "\(id)")
                #expect(now.accessibilityIdentifier() == id)
                #expect(now !== control, "\(id): made again")
            }
        }

        // A view's check and dot are drawn over its icon only: a click there is the icon's.
        @Test func aClickOnAViewsBadgesIsItsIcons() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            let pane = tab.activePane
            await go(tab, harness, "Alpha")
            tab.perform(.rememberFolderView)
            pane.setFolderViewKeeps(FolderViewSetting.options(of: .previewGrid), true)
            let popover = FolderViewPopover(pane: pane, tab: tab, dismiss: {})
            popover.contentView.layoutSubtreeIfNeeded()
            let shown = try panel(popover)
            let icon = try #require(
                SheetInput.control("folderViewPopover.show.previewGrid", in: popover.contentView, as: NSButton.self))
            let badges = shown.badgesForTesting(.previewGrid)
            #expect(badges.count == 3 && badges.contains { !$0.isHidden })
            // The icon's cell in the bar, asked as a click over it asks.
            let cell = try #require(icon.superview)
            let bar = try #require(cell.superview)
            for badge in badges {
                let point = badge.convert(NSPoint(x: badge.bounds.midX, y: badge.bounds.midY), to: bar)
                #expect(cell.hitTest(point) === icon)
            }
        }

        // Every row's name fits whole before its control with its changed dot after it: no name is cut off or wraps,
        // and no dot is drawn smaller to make room.
        @Test func everyRowsNameFitsWithItsDot() {
            for setting in FolderViewSetting.eachView {
                guard let mode = setting.ownView, FolderViewSetting.options(of: mode).count > 1 else { continue }
                #expect(
                    FolderViewPopover.lineIndent + FolderViewPopover.nameRoom(setting.lineTitle)
                        <= FolderViewPopover.linesControlColumn, "\(setting.lineTitle)")
            }
            for title in ["View", "Group By", "Sort By", "Folders First"] {
                #expect(FolderViewPopover.nameRoom(title) <= FolderViewPopover.controlColumn, "\(title)")
            }
            let dot = ViewOptionsControls.changedMark("Saved: Window")
            #expect(dot.fittingSize == NSSize(width: UnsavedDot.diameter, height: UnsavedDot.diameter))
        }

        // "Each View's Options" checked keeps the views not kept yet, with their values on screen, and leaves one kept
        // already as it is on screen, an unsaved change of it included; unchecked, none is kept.
        @Test func eachViewsOptionsBoxKeepsOnlyTheViewsNotKeptYet() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            await go(tab, harness, "Alpha")
            tab.perform(.viewAsPreviewGrid)
            pane.setFolderViewKeeps(.previewGridBackground, true)
            tab.perform(.updateFolderView)
            pane.content.onPreviewLookChanged?(.grid, PreviewLook(caption: .name, background: .black))
            #expect(pane.shownFolderView?.unsaved == [.previewGridBackground])
            let popover = FolderViewPopover(pane: pane, tab: tab, dismiss: {})
            let box = try #require(
                SheetInput.control("folderViewPopover.keep.eachView", in: popover.contentView, as: NSButton.self))
            #expect(box.state == .mixed)
            try SheetInput.click("folderViewPopover.keep.eachView", in: popover.contentView)
            #expect(FolderViewSetting.eachView.allSatisfy { pane.shownFolderView?.shown.keeps($0) == true })
            #expect(pane.shownFolderView?.shown.sizes.previewGrid?.background == .black)
            #expect(pane.shownFolderView?.shown.sizes.iconSize == tab.preferences.iconSize)
            popover.refresh()
            try SheetInput.click("folderViewPopover.keep.eachView", in: popover.contentView)
            #expect(FolderViewSetting.eachView.allSatisfy { pane.shownFolderView?.shown.keeps($0) == false })
            await harness.close()
        }

        // With little room over the status bar, the settings scroll and the buttons stay at the foot; with room, all
        // of it shows. Scrolled, a row opened or a value chosen leaves the settings where they were.
        @Test func folderViewOptionsScrollsWhereItHasNoRoom() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            await go(tab, harness, "Alpha")
            let popover = FolderViewPopover(pane: pane, tab: tab, dismiss: {})
            let whole = popover.contentView.frame.height
            #expect(popover.scrollForTesting?.hasVerticalScroller == false)
            let room = FolderViewPopover.leastRoom + 120
            #expect(whole > room + 60)
            popover.setRoomForTesting(room)
            #expect(popover.contentView.frame.height < whole && popover.contentView.frame.height >= room)
            let scroll = try #require(popover.scrollForTesting)
            #expect(scroll.hasVerticalScroller)
            #expect(SheetInput.control("folderViewPopover.update", in: popover.contentView) != nil)
            scroll.contentView.scroll(to: NSPoint(x: 0, y: 40))
            pane.setFolderViewKeeps(.groupBy, true)
            popover.refresh()
            #expect(popover.scrollForTesting?.contentView.bounds.origin.y == 40)
            // Never less than a few rows' room, however little there is.
            popover.setRoomForTesting(10)
            #expect(popover.contentView.frame.height > FolderViewPopover.leastRoom)
            popover.setRoomForTesting(nil)
            #expect(popover.contentView.frame.height == whole)
            await harness.close()
        }

        // In a preview view, its lines are its size, its captions (what, then where), the background and how sidecars
        // show: chosen there, each is the folder's view's, that line's alone, unsaved until Save, and dimmed while its
        // line isn't kept.
        @Test func previewsHasItsCaptionsAndSidecarsOnLinesOfTheirOwn() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            await go(tab, harness, "Alpha")
            tab.perform(.viewAsPreviewGrid)
            tab.perform(.rememberFolderView)
            let popover = FolderViewPopover(pane: pane, tab: tab, dismiss: {})
            func popUp(_ id: String) throws -> NSPopUpButton {
                try #require(
                    SheetInput.control("folderViewPopover.\(id)", in: popover.contentView) as? NSPopUpButton, "\(id)")
            }
            #expect(try popUp("previewCaptions").titleOfSelectedItem == "Name")
            #expect(try popUp("previewCaptionPlace").titleOfSelectedItem == "Below")
            #expect(try popUp("previewSidecars").titleOfSelectedItem == "Show as Files")
            #expect(try popUp("previewSidecars").isEnabled)
            #expect(try popUp("previewBackground").titleOfSelectedItem == "Window")
            try SheetInput.choose("Black", in: "folderViewPopover.previewBackground", of: popover.contentView)
            #expect(pane.shownKeeps.sizes.previewGrid?.background == .black)
            #expect(pane.shownKeeps.sizes.previewRows?.background == .window)
            #expect(tab.content.pictureBackground == .black)
            popover.refresh()
            try SheetInput.choose(
                "Fold into Pictures", in: "folderViewPopover.previewSidecars", of: popover.contentView)
            #expect(pane.shownKeeps.sizes.previewGrid?.sidecars == .fold)
            #expect(pane.shownKeeps.sizes.previewRows?.sidecars == .files)
            // Preview Grid's alone are changed, each line apart.
            #expect(pane.shownFolderView?.unsaved == [.previewGridBackground, .previewGridSidecars])
            popover.refresh()
            try SheetInput.choose("None", in: "folderViewPopover.previewCaptions", of: popover.contentView)
            popover.refresh()
            #expect(pane.shownKeeps.sizes.previewGrid?.captions?.caption == PreviewCaption.none)
            #expect(
                pane.shownKeeps.sizes.previewRows?.look(over: .init(caption: .details)) == PreviewLooks.defaults.rows)
            // Where nothing shows, there is no place to choose.
            #expect(try !popUp("previewCaptionPlace").isEnabled)
            // A line not kept is dimmed alone.
            pane.setFolderViewKeeps(.previewGridSidecars, false)
            popover.refresh()
            #expect(try !popUp("previewSidecars").isEnabled && popUp("previewBackground").isEnabled)
            // None kept: every line is dimmed.
            pane.setFolderViewKeeps(FolderViewSetting.options(of: .previewGrid), false)
            popover.refresh()
            #expect(
                try !popUp("previewSidecars").isEnabled && !popUp("previewCaptions").isEnabled
                    && !popUp("previewBackground").isEnabled)
            await harness.close()
        }

        // A preview view's size is chosen from its list or typed: a size typed is held to the sizes there are and is
        // the folder's view's once taken; one chosen from the list is taken as the list closes on it; something that is
        // no size, or what is dropped, puts back the size shown.
        @Test func aPreviewSizeIsTypedOrChosen() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            await go(tab, harness, "Alpha")
            tab.perform(.viewAsPreviewGrid)
            tab.perform(.rememberFolderView)
            let popover = FolderViewPopover(pane: pane, tab: tab, dismiss: {})
            func box() throws -> SizeComboBox {
                try #require(
                    SheetInput.control(
                        "folderViewPopover.size.\(pane.shownMode.rawValue)", in: popover.contentView,
                        as: SizeComboBox.self))
            }
            #expect(try box().stringValue == "160 pt" && box().numberOfItems == 15)
            #expect(try box().itemObjectValue(at: 0) as? String == "64 pt")
            try box().stringValue = "250"
            try box().take()
            #expect(pane.shownKeeps.sizes.previewGrid?.size == 248)
            #expect(pane.shownKeeps.sizes.previewRows?.size == 192)
            #expect(pane.shownFolderView?.unsaved == [.previewGridSize])
            popover.refresh()
            // The size between two of the list's is among them.
            #expect(try box().stringValue == "248 pt" && box().numberOfItems == 16)
            try box().stringValue = "big"
            try box().take()
            #expect(try box().stringValue == "248 pt" && pane.shownKeeps.sizes.previewGrid?.size == 248)
            try box().stringValue = "9000 pt"
            try box().revert()
            #expect(try box().stringValue == "248 pt" && pane.shownKeeps.sizes.previewGrid?.size == 248)
            let chosen = try box()
            SheetInput.chooseInSizeList(chosen.indexOfItem(withObjectValue: "320 pt"), of: chosen)
            #expect(await waitUntil { pane.shownKeeps.sizes.previewGrid?.size == 320 })
            // Preview Rows' size is its own.
            tab.perform(.viewAsPreviewRows)
            popover.refresh()
            try panel(popover).choose(ExplorerViewMode.previewRows)
            #expect(try box().stringValue == "192 pt")
            await harness.close()
        }

        // Each line of a view's options says what it keeps, and its dot what is saved: that line's alone.
        @Test func eachViewsLinesSayWhatTheyKeepAndTheirDotsWhatIsSaved() {
            let saved = ViewSizesKeeps(FolderViewSizes.defaults)
            var view = FolderViewOnScreen(
                FolderViewUse(view: FolderView(path: "/a", keeps: FolderViewKeeps(sizes: saved)), own: true))
            view.shown.sizes[.rows]?.size = 320
            #expect(view.unsaved == [.previewRowsSize])
            #expect(FolderViewText.saved(.previewRowsSize, of: view) == "Saved: 192 pt")
            #expect(FolderViewText.value(.previewRowsSize, of: view.shown) == "320 pt")
            #expect(FolderViewText.value(.previewRowsCaptions, of: view.shown) == "None")
            #expect(FolderViewText.value(.previewGridCaptions, of: view.shown) == "Name Below")
            #expect(FolderViewText.value(.icons, of: view.shown) == "64 pt")
            #expect(FolderViewText.value(.compactList, of: view.shown) == "292 pt")
            // A background and sidecars folded are said.
            view.shown.sizes[.grid]?.background = .neutralGrey
            view.shown.sizes[.grid]?.sidecars = .fold
            #expect(FolderViewText.value(.previewGridBackground, of: view.shown) == "Neutral Grey")
            #expect(FolderViewText.value(.previewGridSidecars, of: view.shown) == "Fold into Pictures")
            #expect(view.unsaved == [.previewGridBackground, .previewGridSidecars, .previewRowsSize])
            // One not kept on screen: the dot says it was kept, and what with.
            view.shown.forget(.icons)
            #expect(FolderViewText.saved(.icons, of: view) == "Saved: kept, 64 pt")
            #expect(FolderViewText.saved(.viewerBackground, of: view) == "Saved: not kept")
            // The View with the Viewer says where it closes to.
            var viewer = FolderViewKeeps()
            viewer.setView(.viewer, closingTo: .icons)
            #expect(FolderViewText.value(.view, of: viewer) == "Viewer, closes to Icons")
            var tools = PictureToolsShown()
            tools.filmstrip = true
            tools.histogram = true
            tools.info = true
            tools.navigator = false
            tools.exposureWarnings = false
            let look = ViewerKeeps(background: .black, sidecars: .files, editing: true, pictureTools: tools)
            #expect(
                FolderViewText.viewer(look).hasPrefix("on Black \u{00B7} sidecars as files \u{00B7} Edit \u{00B7} "))
            #expect(FolderViewText.viewer(look, follows: false).contains("own selection"))
            #expect(FolderViewText.viewer(ViewerKeeps(editing: false)) == "Read")
            viewer.viewer = ViewerKeeps(pictureTools: tools)
            // Filmstrip, Histogram, Info over Picture and Sync: counted.
            #expect(FolderViewText.value(.pictureTools, of: viewer) == "4 picture tools")
            #expect(FolderViewText.value(.viewerEditing, of: viewer).isEmpty)
            // The pointer tool is a line of its own, named where there is one; the picture tools leave it out.
            #expect(!FolderViewText.viewer(look).contains("Zoom"))
            tools.pointer = .zoom
            viewer.viewer = ViewerKeeps(tools: tools)
            #expect(FolderViewText.value(.pictureTools, of: viewer) == "4 picture tools")
            #expect(FolderViewText.value(.pointerTool, of: viewer) == "Zoom")
            #expect(FolderViewText.viewer(viewer.viewer ?? ViewerKeeps()).hasSuffix("\u{00B7} Zoom Tool"))
            // How RAW files show, by the pull-down's title.
            viewer.viewer = ViewerKeeps(rawFiles: RawFilesOptions(show: .rawOnly, savedEdits: true))
            #expect(FolderViewText.value(.rawFiles, of: viewer) == "RAW Only \u{00B7} Edits")
            #expect(FolderViewText.value(.pointerTool, of: viewer).isEmpty)
        }

        // A size typed and not taken yet is taken as another view's options are chosen, as a button takes it: the
        // popover is made again then, and the field it was typed in goes.
        @Test func aTypedSizeIsTakenAsAnotherViewIsChosen() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            await go(tab, harness, "Alpha")
            tab.perform(.viewAsPreviewGrid)
            tab.perform(.rememberFolderView)
            let popover = FolderViewPopover(pane: pane, tab: tab, dismiss: {})
            // In a window of its own, never shown, so its field can be typed in.
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered,
                defer: true)
            window.isReleasedWhenClosed = false
            window.contentView = popover.contentView
            defer { window.close() }
            let box = try #require(
                SheetInput.control("folderViewPopover.size.previewGrid", in: popover.contentView, as: SizeComboBox.self)
            )
            SheetInput.focus(box, in: window)
            try SheetInput.type("250", in: window)
            #expect(box.isEditing && pane.shownKeeps.sizes.previewGrid?.size == 160)
            try #require(SheetInput.all(ViewOptionsPanel.self, in: popover.contentView).first).choose(.previewRows)
            #expect(pane.shownKeeps.sizes.previewGrid?.size == 248)
            #expect(SheetInput.all(ViewOptionsPanel.self, in: popover.contentView).first?.shown == .previewRows)
            #expect(pane.shownFolderView?.unsaved == [.previewGridSize])
            await harness.close()
        }

        // A size typed is read with or without "pt"; what is no number is no size.
        @Test func aTypedSizeIsReadInPoints() {
            #expect(SizeComboBox.points("176") == 176 && SizeComboBox.points(" 176 pt ") == 176)
            #expect(SizeComboBox.points("176pt") == 176 && SizeComboBox.points("176 PT") == 176)
            #expect(SizeComboBox.points("big") == nil && SizeComboBox.points("") == nil)
            #expect(SizeComboBox.points("inf") == nil && SizeComboBox.points("nan") == nil)
        }

        @Test func theSizeIsChosenFromEveryStepAndPreviewsFromEveryFourthStep() {
            // The Previews view's, every fourth step, and the size on screen between them.
            let previews = FolderViewPopover.sizeChoices(.previewGrid, current: 168).map(\.value)
            #expect(previews == [64, 96, 128, 160, 168, 192, 224, 256, 288, 320, 352, 384, 416, 448, 480, 512])
            #expect(FolderViewPopover.sizeChoices(.previewRows, current: 192).first?.title == "64 pt")
            let icons = FolderViewPopover.sizeChoices(.icons, current: 64)
            #expect(icons.first?.value == 32 && icons.last?.value == 128 && icons.count == 13)
            // A width between two steps (the Compact List's default) is among them.
            let widths = FolderViewPopover.sizeChoices(.list, current: 292).map(\.value)
            #expect(widths.contains(292) && widths.first == 160 && widths.last == 600)
            #expect(FolderViewPopover.sizeChoices(.details, current: 0).isEmpty)
        }

        /// The widths of every column as a drag reports them, Name at `name`.
        private func draggedWidths(name: Double) -> [DetailColumn: Double] {
            var widths: [DetailColumn: Double] = [:]
            for key in DetailColumnKey.allCases {
                widths[DetailColumn(rawValue: key.rawValue) ?? .name] = Double(DetailColumnWidths.defaults[key])
            }
            widths[.name] = name
            return widths
        }

        /// A second tab on the first one's folder, with its services, once it has read its folder.
        private func secondTab(of first: MainWindowController, _ harness: ExplorerHarness) async throws
            -> MainWindowController
        {
            let group = try #require(first.group)
            group.duplicateTab(first)
            #expect(await waitUntil { group.tabs.count == 2 })
            let second = group.tabs[1]
            second.servicesOverride = first.servicesOverride
            // Its first folder shown: a folder opened before that would be replaced by it.
            #expect(await waitUntil { second.activePane.hasShownFolder && !second.isNavigating })
            harness.services.folderViews.onChanged = { [weak first, weak second] _ in
                first?.folderViewsChanged()
                second?.folderViewsChanged()
            }
            return second
        }

        // Reading a view checks its widths and sizes against their limits. What a drag, the slider and the size
        // commands leave in a view is within them already, at the least and at the greatest too, so the file read
        // back holds the views as they were saved.
        @Test func theWidthsAndSizesTheWindowSavesAreReadBackAsTheyWere() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _) = try await harness.openList()
            let pane = tab.activePane
            // Set before the folder keeps them, far past the limits and between two points.
            await go(tab, harness, "Alpha")
            var widths = draggedWidths(name: 5000.4)
            widths[.size] = 1
            widths[.kind] = 152.5
            widths[.permissions] = 5000
            tab.content.onColumnWidthsChanged?(widths)
            tab.perform(.viewAsIcons)
            tab.content.iconSizeChanged(37, save: true)
            tab.perform(.viewAsList)
            tab.content.compactListWidthChanged(601.4, save: true)
            tab.perform(.rememberFolderView)
            // And in a folder that keeps them, where they are the view's own.
            await go(tab, harness, "Beta")
            tab.perform(.viewAsDetails)
            tab.perform(.rememberFolderView)
            widths[.name] = 0
            tab.content.onColumnWidthsChanged?(widths)
            tab.perform(.viewAsIcons)
            tab.content.iconSizeChanged(1000, save: true)
            tab.perform(.viewAsList)
            tab.content.compactListWidthChanged(3, save: true)
            tab.perform(.increaseSize)
            tab.perform(.updateFolderView)

            let views = pane.folderViews.views
            let alpha = try #require(views.own(real(harness, "Alpha"))?.keeps)
            #expect(alpha.columns?.widths.name == 1000 && alpha.columns?.widths.size == 60)
            #expect(alpha.sizes.iconSize == 40 && alpha.sizes.compactListWidth == 600)
            let beta = try #require(views.own(real(harness, "Beta"))?.keeps)
            #expect(beta.columns?.widths.name == 140)
            #expect(beta.sizes.iconSize == 128 && beta.sizes.compactListWidth == 200)
            #expect(try FolderViews.read(Data(views.serialize().utf8)) == views)
            await harness.close()
        }

        // What a pane changed of the app's columns (what a pane with nothing to copy starts from) goes back at Remember
        // only where nobody changed it since. A width set here and then set again in another tab stays as that tab set
        // it; and a column shown here, then hidden and shown again in another tab, stays shown: it is as this pane left
        // it, but it was that tab that showed it last. The other tab's changes are its own: this pane doesn't show them.
        @Test func whatAnotherTabChangedSinceStaysThoughItIsAsThisPaneLeftIt() async throws {
            let harness = try ExplorerHarness.windowless()
            let (first, _) = try await harness.openList()
            await go(first, harness, "Alpha")
            let second = try await secondTab(of: first, harness)
            let pane = first.activePane
            let alpha = real(harness, "Alpha")
            #expect(first.preferences.detailColumnWidths.name == 320 && !first.preferences.detailColumns.permissions)

            first.content.onColumnWidthsChanged?(draggedWidths(name: 400))
            second.content.onColumnWidthsChanged?(draggedWidths(name: 500))
            first.toggleColumn(.permissions, in: pane)
            // The second shows it in its own pane, hides it, and shows it again.
            second.toggleColumn(.permissions, in: second.activePane)
            second.toggleColumn(.permissions, in: second.activePane)
            #expect(!first.preferences.detailColumns.permissions)
            #expect(pane.shownPreferences(first.preferences).detailColumns.permissions)
            second.toggleColumn(.permissions, in: second.activePane)
            #expect(first.preferences.detailColumns.permissions)
            // Shown here and left alone elsewhere: this one is the pane's to put back.
            first.toggleColumn(.created, in: pane)

            first.perform(.rememberFolderView)
            let kept = try #require(pane.folderViews.views.own(alpha)?.keeps.columns)
            #expect(kept.widths.name == 400 && kept.visibility.permissions && kept.visibility.created)
            #expect(first.preferences.detailColumnWidths.name == 500)
            #expect(first.preferences.detailColumns.permissions)
            #expect(!first.preferences.detailColumns.created)
            // The pane's own width is the one it came in with.
            #expect(pane.viewSizes?.detailColumnWidths.name == 320)
            await harness.close()
        }

        // A preview view's captions and background changed here go back on their own as the folder comes to keep
        // each: the captions kept and saved first leave the background the pane's to put back when it is kept later.
        @Test func theCaptionsAndTheBackgroundGoBackEachOnItsOwn() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            await go(tab, harness, "Alpha")
            tab.perform(.viewAsPreviewGrid)
            let carried = tab.preferences.previewLooks[.grid]
            #expect(carried.caption != .details && carried.background != .black)
            pane.content.onPreviewLookChanged?(.grid, PreviewLook(caption: .details, background: .black))
            #expect(tab.preferences.previewLooks[.grid].background == .black)
            pane.setFolderViewKeeps(.previewGridCaptions, true)
            tab.perform(.updateFolderView)
            #expect(PreviewCaptions(tab.preferences.previewLooks[.grid]) == PreviewCaptions(carried))
            #expect(tab.preferences.previewLooks[.grid].background == .black)
            pane.setFolderViewKeeps(.previewGridBackground, true)
            tab.perform(.updateFolderView)
            #expect(tab.preferences.previewLooks[.grid] == carried)
            let kept = try #require(pane.folderViews.views.own(real(harness, "Alpha"))?.keeps.sizes.previewGrid)
            #expect(kept.captions?.caption == .details && kept.background == .black)
            await harness.close()
        }

        // Reset Columns in a folder with no view is a change of every folder's columns, as any other made there:
        // once the folder keeps its columns, they are the first columns for it alone, and every other folder has
        // back the columns, the order and the widths the pane came in with.
        @Test func resetColumnsThenRememberGivesEveryOtherFolderItsColumnsBack() async throws {
            let harness = try ExplorerHarness.windowless()
            let (tab, _) = try await harness.openList()
            let pane = tab.activePane
            await go(tab, harness, "Beta")
            tab.toggleColumn(.lastOpened, in: pane)
            tab.content.onColumnWidthsChanged?(draggedWidths(name: 444))
            tab.moveColumn(.size, by: -1, in: pane)
            let carried = tab.preferences
            #expect(carried.detailColumnOrder != AppPreferenceLimits.defaultDetailColumnOrder)

            await go(tab, harness, "Alpha")
            tab.resetColumns(in: pane)
            #expect(tab.preferences.detailColumns == .defaults && tab.preferences.detailColumnWidths == .defaults)
            tab.perform(.rememberFolderView)
            let kept = try #require(pane.folderViews.views.own(real(harness, "Alpha"))?.keeps.columns)
            #expect(
                kept
                    == FolderViewColumns(
                        visibility: .defaults, order: AppPreferenceLimits.defaultDetailColumnOrder, widths: .defaults))
            #expect(tab.preferences.detailColumns == carried.detailColumns)
            #expect(tab.preferences.detailColumnOrder == carried.detailColumnOrder)
            #expect(tab.preferences.detailColumnWidths == carried.detailColumnWidths)
            #expect(pane.viewSizes?.detailColumnWidths.name == 444)
            await go(tab, harness, "Beta")
            #expect(pane.columns(from: tab.preferences).columns.contains(.lastOpened))
            await harness.close()
        }

        // A tab in the background whose folder is renamed is read at the new place when it is next shown, and its view
        // went there first: the folder shows it, and the pane's settings count from that arrival.
        @Test func aBackgroundTabThatFollowsARenamedFolderShowsTheFoldersView() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            await go(tab, harness, "Alpha")
            tab.setMode(.previewGrid)
            tab.perform(.rememberFolderView)
            await go(tab, harness, "Beta")
            tab.setMode(.details)
            await go(tab, harness, "Alpha")
            #expect(pane.shownMode == .previewGrid)

            let alpha = real(harness, "Alpha")
            let renamed = real(harness, "") + "/Alpha2"
            try FileManager.default.moveItem(atPath: alpha, toPath: renamed)
            let moves = [PathMove(from: alpha, to: renamed)]
            harness.services.folderViews.followMoves(moves)
            tab.folderViewsChanged()
            tab.takePlace(ExplorerTabs.followMovedItems(tab.snapshot, moves))
            #expect(pane.stale)
            pane.ensureLoaded()
            #expect(await waitUntil { !pane.stale && !tab.isNavigating && pane.shownFolderPath == renamed })
            #expect(pane.shownFolderView?.use.own == true)
            #expect(pane.shownFolderView?.use.view.path == renamed)
            #expect(pane.shownMode == .previewGrid && pane.content.mode == .previewGrid)
            #expect(pane.content.contentShell.pathBarRow.folderViewMark?.whose == .own)
            // Save from there adds to the folder's view, and doesn't put a new one in its place.
            pane.setFolderViewKeeps(.foldersFirst, true)
            tab.perform(.updateFolderView)
            #expect(pane.folderViews.views.own(renamed)?.keeps.view == .previewGrid)
            #expect(pane.folderViews.views.own(renamed)?.keeps.foldersFirst != nil)
            await harness.close()
        }

        // A tab in the background sent elsewhere (its disk went) shows the folder it was sent to as that folder is,
        // not under the view of the folder it was on.
        @Test func aBackgroundTabSentToAnotherFolderLeavesTheViewOfTheOneItWasOn() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            tab.setMode(.details)
            await go(tab, harness, "Alpha")
            tab.setMode(.previewGrid)
            tab.perform(.rememberFolderView)
            #expect(pane.shownMode == .previewGrid && pane.viewMode == .details)

            let alpha = real(harness, "Alpha")
            let beta = real(harness, "Beta")
            tab.takePlace(
                ExplorerTabs.leaveUnmountedDisks(
                    tab.snapshot, unmounted: [alpha], homePath: beta, volumeRoot: { $0 == alpha ? alpha : "/" }))
            #expect(pane.stale)
            pane.ensureLoaded()
            #expect(await waitUntil { !pane.stale && !tab.isNavigating && pane.shownFolderPath == beta })
            #expect(pane.shownFolderView == nil)
            #expect(pane.shownMode == .details && pane.content.mode == .details)
            #expect(pane.content.contentShell.pathBarRow.folderViewMark?.whose == .noView)
            await harness.close()
        }

        // With no folder on screen there is none to customize: the status bar's symbol goes, Folder View Options
        // doesn't open, and Update, Revert and Reset leave the view of the folder let go of as it is saved.
        @Test func withNoFolderOnScreenTheSymbolGoesAndNothingActsOnTheFolderLetGoOf() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            await go(tab, harness, "Alpha")
            tab.setMode(.details)
            tab.perform(.rememberFolderView)
            tab.setMode(.icons)
            let alpha = real(harness, "Alpha")
            let bar = pane.content.contentShell.pathBarRow
            #expect(bar.folderViewMark?.changed == true)
            // Folder View Options, open as the folder is let go of, closes with the symbol.
            tab.folderViewPopover = FolderViewPopover(pane: pane, tab: tab, dismiss: {})

            pane.showNoFolder()
            #expect(tab.folderViewPopover == nil)
            #expect(bar.folderViewMark == nil)
            #expect(bar.folderViewButton.isHidden)
            bar.onFolderViewClick(bar.folderViewButton)
            #expect(tab.folderViewPopover == nil)
            tab.showFolderViewPopover(for: pane, from: nil)
            #expect(tab.folderViewPopover == nil)
            tab.closeFolderViewPopover()
            tab.perform(.updateFolderView)
            #expect(pane.folderViews.views.own(alpha)?.keeps.view == .details)
            pane.updateFolderView()
            #expect(pane.folderViews.views.own(alpha)?.keeps.view == .details)
            tab.perform(.revertFolderView)
            #expect(pane.folderView?.shown.view == .icons)
            tab.perform(.resetFolderView)
            pane.resetFolderView()
            #expect(pane.folderViews.views.own(alpha)?.keeps.view == .details)
            await harness.close()
        }

        // Escape closes Folder View Options and the keyboard goes back to the pane that had it before it opened, the
        // list or the tree. The popover, a window of its own, held it meanwhile; here the window's keyboard is let go
        // of to stand for that.
        @Test func escapeGivesTheKeyboardBackToThePaneThatHadIt() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            await go(tab, harness, "Alpha")
            let window = try #require(tab.window)
            let escape = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                    windowNumber: window.windowNumber, context: nil, characters: "\u{1b}",
                    charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53))
            for focus in [ExplorerPane.content, .tree] {
                if focus == .tree { tab.perform(.focusTreePane) } else { tab.content.focusList() }
                #expect(tab.focusedPane == focus)
                pane.content.contentShell.pathBarRow.onFolderViewClick(
                    pane.content.contentShell.pathBarRow.folderViewButton)
                #expect(tab.folderViewPopover != nil)
                window.makeFirstResponder(nil)
                #expect(tab.focusedPane == nil)
                #expect(WindowEventRouting.intercept(escape, in: window))
                #expect(tab.folderViewPopover == nil)
                #expect(tab.focusedPane == focus)
            }
            await harness.close()
        }

        // A view is found by its folder's real path: a folder moved into a folder named through a link has its view
        // under where it really is, and every view inside it too.
        @Test func aFolderMovedIntoAFolderNamedThroughALinkKeepsItsView() throws {
            let folder = try TemporaryDirectory(prefix: "filetrail-folder-views")
            defer { folder.remove() }
            let root = FolderIdentity.realPath(folder.path)
            let files = FileManager.default
            try files.createDirectory(atPath: root + "/Alpha/Inner", withIntermediateDirectories: true)
            try files.createDirectory(atPath: root + "/Beta", withIntermediateDirectories: true)
            try files.createSymbolicLink(atPath: root + "/Link", withDestinationPath: root + "/Beta")
            let shared = SharedFolderViews()
            shared.update(from: nil) {
                $0.set(FolderView(path: root + "/Alpha", keeps: FolderViewKeeps(view: .icons)))
                $0.set(FolderView(path: root + "/Alpha/Inner", keeps: FolderViewKeeps(view: .details)))
            }
            try files.moveItem(atPath: root + "/Alpha", toPath: root + "/Beta/Alpha")
            shared.followMoves([PathMove(from: root + "/Alpha", to: root + "/Link/Alpha")])
            #expect(shared.views.all.map(\.path) == [root + "/Beta/Alpha", root + "/Beta/Alpha/Inner"])
            #expect(shared.use(for: root + "/Beta/Alpha")?.view.keeps.view == .icons)
            #expect(shared.use(for: root + "/Beta/Alpha/Inner")?.view.keeps.view == .details)
        }

        // The disk is asked where a folder really is only when a view goes with it: a move that carries none asks
        // nothing, and one that carries several asks once.
        @Test func onlyAMoveThatCarriesAViewAsksTheDiskWhereItWent() {
            var asked: [String] = []
            let shared = SharedFolderViews(realPath: {
                asked.append($0)
                return $0 == "/b/Pictures" ? "/real/Pictures" : $0
            })
            shared.update(from: nil) {
                $0.set(FolderView(path: "/a/Pictures", subfolders: true, keeps: FolderViewKeeps(view: .previewGrid)))
                $0.set(FolderView(path: "/a/Pictures/Scans", keeps: FolderViewKeeps(view: .details)))
            }
            shared.followMoves([PathMove(from: "/a/Music", to: "/b/Music"), PathMove(from: "/a/Movies", to: "/b/M")])
            #expect(asked.isEmpty)
            _ = shared.use(for: "/a/Pictures/Scans")
            #expect(asked.isEmpty)
            shared.followMoves([
                PathMove(from: "/a/Music", to: "/b/Music"), PathMove(from: "/a/Pictures", to: "/b/Pictures"),
            ])
            #expect(asked == ["/b/Pictures"])
            #expect(shared.views.all.map(\.path) == ["/real/Pictures", "/real/Pictures/Scans"])
        }

        // A batch rename hands names along (1 to 2, 2 to 3) or swaps them: each folder's view goes where that folder
        // went, and none is carried on by the move of the folder whose name it took.
        @Test func foldersThatPassTheirNamesAlongOrSwapThemEachKeepTheirOwnView() {
            let shared = SharedFolderViews()
            shared.update(from: nil) {
                $0.set(FolderView(path: "/d/A1", keeps: FolderViewKeeps(view: .icons)))
                $0.set(FolderView(path: "/d/A2", keeps: FolderViewKeeps(view: .details)))
            }
            shared.followMoves([PathMove(from: "/d/A1", to: "/d/A2"), PathMove(from: "/d/A2", to: "/d/A3")])
            #expect(shared.views.all.map(\.path) == ["/d/A2", "/d/A3"])
            #expect(shared.views.own("/d/A2")?.keeps.view == .icons)
            #expect(shared.views.own("/d/A3")?.keeps.view == .details)

            shared.followMoves([PathMove(from: "/d/A2", to: "/d/A3"), PathMove(from: "/d/A3", to: "/d/A2")])
            #expect(shared.views.own("/d/A3")?.keeps.view == .icons)
            #expect(shared.views.own("/d/A2")?.keeps.view == .details)
        }

        // What is changed in Folder View Options in a folder with no view waits for Save: a view saved or removed
        // for some other folder meanwhile leaves it on screen.
        @Test func anUnsavedViewOfAFolderWithNoneStaysWhenAnotherFoldersViewChanges() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await harness.open()
            let pane = tab.activePane
            tab.setMode(.icons)
            await go(tab, harness, "Alpha")
            pane.setFolderViewKeeps(.view, true)
            #expect(pane.folderView?.isDraft == true)
            pane.folderViews.update(from: nil) {
                $0.set(FolderView(path: "/x", keeps: FolderViewKeeps(view: .details)))
            }
            tab.folderViewsChanged()
            #expect(pane.folderView?.isDraft == true)
            #expect(pane.folderView?.shown.view == .icons && pane.folderView?.hasUnsavedChanges == true)
            #expect(pane.content.contentShell.pathBarRow.folderViewMark?.changed == true)
            pane.folderViews.update(from: nil) { $0.remove("/x") }
            tab.folderViewsChanged()
            #expect(pane.folderView?.isDraft == true)

            // The folder given a view of its own meanwhile: that is the one it uses, with what is changed here.
            let alpha = real(harness, "Alpha")
            pane.folderViews.update(from: nil) {
                $0.set(FolderView(path: alpha, keeps: FolderViewKeeps(foldersFirst: false)))
            }
            tab.folderViewsChanged()
            #expect(pane.folderView?.isOwnSaved == true)
            #expect(pane.folderView?.shown.view == .icons && pane.folderView?.unsaved == [.view])
            await harness.close()
        }
    }
}
