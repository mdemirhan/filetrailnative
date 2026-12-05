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
        /// One control: its id after the window's prefix, the view whose row it is under (nil: a row of its own), the
        /// value to choose, the setting it changes, and what it reads of the setting's value.
        struct Control: CustomStringConvertible, Sendable {
            let id: String
            let row: FolderViewSetting?
            let value: String
            let setting: FolderViewSetting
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
                Control(id: "size.compactList", row: .compactList, value: "400 pt", setting: .compactList),
            ]
            for row in [FolderViewSetting.previewGrid, .previewRows] {
                controls += [
                    Control(id: "size.\(row.rawValue)", row: row, value: "320 pt", setting: row),
                    Control(id: "previewCaptions", row: row, value: "Details", setting: row),
                    Control(id: "previewBackground", row: row, value: "Neutral Grey", setting: row),
                    Control(id: "previewSidecars", row: row, value: "Fold into Pictures", setting: row),
                ]
            }
            controls += [
                Control(id: "viewerBackground", row: .viewer, value: "Black", setting: .viewer),
                Control(id: "viewerSidecars", row: .viewer, value: "Show as Files", setting: .viewer),
                Control(id: "viewerEditing", row: .viewer, value: "Edit", setting: .viewer),
                Control(id: "pictureTools", row: .viewer, value: "Histogram", setting: .viewer),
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

        private func openRow(_ setting: FolderViewSetting?, in root: NSView) throws {
            guard let setting else { return }
            let row = try #require(SheetInput.all(ViewOptionsRow.self, in: root).first { $0.setting == setting })
            if !row.isOpen { row.onOpen(true) }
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
            let before = FolderViewText.value(control.setting, of: pane.shownKeeps)
            try choose(control.value, in: "folderViewPopover.\(control.id)", of: popover.contentView)
            #expect(pane.shownFolderView?.unsaved == [control.setting], "\(control)")
            #expect(FolderViewText.value(control.setting, of: pane.shownKeeps) != before, "\(control): shows")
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
                Control(id: "size.icons", row: .icons, value: "96 pt", setting: .icons, keep: "icons.keep"),
                Control(
                    id: "size.compactList", row: .compactList, value: "400 pt", setting: .compactList,
                    keep: "compactList.keep"),
            ]
            for (row, key) in [(FolderViewSetting.previewGrid, "grid"), (.previewRows, "rows")] {
                let keep = "\(row.rawValue).keep"
                controls += [
                    Control(id: "previewSize.\(key)", row: row, value: "320 pt", setting: row, keep: keep),
                    Control(id: "previewCaptions.\(key)", row: row, value: "Details", setting: row, keep: keep),
                    Control(id: "previewBackground.\(key)", row: row, value: "Neutral Grey", setting: row, keep: keep),
                    Control(
                        id: "previewSidecars.\(key)", row: row, value: "Fold into Pictures", setting: row, keep: keep),
                ]
            }
            controls += [
                Control(id: "viewerBackground", row: .viewer, value: "Black", setting: .viewer, keep: "viewer.keep"),
                Control(
                    id: "viewerSidecars", row: .viewer, value: "Show as Files", setting: .viewer, keep: "viewer.keep"),
                Control(id: "readEdit", row: .viewer, value: "Edit", setting: .viewer, keep: "viewer.keep"),
                Control(id: "follow", row: .viewer, value: "Off", setting: .viewer, keep: "viewer.keep"),
                Control(id: "pictureTools", row: .viewer, value: "Histogram", setting: .viewer, keep: "viewer.keep"),
            ]
            return controls
        }()

        /// What a tab view keeps of a pane, for one setting: the part of `PaneKeeps` it is kept in, as it reads.
        private static func kept(_ setting: FolderViewSetting, _ pane: PaneKeeps?) -> String {
            guard let pane else { return "nothing" }
            switch setting {
            case .view: return "\(String(describing: pane.view.view)) \(String(describing: pane.opensViewer))"
            case .viewer:
                return "\(String(describing: pane.view.viewer)) \(String(describing: pane.viewerEditing)) "
                    + "\(String(describing: pane.viewerFollows)) \(String(describing: pane.pictureTools))"
            case .icons, .compactList, .previewGrid, .previewRows:
                var sizes = ViewSizesKeeps()
                if let size = setting.size { sizes.take(size, from: pane.sizes ?? ViewSizesKeeps()) }
                return "\(sizes)"
            default:
                var view = FolderViewKeeps()
                view.take(setting, from: pane.view)
                return "\(view)"
            }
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
                #expect(sheet.draft.active.kept.contains(control.setting), "\(control): checked")
            }
            let before = sheet.draft.keeps.pane
            try choose(control.value, in: "tabViewOptions.\(control.id)", of: sheet)
            let after = sheet.draft.keeps.pane
            #expect(sheet.draft.active.kept.contains(control.setting), "\(control): kept")
            #expect(Self.kept(control.setting, after) != Self.kept(control.setting, before), "\(control): keeps it")
            // Nothing else changes of what it keeps.
            for setting in FolderViewSetting.allCases where setting != control.setting {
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
