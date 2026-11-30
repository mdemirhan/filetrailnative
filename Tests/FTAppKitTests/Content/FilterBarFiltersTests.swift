// The filter bar's filters in a pane: a name added stays in every folder, typing opens the bar and its end closes it,
// hiding keeps the choices, the menus list the whole folder and count what choosing would leave
import AppKit
import FTFileSystem
import FTFoundation
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct FilterBarFiltersTests {
        /// Desk: two screenshots, a note and Projects (a screenshot, a plan and Archive).
        private func desk(_ harness: ExplorerHarness) throws -> String {
            let desk = harness.folder.url.appendingPathComponent("Desk")
            let projects = desk.appendingPathComponent("Projects")
            try FileManager.default.createDirectory(
                at: projects.appendingPathComponent("Archive"), withIntermediateDirectories: true)
            for (folder, name) in [
                (desk, "Screenshot 09.12.png"), (desk, "Screenshot 10.02.png"), (desk, "notes.md"),
                (projects, "Screenshot 11.31.png"), (projects, "plan.md"),
            ] {
                try "x".write(to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8)
            }
            let path = desk.path
            guard let resolved = realpath(path, nil) else { return path }
            defer { free(resolved) }
            return String(cString: resolved)
        }

        private func names(_ tab: MainWindowController) -> [String] { tab.content.entries.map(\.name) }

        private func type(_ text: String, _ content: ContentPaneController) {
            for letter in text { content.applyFilterKey(.type(String(letter))) }
        }

        private func arrived(_ pane: BrowserPane) async {
            #expect(await waitUntil { pane.loaded && pane.hasShownFolder && !pane.isNavigating })
            await settle()
        }

        private func rows(_ tab: MainWindowController, _ group: FilterGroup) -> [String: Int] {
            Dictionary(uniqueKeysWithValues: tab.content.filterMenuRows(group).map { ($0.value.title, $0.count) })
        }

        @Test func addingTheNameTypedKeepsWhatIsOnScreenAndTheBar() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open(try desk(harness))
            #expect(await waitUntil { tab.content.entries.count == 4 })
            #expect(!tab.canPerform(.togglePinFilter))
            #expect(!tab.content.container.filterBar.isShowingFilter)

            type("scr", tab.content)
            #expect(names(tab) == ["Screenshot 09.12.png", "Screenshot 10.02.png"])
            #expect(tab.canPerform(.togglePinFilter))
            #expect(tab.content.container.filterBar.isShowingFilter)

            tab.perform(.togglePinFilter)
            #expect(tab.content.paneFilters.names == [NameFilter(text: "scr", mode: .fuzzy)])
            #expect(tab.content.filter.isEmpty)
            // The name matches folders as it did while typed: nothing on screen changes.
            #expect(names(tab) == ["Screenshot 09.12.png", "Screenshot 10.02.png"])
            #expect(tab.menuState.filterBarShown)
            #expect(tab.content.container.filterBar.isShowingFilter)
            // Esc has no name to clear and leaves the bar's filters.
            tab.content.applyFilterKey(.clear)
            #expect(names(tab).count == 2)
        }

        @Test func typingOpensTheBarAndItsEndClosesItUnlessSomethingIsChosen() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open(try desk(harness))
            #expect(await waitUntil { tab.content.entries.count == 4 })
            let bar = tab.content.container.filterBar

            type("n", tab.content)
            #expect(bar.isShowingFilter)
            tab.content.applyFilterKey(.clear)
            #expect(!bar.isShowingFilter)
            type("n", tab.content)
            tab.content.applyFilterKey(.erase)
            #expect(!bar.isShowingFilter)

            // Text chosen in Kind, then the bar hidden: nothing filters, and the choice is kept.
            tab.perform(.toggleFilterBar)
            #expect(bar.isShowingFilter)
            tab.content.toggleFilterValue(FilterValue.category(.text).id, in: .category)
            #expect(names(tab) == ["notes.md"])
            tab.perform(.toggleFilterBar)
            #expect(!bar.isShowingFilter)
            #expect(names(tab).count == 4)
            #expect(tab.content.paneFilters.hasChoices)

            // Typing brings the bar back with its choice on, and it stays when the name ends.
            type("n", tab.content)
            #expect(bar.isShowingFilter)
            #expect(names(tab) == ["notes.md"])
            tab.content.applyFilterKey(.clear)
            #expect(bar.isShowingFilter)
            #expect(names(tab) == ["notes.md"])
        }

        @Test func aNameAddedFollowsThePaneAndATypedOneEndsWithItsFolder() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let path = try desk(harness)
            let tab = try await harness.open(path)
            #expect(await waitUntil { tab.content.entries.count == 4 })
            type("scr", tab.content)
            tab.perform(.togglePinFilter)

            await tab.activePane.navigate(to: path + "/Projects", cause: .command)
            #expect(tab.content.paneFilters.names.first?.text == "scr")
            // Archive's name doesn't match: a name filters folders too.
            #expect(names(tab) == ["Screenshot 11.31.png"])

            tab.perform(.goBack)
            await arrived(tab.activePane)
            #expect(tab.shownFolderPath == path)
            #expect(names(tab) == ["Screenshot 09.12.png", "Screenshot 10.02.png"])

            // A name typed and not added ends with its folder, and the bar typing opened goes with it.
            tab.perform(.clearFilters)
            tab.perform(.toggleFilterBar)
            #expect(!tab.content.container.filterBar.isShowingFilter)
            type("scr", tab.content)
            await tab.activePane.navigate(to: path + "/Projects", cause: .command)
            #expect(tab.content.filter.isEmpty)
            #expect(!tab.content.container.filterBar.isShowingFilter)
            #expect(names(tab).count == 3)
        }

        @Test func eachPaneHasItsOwnBar() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let path = try desk(harness)
            let tab = try await harness.open(path)
            #expect(await waitUntil { tab.content.entries.count == 4 })
            let left = tab.activePane
            type("scr", left.content)
            tab.perform(.togglePinFilter)

            let right = tab.openSecondPane(at: path + "/Projects")
            await arrived(right)
            harness.layout(tab)
            #expect(right.content.paneFilters == PaneFilters())
            #expect(right.content.entries.count == 3)

            tab.perform(.swapPanes)
            #expect(tab.panes.first === right)
            #expect(left.content.paneFilters.names.first?.text == "scr")
            tab.focusPane(right)
            #expect(!tab.menuState.filterBarShown)
            #expect(!tab.canPerform(.togglePinFilter))
            #expect(!tab.canPerform(.clearFilters))
            tab.focusPane(left)
            #expect(tab.menuState.filterBarShown)
            #expect(tab.canPerform(.clearFilters))

            // A pane opened on the active pane's own folder is a copy of it, its bar included, as Duplicate Tab copies.
            tab.activate(right)
            tab.closePane()
            let copy = tab.openSecondPane(at: path)
            await arrived(copy)
            #expect(copy.content.paneFilters == left.content.paneFilters)
        }

        // An item the bar hides that is to be shown (selected here) hides the bar's filters, kept; shown again, they
        // hide it, and it leaves the selection.
        @Test func showingAnItemTheBarHidesHidesTheBarAndShowingItAgainLetsGoOfIt() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let path = try desk(harness)
            let tab = try await harness.open(path)
            #expect(await waitUntil { tab.content.entries.count == 4 })
            type("scr", tab.content)
            tab.perform(.togglePinFilter)

            tab.content.select(paths: [path + "/notes.md"])
            #expect(!tab.content.paneFilters.isShown)
            #expect(tab.content.paneFilters.hasChoices)
            #expect(tab.content.selection.paths == [path + "/notes.md"])
            #expect(names(tab).count == 4)

            tab.perform(.toggleFilterBar)
            #expect(names(tab).count == 2)
            #expect(tab.content.selection.paths.isEmpty)

            tab.perform(.clearFilters)
            #expect(!tab.content.paneFilters.hasChoices)
            #expect(tab.content.container.filterBar.isShowingFilter)
            #expect(names(tab).count == 4)
        }

        @Test func theMenusListTheWholeFolderAndCountWhatChoosingWouldLeave() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open(try desk(harness))
            #expect(await waitUntil { tab.content.entries.count == 4 })
            tab.perform(.toggleFilterBar)
            #expect(rows(tab, .category) == ["Folders": 1, "Pictures": 2, "Text": 1])
            #expect(tab.content.filterMenuRows(.fileExtension).map(\.value.title) == ["md", "png"])
            // The folder is counted as every item is.
            #expect(rows(tab, .date) == ["Today": 4])

            // A name typed changes the counts, not which values are listed.
            type("scr", tab.content)
            #expect(rows(tab, .category) == ["Folders": 0, "Pictures": 2, "Text": 0])

            // A value chosen in a folder that has none is listed, with no items.
            tab.content.applyFilterKey(.clear)
            tab.content.toggleFilterValue(FilterValue.fileExtension("pdf").id, in: .fileExtension)
            let missing = tab.content.filterMenuRows(.fileExtension).last
            #expect(missing?.isMissing == true && missing?.isChosen == true && missing?.count == 0)
            // A folder has no extension: it goes too.
            #expect(names(tab).isEmpty)
        }

        @Test func theFolderIsReadWithItsTagsWhileTheBarShows() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let path = try desk(harness)
            try FinderTags.write([FinderTag(name: "Red", color: .red)], to: path + "/notes.md")
            try FinderTags.write([FinderTag(name: "Work", color: nil)], to: path + "/Screenshot 09.12.png")
            let tab = try await harness.open(path)
            #expect(await waitUntil { tab.content.entries.count == 4 })
            #expect(tab.content.listed.allSatisfy { $0.tagNames == nil })

            tab.perform(.toggleFilterBar)
            #expect(await waitUntil { tab.content.listed.allSatisfy { $0.tagNames != nil } })
            #expect(rows(tab, .tags) == ["Work": 1, "Red": 1, "No Tags": 2])
            tab.content.toggleFilterValue(FilterValue.tag("Red").id, in: .tags)
            // Projects, untagged, goes as a file without Red does.
            #expect(names(tab) == ["notes.md"])
        }

        @Test func duplicateTabKeepsTheBarAndANewTabStartsWithout() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let path = try desk(harness)
            let tab = try await harness.open(path)
            #expect(await waitUntil { tab.content.entries.count == 4 })
            type("scr", tab.content)
            tab.perform(.togglePinFilter)

            #expect(tab.activePane.liveView?.paneFilters?.names.first?.text == "scr")
            let snapshot = tab.snapshot
            #expect(ExplorerTabs.newTab(from: snapshot).view?.paneFilters == nil)
        }

        // The bar is saved with its pane at quit, each pane's its own, and comes back as it was, before the folder is
        // read (the file read back: `PaneFiltersTests`); a new window from the tab starts without one.
        @Test func theBarIsKeptAtQuitWithEachPane() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let path = try desk(harness)
            let tab = try await harness.open(path)
            #expect(await waitUntil { tab.content.entries.count == 4 })
            let right = tab.openSecondPane(at: path + "/Projects")
            await arrived(right)
            tab.activate(tab.panes[0])
            type("scr", tab.content)
            tab.perform(.togglePinFilter)
            tab.panes[0].content.toggleFilterValue(FilterValue.category(.pictures).id, in: .category)
            right.content.setFilterBarShown(true)

            let saved = tab.openTab
            #expect(saved.filters?.names.map(\.text) == ["scr"])
            #expect(saved.filters?.chosenIDs(.category) == [FilterValue.category(.pictures).id])
            #expect(saved.secondPane?.filters == PaneFilters(isShown: true))

            let home = FileManager.default.homeDirectoryForCurrentUser.path
            let relaunched = MainWindowController(tab: StartupTabs.startupTab(saved, homePath: home), frame: nil)
            #expect(relaunched.panes[0].content.paneFilters == tab.panes[0].content.paneFilters)
            #expect(relaunched.panes[1].content.paneFilters == PaneFilters(isShown: true))
            #expect(tab.activePaneTab.filters == nil)
        }

        // Each change to the bar is kept as it is made, as quit writes only what the tab last kept: a value chosen, a
        // name added, Clear. A bar only a typed name opened isn't kept as shown.
        @Test func eachChangeToTheBarIsKeptAtOnce() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open(try desk(harness))
            #expect(await waitUntil { tab.content.entries.count == 4 })
            let record = try #require(tab.group?.recordID)
            func kept() -> PaneFilters? { harness.store.windowPreferences(record).openTabs.first?.filters }

            type("s", tab.content)
            #expect(tab.content.paneFilters.isShown)
            #expect(tab.content.keptFilters == PaneFilters())
            #expect(tab.openTab.filters == nil)
            tab.content.applyFilterKey(.clear)

            tab.perform(.toggleFilterBar)
            #expect(await waitUntil { kept() == PaneFilters(isShown: true) }, "\(String(describing: kept()))")
            tab.content.toggleFilterValue(FilterValue.category(.pictures).id, in: .category)
            #expect(await waitUntil { kept()?.chosenIDs(.category) == [FilterValue.category(.pictures).id] })
            type("scr", tab.content)
            tab.perform(.togglePinFilter)
            #expect(await waitUntil { kept()?.names.map(\.text) == ["scr"] })
            tab.perform(.clearFilters)
            #expect(await waitUntil { kept() == PaneFilters(isShown: true) }, "\(String(describing: kept()))")
        }

        // Over search results the bar is hidden: Clear Filters clears the results' typed name only, and the folder's
        // choices wait for the folder.
        @Test func clearFiltersOverSearchResultsLeavesTheFoldersBar() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open(try desk(harness))
            #expect(await waitUntil { tab.content.entries.count == 4 })
            tab.perform(.toggleFilterBar)
            tab.content.toggleFilterValue(FilterValue.category(.pictures).id, in: .category)
            let chosen = tab.content.paneFilters

            let engine = FakeSearchEngine()
            engine.finds = { _ in (["notes.md", "Screenshot 09.12.png"], false, false) }
            let pane = tab.activePane
            pane.search.session.engine = engine
            pane.search.session.submit("s")
            #expect(await waitUntil { pane.search.session.isSearchMode && tab.content.entries.count == 2 })
            #expect(!tab.canPerform(.clearFilters))
            type("no", tab.content)
            #expect(tab.canPerform(.clearFilters))
            tab.perform(.clearFilters)
            #expect(tab.content.filter.isEmpty)
            #expect(tab.content.paneFilters == chosen)
        }

        // Show Filters' key over search results (the item is dimmed there; a dimmed item's key still runs) leaves the
        // folder's bar as it was and the results' typed name with it.
        @Test func showFiltersOverSearchResultsChangesNothing() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open(try desk(harness))
            #expect(await waitUntil { tab.content.entries.count == 4 })
            tab.perform(.toggleFilterBar)
            let shown = tab.content.paneFilters
            #expect(shown.isShown)

            let engine = FakeSearchEngine()
            engine.finds = { _ in (["notes.md", "Screenshot 09.12.png"], false, false) }
            let pane = tab.activePane
            pane.search.session.engine = engine
            pane.search.session.submit("s")
            #expect(await waitUntil { pane.search.session.isSearchMode && tab.content.entries.count == 2 })
            type("no", tab.content)
            #expect(!tab.canPerform(.toggleFilterBar))
            tab.content.toggleFilterBar()
            #expect(tab.content.paneFilters == shown)
            #expect(!tab.content.filter.isEmpty)
        }

        // A tab view keeps the bar whole: applied, it gives the pane its filters, or takes them off where it kept an
        // empty, hidden bar. Tab View Options starts from the pane's bar.
        @Test func aTabViewGivesThePaneItsBar() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open(try desk(harness))
            #expect(await waitUntil { tab.content.entries.count == 4 })
            var pictures = PaneFilters(isShown: true)
            pictures.toggle(FilterValue.category(.pictures).id, in: .category)
            tab.updatePreferences {
                $0.tabViews = [
                    TabView(id: "pictures", name: "Pictures", keeps: TabViewKeeps(pane: PaneKeeps(filters: pictures))),
                    TabView(id: "none", name: "None", keeps: TabViewKeeps(pane: PaneKeeps(filters: PaneFilters()))),
                ]
            }
            tab.applyTabView(id: "pictures")
            #expect(tab.content.paneFilters == pictures)
            #expect(await waitUntil { names(tab) == ["Screenshot 09.12.png", "Screenshot 10.02.png"] })
            #expect(tab.activePane.tabViewState.filters == pictures)

            tab.applyTabView(id: "none")
            #expect(tab.content.paneFilters == PaneFilters())
            #expect(await waitUntil { tab.content.entries.count == 4 })
            #expect(!tab.content.container.filterBar.isShowingFilter)
        }
    }
}
