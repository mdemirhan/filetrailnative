import AppKit
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    /// The viewer's picture tools (the filmstrip, the histogram, the exposure warnings, the info and the navigator) are
    /// each pane's, as Read or Edit is: a pane that never chose starts with the last choice made in any pane, which is
    /// the app's, and a choice made in a pane is that pane's from then on and the app's.
    @MainActor
    @Suite struct PictureToolsPerPaneTests {
        private func real(_ harness: ExplorerHarness, _ name: String = "") -> String {
            let path = name.isEmpty ? harness.folder.path : harness.folder.path + "/" + name
            guard let resolved = realpath(path, nil) else { return path }
            defer { free(resolved) }
            return String(cString: resolved)
        }

        /// A tab on the harness's folder with two pictures, read.
        private func tabWithPictures(_ harness: ExplorerHarness) async throws -> MainWindowController {
            for name in ["p.jpg", "q.jpg"] {
                try TestPictures.writeJPEG(width: 120, height: 80, color: .grey, to: harness.folder.appending(name))
            }
            let tab = try await harness.open()
            tab.perform(.refreshOrApplySearchSort)
            #expect(await waitUntil { tab.activePane.content.listedEntry(at: real(harness, "q.jpg")) != nil })
            return tab
        }

        /// The pane has read its folder.
        private func arrived(_ pane: BrowserPane) async {
            #expect(await waitUntil { pane.loaded && pane.hasShownFolder && !pane.isNavigating })
            await settle()
        }

        /// `name` shown in place of `pane`'s folder, its picture drawn.
        private func view(
            _ name: String, in pane: BrowserPane, of tab: MainWindowController, _ harness: ExplorerHarness
        ) async throws -> TextViewerController {
            tab.focusPane(pane)
            #expect(await waitUntil { pane.content.listedEntry(at: real(harness, name)) != nil })
            pane.content.select(paths: [real(harness, name)])
            tab.perform(.viewFile)
            let viewer = try #require(pane.viewer)
            #expect(await waitUntil { viewer.pictures.main.drawn != nil })
            return viewer
        }

        /// The tab the group opened after `tab`, read.
        private func opened(_ tab: MainWindowController, after count: Int) async throws -> MainWindowController {
            let group = try #require(tab.group)
            #expect(await waitUntil { group.tabs.count == count + 1 })
            let index = try #require(group.tabs.firstIndex { $0 === tab })
            let new = group.tabs[index + 1]
            new.servicesOverride = tab.servicesOverride
            #expect(await waitUntil { new.panes.allSatisfy { $0.loaded && !$0.isNavigating } })
            return new
        }

        // Unlike the tools, what Show in Toolbar ticks is the app's: a button ticked from one pane's bar shows in the
        // other pane's at once, and the app keeps it; Restore Default Toolbar, from either, keeps nothing again.
        @Test func showInToolbarIsTheAppsNotThePanes() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithPictures(harness)
            let left = tab.activePane
            let right = tab.openSecondPane(at: real(harness))
            await arrived(right)
            let leftViewer = try await view("p.jpg", in: left, of: tab, harness)
            let rightViewer = try await view("q.jpg", in: right, of: tab, harness)
            func header(_ viewer: TextViewerController) throws -> ViewerHeaderView {
                try #require(identified("textViewer.header", in: viewer.view).first as? ViewerHeaderView)
            }
            func navigatorShown(_ viewer: TextViewerController) -> Bool {
                identified("textViewer.item.navigator", in: viewer.view).first?.isHidden == false
            }
            func choose(_ title: String, from viewer: TextViewerController) throws {
                let event = try #require(
                    NSEvent.mouseEvent(
                        with: .rightMouseDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                        context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
                let item = try #require(try header(viewer).menu(for: event)?.items.first { $0.title == title })
                _ = (item.target as? NSObject)?.perform(item.action, with: item)
            }
            #expect(!navigatorShown(leftViewer) && !navigatorShown(rightViewer))

            try choose("Navigator", from: leftViewer)
            #expect(tab.preferences.textViewerSettings.toolbarItems?.contains(.navigator) == true)
            #expect(await waitUntil { navigatorShown(leftViewer) && navigatorShown(rightViewer) })
            #expect(rightViewer.settings.toolbarItems == tab.preferences.textViewerSettings.toolbarItems)
            // The panes' own tools are untouched by it.
            #expect(left.viewSizes?.pictureTools == right.viewSizes?.pictureTools)

            try choose("Restore Default Toolbar", from: rightViewer)
            #expect(tab.preferences.textViewerSettings.toolbarItems == nil)
            #expect(await waitUntil { !navigatorShown(leftViewer) && !navigatorShown(rightViewer) })
        }

        // A tool turned on in one pane leaves the other pane's as they were; the app's take each tool as chosen last,
        // in whichever pane.
        @Test func aToolTurnedOnInOnePaneLeavesTheOtherPanesAlone() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithPictures(harness)
            let left = tab.activePane
            let right = tab.openSecondPane(at: real(harness))
            await arrived(right)

            let leftViewer = try await view("p.jpg", in: left, of: tab, harness)
            let rightViewer = try await view("q.jpg", in: right, of: tab, harness)
            #expect(leftViewer.runPictureCommand(.viewerHistogram))
            #expect(left.viewSizes?.pictureTools.histogram == true)
            #expect(tab.preferences.textViewerSettings.pictureTools.histogram)
            #expect(await waitUntil { !leftViewer.pictures.main.panel.histogram.isHidden })
            // The other pane's viewer, told of the app's change, keeps its own.
            #expect(right.viewSizes?.pictureTools.histogram == false)
            #expect(!rightViewer.settings.pictureTools.histogram)
            #expect(rightViewer.pictures.main.panel.histogram.isHidden)

            // The info turned on and the filmstrip off on the right: the left's stay, the app's take both.
            #expect(rightViewer.runPictureCommand(.viewerInfo))
            #expect(rightViewer.runPictureCommand(.viewerFilmstrip))
            #expect(right.viewSizes?.pictureTools.info == true && right.viewSizes?.pictureTools.filmstrip == false)
            #expect(rightViewer.filmstrip.isHidden)
            #expect(left.viewSizes?.pictureTools.info == false && left.viewSizes?.pictureTools.filmstrip == true)
            #expect(!leftViewer.settings.pictureTools.info && leftViewer.settings.pictureTools.histogram)
            #expect(!leftViewer.filmstrip.isHidden)
            let app = tab.preferences.textViewerSettings.pictureTools
            #expect(app.histogram && app.info && !app.filmstrip && !app.exposureWarnings && app.navigator)

            // The navigator, from the Picture menu, is the pane's too.
            #expect(leftViewer.runPictureCommand(.viewerNavigator))
            #expect(left.viewSizes?.pictureTools.navigator == false && right.viewSizes?.pictureTools.navigator == true)
            #expect(rightViewer.settings.pictureTools.navigator)

            // A viewer opened again in the pane starts with the pane's, not the app's.
            #expect(await tab.closeViewer(in: right))
            let again = try await view("p.jpg", in: right, of: tab, harness)
            #expect(again.settings.pictureTools == right.viewSizes?.pictureTools)
            #expect(!again.settings.pictureTools.histogram && again.settings.pictureTools.info)
        }

        // A new window's pane, which never chose, starts with the last choice made in any pane.
        @Test func aPaneThatNeverChoseStartsWithTheLastChoice() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithPictures(harness)
            let viewer = try await view("p.jpg", in: tab.activePane, of: tab, harness)
            #expect(viewer.runPictureCommand(.viewerExposureWarnings))
            #expect(viewer.runPictureCommand(.viewerFilmstrip))

            let fresh = try await harness.open()
            #expect(fresh !== tab)
            let viewerThere = try await view("q.jpg", in: fresh.activePane, of: fresh, harness)
            #expect(viewerThere.settings.pictureTools.exposureWarnings && !viewerThere.settings.pictureTools.filmstrip)
            #expect(fresh.activePane.viewSizes?.pictureTools == tab.activePane.viewSizes?.pictureTools)
            fresh.window?.close()
        }

        // A pane opened as a copy of the active one, Duplicate Tab and the saved tab carry the pane's tools; Swap
        // Panes moves them with their panes.
        @Test func copiesDuplicatesSavedTabsAndSwapPanesCarryThem() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await tabWithPictures(harness)
            let left = tab.activePane
            let viewer = try await view("p.jpg", in: left, of: tab, harness)
            #expect(viewer.runPictureCommand(.viewerHistogram))
            #expect(await tab.closeViewer(in: left))
            // The app's then turned back, as another pane would: the left keeps its own.
            tab.updatePreferences { $0.textViewerSettings.pictureTools.histogram = false }
            #expect(left.viewSizes?.pictureTools.histogram == true)

            // Two Panes on the active pane's folder copies it.
            tab.focusPane(left)
            let right = tab.openSecondPane()
            await arrived(right)
            #expect(right.viewSizes?.pictureTools.histogram == true)
            let rightViewer = try await view("q.jpg", in: right, of: tab, harness)
            #expect(rightViewer.runPictureCommand(.viewerHistogram))
            #expect(rightViewer.runPictureCommand(.viewerInfo))
            #expect(await tab.closeViewer(in: right))
            let leftTools = try #require(left.viewSizes?.pictureTools)
            let rightTools = try #require(right.viewSizes?.pictureTools)
            #expect(leftTools.histogram && !leftTools.info && !rightTools.histogram && rightTools.info)

            // Saved with the tab, each pane's own.
            let saved = tab.openTab
            #expect(saved.viewSizes?.pictureTools == leftTools)
            #expect(saved.secondPane?.viewSizes?.pictureTools == rightTools)

            // Duplicate Tab: both panes keep theirs.
            let group = try #require(tab.group)
            group.duplicateTab(tab)
            let copy = try await opened(tab, after: 1)
            #expect(copy.panes.count == 2)
            #expect(copy.panes[0].viewSizes?.pictureTools == leftTools)
            #expect(copy.panes[1].viewSizes?.pictureTools == rightTools)
            let copied = try await view("p.jpg", in: copy.panes[1], of: copy, harness)
            #expect(copied.settings.pictureTools == rightTools)
            #expect(await copy.closeViewer(in: copy.panes[1]))
            group.closeTab(copy)
            #expect(await waitUntil { group.tabs.count == 1 })

            // Swap Panes: the tools go with their panes.
            tab.swapPanes()
            #expect(tab.panes[0] === right && tab.panes[1] === left)
            #expect(tab.openTab.viewSizes?.pictureTools == rightTools)
            #expect(tab.openTab.secondPane?.viewSizes?.pictureTools == leftTools)
        }

        // Kept at quit and brought back at launch, each pane's own.
        @Test func theToolsComeBackAtLaunch() async throws {
            let harness = try ExplorerHarness.windowless()
            let tab = try await tabWithPictures(harness)
            let left = tab.activePane
            let right = tab.openSecondPane(at: real(harness))
            await arrived(right)
            let viewer = try await view("p.jpg", in: right, of: tab, harness)
            #expect(viewer.runPictureCommand(.viewerInfo))
            #expect(await tab.closeViewer(in: right))
            tab.updatePreferences { $0.textViewerSettings.pictureTools.info = false }
            #expect(left.viewSizes?.pictureTools.info == false && right.viewSizes?.pictureTools.info == true)
            tab.group?.saveSession()
            harness.store.flush()

            let again = try ExplorerHarness(onScreen: false, startingAgainOn: harness.folder)
            again.windows.home = harness.windows.home
            let restored = try await again.openWhatWasKept()
            #expect(await waitUntil { restored.panes.count == 2 && restored.panes.allSatisfy(\.loaded) })
            #expect(restored.panes[0].viewSizes?.pictureTools.info == false)
            #expect(restored.panes[1].viewSizes?.pictureTools.info == true)
            #expect(!restored.preferences.textViewerSettings.pictureTools.info)
            for each in again.windows.allTabs { each.window?.close() }
            await settle()
            await harness.close()
        }
    }
}
