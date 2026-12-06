import AppKit
import FTFileSystem
import FTFoundation
import Foundation
import PDFKit
import Testing
import WebKit

@testable import FTAppKit

extension ExplorerWindowlessTests {
    /// A file in a pane's Viewer view: its own selection's (Open in Viewer), or the other pane's, following it (Open in
    /// Other Pane on a file).
    @MainActor
    @Suite struct TextViewerWindowTests {
        private func real(_ harness: ExplorerHarness, _ name: String) -> String {
            let path = harness.folder.path + "/" + name
            guard let resolved = realpath(path, nil) else { return path }
            defer { free(resolved) }
            return String(cString: resolved)
        }

        /// A tab on the harness's folder with two text files beside its folders, read.
        private func tabWithFiles(_ harness: ExplorerHarness) async throws -> MainWindowController {
            try "let a = 1\n".write(to: harness.folder.appending("a.swift"), atomically: true, encoding: .utf8)
            try "{\"b\": 2}\n".write(to: harness.folder.appending("b.json"), atomically: true, encoding: .utf8)
            let tab = try await harness.open()
            tab.perform(.refreshOrApplySearchSort)
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: real(harness, "b.json")) != nil })
            return tab
        }

        private func select(_ path: String, in tab: MainWindowController) {
            tab.activePane.content.select(paths: [path])
        }

        /// The name of the file a viewer shows, for a failure's message.
        private func shown(_ viewer: TextViewerController) -> String {
            viewer.path.map(NodePath.basename) ?? "nothing"
        }

        // Open in Viewer shows the file in the Viewer view, the pane's view of its folder: no step of Back, and what
        // acts on the folder works there; Esc leaves the Viewer view for the view before, the file selected. It shows
        // whatever is selected, a folder or nothing too (the owner, 2026-12-05).
        @Test func openInViewerShowsTheViewerViewAndEscGoesBack() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            let a = real(harness, "a.swift")
            #expect(tab.canPerform(.viewFile))
            select(real(harness, "Alpha"), in: tab)
            #expect(tab.canPerform(.viewFile))
            select(a, in: tab)
            #expect(tab.canPerform(.viewFile))
            let history = pane.navigationHistory

            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText })
            #expect(!viewer.follows && tab.shownViewMode == .viewer)
            #expect(viewer.textView.string == "let a = 1\n")
            #expect(pane.navigationHistory == history)
            // Open in Viewer is dimmed, the view showing it; the folder's own commands work.
            #expect(!tab.canPerform(.viewFile))
            #expect(tab.canPerform(.viewAsIcons) && tab.canPerform(.newFolder))

            viewer.previewView.cancelOperation(nil)
            viewer.textView.cancelOperation(nil)
            #expect(await waitUntil { pane.viewer == nil })
            #expect(tab.shownViewMode != .viewer)
            #expect(pane.content.selection.paths == [a])
        }

        // Read or Edit and Follow, given keys in Settings → Shortcuts, do what the bar's switch and button do, where the
        // bar has them; Close Viewer closes as the ✕ does, from Edit too, where Esc goes back to Read first.
        @Test func theBarsReadOrEditFollowAndCloseRunFromTheirCommands() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            select(real(harness, "a.swift"), in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(tab.activePane.viewer)
            #expect(await waitUntil { viewer.isText })
            #expect(tab.paletteKeyCommandCanRun(.viewerEditing) == true)
            #expect(tab.runPaletteKeyCommand(.viewerEditing))
            #expect(viewer.isEditing)
            #expect(viewer.runBarCommand(.viewerEditing))
            #expect(!viewer.isEditing)
            // With one pane no Follow, which follows the other pane, nor the zooms, which text has none of.
            #expect(tab.paletteKeyCommandCanRun(.viewerFollow) == false)
            #expect(!viewer.runBarCommand(.viewerFollow))
            #expect(tab.paletteKeyCommandCanRun(.viewerZoom200) == false)

            viewer.setEditing(true)
            #expect(viewer.runBarCommand(.closeViewer))
            #expect(await waitUntil { tab.panes[0].viewer == nil })
        }

        // With two panes the Viewer view offers Follow, off as entered on its own selection; with one pane, none.
        @Test func theViewerViewOffersFollowBesideAnotherPane() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            func follows(_ viewer: TextViewerController) -> Bool {
                identified("textViewer.follow", in: viewer.view).first?.isHidden == false
            }
            select(real(harness, "a.swift"), in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(tab.activePane.viewer)
            #expect(await waitUntil { viewer.isText })
            tab.perform(.toggleTwoPanes)
            let right = try #require(tab.panes.count == 2 ? tab.panes[1] : nil)
            #expect(await waitUntil { right.content.listedEntry(at: real(harness, "b.json")) != nil })
            viewer.refreshChrome()
            #expect(follows(viewer) && viewer.canFollow() && !viewer.follows)
            tab.perform(.toggleTwoPanes)
            viewer.refreshChrome()
            #expect(!follows(viewer) && !viewer.canFollow())
        }

        @Test func nextFileStepsThroughTheFolderAndReadOrEditIsRemembered() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            select(real(harness, "a.swift"), in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText })
            #expect(!viewer.isEditing)

            viewer.setEditing(true, chosen: true)
            #expect(await waitUntil { tab.preferences.textViewerSettings.opensForEditing })

            tab.stepFile(by: 1)
            #expect(await waitUntil { viewer.path == real(harness, "b.json") && viewer.isText })
            #expect(viewer.isEditing)
            #expect(pane.content.selection.paths == [real(harness, "b.json")])
        }

        // Under a filter, typed or pinned, Next Item steps only through the files it shows, and the filter stays:
        // stepping to a file it hid would select that file, which takes the filter away.
        @Test func nextFileStepsOnlyThroughWhatTheFilterShowsAndKeepsIt() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try "let c = 3\n".write(to: harness.folder.appending("c.swift"), atomically: true, encoding: .utf8)
            try "{\"d\": 4}\n".write(to: harness.folder.appending("d.json"), atomically: true, encoding: .utf8)
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            let (a, c) = (real(harness, "a.swift"), real(harness, "c.swift"))
            #expect(await waitUntil { pane.content.listedEntry(at: real(harness, "d.json")) != nil })
            pane.content.setFilter(".swift", mode: .contains)
            select(a, in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText })
            #expect(viewer.position.map { [$0.index, $0.count] } == [0, 2])

            tab.stepFile(by: 1)
            #expect(await waitUntil { viewer.path == c && viewer.isText }, "\(shown(viewer))")
            #expect(pane.content.filter == ".swift")
            #expect(viewer.position.map { [$0.index, $0.count] } == [1, 2])

            pane.content.togglePin()
            #expect(pane.content.paneFilters.isFiltering)
            // At the last file Next stops there; Previous goes back, and stops at the first.
            #expect(!tab.stepFile(by: 1))
            #expect(viewer.path == c)
            #expect(tab.stepFile(by: -1))
            #expect(await waitUntil { viewer.path == a && viewer.isText }, "\(shown(viewer))")
            #expect(pane.content.paneFilters.names.first?.text == ".swift")
            #expect(pane.content.selection.paths == [a])
            #expect(!tab.stepFile(by: -1))
            #expect(viewer.path == a)
        }

        // The bottom bar counts lines as Info does: a file ending with a line break has no empty line after it, and an
        // empty file has none, and no line ending.
        @Test func theBottomBarCountsLinesAsInfoDoes() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try "".write(to: harness.folder.appending("empty.csv"), atomically: true, encoding: .utf8)
            try "one\ntwo".write(to: harness.folder.appending("open.txt"), atomically: true, encoding: .utf8)
            let tab = try await tabWithFiles(harness)
            select(real(harness, "a.swift"), in: tab)
            let (viewerPane, viewer) = try await openInOtherPane(tab)
            let bar = viewerPane.content.contentShell.pathBarRow
            #expect(await waitUntil { viewer.path == real(harness, "a.swift") && viewer.isText })
            #expect(bar.fileStatus?.hasPrefix("1 line · ") == true, "\(bar.fileStatus ?? "none")")
            select(real(harness, "open.txt"), in: tab)
            #expect(await waitUntil { viewer.path == real(harness, "open.txt") && viewer.isText })
            #expect(bar.fileStatus?.hasPrefix("2 lines · ") == true, "\(bar.fileStatus ?? "none")")
            select(real(harness, "empty.csv"), in: tab)
            #expect(await waitUntil { viewer.path == real(harness, "empty.csv") && viewer.isText })
            #expect(bar.fileStatus?.hasPrefix("0 lines · ") == true, "\(bar.fileStatus ?? "none")")
            #expect(bar.fileStatus?.hasSuffix(" · LF") == false)
        }

        /// Open in Other Pane on the file selected: the other pane in the Viewer view on it, once its folder is read.
        private func openInOtherPane(_ tab: MainWindowController) async throws -> (BrowserPane, TextViewerController) {
            tab.perform(.openSelectionInOtherPane)
            #expect(await waitUntil { tab.otherPane?.viewer != nil })
            let pane = try #require(tab.otherPane)
            return (pane, try #require(pane.viewer))
        }

        // Open in Other Pane on a file: the other pane shows it in the Viewer view, a passing look, selected in its
        // folder, and follows the list from then on: each file, and a folder, the list selects is selected there;
        // several, the same several, led by the same one, shown together; nothing, nothing, said so (the owner,
        // 2026-12-05). The keyboard stays in the list. Two Panes closes it as it closes any second pane, and brings it
        // back following.
        @Test func openInOtherPaneShowsAFileThereAndFollowsTheList() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let list = tab.activePane
            select(real(harness, "a.swift"), in: tab)
            #expect(tab.canPerform(.openSelectionInOtherPane))

            let (viewerPane, viewer) = try await openInOtherPane(tab)
            #expect(tab.showsTwoPanes && viewer.follows)
            #expect(viewerPane.shownViewMode == .viewer && viewerPane.viewerIsPassing)
            #expect(tab.activePane === list)
            #expect(await waitUntil { viewer.path == real(harness, "a.swift") && viewer.isText })
            #expect(viewerPane.content.selection.paths == [real(harness, "a.swift")])
            // The pane's bottom bar tells of the file.
            let bar = viewerPane.content.contentShell.pathBarRow
            #expect(await waitUntil { bar.fileStatus?.contains("Swift") == true })

            select(real(harness, "b.json"), in: tab)
            #expect(await waitUntil { viewer.path == real(harness, "b.json") && viewer.isText })
            #expect(viewerPane.content.selection.paths == [real(harness, "b.json")])
            // A folder selected is selected there too: its card.
            select(real(harness, "Alpha"), in: tab)
            #expect(await waitUntil { viewer.path == real(harness, "Alpha") && viewer.shownCard == .folder })
            #expect(!viewer.isText)
            let two = [real(harness, "a.swift"), real(harness, "b.json")]
            list.content.selectionChanged(ContentSelection(paths: two, anchorPath: two[0], leadPath: two[1]))
            #expect(
                await waitUntil {
                    viewer.showsSeveral && Set(viewerPane.content.selection.paths) == Set(two)
                        && viewerPane.content.selection.leadPath == two[1]
                })
            #expect(viewer.severalLead == two[1] && tab.activePane === list)
            list.content.select(paths: [])
            #expect(await waitUntil { viewer.showsNothing && viewerPane.content.selection.paths.isEmpty })
            // Saved so: it comes back saying nothing is selected, following.
            let saved = try #require(tab.savedViewer(of: viewerPane))
            #expect(saved.path == nil && saved.follows)
            select(real(harness, "Alpha"), in: tab)
            #expect(await waitUntil { viewer.path == real(harness, "Alpha") })
            #expect(tab.openTab.secondPane?.viewer?.follows == true)

            tab.perform(.toggleTwoPanes)
            #expect(!tab.showsTwoPanes)
            tab.perform(.toggleTwoPanes)
            #expect(await waitUntil { tab.otherPane?.viewer != nil })
            #expect(tab.otherPane?.viewer?.follows == true)
        }

        // ⌘A in the list beside a following Viewer: more than twelve, another set, open on the first page, though ⌘A
        // leaves the list's lead on the last item; told again unmoved it stays; a move of the lead within the same set
        // is followed to its page.
        @Test func aFollowedSetPastTwelveOpensOnItsFirstPage() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            for index in 1...14 {
                try "\(index)\n".write(
                    to: harness.folder.appending(String(format: "n%02d.txt", index)), atomically: true, encoding: .utf8)
            }
            let tab = try await tabWithFiles(harness)
            let list = tab.activePane
            select(real(harness, "a.swift"), in: tab)
            let (viewerPane, viewer) = try await openInOtherPane(tab)
            #expect(await waitUntil { viewer.path == real(harness, "a.swift") })
            let all = list.content.entryPaths
            try #require(all.count > SeveralState.places)
            list.content.selectionChanged(ContentSelection(paths: all, anchorPath: all.first, leadPath: all.last))
            #expect(
                await waitUntil {
                    viewer.showsSeveral && viewerPane.content.selection.paths.count == all.count
                })
            let first = try #require(viewer.several?.selected.first)
            #expect(viewer.severalLead == first && viewer.several?.pageStart == 0)
            // The same set told again, its lead unmoved (a folder read again, a write): the page stays.
            list.content.selectionChanged(ContentSelection(paths: all, anchorPath: all.first, leadPath: all.last))
            try await Task.sleep(for: .seconds(InfoMetrics.fetchDelay + 0.3))
            #expect(viewer.severalLead == first && viewer.several?.pageStart == 0)
            // The lead moved in the list, the same set: followed to its page.
            let moved = real(harness, "n14.txt")
            list.content.selectionChanged(ContentSelection(paths: all, anchorPath: all.first, leadPath: moved))
            #expect(await waitUntil { viewer.severalLead == moved }, "\(viewer.severalLead ?? "none")")
        }

        // A file the list selects in another folder takes the following pane there, a step of its Back; the next folder
        // followed takes that step's place.
        @Test func aFollowingPaneGoesToTheFolderOfWhatTheListSelects() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try "inside\n".write(to: harness.folder.appending("Alpha/a.txt"), atomically: true, encoding: .utf8)
            try "beta\n".write(to: harness.folder.appending("Beta/b.txt"), atomically: true, encoding: .utf8)
            let tab = try await tabWithFiles(harness)
            let list = tab.activePane
            select(real(harness, "a.swift"), in: tab)
            let (viewerPane, viewer) = try await openInOtherPane(tab)
            #expect(await waitUntil { viewer.path == real(harness, "a.swift") })
            #expect(await tab.navigate(to: real(harness, "Alpha")))
            #expect(tab.activePane === list)
            select(real(harness, "Alpha/a.txt"), in: tab)
            #expect(await waitUntil { samePath(viewerPane.shownFolderPath, real(harness, "Alpha")) })
            #expect(await waitUntil { viewer.path == real(harness, "Alpha/a.txt") && viewer.isText })
            #expect(viewerPane.shownViewMode == .viewer && tab.viewerOfView(in: viewerPane) === viewer)
            #expect(viewerPane.navigationHistory.backTarget.map { samePath($0, real(harness, "")) } == true)
            // On to another folder: it takes the followed one's place in Back, which goes to where the pane was before
            // it followed.
            #expect(await tab.navigate(to: real(harness, "Beta")))
            select(real(harness, "Beta/b.txt"), in: tab)
            #expect(await waitUntil { viewer.path == real(harness, "Beta/b.txt") })
            #expect(viewerPane.navigationHistory.backTarget.map { samePath($0, real(harness, "")) } == true)
        }

        // Follow, off in the bar: the pane stays on its own selection as the list's moves; on again, it selects what
        // the list selects now.
        @Test func followOffLeavesThePaneOnItsOwnSelection() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            select(real(harness, "a.swift"), in: tab)
            let (viewerPane, viewer) = try await openInOtherPane(tab)
            #expect(await waitUntil { viewer.path == real(harness, "a.swift") })
            func button() -> NSButton? { identified("textViewer.follow", in: viewer.view).first as? NSButton }
            viewer.refreshChrome()
            #expect(button()?.isHidden == false && button()?.state == .on)
            #expect(viewer.runBarCommand(.viewerFollow))
            #expect(!viewer.follows && button()?.state == .off)
            select(real(harness, "b.json"), in: tab)
            try await Task.sleep(for: .seconds(InfoMetrics.fetchDelay + 0.3))
            #expect(viewer.path == real(harness, "a.swift") && viewerPane.content.selection.paths.count == 1)
            #expect(viewer.runBarCommand(.viewerFollow))
            #expect(viewer.follows)
            #expect(await waitUntil { viewer.path == real(harness, "b.json") })
        }

        // Follow turned on over edits not saved, the list on another file, or on nothing: asked first; Cancel leaves
        // Follow off and the file with its edits, Don't Save turns it on and shows the list's file.
        @Test func followTurnedOnOverEditsAsksFirst() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let list = tab.activePane
            select(real(harness, "a.swift"), in: tab)
            let (_, viewer) = try await openInOtherPane(tab)
            #expect(await waitUntil { viewer.path == real(harness, "a.swift") && viewer.isText })
            #expect(viewer.runBarCommand(.viewerFollow))
            #expect(!viewer.follows)
            viewer.setEditing(true)
            viewer.textView.insertText("more ", replacementRange: NSRange(location: 0, length: 0))
            list.content.select(paths: [])
            #expect(viewer.runBarCommand(.viewerFollow))
            #expect(await waitUntil { tab.frontAlert != nil })
            #expect(!viewer.follows, "not on while it asks")
            try #require(tab.frontAlert?.buttons.first { $0.title == "Cancel" }).performClick(nil)
            #expect(await waitUntil { tab.frontAlert == nil })
            #expect(!viewer.follows && viewer.isDirty && viewer.path == real(harness, "a.swift"))
            list.content.select(paths: [real(harness, "b.json")])
            // By the bar's checkbox, which shows Follow as the viewer has it, not as it was pressed.
            let checkbox = try #require(identified("textViewer.follow", in: viewer.view).first as? NSButton)
            viewer.refreshChrome()
            checkbox.performClick(nil)
            #expect(await waitUntil { tab.frontAlert != nil })
            #expect(!viewer.follows && checkbox.state == .off, "not on while it asks")
            try #require(tab.frontAlert?.buttons.first { $0.title == "Cancel" }).performClick(nil)
            #expect(await waitUntil { tab.frontAlert == nil })
            #expect(!viewer.follows && viewer.isDirty && viewer.path == real(harness, "a.swift"))
            #expect(checkbox.state == .off)
            #expect(viewer.runBarCommand(.viewerFollow))
            #expect(await waitUntil { tab.frontAlert != nil })
            try #require(tab.frontAlert?.buttons.first { $0.title == "Don\u{2019}t Save" }).performClick(nil)
            #expect(await waitUntil { viewer.follows && viewer.path == real(harness, "b.json") })
            #expect(checkbox.state == .on)
        }

        // One pane follows the other at most: Follow turned on in one turns it off in the other, so neither sends back
        // what it was sent. With two panes a picture in full screen doesn't have the screen to itself.
        @Test func followIsOneWay() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let list = tab.activePane
            select(real(harness, "a.swift"), in: tab)
            let (viewerPane, viewer) = try await openInOtherPane(tab)
            #expect(await waitUntil { viewer.path == real(harness, "a.swift") })
            #expect(viewer.follows && !viewer.hasScreenToItself())
            tab.focusPane(list)
            tab.perform(.viewFile)
            let own = try #require(tab.viewerOfView(in: list))
            #expect(!own.follows && viewer.follows)
            #expect(own.runBarCommand(.viewerFollow))
            #expect(own.follows && !viewer.follows)
            #expect(viewerPane.viewerDefaults.follows && list.viewerDefaults.follows)
        }

        // A file the list selects in a folder that keeps its own view: the following pane stays in the Viewer view
        // there, a passing look over the folder's view, following still.
        @Test func aFollowingPaneStaysInTheViewerOverAFolderView() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try "inside\n".write(to: harness.folder.appending("Alpha/a.txt"), atomically: true, encoding: .utf8)
            let tab = try await tabWithFiles(harness)
            let list = tab.activePane
            select(real(harness, "a.swift"), in: tab)
            let (viewerPane, viewer) = try await openInOtherPane(tab)
            #expect(await waitUntil { viewer.path == real(harness, "a.swift") })
            #expect(await tab.navigate(to: real(harness, "Alpha")))
            tab.setMode(.details)
            list.rememberFolderView()
            #expect(list.folderView?.isOwnSaved == true)
            select(real(harness, "Alpha/a.txt"), in: tab)
            #expect(await waitUntil { samePath(viewerPane.shownFolderPath, real(harness, "Alpha")) })
            #expect(
                await waitUntil {
                    tab.viewerOfView(in: viewerPane)?.path == real(harness, "Alpha/a.txt")
                        && viewerPane.shownViewMode == .viewer
                })
            #expect(tab.viewerOfView(in: viewerPane)?.follows == true && viewerPane.viewerIsPassing)
            #expect(viewerPane.carriedMode == .details)
        }

        // A following pane closed with Two Panes, the list gone to another folder since, comes back in that folder,
        // showing what the list selects there.
        @Test func aFollowingPaneOpenedAgainGoesWhereTheListIs() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try "inside\n".write(to: harness.folder.appending("Alpha/a.txt"), atomically: true, encoding: .utf8)
            let tab = try await tabWithFiles(harness)
            select(real(harness, "a.swift"), in: tab)
            let (_, first) = try await openInOtherPane(tab)
            #expect(await waitUntil { first.path == real(harness, "a.swift") })
            tab.perform(.toggleTwoPanes)
            #expect(await tab.navigate(to: real(harness, "Alpha")))
            select(real(harness, "Alpha/a.txt"), in: tab)
            tab.perform(.toggleTwoPanes)
            #expect(await waitUntil { tab.otherPane?.viewer?.path == real(harness, "Alpha/a.txt") })
            let back = try #require(tab.otherPane)
            #expect(samePath(back.shownFolderPath, real(harness, "Alpha")) && back.viewer?.follows == true)
        }

        // Open in Other Pane over a Viewer view there with edits not saved asks about them first: Cancel leaves it as it
        // was, on its file, Follow as it was.
        @Test func openInOtherPaneAsksAboutTheOtherPanesEditsFirst() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let list = tab.activePane
            let a = real(harness, "a.swift")
            select(a, in: tab)
            let (_, viewer) = try await openInOtherPane(tab)
            #expect(await waitUntil { viewer.isText && viewer.path == a })
            #expect(viewer.runBarCommand(.viewerFollow))
            #expect(!viewer.follows)
            viewer.setEditing(true)
            viewer.textView.insertText("// top\n", replacementRange: NSRange(location: 0, length: 0))
            tab.focusPane(list)
            list.content.select(paths: [real(harness, "b.json")])
            tab.perform(.openSelectionInOtherPane)
            #expect(await waitUntil { tab.frontAlert != nil })
            try #require(tab.frontAlert?.buttons.first { $0.title == "Cancel" }).performClick(nil)
            #expect(await waitUntil { tab.frontAlert == nil })
            try await Task.sleep(for: .seconds(InfoMetrics.fetchDelay + 0.3))
            #expect(viewer.path == a && viewer.isDirty && !viewer.follows)
        }

        // Read or Edit and Follow are the pane's: chosen by hand in a viewer, the next Viewer view Open in Other Pane
        // opens in that pane starts the same way, whatever another pane chose since; Read or Edit chosen is the app's
        // too, what a new pane starts at.
        @Test func readOrEditAndFollowAreThePanes() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let list = tab.activePane
            select(real(harness, "a.swift"), in: tab)
            let (viewerPane, viewer) = try await openInOtherPane(tab)
            #expect(await waitUntil { viewer.isText })
            viewer.onFollowChange(false)
            viewer.setEditing(true, chosen: true)
            #expect(!viewer.follows)
            #expect(viewerPane.viewerDefaults == PaneViewer(follows: false, editing: true))
            #expect(await waitUntil { tab.preferences.textViewerSettings.opensForEditing })
            // Read chosen since in another pane is the app's now, but this pane keeps Edit.
            tab.updatePreferences { $0.textViewerSettings.opensForEditing = false }

            #expect(await tab.closeViewer(in: viewerPane))
            #expect(viewerPane.shownViewMode != .viewer)
            tab.focusPane(list)
            select(real(harness, "b.json"), in: tab)
            let (_, again) = try await openInOtherPane(tab)
            #expect(!again.follows)
            #expect(await waitUntil { again.path == real(harness, "b.json") && again.isText })
            #expect(again.isEditing)
            // Not following, it stays on its file as the list's selection moves.
            select(real(harness, "a.swift"), in: tab)
            try await Task.sleep(for: .seconds(InfoMetrics.fetchDelay + 0.3))
            #expect(again.path == real(harness, "b.json"))
        }

        // A following pane closed with Two Panes and opened again comes back following the list as it is now: it
        // selects the file selected since, and the list keeps that selection when it reads its folder again.
        @Test func aFollowingPaneOpenedAgainShowsWhatTheListSelectsNow() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let list = tab.activePane
            select(real(harness, "a.swift"), in: tab)
            let (_, first) = try await openInOtherPane(tab)
            #expect(await waitUntil { first.path == real(harness, "a.swift") })

            tab.perform(.toggleTwoPanes)
            #expect(!tab.showsTwoPanes)
            select(real(harness, "b.json"), in: tab)
            tab.perform(.toggleTwoPanes)
            #expect(await waitUntil { tab.otherPane?.viewer != nil })
            let back = try #require(tab.otherPane?.viewer)
            #expect(back.follows)
            #expect(await waitUntil { back.path == real(harness, "b.json") }, "shows \(shown(back))")
            #expect(tab.activePane === list)

            // The list reads its folder again: what it selects stays selected, and the pane shows it.
            try "c\n".write(to: harness.folder.appending("c.txt"), atomically: true, encoding: .utf8)
            tab.perform(.refreshOrApplySearchSort)
            #expect(await waitUntil { list.content.listedEntry(at: real(harness, "c.txt")) != nil })
            #expect(list.content.selection.paths == [real(harness, "b.json")])
            try await Task.sleep(for: .seconds(InfoMetrics.fetchDelay + 0.3))
            #expect(back.path == real(harness, "b.json") && back.isText, "shows \(shown(back))")
        }

        // A second pane closed with Two Panes before its first read ends finishes that read in a pane no longer the
        // tab's: it shows nothing in the Viewer view then, and nothing reaches the pane opened again.
        @Test func aClosedPanesLastReadLeavesThePaneOpenedAgainAlone() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            select(real(harness, "a.swift"), in: tab)
            tab.perform(.openSelectionInOtherPane)
            let closed = try #require(tab.otherPane)
            var closedRead = false
            closed.whenFirstReadFinished { _ in closedRead = true }
            // Closed and opened again in the same turn, before the closed pane's read can end.
            tab.perform(.toggleTwoPanes)
            #expect(!closedRead)
            tab.perform(.toggleTwoPanes)
            #expect(await waitUntil { closedRead }, "the closed pane's read ended")
            try await Task.sleep(for: .seconds(InfoMetrics.fetchDelay + 0.3))
            let back = try #require(tab.otherPane)
            #expect(back !== closed && back.viewer == nil && closed.viewer == nil)
            #expect(back.shownViewMode != .viewer)
        }

        // Editing keeps Follow on; ⌘S saves the file from its own pane only. Saved, the next file the list selects is
        // followed with no question, in Edit as before.
        @Test func editingKeepsFollowingAndSaveWritesTheFile() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let a = real(harness, "a.swift")
            select(a, in: tab)
            let (_, viewer) = try await openInOtherPane(tab)
            #expect(await waitUntil { viewer.isText })

            viewer.setEditing(true, chosen: true)
            #expect(viewer.isEditing && viewer.follows)
            #expect(await waitUntil { tab.preferences.textViewerSettings.opensForEditing })
            viewer.textView.setSelectedRange(NSRange(location: 0, length: 0))
            viewer.textView.insertText("// top\n", replacementRange: NSRange(location: 0, length: 0))
            #expect(viewer.isDirty)

            // ⌘S saves it from its own pane only: from the list it goes on as it would.
            let window = try #require(tab.window)
            let save = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [.command], timestamp: 0,
                    windowNumber: window.windowNumber, context: nil, characters: "s", charactersIgnoringModifiers: "s",
                    isARepeat: false, keyCode: 1))
            tab.focusPane(tab.panes[0])
            _ = window.performKeyEquivalent(with: save)
            #expect(viewer.isDirty)
            tab.focusPane(try #require(tab.otherPane))
            #expect(window.performKeyEquivalent(with: save))
            #expect(await waitUntil { !viewer.isDirty })
            #expect(try String(contentsOfFile: a, encoding: .utf8) == "// top\nlet a = 1\n")
            let saved = try #require(tab.openTab.secondPane?.viewer)
            #expect(saved.follows && saved.path == a && saved.editing)

            tab.focusPane(tab.panes[0])
            select(real(harness, "b.json"), in: tab)
            #expect(await waitUntil { viewer.path == real(harness, "b.json") && viewer.isText })
            #expect(viewer.isEditing)
        }

        // A following pane with edits not saved asks about them before it follows the list: Cancel keeps the file and
        // its edits, the list's selection where it went; Don't Save follows.
        @Test func aFollowingPaneAsksAboutEditsBeforeItFollows() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let a = real(harness, "a.swift")
            select(a, in: tab)
            let list = tab.activePane
            let (_, viewer) = try await openInOtherPane(tab)
            #expect(await waitUntil { viewer.isText && viewer.path == a })
            viewer.setEditing(true)
            viewer.textView.insertText("// top\n", replacementRange: NSRange(location: 0, length: 0))
            // Chosen in the list, which has the keyboard again.
            tab.focusPane(list)
            list.content.select(paths: [real(harness, "b.json")])
            #expect(await waitUntil { tab.frontAlert != nil })
            try #require(tab.frontAlert?.buttons.first { $0.title == "Cancel" }).performClick(nil)
            #expect(await waitUntil { tab.frontAlert == nil })
            #expect(viewer.path == a && viewer.isDirty)
            #expect(list.content.selection.paths == [real(harness, "b.json")])
            list.content.select(paths: [a])
            list.content.select(paths: [real(harness, "b.json")])
            #expect(await waitUntil { tab.frontAlert != nil })
            try #require(tab.frontAlert?.buttons.first { $0.title == "Don\u{2019}t Save" }).performClick(nil)
            #expect(await waitUntil { viewer.path == real(harness, "b.json") })
            #expect(try String(contentsOfFile: a, encoding: .utf8) == "let a = 1\n")
        }

        // A file's text read in the Viewer view, with the keyboard in it: the commands act on the selection, the file,
        // from the menus and keys, Open, Move to Trash (⌘⌫, which the text doesn't keep), Rename (F2) and the rest.
        // Edited, the text keeps ⌘⌫ and they wait.
        @Test func aTextBeingReadTakesTheFileShownsCommands() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            select(real(harness, "a.swift"), in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(tab.activePane.viewer)
            #expect(await waitUntil { viewer.isText })
            let window = try #require(tab.window)
            func key(_ characters: String, _ keyCode: UInt16, _ flags: NSEvent.ModifierFlags) throws -> NSEvent {
                try #require(
                    NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                        windowNumber: window.windowNumber, context: nil, characters: characters,
                        charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode))
            }
            let trash = try key("\u{7F}", 51, [.command])
            let f2 = try key(String(Character(try #require(UnicodeScalar(UInt32(NSF2FunctionKey))))), 120, [.function])

            viewer.setEditing(false, chosen: true)
            window.makeFirstResponder(viewer.textView)
            // Text read in the Viewer view is the pane's view, as a list is: the window's commands act on its file.
            #expect(tab.focusedPane == .content && !tab.isTextFieldEditing)
            for command in [
                AppCommand.openSelection, .trashSelection, .removeAllTags, .renameSelection, .duplicateSelection,
                .copyPath, .editTags,
            ] {
                #expect(tab.canPerform(command), "\(command)")
            }
            #expect(!tab.textFieldKeepsKey(trash) && tab.viewerTextCommand(trash) == .trashSelection)
            #expect(tab.viewerTextCommand(f2) == .renameSelection)

            viewer.setEditing(true, chosen: true)
            window.makeFirstResponder(viewer.textView)
            #expect(tab.isTextFieldEditing && tab.textFieldKeepsKey(trash) && tab.viewerTextCommand(f2) == nil)
            for command in [AppCommand.openSelection, .trashSelection, .renameSelection, .duplicateSelection] {
                #expect(!tab.canPerform(command), "\(command)")
            }
        }

        @Test func saveKeyWithNothingToSaveIsQuietInEditAndBeepsInRead() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let a = real(harness, "a.swift")
            select(a, in: tab)
            let (_, viewer) = try await openInOtherPane(tab)
            #expect(await waitUntil { viewer.isText })
            var beeps = 0
            viewer.saveKeyBeep = { beeps += 1 }
            let window = try #require(tab.window)
            let save = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [.command], timestamp: 0,
                    windowNumber: window.windowNumber, context: nil, characters: "s", charactersIgnoringModifiers: "s",
                    isARepeat: false, keyCode: 1))

            // Edit with nothing to save: the key is taken and nothing happens.
            viewer.setEditing(true, chosen: true)
            tab.focusPane(try #require(tab.otherPane))
            window.makeFirstResponder(viewer.textView)
            #expect(await waitUntil { !viewer.isDirty })
            #expect(window.performKeyEquivalent(with: save))
            #expect(beeps == 0)
            #expect(try String(contentsOfFile: a, encoding: .utf8) == "let a = 1\n")

            // Read: there is nothing to save, and the key beeps.
            viewer.setEditing(false, chosen: true)
            window.makeFirstResponder(viewer.keyboardView)
            #expect(window.performKeyEquivalent(with: save))
            #expect(beeps == 1)
        }

        @Test func escLeavesEditThenTheFileInPlaceAndUndoBackLeavesNothingToSave() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            select(real(harness, "a.swift"), in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText })
            // The pane's bottom bar tells of the file, not the folder; the keyboard is in the text.
            #expect(pane.content.contentShell.pathBarRow.fileStatus?.contains("Swift") == true)
            tab.focusPane(pane)
            #expect(viewer.textHasKeyboard)
            // The Viewer view shows the folder: the Go menu's places go elsewhere in it, as from any view.
            #expect(tab.canPerform(.goDocuments))

            viewer.setEditing(true)
            viewer.textView.setSelectedRange(NSRange(location: 3, length: 0))
            viewer.textView.insertNewline(nil)
            #expect(viewer.isDirty)
            viewer.textView.breakUndoCoalescing()
            tab.perform(.undo)
            #expect(viewer.textView.string == "let a = 1\n")
            #expect(await waitUntil { !viewer.isDirty })

            viewer.textView.cancelOperation(nil)
            #expect(!viewer.isEditing)
            #expect(pane.viewer === viewer)
            // Return in Read is Edit again, and Esc Read.
            let window = try #require(tab.window)
            let returnKey = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                    windowNumber: window.windowNumber, context: nil, characters: "\r",
                    charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
            viewer.textView.keyDown(with: returnKey)
            #expect(viewer.isEditing)
            #expect(!tab.preferences.textViewerSettings.opensForEditing)
            viewer.textView.cancelOperation(nil)
            #expect(!viewer.isEditing)
            // In place, Esc in Read closes the file: its folder again.
            viewer.textView.cancelOperation(nil)
            #expect(await waitUntil { pane.viewer == nil })
            #expect(pane.content.contentShell.pathBarRow.fileStatus == nil)
        }

        // Esc in the other pane's Viewer view leaves Edit, then the Viewer view, for the view the pane was in before,
        // with the keyboard; the two panes stay.
        @Test func escInTheOtherPanesViewerLeavesEditThenTheViewer() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            select(real(harness, "a.swift"), in: tab)
            let (viewerPane, viewer) = try await openInOtherPane(tab)
            #expect(await waitUntil { viewer.isText })
            tab.focusPane(viewerPane)
            #expect(viewer.textHasKeyboard)
            viewer.setEditing(true)

            viewer.textView.cancelOperation(nil)
            #expect(!viewer.isEditing)
            #expect(viewerPane.viewer === viewer)
            viewer.textView.cancelOperation(nil)
            #expect(await waitUntil { viewerPane.viewer == nil })
            #expect(tab.showsTwoPanes)
            #expect(viewerPane.shownViewMode != .viewer && viewerPane.content.mode != .viewer)
            #expect(viewerPane.shownFolderPath == real(harness, ""))
            #expect(tab.activePane === viewerPane)
            let window = try #require(tab.window)
            let responder = try #require(window.firstResponder as? NSView)
            #expect(responder.isDescendant(of: viewerPane.content.view))
        }

        // The bar's close button leaves the Viewer view as Esc in Read does, in Edit too, in the other pane and in the
        // pane's own: the view before comes back with the file selected, and the two panes stay.
        @Test func theCloseButtonLeavesTheViewerViewInEitherPane() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let a = real(harness, "a.swift")
            func clickClose(_ viewer: TextViewerController) throws {
                let button = try #require(identified("textViewer.close", in: viewer.view).first as? NSButton)
                button.performClick(nil)
            }

            let pane = tab.activePane
            select(a, in: tab)
            let (viewerPane, beside) = try await openInOtherPane(tab)
            #expect(await waitUntil { beside.isText })
            beside.setEditing(true)
            try clickClose(beside)
            #expect(await waitUntil { viewerPane.viewer == nil })
            #expect(tab.showsTwoPanes)
            #expect(viewerPane.content.mode != .viewer && viewerPane.content.selection.paths == [a])
            #expect(viewerPane.shownFolderPath == real(harness, ""))

            tab.focusPane(pane)
            pane.content.select(paths: [a])
            tab.perform(.viewFile)
            let inPlace = try #require(pane.viewer)
            #expect(await waitUntil { inPlace.isText })
            try clickClose(inPlace)
            #expect(await waitUntil { pane.viewer == nil })
            #expect(pane.content.mode != .viewer)
            #expect(pane.content.selection.paths == [a])
        }

        @Test func thePageKeysMoveTheCaretWithTheTextInEditAndOnlyTheTextInRead() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let lines = (0..<400).map { String(format: "line %03d abcdef", $0) }
            try (lines.joined(separator: "\n") + "\n").write(
                to: harness.folder.appending("long.txt"), atomically: true, encoding: .utf8)
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            let long = real(harness, "long.txt")
            #expect(await waitUntil { pane.content.listedEntry(at: long) != nil })
            select(long, in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText })
            tab.focusPane(pane)
            let text = viewer.textView
            let window = try #require(tab.window)
            func press(_ characters: String, _ ignoring: String, _ keyCode: UInt16, _ flags: NSEvent.ModifierFlags = [])
                throws
            {
                text.keyDown(
                    with: try #require(
                        NSEvent.keyEvent(
                            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                            windowNumber: window.windowNumber, context: nil, characters: characters,
                            charactersIgnoringModifiers: ignoring, isARepeat: false, keyCode: keyCode)))
            }
            let pageDown = String(UnicodeScalar(UInt16(NSPageDownFunctionKey))!)
            let pageUp = String(UnicodeScalar(UInt16(NSPageUpFunctionKey))!)
            let lineLength = lines[0].utf16.count + 1
            func line() -> Int { text.selectedRange().location / lineLength }
            func column() -> Int { text.selectedRange().location % lineLength }
            func caretShown() -> Bool {
                let caret = text.firstRect(forCharacterRange: text.selectedRange(), actualRange: nil)
                return window.convertFromScreen(caret).intersects(text.convert(text.visibleRect, to: nil))
            }

            // Read: the text moves, the caret stays.
            let top = viewer.scrollView.contentView.bounds.origin.y
            try press(pageDown, pageDown, 121)
            #expect(viewer.scrollView.contentView.bounds.origin.y > top)
            #expect(text.selectedRange().location == 0)

            // Edit: the caret goes as far as the text, in its column, and stays on screen.
            viewer.setEditing(true)
            text.setSelectedRange(NSRange(location: 2 * lineLength + 5, length: 0))
            text.scrollRangeToVisible(text.selectedRange())
            try press(pageDown, pageDown, 121)
            let afterPage = line()
            #expect(afterPage > 10)
            #expect(column() == 5)
            #expect(caretShown())
            try press("\u{4}", "d", 2, [.control])
            #expect(line() > afterPage)
            #expect(line() < afterPage + afterPage)
            #expect(column() == 5)
            #expect(caretShown())
            try press("\u{15}", "u", 32, [.control])
            #expect(line() == afterPage)
            try press(pageUp, pageUp, 116)
            #expect(line() == 2)
            #expect(column() == 5)
            // At the top, the first line; at the bottom, the end.
            try press(pageUp, pageUp, 116)
            #expect(text.selectedRange().location == 0)
            for _ in 0..<60 { try press(pageDown, pageDown, 121) }
            #expect(text.selectedRange().location == (text.string as NSString).length)
            #expect(caretShown())

            // From the command palette, the same.
            text.setSelectedRange(NSRange(location: 0, length: 0))
            text.scrollRangeToVisible(text.selectedRange())
            #expect(tab.runPaletteKeyCommand(.halfPageDown))
            #expect(line() > 2)
            #expect(viewer.isEditing)
        }

        // Markdown's Preview takes the keys of the text in Read: it has the keyboard, the page keys and the arrows move
        // it, Return is Edit in the source, and Esc there is the Preview again, with the keyboard.
        @Test func theMarkdownPreviewTakesTheKeysOfTheTextInRead() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            // Enough that twelve pages down leave more than half a page below, in a pane of any height: 300 ended
            // within half a page of the bottom in a taller pane, and the half page there was cut short.
            let paragraphs = (0..<900).map { "Paragraph \($0) of the notes." }
            try ("# Notes\n\n" + paragraphs.joined(separator: "\n\n") + "\n").write(
                to: harness.folder.appending("notes.md"), atomically: true, encoding: .utf8)
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            let notes = real(harness, "notes.md")
            #expect(await waitUntil { pane.content.listedEntry(at: notes) != nil })
            select(notes, in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText && viewer.previewText.length > 0 })
            tab.focusPane(pane)
            let window = try #require(tab.window)
            #expect(window.firstResponder === viewer.previewView)
            #expect(viewer.textHasKeyboard)
            // Read, the Preview is the pane's view of its file, not a field being edited.
            #expect(!tab.isTextFieldEditing && tab.focusedPane == .content)
            func press(_ characters: String, _ ignoring: String, _ keyCode: UInt16, _ flags: NSEvent.ModifierFlags = [])
                throws
            {
                let event = try #require(
                    NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                        windowNumber: window.windowNumber, context: nil, characters: characters,
                        charactersIgnoringModifiers: ignoring, isARepeat: false, keyCode: keyCode))
                (window.firstResponder as? NSView)?.keyDown(with: event)
            }
            let clip = try #require(viewer.previewView.enclosingScrollView).contentView
            func top() -> CGFloat { clip.bounds.origin.y }
            let pageDown = String(UnicodeScalar(UInt16(NSPageDownFunctionKey))!)
            let pageUp = String(UnicodeScalar(UInt16(NSPageUpFunctionKey))!)
            let down = String(UnicodeScalar(UInt16(NSDownArrowFunctionKey))!)

            // Laid out to its end first, as the Preview is long before a key can be pressed in the app: its 900
            // paragraphs are laid out after the text is given, and a busy test run can press sooner.
            #expect(await waitUntil { (clip.documentView?.frame.height ?? 0) > clip.bounds.height * 20 })
            let start = top()
            try press("\u{4}", "d", 2, [.control])
            let half = top() - start
            #expect(half > 0)
            try press(pageDown, pageDown, 121)
            #expect(top() - start > half * 2.5)
            try press(pageUp, pageUp, 116)
            #expect(abs(top() - start - half) < 1)
            try press("\u{15}", "u", 32, [.control])
            #expect(abs(top() - start) < 1)
            // ↓ glides it, on the display's frames, which a window off screen doesn't have (tried in the app).
            try press(down, down, 125)
            #expect(viewer.previewView.isGliding)
            viewer.previewView.stopGliding()
            try press(" ", " ", 49)
            #expect(top() - start > half)
            // From the command palette, the same.
            let beforePalette = top()
            #expect(tab.runPaletteKeyCommand(.halfPageDown))
            #expect(top() > beforePalette)

            // Return: Edit, in the source, with the keyboard, at the paragraph the Preview showed at its top, the caret
            // on its line; the next file still opens in Read.
            for _ in 0..<12 { try press(pageDown, pageDown, 121) }
            let preview = viewer.previewView
            let previewString = preview.string as NSString
            let topParagraph = previewString.substring(
                with: previewString.lineRange(for: NSRange(location: preview.firstCharacterShown, length: 0)))
            let number = try #require(topParagraph.split(separator: " ").dropFirst().first.flatMap { Int($0) })
            #expect(number > 40, "\(topParagraph)")
            try press("\r", "\r", 36)
            #expect(viewer.isEditing)
            #expect(window.firstResponder === viewer.textView)
            #expect(preview.enclosingScrollView?.isHidden == true)
            #expect(!viewer.scrollView.isHidden)
            #expect(!tab.preferences.textViewerSettings.opensForEditing)
            let source = viewer.textView.string as NSString
            func sourceLine(_ location: Int) -> String {
                source.substring(with: source.lineRange(for: NSRange(location: location, length: 0)))
            }
            #expect(sourceLine(viewer.textView.firstCharacterShown) == "Paragraph \(number) of the notes.\n")
            #expect(sourceLine(viewer.textView.selectedRange().location) == "Paragraph \(number) of the notes.\n")
            // A half page at once moves the text and the caret as far, though the source was hidden till now.
            let sourceClip = viewer.scrollView.contentView
            let beforeHalf = sourceClip.bounds.origin.y
            let caretBefore = viewer.textView.selectedRange().location
            try press("\u{4}", "d", 2, [.control])
            let moved = sourceClip.bounds.origin.y - beforeHalf
            #expect(moved > sourceClip.bounds.height * 0.4 && moved < sourceClip.bounds.height * 0.6, "\(moved)")
            #expect(viewer.textView.selectedRange().location > caretBefore)
            // Esc: the Preview follows the source, and the keyboard goes with it.
            let sourceTop = sourceLine(viewer.textView.firstCharacterShown)
            #expect(sourceTop.hasPrefix("Paragraph"))
            let sourcePlace = sourceClip.bounds.origin.y
            viewer.textView.cancelOperation(nil)
            #expect(!viewer.isEditing)
            #expect(window.firstResponder === preview)
            let previewTop = previewString.substring(
                with: previewString.lineRange(for: NSRange(location: preview.firstCharacterShown, length: 0)))
            #expect(previewTop == sourceTop, "\(previewTop) for \(sourceTop)")
            // Back and forth with nothing moved: each where it was.
            let previewPlace = top()
            try press("\r", "\r", 36)
            #expect(sourceClip.bounds.origin.y == sourcePlace)
            viewer.textView.cancelOperation(nil)
            #expect(top() == previewPlace)
            // So does Source and Preview in Read, and back at the top, the top.
            viewer.setPreview(false)
            #expect(sourceLine(viewer.textView.firstCharacterShown) == sourceTop)
            viewer.setPreview(true)
            preview.page(-1000)
            viewer.setPreview(false)
            #expect(viewer.scrollView.contentView.bounds.origin.y <= 0)
            viewer.setPreview(true)
            // Esc in the Preview closes the file, as in Read.
            viewer.previewView.cancelOperation(nil)
            #expect(await waitUntil { pane.viewer == nil })
        }

        // Long lines wrap: Edit from the Preview starts at a line's start, and each half page from there moves the text
        // and the caret half a page, the caret drawn at the start of a wrapped line and not at the end of the one
        // before, off screen, which the text would jump back to. A caret line partly off the top is brought on screen
        // by as little as that takes.
        @Test func theHalfPageKeysGoOnThroughWrappedLinesInEdit() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let words = (0..<90).map { "word\($0)" }.joined(separator: " ")
            let paragraphs = (0..<80).map { "Paragraph \($0): \(words)" }
            try ("# Notes\n\n" + paragraphs.joined(separator: "\n\n") + "\n").write(
                to: harness.folder.appending("long.md"), atomically: true, encoding: .utf8)
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            let long = real(harness, "long.md")
            #expect(await waitUntil { pane.content.listedEntry(at: long) != nil })
            select(long, in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText && viewer.previewText.length > 0 })
            tab.focusPane(pane)
            let window = try #require(tab.window)
            func press(_ characters: String, _ ignoring: String, _ keyCode: UInt16, _ flags: NSEvent.ModifierFlags = [])
                throws
            {
                let event = try #require(
                    NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                        windowNumber: window.windowNumber, context: nil, characters: characters,
                        charactersIgnoringModifiers: ignoring, isARepeat: false, keyCode: keyCode))
                (window.firstResponder as? NSView)?.keyDown(with: event)
            }
            let pageDown = String(UnicodeScalar(UInt16(NSPageDownFunctionKey))!)
            for _ in 0..<4 { try press(pageDown, pageDown, 121) }
            try press("\r", "\r", 36)
            #expect(viewer.isEditing)
            let text = viewer.textView
            let clip = viewer.scrollView.contentView
            let font = try #require(text.font)
            let lineHeight = try #require(text.layoutManager).defaultLineHeight(for: font)
            let half = (clip.bounds.height - 2 * lineHeight) / 2
            #expect(half > 100)
            // The top line partly scrolled off, as after a scroll: the caret's line comes in on screen, as little as
            // that takes, and not to the middle.
            text.scroll(lines: 0.4)
            for step in 0..<6 {
                // As keys come, with the run loop turning between them.
                try await Task.sleep(for: .milliseconds(150))
                let before = clip.bounds.origin.y
                let caret = text.selectedRange().location
                try press("\u{4}", "d", 2, [.control])
                let moved = clip.bounds.origin.y - before
                #expect(moved > half - lineHeight && moved < half + 1, "step \(step): \(moved)")
                #expect(text.selectedRange().location > caret, "step \(step)")
            }
        }

        // A Markdown file's Preview shows the pictures beside it from the first, and one added in Edit once it is
        // read, back in Read.
        @Test func theMarkdownPreviewShowsPicturesOnTheDiskAndOneAddedInEdit() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            func png(_ width: Int) throws -> Data {
                let rep = try #require(
                    NSBitmapImageRep(
                        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: 10, bitsPerSample: 8,
                        samplesPerPixel: 3, hasAlpha: false, isPlanar: false, colorSpaceName: .deviceRGB,
                        bytesPerRow: 0, bitsPerPixel: 0))
                return try #require(rep.representation(using: .png, properties: [:]))
            }
            try png(30).write(to: harness.folder.appending("one.png"))
            try png(20).write(to: harness.folder.appending("two.png"))
            try "# Notes\n\n![one](one.png)\n".write(
                to: harness.folder.appending("notes.md"), atomically: true, encoding: .utf8)
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            let notes = real(harness, "notes.md")
            #expect(await waitUntil { pane.content.listedEntry(at: notes) != nil })
            select(notes, in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            func widths() -> [CGFloat] {
                var found: [CGFloat] = []
                let text = viewer.previewText
                text.enumerateAttribute(.attachment, in: NSRange(location: 0, length: text.length)) { value, _, _ in
                    if let cell = (value as? NSTextAttachment)?.attachmentCell { found.append(cell.cellSize().width) }
                }
                return found
            }
            // The text shows first, and the picture once it is read.
            #expect(await waitUntil { viewer.isText })
            #expect(await waitUntil { widths() == [30] }, "\(widths())")

            // The file changed on disk, and its picture with it: the picture is read again.
            try png(40).write(to: harness.folder.appending("one.png"))
            try "# Notes\n\n![one](one.png)\n\n".write(
                to: harness.folder.appending("notes.md"), atomically: true, encoding: .utf8)
            #expect(await waitUntil { widths() == [40] }, "\(widths())")

            viewer.setEditing(true)
            viewer.textView.insertText("![two](two.png)\n\n", replacementRange: NSRange(location: 9, length: 0))
            viewer.setEditing(false)
            #expect(await waitUntil { widths() == [20, 40] }, "\(widths())")
        }

        // Esc in the source's find bar closes the bar and nothing else: Edit stays, and in Read the viewer stays open.
        // The window takes it as it arrives, before the bar, the text or the viewer could make more of it.
        @Test func escInTheSourcesFindBarClosesOnlyTheBar() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            select(real(harness, "a.swift"), in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText })
            tab.focusPane(pane)
            let window = try #require(tab.window)
            let escape = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                    windowNumber: window.windowNumber, context: nil, characters: "\u{1B}",
                    charactersIgnoringModifiers: "\u{1B}", isARepeat: false, keyCode: 53))
            func findHasKeyboard() -> Bool {
                guard let bar = viewer.scrollView.findBarView else { return false }
                return (window.firstResponder as? NSView)?.isDescendant(of: bar) == true
            }

            viewer.setEditing(true)
            viewer.showFind()
            #expect(viewer.scrollView.isFindBarVisible)
            #expect(findHasKeyboard())
            (window.firstResponder as? NSTextView)?.insertText(
                "a", replacementRange: NSRange(location: NSNotFound, length: 0))
            window.sendEvent(escape)
            #expect(!viewer.scrollView.isFindBarVisible)
            #expect(viewer.isEditing)
            #expect(window.firstResponder === viewer.textView)
            // The next Esc is the viewer's again: Read.
            window.sendEvent(escape)
            #expect(!viewer.isEditing)

            // In Read the viewer stays open.
            viewer.showFind()
            #expect(findHasKeyboard())
            window.sendEvent(escape)
            #expect(!viewer.scrollView.isFindBarVisible)
            #expect(pane.viewer === viewer)
            #expect(window.firstResponder === viewer.textView)

            // With the bar open and the keyboard back in the text, Esc is the viewer's: Edit goes to Read.
            viewer.setEditing(true)
            viewer.showFind()
            window.makeFirstResponder(viewer.textView)
            window.sendEvent(escape)
            #expect(!viewer.isEditing)
        }

        // Esc held down in the viewer does what its press did and no more: in the find bar over text with edits, the bar
        // closes, and its repeats leave Edit, the viewer and the edits as they are, asking nothing. Pressed again, it is
        // the viewer's.
        @Test func aHeldEscDoesWhatItsPressDid() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            select(real(harness, "a.swift"), in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText })
            tab.focusPane(pane)
            let window = try #require(tab.window)
            func escape(repeated: Bool) throws -> NSEvent {
                try #require(
                    NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                        windowNumber: window.windowNumber, context: nil, characters: "\u{1B}",
                        charactersIgnoringModifiers: "\u{1B}", isARepeat: repeated, keyCode: 53))
            }

            viewer.setEditing(true)
            viewer.textView.insertText("b", replacementRange: NSRange(location: 0, length: 0))
            #expect(viewer.isDirty)
            viewer.showFind()
            window.sendEvent(try escape(repeated: false))
            for _ in 0..<3 { window.sendEvent(try escape(repeated: true)) }
            #expect(!viewer.scrollView.isFindBarVisible)
            #expect(viewer.isEditing && viewer.isDirty)
            #expect(pane.viewer === viewer)
            #expect(window.firstResponder === viewer.textView)
            #expect(DialogScrim.front(in: window) == nil)

            // In Edit with the bar shut, the press goes to Read and its repeats leave the viewer open.
            window.sendEvent(try escape(repeated: false))
            for _ in 0..<3 { window.sendEvent(try escape(repeated: true)) }
            #expect(!viewer.isEditing && viewer.isDirty)
            #expect(pane.viewer === viewer)
            #expect(DialogScrim.front(in: window) == nil)
            viewer.revertToSaved()
            #expect(await waitUntil { !viewer.isDirty })
        }

        // A match gone to with Return, then Esc in the find bar: the match stays selected and on screen, in the theme's
        // color of a match until the selection moves, so where the text was left shows.
        @Test func escAfterAMatchLeavesItSelectedInTheMatchColor() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let lines = (0..<300).map { $0 == 200 ? "let needle = 200" : "let line\($0) = \($0)" }
            try (lines.joined(separator: "\n") + "\n").write(
                to: harness.folder.appending("long.swift"), atomically: true, encoding: .utf8)
            let tab = try await harness.open()
            tab.perform(.refreshOrApplySearchSort)
            let path = real(harness, "long.swift")
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: path) != nil })
            let pane = tab.activePane
            select(path, in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText })
            tab.focusPane(pane)
            let window = try #require(tab.window)
            let text = viewer.textView
            let needle = (text.string as NSString).range(of: "needle")
            func key(_ characters: String, _ keyCode: UInt16) throws -> NSEvent {
                try #require(
                    NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                        windowNumber: window.windowNumber, context: nil, characters: characters,
                        charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode))
            }
            func findMatch() async throws {
                text.setSelectedRange(NSRange(location: 0, length: 0))
                text.scrollRangeToVisible(NSRange(location: 0, length: 0))
                viewer.showFind()
                let field = try #require(window.firstResponder as? NSTextView)
                field.selectAll(nil)
                field.insertText("needle", replacementRange: NSRange(location: NSNotFound, length: 0))
                // Return goes to the match once what was typed is looked for, which the find bar does in a moment: the
                // only match, however often it is pressed.
                let returnKey = try key("\r", 36)
                #expect(
                    await waitUntil {
                        if text.selectedRange() != needle { field.keyDown(with: returnKey) }
                        return text.selectedRange() == needle
                    }, "\(text.selectedRange())")
            }
            func onScreen(_ range: NSRange) -> Bool {
                guard let manager = text.layoutManager, let container = text.textContainer else { return false }
                let glyphs = manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
                var rect = manager.boundingRect(forGlyphRange: glyphs, in: container)
                rect.origin.y += text.textContainerOrigin.y
                return text.visibleRect.contains(rect)
            }
            func selectionColor() -> NSColor? { text.selectedTextAttributes[.backgroundColor] as? NSColor }

            viewer.setEditing(true)
            try await findMatch()
            window.sendEvent(try key("\u{1B}", 53))
            #expect(viewer.isEditing)
            #expect(window.firstResponder === text)
            #expect(text.selectedRange() == needle)
            #expect(onScreen(needle))
            #expect(selectionColor() == text.foundMatchColor)
            // The selection moved: the theme's color of a selection again.
            text.moveRight(nil)
            #expect(text.selectedRange() == NSRange(location: NSMaxRange(needle), length: 0))
            #expect(selectionColor() == text.selectionColor)

            // In Read too the match stays selected.
            viewer.setEditing(false)
            try await findMatch()
            window.sendEvent(try key("\u{1B}", 53))
            #expect(text.selectedRange() == needle)
            #expect(selectionColor() == text.foundMatchColor)

            // A selection made before ⌘F, the bar finding nothing since: Esc leaves it in the color of a selection,
            // as it was, not a match's.
            viewer.setEditing(true)
            let mine = NSRange(location: 4, length: 5)
            text.setSelectedRange(mine)
            #expect(selectionColor() == text.selectionColor)
            viewer.showFind()
            #expect(text.selectedRange() == mine)
            window.sendEvent(try key("\u{1B}", 53))
            #expect(text.selectedRange() == mine && window.firstResponder === text)
            #expect(selectionColor() == text.selectionColor)

            // The match left by Esc, then the same text selected by hand: ⌘F and Esc leave it in the color of a
            // selection, the bar having found nothing since.
            try await findMatch()
            window.sendEvent(try key("\u{1B}", 53))
            #expect(selectionColor() == text.foundMatchColor)
            text.moveRight(nil)
            text.setSelectedRange(needle)
            viewer.showFind()
            #expect(text.selectedRange() == needle)
            window.sendEvent(try key("\u{1B}", 53))
            #expect(text.selectedRange() == needle && selectionColor() == text.selectionColor)

            // A match found, the keyboard taken back to the text, and the same text selected there by hand: the same.
            try await findMatch()
            window.makeFirstResponder(text)
            text.moveRight(nil)
            text.setSelectedRange(needle)
            viewer.showFind()
            #expect(text.selectedRange() == needle)
            window.sendEvent(try key("\u{1B}", 53))
            #expect(text.selectedRange() == needle && selectionColor() == text.selectionColor)
        }

        @Test func escClosesAFileThatIsNotTextAndTabGoesOnInTheOtherPane() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try Data([0, 1, 2, 3, 0, 0xFF, 0xFE, 0]).write(to: harness.folder.appending("c.bin"))
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            let c = real(harness, "c.bin")
            #expect(await waitUntil { pane.content.listedEntry(at: c) != nil })
            let window = try #require(tab.window)
            func press(_ characters: String, _ keyCode: UInt16) throws {
                let event = try #require(
                    NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                        windowNumber: window.windowNumber, context: nil, characters: characters,
                        charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode))
                (window.firstResponder as? NSView)?.keyDown(with: event)
            }

            /// Esc as the app sends it: to the window's key equivalents, then to what has the keyboard.
            func escape() throws {
                let event = try #require(
                    NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                        windowNumber: window.windowNumber, context: nil, characters: "\u{1B}",
                        charactersIgnoringModifiers: "\u{1B}", isARepeat: false, keyCode: 53))
                if !window.performKeyEquivalent(with: event) { window.sendEvent(event) }
            }

            // Open in Viewer on one: the viewer has the keyboard, and Esc closes it.
            select(c, in: tab)
            tab.perform(.viewFile)
            let direct = try #require(pane.viewer)
            #expect(await waitUntil { direct.quickLook.preview != nil })
            #expect(
                await waitUntil {
                    direct.hasKeyboard
                        && direct.quickLook.preview.map {
                            (window.firstResponder as? NSView)?.isDescendant(of: $0) == true
                        } == true
                })
            try escape()
            #expect(await waitUntil { pane.viewer == nil })

            // The same with Quick Look's preview clicked into.
            tab.perform(.viewFile)
            let clicked = try #require(pane.viewer)
            let preview = try #require(
                await waitUntil { clicked.quickLook.preview != nil } ? clicked.quickLook.preview : nil)
            window.makeFirstResponder(preview)
            try escape()
            #expect(await waitUntil { pane.viewer == nil })

            // From a text file to one that isn't: the keyboard goes from the text to the viewer, and Esc still closes.
            select(real(harness, "b.json"), in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText })
            tab.focusPane(pane)
            #expect(viewer.textHasKeyboard)
            tab.stepFile(by: 1)
            #expect(await waitUntil { viewer.path == c && viewer.quickLook.preview != nil })
            #expect(
                await waitUntil {
                    viewer.hasKeyboard
                        && viewer.quickLook.preview.map {
                            (window.firstResponder as? NSView)?.isDescendant(of: $0) == true
                        } == true
                })
            try press("\u{1B}", 53)
            #expect(await waitUntil { pane.viewer == nil })
            #expect(pane.content.selection.paths == [c])

            // Focusing the other pane's Viewer view showing one gives the viewer the keyboard; Tab moves on, and Esc
            // leaves the Viewer view.
            let (besidePane, beside) = try await openInOtherPane(tab)
            #expect(await waitUntil { beside.quickLook.preview != nil })
            tab.focusPane(besidePane)
            #expect(
                await waitUntil {
                    beside.hasKeyboard
                        && beside.quickLook.preview.map {
                            (window.firstResponder as? NSView)?.isDescendant(of: $0) == true
                        } == true
                })
            try press("\t", 48)
            #expect(!beside.hasKeyboard)
            tab.focusPane(besidePane)
            #expect(beside.hasKeyboard)
            try press("\u{1B}", 53)
            #expect(await waitUntil { besidePane.viewer == nil })
            #expect(tab.showsTwoPanes)
        }

        // From one file Quick Look shows to another, the keyboard goes on into the new one: Quick Look takes away the
        // view the last one gave it to, and the window was left with it.
        @Test func theKeyboardGoesFromOneQuickLookPreviewToTheNext() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try Data([0, 1, 2, 3, 0, 0xFF, 0xFE, 0]).write(to: harness.folder.appending("c.bin"))
            try Data([0, 4, 5, 6, 0, 0xFF, 0xFE, 0]).write(to: harness.folder.appending("d.bin"))
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            let (b, c, d) = (real(harness, "b.json"), real(harness, "c.bin"), real(harness, "d.bin"))
            #expect(await waitUntil { pane.content.listedEntry(at: d) != nil })
            let window = try #require(tab.window)
            func previewHasKeyboard(_ viewer: TextViewerController) -> Bool {
                viewer.quickLook.preview.map { (window.firstResponder as? NSView)?.isDescendant(of: $0) == true }
                    ?? false
            }
            select(b, in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText })
            tab.focusPane(pane)
            tab.stepFile(by: 1)
            #expect(await waitUntil { viewer.path == c && previewHasKeyboard(viewer) })
            tab.stepFile(by: 1)
            #expect(await waitUntil { viewer.path == d })
            #expect(await waitUntil { previewHasKeyboard(viewer) }, "\(String(describing: window.firstResponder))")
            tab.stepFile(by: -1)
            #expect(await waitUntil { viewer.path == c })
            #expect(await waitUntil { previewHasKeyboard(viewer) }, "\(String(describing: window.firstResponder))")
        }

        /// Quick Look stops the app when its view is closed out of a window: it is closed as the viewer leaves the
        /// window, whichever way it goes.
        @Test func aFileShownByQuickLookIsClosedAsItsViewerGoes() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try Data([0, 1, 2, 3, 0, 0xFF, 0xFE, 0]).write(to: harness.folder.appending("c.bin"))
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            let c = real(harness, "c.bin")
            #expect(await waitUntil { pane.content.listedEntry(at: c) != nil })

            // In the Viewer view, then another view.
            select(c, in: tab)
            tab.perform(.viewFile)
            let inPlace = try #require(pane.viewer)
            #expect(await waitUntil { inPlace.quickLook.preview != nil })
            tab.perform(.viewAsIcons)
            #expect(await waitUntil { pane.viewer == nil })
            #expect(inPlace.quickLook.preview == nil)

            // In the other pane, then Two Panes off, then on again with it shown anew.
            let (_, beside) = try await openInOtherPane(tab)
            #expect(await waitUntil { beside.quickLook.preview != nil })
            tab.perform(.toggleTwoPanes)
            #expect(beside.quickLook.preview == nil)
            tab.perform(.toggleTwoPanes)
            #expect(await waitUntil { tab.otherPane?.viewer != nil })
            let back = try #require(tab.otherPane?.viewer)
            #expect(await waitUntil { back.quickLook.preview != nil })

            // The window closed with it shown.
            tab.window?.close()
            #expect(back.quickLook.preview == nil)
        }

        // A press anywhere in a file a pane shows makes that pane the active one, with the keyboard: on Quick Look's
        // preview and on the viewer's bar, which take no keyboard of their own.
        @Test func aPressInAViewerMakesItsPaneTheActiveOne() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try Data([0, 1, 2, 3, 0, 0xFF, 0xFE, 0]).write(to: harness.folder.appending("c.bin"))
            let tab = try await tabWithFiles(harness)
            let list = tab.activePane
            let c = real(harness, "c.bin")
            #expect(await waitUntil { list.content.listedEntry(at: c) != nil })
            select(c, in: tab)
            let (besidePane, viewer) = try await openInOtherPane(tab)
            let preview = try #require(
                await waitUntil { viewer.quickLook.preview != nil } ? viewer.quickLook.preview : nil)
            #expect(tab.activePane === list)
            let window = try #require(tab.window)
            window.layoutIfNeeded()
            func press(_ view: NSView, at point: NSPoint) throws {
                let location = view.convert(point, to: nil)
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    window.sendEvent(
                        try #require(
                            NSEvent.mouseEvent(
                                with: type, location: location, modifierFlags: [], timestamp: 0,
                                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
                                pressure: 1)))
                }
            }

            try press(preview, at: NSPoint(x: preview.bounds.midX, y: preview.bounds.midY))
            #expect(tab.activePane === besidePane)
            #expect(viewer.hasKeyboard)

            tab.focusPane(list)
            #expect(tab.activePane === list)
            // Its bar, beside the file's name.
            try press(viewer.view, at: NSPoint(x: viewer.view.bounds.maxX - 200, y: 10))
            #expect(tab.activePane === besidePane)
            #expect(viewer.hasKeyboard)
        }

        // The search field searches the active pane's folder: in the Viewer view, which shows it, it works, in the
        // pane's own and in the other pane's.
        @Test func theSearchFieldWorksInTheViewerView() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let field = tab.explorerToolbar.searchField
            #expect(field.isEnabled)
            select(real(harness, "a.swift"), in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(tab.activePane.viewer)
            // The Viewer view shows the folder: its files are searched as from any view.
            #expect(await waitUntil { viewer.isText })
            #expect(field.isEnabled)
            #expect(await tab.closeViewer(in: tab.activePane))

            let (other, beside) = try await openInOtherPane(tab)
            #expect(await waitUntil { beside.isText })
            #expect(field.isEnabled)
            tab.focusPane(other)
            #expect(field.isEnabled)
        }

        // Save File, Next Item and Previous Item are the viewer's keys as Settings → Shortcuts has them.
        @Test func theViewersKeysAreTheOnesChosenInSettings() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            tab.updatePreferences {
                $0.shortcutOverrides = ["nextViewerFile": ["Cmd+Option+N"], "saveViewerFile": ["Cmd+Shift+S"]]
            }
            let pane = tab.activePane
            let a = real(harness, "a.swift")
            select(a, in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText })
            tab.focusPane(pane)
            #expect(viewer.keyLabel(.nextViewerFile) == "⌥⌘N")
            #expect(viewer.keyLabel(.previousViewerFile) == "←")
            let window = try #require(tab.window)
            func press(_ key: String, _ keyCode: UInt16, _ flags: NSEvent.ModifierFlags) throws -> Bool {
                let event = try #require(
                    NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                        windowNumber: window.windowNumber, context: nil, characters: key,
                        charactersIgnoringModifiers: key, isARepeat: false, keyCode: keyCode))
                return window.performKeyEquivalent(with: event)
            }

            // The key it had before is no longer Next Item; the one chosen is.
            _ = try press("]", 30, [.command, .option])
            #expect(viewer.path == a)
            #expect(try press("n", 45, [.command, .option]))
            #expect(await waitUntil { viewer.path == real(harness, "b.json") && viewer.isText })

            // Nor is ⌘S Save File any more; ⇧⌘S is.
            viewer.setEditing(true)
            viewer.textView.insertText("1", replacementRange: NSRange(location: 0, length: 0))
            #expect(viewer.isDirty)
            _ = try press("s", 1, [.command])
            #expect(viewer.isDirty)
            #expect(try press("S", 1, [.command, .shift]))
            #expect(await waitUntil { !viewer.isDirty })
        }

        // Save File given a letter on its own: text being edited types the letter, as it does every viewer command's
        // key; in Read the letter saves. The bar's keys follow each change made in Settings → Shortcuts.
        @Test func saveFileOnALetterLeavesTheLetterToTextBeingEdited() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            tab.updatePreferences { $0.shortcutOverrides = ["saveViewerFile": ["S"]] }
            let pane = tab.activePane
            select(real(harness, "a.swift"), in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText })
            tab.focusPane(pane)
            #expect(viewer.keyLabel(.saveViewerFile) == "S")
            let window = try #require(tab.window)
            // As the app hands a key over: the window's key equivalents first, then the key to what has the keyboard.
            func press(_ key: String, _ keyCode: UInt16) throws {
                let event = try #require(
                    NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                        windowNumber: window.windowNumber, context: nil, characters: key,
                        charactersIgnoringModifiers: key, isARepeat: false, keyCode: keyCode))
                if !window.performKeyEquivalent(with: event) { window.sendEvent(event) }
            }
            viewer.setEditing(true)
            viewer.textView.setSelectedRange(NSRange(location: 0, length: 0))
            try press("s", 1)
            #expect(viewer.textView.string == "slet a = 1\n")
            #expect(viewer.isDirty)
            viewer.setEditing(false)
            #expect(viewer.isDirty)
            try press("s", 1)
            #expect(await waitUntil { !viewer.isDirty })
            #expect(try String(contentsOfFile: real(harness, "a.swift"), encoding: .utf8) == "slet a = 1\n")
            tab.updatePreferences { $0.shortcutOverrides = ["saveViewerFile": ["Cmd+Shift+S"]] }
            #expect(viewer.keyLabel(.saveViewerFile) == "⇧⌘S")
        }

        // → and ← step through the folder's files in Read, from the text and from a file Quick Look shows, before
        // the view with the keyboard can take them; in Edit they move the caret, and ⌥→ moves it by a word.
        @Test func arrowsStepTheFilesInReadAndMoveTheCaretInEdit() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try Data([0, 1, 2, 3, 0, 0xFF, 0xFE, 0]).write(to: harness.folder.appending("c.bin"))
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            let (a, b, c) = (real(harness, "a.swift"), real(harness, "b.json"), real(harness, "c.bin"))
            #expect(await waitUntil { pane.content.listedEntry(at: c) != nil })
            let window = try #require(tab.window)
            func arrow(right: Bool, _ flags: NSEvent.ModifierFlags = []) throws {
                let scalar = try #require(UnicodeScalar(right ? NSRightArrowFunctionKey : NSLeftArrowFunctionKey))
                let event = try #require(
                    NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: flags.union([.function, .numericPad]),
                        timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: String(scalar),
                        charactersIgnoringModifiers: String(scalar), isARepeat: false, keyCode: right ? 124 : 123))
                window.sendEvent(event)
            }
            select(a, in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText })
            tab.focusPane(pane)
            #expect(viewer.textHasKeyboard)
            #expect(identified("textViewer.next", in: viewer.view).first?.toolTip == "Next Item (→)")
            #expect(identified("textViewer.previous", in: viewer.view).first?.toolTip == "Previous Item (←)")

            try arrow(right: true)
            #expect(await waitUntil { viewer.path == b && viewer.isText }, "\(shown(viewer))")
            try arrow(right: true)
            #expect(await waitUntil { viewer.path == c && viewer.quickLook.preview != nil }, "\(shown(viewer))")
            #expect(await waitUntil { viewer.hasKeyboard })
            try arrow(right: false)
            #expect(await waitUntil { viewer.path == b && viewer.isText }, "\(shown(viewer))")
            // ⌥→ no longer steps: it is the file's own sideways movement.
            try arrow(right: true, .option)
            try await Task.sleep(for: .milliseconds(200))
            #expect(viewer.path == b)

            // In Edit the text keeps them: → moves the caret, ⌥→ by a word.
            viewer.setEditing(true)
            #expect(viewer.textHasKeyboard)
            viewer.textView.setSelectedRange(NSRange(location: 0, length: 0))
            try arrow(right: true)
            try await Task.sleep(for: .milliseconds(300))
            #expect(viewer.path == b)
            #expect(viewer.textView.selectedRange().location == 1)
            try arrow(right: true, .option)
            #expect(viewer.textView.selectedRange().location > 1)
            #expect(viewer.path == b)
        }

        /// A file in the Viewer view is kept for the next launch as soon as it shows, and a file closed is gone from what
        /// the window keeps, so quitting right after doesn't bring it back.
        @Test func aViewerClosedIsNoLongerKeptForTheNextLaunch() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            select(real(harness, "a.swift"), in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.path == real(harness, "a.swift") })
            let record = try #require(tab.group?.recordID)
            func kept() -> ViewerPreference? {
                harness.store.windowPreferences(record).openTabs.first?.viewer
            }
            #expect(await waitUntil { kept()?.path == real(harness, "a.swift") }, "\(String(describing: kept()))")
            // Another file shown is kept as it shows.
            tab.stepFile(by: 1)
            #expect(await waitUntil { kept()?.path == real(harness, "b.json") }, "\(String(describing: kept()))")
            #expect(await tab.closeViewer(in: pane))
            #expect(pane.viewer == nil)
            #expect(kept() == nil)
        }

        @Test func aTabsSnapshotKeepsItsViewers() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithFiles(harness)
            select(real(harness, "a.swift"), in: tab)
            _ = try await openInOtherPane(tab)
            let saved = tab.snapshot
            #expect(saved.secondPane?.pane.viewer?.follows == true)
            #expect(saved.viewer == nil)
        }

        // A PDF opens at the top of its first page, opened from the list, stepped to from text, from a PDF scrolled
        // down, and at a zoom kept from the one before: PDFKit kept a place a sixth of a page down as it set the scale.
        @Test func aPDFOpensAtTheTopOfItsFirstPage() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try writePDF(pages: 3, to: harness.folder.appending("p1.pdf"))
            try writePDF(pages: 3, to: harness.folder.appending("p2.pdf"))
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            let (p1, p2) = (real(harness, "p1.pdf"), real(harness, "p2.pdf"))
            #expect(await waitUntil { pane.content.listedEntry(at: p2) != nil })
            func fromTop(_ viewer: TextViewerController) -> CGFloat? {
                guard let scroll = viewer.pdfView.documentView?.enclosingScrollView, let pages = scroll.documentView
                else { return nil }
                let clip = scroll.contentView.bounds
                return pages.isFlipped ? clip.minY - pages.bounds.minY : pages.bounds.maxY - clip.maxY
            }
            func atTop(_ viewer: TextViewerController) -> Bool { fromTop(viewer).map { abs($0) < 0.5 } ?? false }
            // The viewer has the path at once and reads the file after: until then the PDF before is still shown,
            // scrolled where it was left.
            func shows(_ viewer: TextViewerController, _ path: String) -> Bool {
                viewer.path == path && viewer.pdfView.document?.documentURL?.path == path
            }

            select(p1, in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.pdfView.document != nil })
            #expect(atTop(viewer), "\(String(describing: fromTop(viewer)))")
            viewer.pdfView.scroll(pages: 1.5)
            #expect(!atTop(viewer))
            tab.stepFile(by: 1)
            #expect(await waitUntil { shows(viewer, p2) })
            #expect(atTop(viewer), "\(String(describing: fromTop(viewer)))")
            // At a zoom kept from the one before.
            tab.perform(.increaseSize)
            viewer.pdfView.scroll(pages: 1)
            tab.stepFile(by: -1)
            #expect(await waitUntil { shows(viewer, p1) })
            #expect(!viewer.pdfView.fitsWidth)
            #expect(atTop(viewer), "\(String(describing: fromTop(viewer)))")
            // From text.
            tab.stepFile(by: -1)
            #expect(await waitUntil { viewer.isText })
            tab.stepFile(by: 1)
            #expect(await waitUntil { shows(viewer, p1) })
            #expect(atTop(viewer), "\(String(describing: fromTop(viewer)))")
        }

        // ↓ and ↑ in Read glide the text, as a PDF's do, where each moved it a line a key repeat, slowly; another file
        // stops a glide, and in Edit they move the caret. The glide itself runs on the display's frames, which a window
        // off screen doesn't have: it is tried in the app.
        @Test func theArrowsGlideTheTextInRead() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let lines = (0..<400).map { "let line\($0) = \($0)" }.joined(separator: "\n")
            try lines.write(to: harness.folder.appending("long.swift"), atomically: true, encoding: .utf8)
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            let long = real(harness, "long.swift")
            #expect(await waitUntil { pane.content.listedEntry(at: long) != nil })
            select(long, in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.isText })
            tab.focusPane(pane)
            #expect(viewer.textHasKeyboard)
            let window = try #require(tab.window)
            func arrow(down: Bool) throws {
                let scalar = try #require(UnicodeScalar(down ? NSDownArrowFunctionKey : NSUpArrowFunctionKey))
                let event = try #require(
                    NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: [.function, .numericPad], timestamp: 0,
                        windowNumber: window.windowNumber, context: nil, characters: String(scalar),
                        charactersIgnoringModifiers: String(scalar), isARepeat: false, keyCode: down ? 125 : 126))
                window.sendEvent(event)
            }
            let caret = viewer.textView.selectedRange()
            try arrow(down: true)
            #expect(viewer.textView.isGliding)
            #expect(viewer.textView.selectedRange() == caret)
            tab.stepFile(by: 1)
            #expect(await waitUntil { viewer.path != long && !viewer.textView.isGliding })
            tab.stepFile(by: -1)
            #expect(await waitUntil { viewer.path == long && viewer.isText })

            viewer.setEditing(true)
            #expect(viewer.textHasKeyboard)
            viewer.textView.setSelectedRange(NSRange(location: 0, length: 0))
            try arrow(down: true)
            #expect(!viewer.textView.isGliding)
            #expect(viewer.textView.selectedRange().location > 0)
        }

        // The text of a Word document can be selected, as a PDF's can: Quick Look turns selecting off in the web view it
        // shows one in, and the viewer turns it on again, for the next document too.
        @Test func aWordDocumentsTextCanBeSelected() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            for (name, words) in [("w1.docx", "First document's words"), ("w2.docx", "Second document's words")] {
                let text = NSAttributedString(string: words + ".\nAnother paragraph.\n")
                let data = try text.data(
                    from: NSRange(location: 0, length: text.length),
                    documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML])
                try data.write(to: harness.folder.appending(name))
            }
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            let (w1, w2) = (real(harness, "w1.docx"), real(harness, "w2.docx"))
            #expect(await waitUntil { pane.content.listedEntry(at: w2) != nil })
            select(w1, in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.hasKeyboard && viewer.quickLook.webView != nil }, "\(shown(viewer))")
            func evaluate(_ script: String) async -> String {
                guard let web = viewer.quickLook.webView else { return "" }
                return (try? await web.evaluateJavaScript(script) as? String) ?? ""
            }
            func selected() async -> String { await evaluate("window.getSelection().toString()") }
            // By the clock, as `waitUntil` waits: Quick Look reads the next document in a process of its own, which a
            // busy Mac can keep for seconds. Giving up, it says what the page showed and what was selected.
            func selectsAll(_ words: String) async -> String? {
                let deadline = ContinuousClock.now + .seconds(30)
                while ContinuousClock.now < deadline {
                    if viewer.hasKeyboard, viewer.performEdit(.editSelectAll), await selected().contains(words) {
                        return nil
                    }
                    try? await Task.sleep(for: .milliseconds(100))
                }
                let page = await evaluate("document.body ? document.body.innerText.slice(0, 80) : 'no body'")
                // 39 characters, `<html><head></head><body></body></html>`: Quick Look's answer was empty.
                let html = await evaluate("String(document.documentElement.outerHTML.length)")
                return "page \"\(page)\" (\(html) characters of HTML), selected \"\(await selected())\", "
                    + "keyboard \(viewer.hasKeyboard), asked again \(viewer.quickLook.emptyPageRetries) times"
            }
            let first = await selectsAll("First document's words")
            #expect(first == nil, "\(first ?? "")")
            tab.stepFile(by: 1)
            #expect(await waitUntil { viewer.path == w2 })
            let second = await selectsAll("Second document's words")
            #expect(second == nil, "\(second ?? "")")
        }

        // Quick Look's page of a Word document that comes empty, as it does when quicklookd quits between making the page
        // and the web view asking it for it, is asked for again: the document shows, its text selectable, the keyboard
        // still in it. Quick Look's page emptied stands in for its empty answer, which only stopping quicklookd at that
        // moment brings on (`docs/process/debugging.md`).
        @Test func aWordDocumentsPageThatComesEmptyIsAskedForAgain() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let text = NSAttributedString(string: "The document's words.\n")
            try text.data(
                from: NSRange(location: 0, length: text.length),
                documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML]
            ).write(to: harness.folder.appending("e.docx"))
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            let docx = real(harness, "e.docx")
            #expect(await waitUntil { pane.content.listedEntry(at: docx) != nil })
            select(docx, in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            func evaluate(_ script: String) async -> String {
                guard let web = viewer.quickLook.webView else { return "" }
                return (try? await web.evaluateJavaScript(script) as? String) ?? ""
            }
            // By the clock, as `waitUntil` waits, which can't wait on the page's answers.
            func eventually(_ condition: () async -> Bool) async -> Bool {
                let deadline = ContinuousClock.now + .seconds(30)
                while ContinuousClock.now < deadline {
                    if await condition() { return true }
                    try? await Task.sleep(for: .milliseconds(100))
                }
                return false
            }
            func selectsAll() async -> Bool {
                guard viewer.hasKeyboard, viewer.performEdit(.editSelectAll) else { return false }
                return await evaluate("window.getSelection().toString()").contains("The document's words")
            }
            let shown = await eventually(selectsAll)
            let first = await evaluate("document.body.innerText")
            #expect(shown, "page \"\(first)\"")
            let web = try #require(viewer.quickLook.webView)
            _ = try? await web.evaluateJavaScript("document.head.replaceChildren(); document.body.replaceChildren(); 0")
            let emptied = await evaluate("String(document.head.childNodes.length + document.body.childNodes.length)")
            #expect(emptied == "0")
            viewer.quickLook.checkEmptyPage(web)
            // Asked again once, or, on a busy Mac where the page asked again comes empty for a moment first, up to the
            // limit (seen in a full run, 2026-11-30: twice, then the document).
            let askedAgain = await eventually {
                let retries = viewer.quickLook.emptyPageRetries
                guard (1...QuickLookHost.emptyPageRetryLimit).contains(retries) else { return false }
                return await selectsAll()
            }
            let page = await evaluate("document.body.innerText")
            #expect(askedAgain, "asked again \(viewer.quickLook.emptyPageRetries) times, page \"\(page)\"")
        }

        /// ⌘F finds in a Word document as in a PDF, in the page Quick Look shows it in: without regard to case or
        /// accents, across a change of style in a word, every match marked and the first shown; the steps go round at
        /// the ends, the bar looks again in the next document, and Done takes the marks away.
        @Test func aWordDocumentFindsAsAPDFDoes() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let first = NSMutableAttributedString(string: "The Lighthouse keeper.\nA líghthouse in Spain.\nlight")
            first.append(
                NSAttributedString(string: "house", attributes: [.font: NSFont.boldSystemFont(ofSize: 12)]))
            first.append(NSAttributedString(string: " again.\nNothing else.\n"))
            let second = NSAttributedString(string: "One lighthouse only.\n")
            for (name, text) in [("f1.docx", first), ("f2.docx", second)] {
                let data = try text.data(
                    from: NSRange(location: 0, length: text.length),
                    documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML])
                try data.write(to: harness.folder.appending(name))
            }
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            let (f1, f2) = (real(harness, "f1.docx"), real(harness, "f2.docx"))
            #expect(await waitUntil { pane.content.listedEntry(at: f2) != nil })
            select(f1, in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.hasKeyboard && viewer.canFind }, "\(shown(viewer))")
            let window = try #require(tab.window)
            func marks() async -> Int {
                guard let web = viewer.quickLook.webView else { return -1 }
                let script = "(CSS.highlights.get('file-trail-find') || new Set()).size"
                return (try? await web.evaluateJavaScript(script) as? NSNumber)?.intValue ?? -1
            }

            tab.perform(.focusFileSearch)
            #expect(!viewer.findBar.isHidden)
            #expect((window.firstResponder as? NSView)?.isDescendant(of: viewer.findBar) == true)
            #expect(viewer.findBar.field.placeholderString == "Find in Document")
            let find = viewer.quickLook.pageFind
            viewer.findBar.field.stringValue = "lighthouse"
            viewer.findBar.onChange("lighthouse")
            #expect(await waitUntil { !find.isFinding && find.matchCount == 3 }, "\(find.matchCount)")
            #expect(find.matchIndex == 0)
            #expect(await marks() == 3)
            viewer.findBar.onStep(true)
            #expect(await waitUntil { find.matchIndex == 1 })
            viewer.findBar.onStep(false)
            viewer.findBar.onStep(false)
            #expect(await waitUntil { find.matchIndex == 2 })

            // The next document is looked in again, the bar still open.
            tab.stepFile(by: 1)
            #expect(await waitUntil { viewer.path == f2 })
            #expect(await waitUntil { !find.isFinding && find.matchCount == 1 }, "\(find.matchCount)")
            #expect(!viewer.findBar.isHidden)

            viewer.closeFind()
            #expect(viewer.findBar.isHidden && find.matchCount == 0)
            var left = await marks()
            for _ in 0..<40 where left != 0 {
                try? await Task.sleep(for: .milliseconds(50))
                left = await marks()
            }
            #expect(left == 0)
            #expect(
                viewer.quickLook.preview.map { (window.firstResponder as? NSView)?.isDescendant(of: $0) == true }
                    == true)
        }

        /// Markdown's Preview finds in its own bar, as a PDF does, without going to the source; an RTF document is shown
        /// as the document it is, by Quick Look, and found in too. Done takes the marks away.
        @Test func thePreviewAndAnRTFDocumentFindAsAPDFDoes() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try "# Notes\n\nThe **lighthouse** and the Lighthouse.\n".write(
                to: harness.folder.appending("notes.md"), atomically: true, encoding: .utf8)
            let rich = NSAttributedString(string: "A líghthouse here.\nAnother lighthouse there.\n")
            try rich.data(
                from: NSRange(location: 0, length: rich.length),
                documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
            ).write(to: harness.folder.appending("r.rtf"))
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            let (notes, rtf) = (real(harness, "notes.md"), real(harness, "r.rtf"))
            #expect(await waitUntil { pane.content.listedEntry(at: rtf) != nil })
            select(notes, in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.finder === viewer.previewFind && viewer.hasKeyboard }, "\(shown(viewer))")

            tab.perform(.focusFileSearch)
            #expect(!viewer.findBar.isHidden)
            #expect(viewer.findBar.field.placeholderString == "Find in Preview")
            #expect(viewer.finder === viewer.previewFind, "the Preview stays")
            viewer.findBar.field.stringValue = "lighthouse"
            viewer.findBar.onChange("lighthouse")
            let preview = viewer.previewFind
            #expect(preview.matchCount == 2 && preview.matchIndex == 0)
            viewer.findBar.onStep(true)
            viewer.findBar.onStep(true)
            #expect(preview.matchIndex == 0)
            let first = (viewer.previewView.string as NSString).range(of: "lighthouse")
            func marked() -> Bool {
                viewer.previewView.layoutManager?.temporaryAttribute(
                    .backgroundColor, atCharacterIndex: first.location, effectiveRange: nil) != nil
            }
            #expect(marked())
            viewer.closeFind()
            #expect(viewer.findBar.isHidden && preview.matchCount == 0 && !marked())

            // RTF, in Quick Look's text.
            tab.stepFile(by: 1)
            #expect(await waitUntil { viewer.path == rtf && viewer.quickLook.textView != nil }, "\(shown(viewer))")
            #expect(await waitUntil { viewer.canFind })
            tab.perform(.focusFileSearch)
            #expect(!viewer.findBar.isHidden)
            #expect(viewer.findBar.field.placeholderString == "Find in Document")
            viewer.findBar.field.stringValue = "lighthouse"
            viewer.findBar.onChange("lighthouse")
            #expect(viewer.quickLook.textFind.matchCount == 2)
            viewer.closeFind()
            #expect(viewer.quickLook.textFind.matchCount == 0)
        }

        /// The script in the page Quick Look shows a document in finds in a frame from another origin, as Quick Look
        /// shows a spreadsheet's sheet in, and reads a page of pictures, as Quick Look shows Keynote's slides and Pages'
        /// pages, as pages to step through.
        @Test func thePageScriptFindsInFramesAndStepsPagesOfPictures() async throws {
            let sheet = "<table><tr><td>Lighthouse north</td></tr><tr><td>l\u{ED}ghthouse south</td></tr></table>"
            let server = PageServer([
                "main": "<p>The lighthouse page.</p><iframe style='width: 500px; height: 200px'"
                    + " src='filetrail-test://sheet/'></iframe>",
                "sheet": sheet,
            ])
            let configuration = WKWebViewConfiguration()
            configuration.setURLSchemeHandler(server, forURLScheme: "filetrail-test")
            let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 600, height: 400), configuration: configuration)
            QuickLookPageScript.install(in: web)
            web.load(URLRequest(url: try #require(URL(string: "filetrail-test://main/"))))
            #expect(await waitUntil { !web.isLoading })
            let find = WebPageFind { web }
            find.find("lighthouse")
            #expect(await waitUntil { !find.isFinding })
            #expect(find.matchCount == 3, "\(find.matchCount)")
            #expect(find.matchIndex == 0)
            find.stepMatch(forward: false)
            #expect(await waitUntil { !find.isFinding && find.matchIndex == 2 })
            find.stopFinding()

            let picture = "<div><img width='500' height='400' src='data:image/gif;base64,R0lGODlhAQABAAAAACw='></div>"
            web.loadHTMLString(
                "<body style='margin: 0'>\(String(repeating: picture, count: 3))</body>", baseURL: nil)
            #expect(await waitUntil { !web.isLoading })
            let pages = try await QuickLookPageScript.call(web, ["action": "pages"])
            #expect((pages?["count"] as? NSNumber)?.intValue == 3)
            #expect((pages?["current"] as? NSNumber)?.intValue == 0)
            _ = try await QuickLookPageScript.call(web, ["action": "goToPage", "number": 2])
            let shown = try await QuickLookPageScript.call(web, ["action": "pages"])
            #expect((shown?["current"] as? NSNumber)?.intValue == 2)
        }

        /// A PDF of one US Letter page with a grey box and no text, as a scan's page has none.
        private func writeBlankPDF(to url: URL) throws {
            var box = CGRect(x: 0, y: 0, width: 612, height: 792)
            let context = try #require(CGContext(url as CFURL, mediaBox: &box, nil))
            context.beginPDFPage(nil)
            context.setFillColor(gray: 0.5, alpha: 1)
            context.fill(CGRect(x: 72, y: 72, width: 468, height: 648))
            context.endPDFPage()
            context.closePDF()
        }

        /// A PDF of `pages` US Letter pages, each with its number.
        private func writePDF(pages: Int, to url: URL) throws {
            var box = CGRect(x: 0, y: 0, width: 612, height: 792)
            let context = try #require(CGContext(url as CFURL, mediaBox: &box, nil))
            for page in 1...pages {
                context.beginPDFPage(nil)
                let line = CTLineCreateWithAttributedString(
                    NSAttributedString(string: "Page \(page)", attributes: [.font: NSFont.systemFont(ofSize: 48)]))
                context.textPosition = CGPoint(x: 72, y: 700)
                CTLineDraw(line, context)
                context.endPDFPage()
            }
            context.closePDF()
        }

        // ⌘C over a PDF copies the file while nothing of its text is selected, and the text once some is.
        @Test func copyOverAPDFCopiesTheFileUnlessTextIsSelected() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try writePDF(pages: 1, to: harness.folder.appending("d.pdf"))
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            let d = real(harness, "d.pdf")
            #expect(await waitUntil { pane.content.listedEntry(at: d) != nil })
            select(d, in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.pdfView.document != nil })
            let window = try #require(tab.window)
            window.makeFirstResponder(viewer.pdfView)
            #expect(!viewer.copiesWhatIsSelected)
            viewer.pdfView.selectAll(nil)
            #expect(viewer.copiesWhatIsSelected)
        }

        // Select All with one file shown selects inside it, what Copy then copies (the owner, 2026-12-06): all of a
        // text's source, all of Markdown's Preview, all of a PDF's text, the page of a Word document Quick Look shows,
        // not a font, RTF (text that can't be selected), a Keynote document or a scan;
        // the keyboard goes to the file where it was elsewhere in the viewer, and the pane's selection stays the file.
        // Text being edited and the find bar keep their own Select All, never dimmed. A sound and an empty text have
        // nothing to select: Select All is dimmed there, and ⌘A selects no item.
        @Test func selectAllSelectsInsideTheOneFileShown() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try writePDF(pages: 2, to: harness.folder.appending("d.pdf"))
            try "# Notes\n\nSome words here.\n".write(
                to: harness.folder.appending("m.md"), atomically: true, encoding: .utf8)
            try writeWAV(seconds: 2, to: harness.folder.appending("s.wav"))
            try Data().write(to: harness.folder.appending("e.txt"))
            let text = NSAttributedString(string: "The document's words.\n")
            try text.data(
                from: NSRange(location: 0, length: text.length),
                documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML]
            ).write(to: harness.folder.appending("w.docx"))
            try FileManager.default.copyItem(
                at: URL(fileURLWithPath: "/System/Library/Fonts/Monaco.ttf"), to: harness.folder.appending("f.ttf"))
            try Data("not a presentation".utf8).write(to: harness.folder.appending("k.key"))
            for (name, words) in [("r.rtf", "Rich words.\n")] {
                let rich = NSAttributedString(string: words)
                try rich.data(
                    from: NSRange(location: 0, length: rich.length),
                    documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
                ).write(to: harness.folder.appending(name))
            }
            try writeBlankPDF(to: harness.folder.appending("b.pdf"))
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            #expect(await waitUntil { pane.content.listedEntry(at: real(harness, "s.wav")) != nil })
            let window = try #require(tab.window)
            // Text: all of its source, the keyboard taken to it from the viewer itself.
            let a = real(harness, "a.swift")
            select(a, in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.path == a && viewer.textView.string == "let a = 1\n" })
            window.makeFirstResponder(viewer.view)
            #expect(tab.viewerSelectAll(in: pane) == .text && tab.canPerform(.editSelectAll))
            tab.perform(.editSelectAll)
            #expect(viewer.textHasKeyboard)
            #expect(viewer.textView.selectedRange() == NSRange(location: 0, length: viewer.textView.string.utf16.count))
            #expect(pane.content.selection.paths == [a] && tab.viewerInView === viewer)
            // Being edited, the text's own Select All: never dimmed by the Viewer, and the text selected.
            viewer.setEditing(true)
            #expect(await waitUntil { viewer.textView.isEditable && viewer.textHasKeyboard })
            viewer.textView.setSelectedRange(NSRange(location: 0, length: 0))
            #expect(tab.canPerform(.editSelectAll))
            tab.perform(.editSelectAll)
            #expect(viewer.textView.selectedRange().length == viewer.textView.string.utf16.count)
            viewer.setEditing(false)
            #expect(await waitUntil { !viewer.textView.isEditable })
            // The find bar's field: its own Select All, never dimmed.
            viewer.showFind()
            #expect(await waitUntil { tab.isTextFieldEditing })
            #expect(tab.canPerform(.editSelectAll) && tab.focusedPane == nil)
            viewer.closeFind()
            window.makeFirstResponder(viewer.view)
            // An empty text: nothing to select.
            let e = real(harness, "e.txt")
            select(e, in: tab)
            #expect(await waitUntil { viewer.path == e && tab.viewerSelectAll(in: pane) == ViewerSelectAll.nothing })
            #expect(!tab.canPerform(.editSelectAll))
            #expect(!tab.selectAllInViewer(of: pane, beeps: false))
            // Markdown read: all of its Preview, or of its source where it shows that.
            let m = real(harness, "m.md")
            select(m, in: tab)
            #expect(
                await waitUntil {
                    viewer.path == m
                        && [viewer.previewView, viewer.textView].contains { $0.string.contains("Some words here.") }
                })
            tab.perform(.editSelectAll)
            let markdown = try #require(window.firstResponder as? ViewerTextView)
            #expect(markdown === viewer.previewView || markdown === viewer.textView)
            #expect(markdown.string.contains("Some words here."))
            #expect(markdown.selectedRange() == NSRange(location: 0, length: markdown.string.utf16.count))
            #expect(pane.content.selection.paths == [m])
            // A PDF: all of its text, every page.
            let d = real(harness, "d.pdf")
            select(d, in: tab)
            #expect(await waitUntil { viewer.path == d && viewer.pdfView.document?.pageCount == 2 })
            tab.perform(.editSelectAll)
            let chosen = viewer.pdfView.currentSelection?.string ?? ""
            #expect(chosen.contains("Page 1") && chosen.contains("Page 2"), "\(chosen)")
            #expect(viewer.copiesWhatIsSelected && pane.content.selection.paths == [d])
            // A Word document Quick Look shows: once its page is there, Select All selects its text.
            let w = real(harness, "w.docx")
            select(w, in: tab)
            #expect(await waitUntil { viewer.path == w })
            func selected() async -> String {
                guard let web = viewer.quickLook.webView else { return "" }
                return (try? await web.evaluateJavaScript("window.getSelection().toString()") as? String) ?? ""
            }
            // By the clock, as Quick Look reads the document in a process of its own, which a busy Mac can keep a while.
            let deadline = ContinuousClock.now + .seconds(30)
            var selectedPage = false
            while ContinuousClock.now < deadline, !selectedPage {
                // The keyboard on Quick Look's preview itself, outside its page: Select All takes it into the page.
                if let preview = viewer.quickLook.preview { #expect(window.makeFirstResponder(preview)) }
                if tab.viewerSelectAll(in: pane) == .text, tab.selectAllInViewer(of: pane, beeps: false) {
                    selectedPage = await selected().contains("The document's words")
                }
                if !selectedPage { try? await Task.sleep(for: .milliseconds(100)) }
            }
            let selectedText = await selected()
            #expect(selectedPage, "selected \"\(selectedText)\"")
            #expect(window.firstResponder !== viewer.quickLook.preview)
            #expect(pane.content.selection.paths == [w])
            // A Keynote document, which Quick Look shows as pictures: nothing to select, whether it shows or not.
            let k = real(harness, "k.key")
            select(k, in: tab)
            #expect(await waitUntil { viewer.path == k })
            #expect(tab.viewerSelectAll(in: pane) == ViewerSelectAll.nothing && !tab.canPerform(.editSelectAll))
            #expect(!tab.selectAllInViewer(of: pane, beeps: false) && pane.content.selection.paths == [k])
            // A PDF with no text in it, as a scan has none: Select All selects nothing there, and says so.
            let b = real(harness, "b.pdf")
            select(b, in: tab)
            #expect(await waitUntil { viewer.path == b && viewer.pdfView.document != nil })
            #expect(tab.viewerSelectAll(in: pane) == .text)
            #expect(!tab.selectAllInViewer(of: pane, beeps: false) && pane.content.selection.paths == [b])
            #expect(window.firstResponder === viewer.pdfView)
            // A sound: nothing to select.
            let s = real(harness, "s.wav")
            select(s, in: tab)
            #expect(await waitUntil { viewer.path == s && viewer.mediaView.player != nil })
            #expect(tab.viewerSelectAll(in: pane) == ViewerSelectAll.nothing && !tab.canPerform(.editSelectAll))
            tab.perform(.editSelectAll)
            #expect(pane.content.selection.paths == [s])
            // A font, after the sound, so no page of a file before it stands in for it: Quick Look shows it with no
            // page, nothing to select, before it comes and after.
            let f = real(harness, "f.ttf")
            select(f, in: tab)
            #expect(await waitUntil { viewer.path == f && viewer.quickLook.preview != nil })
            let fontDeadline = ContinuousClock.now + .seconds(3)
            var fontSelects = false
            while ContinuousClock.now < fontDeadline, !fontSelects {
                fontSelects = tab.viewerSelectAll(in: pane) != ViewerSelectAll.nothing || tab.canPerform(.editSelectAll)
                try? await Task.sleep(for: .milliseconds(100))
            }
            #expect(!fontSelects && !tab.selectAllInViewer(of: pane, beeps: false))
            // RTF, which Quick Look shows as text that can't be selected: nothing to select, though Find finds in it.
            let r = real(harness, "r.rtf")
            select(r, in: tab)
            #expect(await waitUntil { viewer.path == r && viewer.quickLook.textView?.string.contains("Rich") == true })
            #expect(viewer.quickLook.textView?.isSelectable == false && viewer.canFind)
            #expect(tab.viewerSelectAll(in: pane) == ViewerSelectAll.nothing && !tab.canPerform(.editSelectAll))
        }

        /// A PDF is drawn by the viewer itself: it takes the keyboard as it opens at the pane's width, the size commands
        /// zoom it and Zoom to Fit takes it back to the pane's width, ← and → go to the next and previous file, the
        /// half-page keys move it, and Tab goes on to the next pane. Nothing else the viewer shows zooms.
        @Test func aPDFTakesTheKeyboardZoomsAndGoesOnToTheNextFile() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try writePDF(pages: 3, to: harness.folder.appending("d.pdf"))
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            let d = real(harness, "d.pdf")
            #expect(await waitUntil { pane.content.listedEntry(at: d) != nil })
            let window = try #require(tab.window)
            #expect(!tab.canPerform(.zoomToFit))

            select(d, in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.pdfView.document?.pageCount == 3 })
            let pdf = viewer.pdfView
            #expect(await waitUntil { window.firstResponder === pdf })
            window.layoutIfNeeded()
            #expect(pdf.fit == .width)
            #expect(tab.menuState.fileShown)
            #expect(tab.canPerform(.increaseSize) && tab.canPerform(.decreaseSize))
            #expect(pdf.fitsWidth && !tab.canPerform(.zoomToFit))

            let opened = pdf.scaleFactor
            tab.perform(.increaseSize)
            #expect(pdf.scaleFactor > opened)
            #expect(tab.canPerform(.zoomToFit))
            tab.perform(.resetSize)
            #expect(pdf.isActualSize)
            #expect(!tab.canPerform(.resetSize))
            tab.perform(.zoomToFit)
            #expect(pdf.fitsWidth)
            #expect(!tab.canPerform(.zoomToFit))
            window.layoutIfNeeded()
            #expect(abs(pdf.scaleFactor - opened) < 0.005)

            func send(_ characters: String, _ ignoring: String, _ keyCode: UInt16, _ flags: NSEvent.ModifierFlags = [])
                throws
            {
                window.sendEvent(
                    try #require(
                        NSEvent.keyEvent(
                            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                            windowNumber: window.windowNumber, context: nil, characters: characters,
                            charactersIgnoringModifiers: ignoring, isARepeat: false, keyCode: keyCode)))
            }
            // → and ← are the next and the previous file, from a PDF too; Go to Page and the page keys move its pages.
            let right = String(UnicodeScalar(UInt16(NSRightArrowFunctionKey))!)
            let left = String(UnicodeScalar(UInt16(NSLeftArrowFunctionKey))!)
            try send(right, right, 124, [.function, .numericPad])
            #expect(await waitUntil { viewer.path != d && viewer.file != nil && viewer.pdfView.document == nil })
            try send(left, left, 123, [.function, .numericPad])
            #expect(await waitUntil { viewer.path == d && viewer.pdfView.document?.pageCount == 3 })
            #expect(await waitUntil { window.firstResponder === pdf })
            window.layoutIfNeeded()

            let clip = try #require(pdf.documentView?.enclosingScrollView?.contentView)
            let top = clip.bounds.origin.y
            try send("\u{4}", "d", 2, [.control])
            #expect(abs(clip.bounds.origin.y - top) >= clip.bounds.height / 2 - 1)
            // ⌘=, ⌘+'s other key, which the menu doesn't listen for.
            let fitted = pdf.scaleFactor
            try send("=", "=", 24, [.command])
            #expect(pdf.scaleFactor > fitted)

            try send("\t", "\t", 48)
            #expect(!viewer.hasKeyboard)

            // Text: the size commands change the text's size, ⌘= too, and nothing fits.
            tab.focusPane(pane)
            tab.stepFile(by: -1)
            #expect(await waitUntil { viewer.isText })
            #expect(viewer.pdfView.document == nil)
            #expect(tab.canPerform(.increaseSize) && !tab.canPerform(.zoomToFit) && !tab.canPerform(.resetSize))
            #expect(tab.menuState.fileShowsText)
            let size = viewer.settings.fontSize
            try send("=", "=", 24, [.command])
            #expect(await waitUntil { viewer.settings.fontSize == size + 1 })
            tab.perform(.resetSize)
            #expect(await waitUntil { viewer.settings.fontSize == TextViewerSettings().fontSize })
        }

        /// A PDF's find bar marks every match and steps through them; Go to Page goes to a page by its number; Copy
        /// copies the text selected in it, not the file; and the next PDF opens at the zoom the one before was given.
        @Test func aPDFFindsGoesToAPageCopiesItsTextAndKeepsItsZoomForTheNext() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try writePDF(pages: 4, to: harness.folder.appending("d.pdf"))
            try writePDF(pages: 2, to: harness.folder.appending("e.pdf"))
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            let d = real(harness, "d.pdf")
            #expect(await waitUntil { pane.content.listedEntry(at: real(harness, "e.pdf")) != nil })
            select(d, in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.pdfView.document?.pageCount == 4 })
            let pdf = viewer.pdfView
            let window = try #require(tab.window)
            window.layoutIfNeeded()

            // Find, from the menu's ⌘F.
            #expect(viewer.canFind)
            tab.perform(.focusFileSearch)
            #expect(!viewer.findBar.isHidden)
            #expect((window.firstResponder as? NSView)?.isDescendant(of: viewer.findBar) == true)
            viewer.findBar.field.stringValue = "page"
            viewer.findBar.onChange("page")
            #expect(await waitUntil { !pdf.isFinding && pdf.matches.count == 4 })
            #expect(pdf.matchIndex == 0)
            viewer.findBar.onStep(true)
            #expect(pdf.matchIndex == 1)
            viewer.findBar.onStep(false)
            viewer.findBar.onStep(false)
            #expect(pdf.matchIndex == 3)
            viewer.closeFind()
            #expect(viewer.findBar.isHidden && pdf.matches.isEmpty && pdf.highlightedSelections == nil)
            #expect(window.firstResponder === pdf)

            // Go to Page.
            #expect(tab.canPerform(.goToPage))
            #expect(viewer.pageCount == 4)
            #expect(viewer.goToPage(2))
            #expect(await waitUntil { viewer.pageIndex == 2 })
            #expect(!viewer.goToPage(4))

            // Copy: the selected text goes on the clipboard, the file doesn't.
            NSPasteboard.general.clearContents()
            pdf.setCurrentSelection(
                pdf.document?.page(at: 0)?.selection(for: pdf.document!.page(at: 0)!.bounds(for: .mediaBox)),
                animate: false)
            tab.perform(.editCopy)
            #expect(NSPasteboard.general.string(forType: .string)?.contains("Page 1") == true)
            #expect(
                NSPasteboard.general.readObjects(forClasses: [NSURL.self]) as? [URL] == nil
                    || (NSPasteboard.general.readObjects(forClasses: [NSURL.self]) as? [URL])?.isEmpty == true)

            // The zoom chosen goes on to the next PDF.
            tab.perform(.resetSize)
            #expect(pdf.isActualSize)
            tab.stepFile(by: 1)
            #expect(await waitUntil { viewer.pdfView.document?.pageCount == 2 })
            #expect(viewer.pdfView.isActualSize)
            tab.perform(.zoomToFit)
            tab.stepFile(by: -1)
            #expect(await waitUntil { viewer.pdfView.document?.pageCount == 4 })
            #expect(viewer.pdfView.fitsWidth)
        }

        /// A PNG of `width` by `height` pixels.
        private func writePNG(width: Int, height: Int, to url: URL) throws {
            let rep = try #require(
                NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
                    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            try #require(rep.representation(using: .png, properties: [:])).write(to: url)
        }

        /// Over a picture, Copy takes the file shown, as Cut does, not the picture's pixels; Add to Copied, Add to Cut
        /// and Remove from Clipboard act on it too, never on the list's selection under it.
        @Test func overAPictureCopyAndTheClipboardsOwnTakeTheFileShown() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try writePNG(width: 400, height: 300, to: harness.folder.appending("p.png"))
            try writePNG(width: 40, height: 30, to: harness.folder.appending("q.png"))
            let tab = try await tabWithFiles(harness)
            let operations = AppWriteOperations(
                userData: harness.folder.url, directoryService: DirectoryService(), windows: harness.windows,
                trash: .standIn, emptyTrash: { (true, nil) }, log: { _ in })
            defer { withExtendedLifetime(operations) {} }
            let pane = tab.activePane
            let shown = real(harness, "p.png")
            #expect(await waitUntil { pane.content.listedEntry(at: real(harness, "q.png")) != nil })
            select(shown, in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.imageView.image != nil })
            #expect(viewer.keyboardInPages && !viewer.copiesWhatIsSelected)
            let clipboard = tab.services.clipboard
            tab.perform(.editCopy)
            #expect(clipboard.contents.sourcePaths == [shown])
            #expect(tab.canPerform(.removeFromClipboard))
            tab.perform(.removeFromClipboard)
            #expect(clipboard.contents.sourcePaths.isEmpty)
            #expect(tab.canPerform(.addToCopied) && tab.canPerform(.addToCut))
            tab.perform(.addToCopied)
            #expect(clipboard.contents.sourcePaths == [shown])
            // Stepped on, Add to Copied adds the next file shown.
            tab.stepFile(by: 1)
            #expect(await waitUntil { viewer.imageView.pixelSize.width == 40 })
            tab.perform(.addToCopied)
            #expect(Set(clipboard.contents.sourcePaths) == [shown, real(harness, "q.png")])

            // Over text, with the keyboard in it, they act on the file shown too; under a dialog they wait.
            let text = real(harness, "a.swift")
            _ = await tab.closeViewer(in: pane)
            #expect(pane.viewer == nil)
            select(text, in: tab)
            tab.perform(.viewFile)
            let textViewer = try #require(pane.viewer)
            #expect(await waitUntil { textViewer.isText && textViewer.textHasKeyboard })
            #expect(tab.canPerform(.addToCut))
            tab.perform(.addToCut)
            #expect(clipboard.contents.sourcePaths.contains(text))
            #expect(tab.canPerform(.removeFromClipboard))
            let scrim = InWindowAlerts.present(
                AlertContent(
                    title: "T", message: nil, buttons: [AlertButton(title: "OK", variant: .plain) {}], stacked: nil,
                    accessory: nil, onEscape: {}), in: try #require(tab.window))
            #expect(!tab.canPerform(.removeFromClipboard))
            scrim.dismiss()
        }

        /// A picture opens fitted and never enlarged; it zooms, shows at its actual size (its pixels as points) and
        /// fits the pane, enlarged if small; the next picture opens at the zoom chosen; Space isn't Quick Look's while
        /// a file has the keyboard.
        @Test func aPictureZoomsFitsAndKeepsItsZoomForTheNext() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try writePNG(width: 4000, height: 3000, to: harness.folder.appending("p.png"))
            try writePNG(width: 40, height: 30, to: harness.folder.appending("q.png"))
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            #expect(await waitUntil { pane.content.listedEntry(at: real(harness, "q.png")) != nil })
            select(real(harness, "p.png"), in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.imageView.image != nil })
            let picture = viewer.imageView
            let window = try #require(tab.window)
            window.layoutIfNeeded()
            #expect(picture.pixelSize == NSSize(width: 4000, height: 3000))
            #expect(picture.scale < 1 && picture.fit == .opening)
            #expect(viewer.hasKeyboard && viewer.keyboardInPages)
            #expect(tab.canPerform(.increaseSize) && tab.canPerform(.resetSize) && tab.canPerform(.zoomToFit))

            tab.perform(.resetSize)
            #expect(picture.isActualSize)
            tab.perform(.increaseSize)
            #expect(picture.scale > 1)
            tab.perform(.resetSize)

            // The small one opens at its actual size too, then fits the pane, enlarged.
            tab.stepFile(by: 1)
            #expect(await waitUntil { viewer.imageView.pixelSize.width == 40 })
            #expect(picture.isActualSize)
            tab.perform(.zoomToFit)
            #expect(picture.fits && picture.scale > 1)
            tab.stepFile(by: -1)
            #expect(await waitUntil { viewer.imageView.pixelSize.width == 4000 })
            #expect(picture.fits && picture.scale < 1)

            // Space with the keyboard in the picture is the picture's, not Quick Look's.
            var quickLooked: [String] = []
            tab.showQuickLook = { quickLooked.append($0) }
            window.makeFirstResponder(viewer.keyboardView)
            window.sendEvent(
                try #require(
                    NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                        windowNumber: window.windowNumber, context: nil, characters: " ",
                        charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49)))
            #expect(quickLooked.isEmpty)
        }

        /// Zoomed in, the next picture opens on the same part of the scene, as a share of its width and height: one
        /// half the size, then, from one turned, the point turned back upright. Fitted, the next opens fitted.
        @Test func theNextPictureZoomedInOpensOnTheSamePart() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try writePNG(width: 4000, height: 3000, to: harness.folder.appending("shot1.png"))
            try writePNG(width: 2000, height: 1500, to: harness.folder.appending("shot2.png"))
            try writePNG(width: 3000, height: 4000, to: harness.folder.appending("shot3.png"))
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            #expect(await waitUntil { pane.content.listedEntry(at: real(harness, "shot3.png")) != nil })
            select(real(harness, "shot1.png"), in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.imageView.image != nil })
            let picture = viewer.imageView
            try #require(tab.window).layoutIfNeeded()
            func near(_ point: CGPoint, _ x: CGFloat, _ y: CGFloat) -> Bool {
                abs(point.x - x) < 0.01 && abs(point.y - y) < 0.01
            }

            tab.perform(.resetSize)
            picture.move(middle: CGPoint(x: 0.75, y: 0.25))
            #expect(near(picture.place.middle, 0.75, 0.25), "\(picture.place.middle)")
            tab.stepFile(by: 1)
            #expect(
                await waitUntil { picture.pixelSize.width == 2000 && picture.image != nil },
                "\(String(describing: viewer.path)) \(picture.pixelSize)")
            #expect(picture.isActualSize)
            #expect(near(picture.place.middle, 0.75, 0.25), "\(picture.place.middle)")

            // Turned a quarter to the right, (0.6, 0.3) on screen is (0.3, 0.4) of the picture upright, where the next
            // one, opening upright, shows.
            #expect(viewer.runPictureCommand(.viewerRotateRight))
            picture.move(middle: CGPoint(x: 0.6, y: 0.3))
            #expect(near(picture.place.middle, 0.6, 0.3), "\(picture.place.middle)")
            tab.stepFile(by: 1)
            #expect(await waitUntil { picture.pixelSize.width == 3000 && picture.image != nil })
            #expect(picture.rotation == PictureRotation() && picture.isActualSize)
            #expect(near(picture.place.middle, 0.3, 0.4), "\(picture.place.middle)")

            // Fitted, the one before opens fitted, whole.
            tab.perform(.zoomToFit)
            tab.stepFile(by: -1)
            #expect(await waitUntil { picture.pixelSize.width == 2000 && picture.image != nil })
            #expect(picture.fits)
        }

        /// `seconds` of a quiet tone as a WAV: 8 kHz, one channel, 16 bits.
        private func writeWAV(seconds: Int, to url: URL) throws {
            let rate = 8000
            let samples = rate * seconds
            var data = Data()
            func append<T: FixedWidthInteger>(_ value: T) {
                withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
            }
            data.append(contentsOf: Array("RIFF".utf8))
            append(UInt32(36 + samples * 2))
            data.append(contentsOf: Array("WAVEfmt ".utf8))
            append(UInt32(16))
            append(UInt16(1))
            append(UInt16(1))
            append(UInt32(rate))
            append(UInt32(rate * 2))
            append(UInt16(2))
            append(UInt16(16))
            data.append(contentsOf: Array("data".utf8))
            append(UInt32(samples * 2))
            for index in 0..<samples { append(Int16(sin(Double(index) * 0.3) * 300)) }
            try data.write(to: url)
        }

        /// A sound or a movie plays in the pane, paused as it opens: Space plays and pauses, ⌥→ and ⌥← go five seconds
        /// forward and back, and it stops as the viewer closes.
        @Test func aSoundPlaysWithSpaceAndSeeksWithTheArrows() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try writeWAV(seconds: 12, to: harness.folder.appending("m.wav"))
            let tab = try await tabWithFiles(harness)
            let pane = tab.activePane
            let m = real(harness, "m.wav")
            #expect(await waitUntil { pane.content.listedEntry(at: m) != nil })
            select(m, in: tab)
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.mediaView.player != nil })
            let media = viewer.mediaView
            let window = try #require(tab.window)
            #expect(await waitUntil { viewer.keyboardInPages })
            #expect(!media.isPlaying)
            #expect(!tab.canPerform(.increaseSize) && !tab.canPerform(.goToPage))
            func send(_ characters: String, _ keyCode: UInt16, _ flags: NSEvent.ModifierFlags = []) throws {
                window.sendEvent(
                    try #require(
                        NSEvent.keyEvent(
                            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                            windowNumber: window.windowNumber, context: nil, characters: characters,
                            charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode)))
            }
            try send(" ", 49)
            #expect(await waitUntil { media.isPlaying })
            try send(" ", 49)
            #expect(await waitUntil { !media.isPlaying })
            let right = String(UnicodeScalar(UInt16(NSRightArrowFunctionKey))!)
            let left = String(UnicodeScalar(UInt16(NSLeftArrowFunctionKey))!)
            let start = media.player?.currentTime().seconds ?? 0
            try send(right, 124, [.option, .function, .numericPad])
            #expect(await waitUntil { (media.player?.currentTime().seconds ?? 0) >= start + 4.9 })
            try send(left, 123, [.option, .function, .numericPad])
            #expect(await waitUntil { abs((media.player?.currentTime().seconds ?? 0) - start) < 0.1 })

            try send(" ", 49)
            #expect(await waitUntil { media.isPlaying })
            #expect(await tab.closeViewer(in: pane))
            #expect(await waitUntil { pane.viewer == nil })
            #expect(!media.isPlaying)
        }
    }
}

/// Serves a page and the frame in it from hosts of their own, as Quick Look serves a spreadsheet and its sheet: the page
/// can't reach into the frame.
private final class PageServer: NSObject, WKURLSchemeHandler {
    private let pages: [String: String]

    init(_ pages: [String: String]) {
        self.pages = pages
    }

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        let host = task.request.url?.host() ?? ""
        let data = Data("<!doctype html><meta charset='utf-8'><body>\(pages[host] ?? "")</body>".utf8)
        guard let url = task.request.url else { return }
        task.didReceive(
            URLResponse(url: url, mimeType: "text/html", expectedContentLength: data.count, textEncodingName: "utf-8"))
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}
}
