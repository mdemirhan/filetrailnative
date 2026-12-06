// Checks every control of Folder View Options and of Tab View Options's View page, one by one: a value chosen in
// Folder View Options is that option's change alone, unsaved, the saved view as it was; one chosen in Tab View
// Options is kept, with that value, and what the tab view keeps of nothing else changes.
import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct ViewOptionsControlsTests {
        /// One control: its id after the window's prefix, the view whose options it is under (nil: a row of its own),
        /// the value to choose, and the setting it changes (nil: a tab view's Follow, which a folder's view hasn't).
        struct Control: CustomStringConvertible, Sendable {
            let id: String
            let row: ExplorerViewMode?
            let value: String
            let setting: FolderViewSetting?
            /// The box that keeps it, checked first where its controls are dimmed until it is.
            var keep: String? = nil
            var description: String { "\(id) → \(value)" }
        }

        /// Folder View Options' controls, every one: the View and Closes To, the three of every view, and each view's
        /// lines.
        nonisolated static let popoverControls: [Control] = {
            var controls = [
                Control(id: "view", row: nil, value: "Preview Rows", setting: .view),
                Control(id: "viewerClosesTo", row: nil, value: "Compact List", setting: .view),
                Control(id: "groupBy", row: nil, value: "Kind", setting: .groupBy),
                Control(id: "sort", row: nil, value: "Size", setting: .sort),
                Control(id: "direction", row: nil, value: "Descending", setting: .sort),
                Control(id: "foldersFirst", row: nil, value: "Mixed with Files", setting: .foldersFirst),
                Control(id: "size.icons", row: .icons, value: "96 pt", setting: .icons),
                Control(id: "size.compactList", row: .list, value: "400 pt", setting: .compactList),
            ]
            for layout in PreviewsLayout.allCases {
                let row = layout.view
                controls += [
                    Control(
                        id: "size.\(ViewOptionsPanel.name(of: row))", row: row, value: "320 pt",
                        setting: .preview(layout, .size)),
                    Control(id: "previewCaptions", row: row, value: "Details", setting: .preview(layout, .captions)),
                    Control(
                        id: "previewBackground", row: row, value: "Neutral Grey", setting: .preview(layout, .background)
                    ),
                    Control(
                        id: "previewSidecars", row: row, value: "Fold into Pictures",
                        setting: .preview(layout, .sidecars)),
                ]
            }
            controls += [
                Control(id: "viewerBackground", row: .viewer, value: "Black", setting: .viewerBackground),
                Control(id: "viewerSidecars", row: .viewer, value: "Show as Files", setting: .viewerSidecars),
                Control(id: "viewerEditing", row: .viewer, value: "Edit", setting: .viewerEditing),
                Control(id: "pictureTools", row: .viewer, value: "Histogram", setting: .pictureTools),
            ]
            return controls
        }()

        private func real(_ harness: ExplorerHarness, _ name: String) -> String {
            let path = harness.folder.path + "/" + name
            guard let resolved = realpath(path, nil) else { return path }
            defer { free(resolved) }
            return String(cString: resolved)
        }

        /// `value` chosen in the control `id` under `root`: an item of a pop-up or a pull-down, or a size typed and
        /// taken.
        private func choose(_ value: String, in id: String, of root: NSView) throws {
            if let box = SheetInput.control(id, in: root, as: SizeComboBox.self) {
                #expect(box.isEnabled, "\(id) is dimmed")
                box.stringValue = value
                box.take()
                return
            }
            let popup = try #require(SheetInput.control(id, in: root, as: NSPopUpButton.self), "no \(id)")
            #expect(popup.isEnabled, "\(id) is dimmed")
            if popup.pullsDown {
                let index = try #require(popup.itemTitles.dropFirst().firstIndex(of: value), "no \(value)")
                popup.selectItem(at: index)
                NSApp.sendAction(try #require(popup.action), to: popup.target, from: popup)
            } else {
                try SheetInput.choose(value, in: id, of: root)
            }
        }

        private func openRow(_ mode: ExplorerViewMode?, in root: NSView) throws {
            guard let mode else { return }
            let panel = try #require(SheetInput.all(ViewOptionsPanel.self, in: root).first)
            if panel.shown != mode { panel.choose(mode) }
        }

        @Test(arguments: Self.popoverControls)
        func eachFolderViewControlChangesItsOptionAlone(_ control: Control) async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            let pane = tab.activePane
            tab.setMode(.icons)
            await tab.navigate(to: real(harness, "Alpha"))
            #expect(await waitUntil { !tab.isNavigating })
            if control.id == "viewerClosesTo" {
                pane.setFolderViewKeeps(.view, true)
                pane.setFolderViewValue(.view) { $0.setView(.viewer, closingTo: .icons) }
            }
            tab.perform(.rememberFolderView)
            let saved = try #require(pane.shownFolderView?.saved)
            let popover = FolderViewPopover(pane: pane, tab: tab, dismiss: {})
            try openRow(control.row, in: popover.contentView)
            let setting = try #require(control.setting)
            let before = FolderViewText.value(setting, of: pane.shownKeeps)
            try choose(control.value, in: "folderViewPopover.\(control.id)", of: popover.contentView)
            #expect(pane.shownFolderView?.unsaved == [setting], "\(control)")
            #expect(FolderViewText.value(setting, of: pane.shownKeeps) != before, "\(control): shows")
            #expect(pane.shownFolderView?.saved == saved, "\(control): the saved view stays")
            // Shown again as chosen.
            popover.refresh()
            try openRow(control.row, in: popover.contentView)
            if let popup = SheetInput.control(
                "folderViewPopover.\(control.id)", in: popover.contentView, as: NSPopUpButton.self), !popup.pullsDown
            {
                #expect(popup.titleOfSelectedItem == control.value, "\(control)")
            }
            tab.perform(.updateFolderView)
            #expect(pane.shownFolderView?.hasUnsavedChanges == false)
            #expect(pane.folderViews.views.own(real(harness, "Alpha"))?.keeps == pane.shownFolderView?.shown)
        }

        /// Tab View Options' View page controls, every one.
        nonisolated static let sheetControls: [Control] = {
            var controls = [
                Control(id: "view", row: nil, value: "Preview Rows", setting: .view),
                Control(id: "viewerClosesTo", row: nil, value: "Compact List", setting: .view),
                Control(id: "groupBy", row: nil, value: "Kind", setting: .groupBy, keep: "keep.Group By"),
                Control(id: "sortBy", row: nil, value: "Size", setting: .sort, keep: "keep.Sort By"),
                Control(id: "sortOrder", row: nil, value: "Descending", setting: .sort, keep: "keep.Sort By"),
                Control(
                    id: "foldersFirst", row: nil, value: "Mixed with Files", setting: .foldersFirst,
                    keep: "keep.Folders First"),
                Control(id: "size.icons", row: .icons, value: "96 pt", setting: .icons, keep: "keepView"),
                Control(id: "size.compactList", row: .list, value: "400 pt", setting: .compactList, keep: "keepView"),
            ]
            for layout in PreviewsLayout.allCases {
                let (row, key) = (layout.view, layout.rawValue)
                let lines: [(String, String, PreviewViewKeeps.Part)] = [
                    ("previewSize", "320 pt", .size), ("previewCaptions", "Details", .captions),
                    ("previewBackground", "Neutral Grey", .background),
                    ("previewSidecars", "Fold into Pictures", .sidecars),
                ]
                controls += lines.map { id, value, part in
                    let setting = FolderViewSetting.preview(layout, part)
                    return Control(
                        id: "\(id).\(key)", row: row, value: value, setting: setting, keep: "keep.\(setting.rawValue)")
                }
            }
            controls += [
                Control(
                    id: "viewerBackground", row: .viewer, value: "Black", setting: .viewerBackground,
                    keep: "keep.viewerBackground"),
                Control(
                    id: "viewerSidecars", row: .viewer, value: "Show as Files", setting: .viewerSidecars,
                    keep: "keep.viewerSidecars"),
                Control(
                    id: "readEdit", row: .viewer, value: "Edit", setting: .viewerEditing, keep: "keep.viewerEditing"),
                Control(id: "follow", row: .viewer, value: "Off", setting: nil, keep: "keep.viewerFollows"),
                Control(
                    id: "pictureTools", row: .viewer, value: "Histogram", setting: .pictureTools,
                    keep: "keep.pictureTools"),
            ]
            return controls
        }()

        /// What a tab view keeps of a pane, for one setting (nil: Follow): the part of `PaneKeeps` it is kept in, as it
        /// reads.
        private static func kept(_ setting: FolderViewSetting?, _ pane: PaneKeeps?) -> String {
            guard let pane else { return "nothing" }
            guard let setting else { return String(describing: pane.viewerFollows) }
            if let preview = setting.previewPart {
                var sizes = ViewSizesKeeps()
                sizes.take(preview.part, of: preview.layout, from: pane.sizes ?? ViewSizesKeeps())
                return "\(sizes)"
            }
            switch setting {
            case .view: return "\(String(describing: pane.view.view)) \(String(describing: pane.opensViewer))"
            case .viewerBackground: return String(describing: pane.view.viewer?.background)
            case .viewerSidecars: return String(describing: pane.view.viewer?.sidecars)
            case .viewerEditing: return String(describing: pane.viewerEditing)
            case .pictureTools: return String(describing: pane.pictureTools)
            case .icons, .compactList:
                var sizes = ViewSizesKeeps()
                if let size = setting.size { sizes.take(size, from: pane.sizes ?? ViewSizesKeeps()) }
                return "\(sizes)"
            default:
                var view = FolderViewKeeps()
                view.take(setting, from: pane.view)
                return "\(view)"
            }
        }

        /// Whether the sheet's pane keeps `setting` (nil: Follow).
        private static func keeps(_ setting: FolderViewSetting?, _ pane: TabViewDraft.Pane) -> Bool {
            setting.map(pane.kept.contains) ?? pane.keepsFollows
        }

        @Test(arguments: Self.sheetControls)
        func eachTabViewControlKeepsItsOptionAlone(_ control: Control) async throws {
            let harness = try ExplorerHarness.windowless()
            defer { Task { await harness.close() } }
            let tab = try await harness.open()
            tab.perform(.saveTabView)
            let sheet = try SheetInput.tabSheet(tab)
            if control.id == "viewerClosesTo" { try SheetInput.choose("Viewer", in: "tabViewOptions.view", of: sheet) }
            try openRow(control.row, in: sheet)
            if let keep = control.keep {
                try SheetInput.click("tabViewOptions.\(keep)", in: sheet)
                #expect(Self.keeps(control.setting, sheet.draft.active), "\(control): checked")
            }
            let before = sheet.draft.keeps.pane
            try choose(control.value, in: "tabViewOptions.\(control.id)", of: sheet)
            let after = sheet.draft.keeps.pane
            #expect(Self.keeps(control.setting, sheet.draft.active), "\(control): kept")
            #expect(Self.kept(control.setting, after) != Self.kept(control.setting, before), "\(control): keeps it")
            // Nothing else changes of what it keeps.
            for setting in FolderViewSetting.allCases.map(Optional.some) + [nil] where setting != control.setting {
                #expect(Self.kept(setting, after) == Self.kept(setting, before), "\(control): \(setting)")
            }
            // Shown as chosen.
            if let popup = SheetInput.control("tabViewOptions.\(control.id)", in: sheet, as: NSPopUpButton.self),
                !popup.pullsDown
            {
                #expect(popup.titleOfSelectedItem == control.value, "\(control)")
            }
            // Saved as it is in the sheet.
            SheetInput.focus(sheet.nameBox, in: tab.window)
            try SheetInput.type("Kept", in: tab.window)
            try SheetInput.press(["Return"], in: tab.window)
            #expect(await waitUntil { !tab.preferences.tabViews.isEmpty })
            #expect(tab.preferences.tabViews.first?.keeps.pane == after, "\(control): saved")
        }
    }
}
