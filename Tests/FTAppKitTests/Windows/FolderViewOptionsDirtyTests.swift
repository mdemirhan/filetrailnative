// Checks every option a folder's view can keep, one by one, through the paths the app changes it by: kept, a change is
// that option's alone, unsaved, with its dot, and the pane's own settings stay; changed back by hand, no change; not
// kept, a change is the pane's own and nothing of the folder's view is unsaved; kept again, it is.
import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct FolderViewOptionsDirtyTests {
        /// One option: the setting that keeps it, what the test does first (in the pane, before the folder's view is
        /// remembered), the change and the change back as the app makes them, and what shows of it.
        struct Option: CustomStringConvertible {
            let name: String
            let setting: FolderViewSetting
            var setUp: @MainActor (MainWindowController, BrowserPane) -> Void = { _, _ in }
            let change: @MainActor (MainWindowController, BrowserPane) -> Void
            let changeBack: @MainActor (MainWindowController, BrowserPane) -> Void
            /// What shows of it now.
            let shown: @MainActor (MainWindowController, BrowserPane) -> String
            var description: String { name }
        }

        private static func widths(_ pane: BrowserPane, _ tab: MainWindowController) -> [DetailColumn: Double] {
            let now = pane.shownPreferences(tab.preferences).detailColumnWidths
            return Dictionary(
                uniqueKeysWithValues: DetailColumnKey.allCases.compactMap { key in
                    DetailColumn(rawValue: key.rawValue).map { ($0, Double(now[key])) }
                })
        }

        private static func look(_ pane: BrowserPane, _ tab: MainWindowController, _ layout: PreviewsLayout)
            -> PreviewLook
        {
            pane.shownPreferences(tab.preferences).previewLooks[layout]
        }

        nonisolated private static func previewOptions(_ layout: PreviewsLayout) -> [Option] {
            let setting = FolderViewSetting.options(of: layout.view)
            let name = layout.title
            @MainActor func shown(_ tab: MainWindowController, _ pane: BrowserPane) -> String {
                let preferences = pane.shownPreferences(tab.preferences)
                return "\(preferences.previewPointSizes[layout]) \(preferences.previewLooks[layout]) "
                    + "\(preferences.previewSidecars[layout])"
            }
            func changeLook(_ change: @escaping @Sendable (inout PreviewLook) -> Void)
                -> @MainActor (MainWindowController, BrowserPane) -> Void
            {
                { tab, pane in
                    var look = look(pane, tab, layout)
                    change(&look)
                    pane.content.onPreviewLookChanged?(layout, look)
                }
            }
            return [
                Option(
                    name: "\(name) size", setting: setting,
                    change: { _, pane in pane.content.onPreviewSizeChanged?(layout, 320) },
                    changeBack: { _, pane in
                        pane.content.onPreviewSizeChanged?(layout, AppPreferenceLimits.previewSizeDefault(layout))
                    }, shown: shown),
                Option(
                    name: "\(name) captions", setting: setting,
                    change: changeLook { $0.caption = .details },
                    changeBack: changeLook { $0.caption = PreviewLooks.defaults[layout].caption }, shown: shown),
                Option(
                    name: "\(name) caption place", setting: setting,
                    setUp: { tab, pane in changeLook { $0.caption = .name }(tab, pane) },
                    change: changeLook { $0.captionPlace = .over },
                    changeBack: changeLook { $0.captionPlace = .under }, shown: shown),
                Option(
                    name: "\(name) background", setting: setting,
                    change: changeLook { $0.background = .neutralGrey },
                    changeBack: changeLook { $0.background = .window }, shown: shown),
                Option(
                    name: "\(name) sidecars", setting: setting,
                    change: { _, pane in pane.content.onSidecarModeChanged?(layout, .fold) },
                    changeBack: { _, pane in pane.content.onSidecarModeChanged?(layout, .files) }, shown: shown),
            ]
        }

        /// Every option, each through the path the app changes it by: a view chosen, a command, the status bar's size,
        /// a column's header, a preview view's options, the Viewer's bar.
        nonisolated static var options: [Option] {
            var options = [
                Option(
                    name: "View", setting: .view,
                    change: { tab, _ in tab.setMode(.details) }, changeBack: { tab, _ in tab.setMode(.icons) },
                    shown: { _, pane in "\(pane.shownMode)" }),
                Option(
                    name: "Group By", setting: .groupBy,
                    change: { tab, _ in tab.perform(.groupByKind) },
                    changeBack: { tab, _ in tab.perform(.groupByNone) },
                    shown: { _, pane in "\(pane.shownGroupBy)" }),
                Option(
                    name: "Group order", setting: .groupBy,
                    setUp: { tab, _ in tab.perform(.groupByKind) },
                    change: { tab, _ in tab.perform(.reverseGroupOrder) },
                    changeBack: { tab, _ in tab.perform(.reverseGroupOrder) },
                    shown: { _, pane in "\(pane.shownGroupReversed)" }),
                Option(
                    name: "Group order, back by None and Kind", setting: .groupBy,
                    setUp: { tab, _ in tab.perform(.groupByKind) },
                    change: { tab, _ in tab.perform(.reverseGroupOrder) },
                    changeBack: { tab, _ in
                        tab.perform(.groupByNone)
                        tab.perform(.groupByKind)
                    },
                    shown: { _, pane in "\(pane.shownGroupBy) \(pane.shownGroupReversed)" }),
                Option(
                    name: "Sort By", setting: .sort,
                    change: { tab, _ in tab.perform(.sortBySize) }, changeBack: { tab, _ in tab.perform(.sortByName) },
                    shown: { _, pane in "\(pane.shownSortBy)" }),
                Option(
                    name: "Sort direction", setting: .sort,
                    change: { tab, _ in tab.perform(.sortByName) }, changeBack: { tab, _ in tab.perform(.sortByName) },
                    shown: { _, pane in "\(pane.shownSortDirection)" }),
                Option(
                    name: "Folders First", setting: .foldersFirst,
                    change: { tab, _ in tab.perform(.toggleFoldersFirst) },
                    changeBack: { tab, _ in tab.perform(.toggleFoldersFirst) },
                    shown: { _, pane in "\(pane.shownFoldersFirst)" }),
                Option(
                    name: "Column shown", setting: .columns,
                    change: { tab, pane in tab.toggleColumn(.permissions, in: pane) },
                    changeBack: { tab, pane in tab.toggleColumn(.permissions, in: pane) },
                    shown: { tab, pane in "\(pane.shownPreferences(tab.preferences).detailColumns)" }),
                Option(
                    name: "Column order", setting: .columns,
                    change: { tab, pane in tab.moveColumn(.modified, by: 1, in: pane) },
                    changeBack: { tab, pane in tab.moveColumn(.modified, by: -1, in: pane) },
                    shown: { tab, pane in "\(pane.shownPreferences(tab.preferences).detailColumnOrder)" }),
                Option(
                    name: "Column width", setting: .columns,
                    change: { tab, pane in
                        var widths = widths(pane, tab)
                        widths[.name] = (widths[.name] ?? 0) + 40
                        pane.content.onColumnWidthsChanged?(widths)
                    },
                    changeBack: { tab, pane in
                        var widths = widths(pane, tab)
                        widths[.name] = (widths[.name] ?? 0) - 40
                        pane.content.onColumnWidthsChanged?(widths)
                    },
                    shown: { tab, pane in "\(pane.shownPreferences(tab.preferences).detailColumnWidths)" }),
                Option(
                    name: "Icon size", setting: .icons,
                    change: { _, pane in pane.content.onIconSizeChanged?(96) },
                    changeBack: { _, pane in pane.content.onIconSizeChanged?(AppPreferenceLimits.iconSizeDefault) },
                    shown: { tab, pane in "\(pane.shownPreferences(tab.preferences).iconSize)" }),
                Option(
                    name: "Compact List width", setting: .compactList,
                    change: { _, pane in pane.content.onCompactListWidthChanged?(400) },
                    changeBack: { _, pane in
                        pane.content.onCompactListWidthChanged?(AppPreferenceLimits.compactListWidthDefault)
                    },
                    shown: { tab, pane in "\(pane.shownPreferences(tab.preferences).compactListWidth)" }),
            ]
            options += PreviewsLayout.allCases.flatMap(previewOptions)
            let inViewer: @MainActor (MainWindowController, BrowserPane) -> Void = { tab, _ in
                tab.perform(.viewAsViewer)
            }
            options += [
                Option(
                    name: "Viewer background", setting: .viewer,
                    change: { _, pane in pane.content.onViewerBackgroundChanged?(.black) },
                    changeBack: { _, pane in pane.content.onViewerBackgroundChanged?(.window) },
                    shown: { tab, pane in "\(pane.shownPreferences(tab.preferences).viewerBackground)" }),
                Option(
                    name: "Viewer sidecars", setting: .viewer,
                    change: { _, pane in pane.content.onViewerSidecarsChanged?(.files) },
                    changeBack: { _, pane in pane.content.onViewerSidecarsChanged?(.fold) },
                    shown: { tab, pane in "\(pane.shownPreferences(tab.preferences).viewerSidecars)" }),
                Option(
                    name: "Viewer Read or Edit", setting: .viewer, setUp: inViewer,
                    change: { _, pane in pane.viewer?.onEditingChosen(true) },
                    changeBack: { _, pane in pane.viewer?.onEditingChosen(false) },
                    shown: { _, pane in "\(pane.viewerDefaults.editing)" }),
                Option(
                    name: "Viewer picture tools", setting: .viewer, setUp: inViewer,
                    change: { tab, pane in
                        guard let viewer = pane.viewer else { return }
                        var settings = pane.viewerSettings(tab.preferences)
                        settings.pictureTools.histogram.toggle()
                        viewer.onSettingsChange(settings)
                    },
                    changeBack: { tab, pane in
                        guard let viewer = pane.viewer else { return }
                        var settings = pane.viewerSettings(tab.preferences)
                        settings.pictureTools.histogram.toggle()
                        viewer.onSettingsChange(settings)
                    },
                    shown: { tab, pane in "\(pane.viewerSettings(tab.preferences).pictureTools)" }),
            ]
            return options
        }

        /// The pane's own settings, and the app's, which a change of the folder's view leaves as they are.
        private func own(_ tab: MainWindowController, _ pane: BrowserPane) -> String {
            [
                "\(pane.viewMode)", "\(pane.sortBy)", "\(pane.sortDirection)", "\(pane.foldersFirst)",
                "\(pane.groupBy)", "\(pane.groupReversed)", "\(String(describing: pane.viewSizes))",
                "\(PaneViewSizes(tab.preferences))",
            ].joined(separator: "|")
        }

        private func real(_ harness: ExplorerHarness, _ name: String) -> String {
            let path = harness.folder.path + "/" + name
            guard let resolved = realpath(path, nil) else { return path }
            defer { free(resolved) }
            return String(cString: resolved)
        }

        /// Folder View Options' panel of each view's options.
        private func panel(_ popover: FolderViewPopover) -> ViewOptionsPanel? {
            SheetInput.all(ViewOptionsPanel.self, in: popover.contentView).first
        }

        @Test(arguments: Self.options.map(\.name))
        func eachOptionIsUnsavedOnlyWhereItIsKept(_ name: String) async throws {
            let option = try #require(Self.options.first { $0.name == name })
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            try TestPictures.writeJPEG(
                width: 60, height: 40, color: .blue, to: harness.folder.appending("Alpha/picture.jpg"))
            let tab = try await harness.open()
            let pane = tab.activePane
            tab.setMode(.icons)
            await tab.navigate(to: real(harness, "Alpha"))
            #expect(await waitUntil { !tab.isNavigating })
            pane.content.select(paths: [real(harness, "Alpha/picture.jpg")])
            option.setUp(tab, pane)
            if pane.shownMode == .viewer { #expect(await waitUntil { pane.viewer != nil }) }

            // Kept: the change is the folder's view's, that option's setting alone, with its dot.
            tab.perform(.rememberFolderView)
            #expect(pane.shownFolderView?.hasUnsavedChanges == false)
            let popover = FolderViewPopover(pane: pane, tab: tab, dismiss: {})
            let ownBefore = own(tab, pane)
            let shownBefore = option.shown(tab, pane)
            option.change(tab, pane)
            #expect(option.shown(tab, pane) != shownBefore, "\(option): the change shows")
            #expect(pane.shownFolderView?.unsaved == [option.setting], "\(option)")
            #expect(pane.content.contentShell.pathBarRow.folderViewMark?.changed == true, "\(option)")
            #expect(own(tab, pane) == ownBefore, "\(option): the pane's own settings stay")
            popover.refresh()
            if FolderViewSetting.eachView.contains(option.setting) {
                #expect(panel(popover)?.changedMarksForTesting == [option.setting], "\(option): the dot on its icon")
                #expect(panel(popover)?.keptMarksForTesting == Set(FolderViewSetting.eachView), "\(option)")
                panel(popover)?.choose(option.setting)
                #expect(panel(popover)?.showsChangedMark == true, "\(option): the dot by its checkbox")
            }
            // Changed back by hand: no change.
            option.changeBack(tab, pane)
            #expect(option.shown(tab, pane) == shownBefore, "\(option): back")
            #expect(pane.shownFolderView?.hasUnsavedChanges == false, "\(option): back is no change")
            #expect(pane.content.contentShell.pathBarRow.folderViewMark?.changed == false, "\(option)")

            // Not kept, saved so: the change is the pane's own; nothing of the folder's view is unsaved.
            pane.setFolderViewKeeps(option.setting, false)
            tab.perform(.updateFolderView)
            let saved = try #require(pane.folderViews.views.own(real(harness, "Alpha")))
            #expect(!saved.keeps.keeps(option.setting), "\(option)")
            #expect(pane.shownFolderView?.hasUnsavedChanges == false)
            let ownUnkept = own(tab, pane)
            option.change(tab, pane)
            #expect(
                pane.shownFolderView?.hasUnsavedChanges == false,
                "\(option): not kept, no change of the view: \(pane.shownFolderView?.unsaved ?? [])")
            #expect(pane.content.contentShell.pathBarRow.folderViewMark?.changed == false, "\(option)")
            #expect(own(tab, pane) != ownUnkept, "\(option): the pane's own changed")
            popover.refresh()
            if FolderViewSetting.eachView.contains(option.setting), let shown = panel(popover) {
                if shown.shown != option.setting { shown.choose(option.setting) }
                let chosen = try #require(panel(popover))
                #expect(!chosen.showsChangedMark && chosen.keepNoteForTesting == "Follows the pane", "\(option)")
                #expect(!chosen.keptMarksForTesting.contains(option.setting) && chosen.changedMarksForTesting.isEmpty)
            }
            // Kept again: the value on screen, unsaved, saved as not kept.
            pane.setFolderViewKeeps(option.setting, true)
            #expect(pane.shownFolderView?.unsaved == [option.setting], "\(option): kept again")
            let view = try #require(pane.shownFolderView)
            #expect(FolderViewText.saved(option.setting, of: view) == "Saved: not kept")
            tab.perform(.revertFolderView)
            #expect(pane.shownFolderView?.hasUnsavedChanges == false)
            option.changeBack(tab, pane)
        }

        // A folder's Viewer kept before it kept Read or Edit and the picture tools: its background changed and changed
        // back in Folder View Options is no change, and saved, it still leaves those two to the pane.
        @Test func aViewerKeptWithoutReadOrEditStaysWithoutThem() async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            let pane = tab.activePane
            let alpha = real(harness, "Alpha")
            pane.folderViews.update(from: nil) {
                $0.set(
                    FolderView(
                        path: alpha, keeps: FolderViewKeeps(viewer: ViewerKeeps(background: .window, sidecars: .fold))))
            }
            await tab.navigate(to: alpha)
            #expect(await waitUntil { !tab.isNavigating })
            #expect(pane.shownFolderView?.saved.viewer?.editing == nil)
            pane.setFolderViewValue(.viewer) { $0.viewer?.background = .black }
            #expect(pane.shownFolderView?.unsaved == [.viewer])
            pane.setFolderViewValue(.viewer) { $0.viewer?.background = .window }
            #expect(pane.shownFolderView?.hasUnsavedChanges == false)
            // Read or Edit chosen there is kept.
            pane.setFolderViewValue(.viewer) { $0.viewer?.editing = true }
            #expect(pane.shownFolderView?.shown.viewer?.editing == true)
            tab.perform(.revertFolderView)
            pane.setFolderViewValue(.viewer) { $0.viewer?.background = .black }
            tab.perform(.updateFolderView)
            let kept = pane.folderViews.views.own(alpha)?.keeps.viewer
            #expect(kept?.background == .black && kept?.editing == nil && kept?.pictureTools == nil)
        }

        // Every option is listed, and each setting has at least one.
        @Test func everySettingHasItsOptionsChecked() {
            let settings = Set(Self.options.map(\.setting))
            #expect(settings == Set(FolderViewSetting.allCases))
            #expect(Self.options.filter { $0.setting == .previewGrid }.count == 5)
            #expect(Self.options.filter { $0.setting == .previewRows }.count == 5)
        }
    }
}
