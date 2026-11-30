// What a double-click and Return do in the file views and in Previews (Settings → Files → Opening Files): defaults,
// a saved Return = Open read as Show in Viewer, and the Rename hint and key display that follow them
import Foundation
import Testing

@testable import FTFoundation

@Suite struct OpeningFilesTests {
    private func read(_ text: String) throws -> AppPreferences {
        try #require(
            try AppStateReader.read(data: Data(#"{"preferences":\#(text)}"#.utf8), defaults: .defaults()).preferences)
    }

    // At first a double-click opens a file in its app in Icons, List and Compact List and shows it in the viewer in
    // Previews; Return renames in both.
    @Test func theDefaults() {
        let defaults = AppPreferences.defaults()
        #expect(defaults.doubleClickAction(in: .files) == .open)
        #expect(defaults.doubleClickAction(in: .previews) == .viewer)
        #expect(defaults.returnKeyAction(in: .files) == .rename)
        #expect(defaults.returnKeyAction(in: .previews) == .rename)
        #expect(defaults.viewsWhereReturnRenames == [.files, .previews])
        #expect(defaults.returnKeyActionForHelp == .rename)
    }

    // The views are told apart by the one the preview views have.
    @Test func thePreviewViewsAreTheOtherColumn() {
        #expect(OpeningViews(.previewGrid) == .previews && OpeningViews(.previewRows) == .previews)
        for mode in [ExplorerViewMode.icons, .list, .details] { #expect(OpeningViews(mode) == .files) }
        #expect(OpeningViews.files.title == "Icons, List, Compact List")
        #expect(OpeningViews.previews.title == "Preview Grid and Rows")
        #expect(DoubleClickAction.open.other == .viewer && DoubleClickAction.viewer.other == .open)
    }

    // "Open", Return's choice until the owner took it back, reads as Show in Viewer, in both columns; a file from
    // before Previews had its own Return gives Previews the one Return had everywhere.
    @Test func aSavedReturnOpenIsReadAsShowInViewer() throws {
        let old = try read(#"{"returnKeyAction":"open"}"#)
        #expect(old.returnKeyAction == .viewer && old.previewsReturnKeyAction == .viewer)
        #expect(ReturnKeyAction(rawValue: "open") == .viewer)
        #expect(ReturnKeyAction.viewer.rawValue == "viewer")
        let renaming = try read(#"{"returnKeyAction":"rename"}"#)
        #expect(renaming.returnKeyAction == .rename && renaming.previewsReturnKeyAction == .rename)
        let apart = try read(#"{"returnKeyAction":"open","previewsReturnKeyAction":"rename"}"#)
        #expect(apart.returnKeyAction == .viewer && apart.previewsReturnKeyAction == .rename)
        // Written and read again, it stays.
        let written = try JSONEncoder().encode(old)
        let again = try JSONDecoder().decode(AppPreferences.self, from: written)
        #expect(again.returnKeyAction == .viewer && again.previewsReturnKeyAction == .viewer)
    }

    // What isn't one of the choices takes the default, column by column.
    @Test func aValueNotAChoiceTakesTheDefault() throws {
        let read = try read(
            #"{"returnKeyAction":"edit","previewsReturnKeyAction":1,"doubleClickAction":"x","previewsDoubleClickAction":"open"}"#
        )
        #expect(read.returnKeyAction == .rename && read.previewsReturnKeyAction == .rename)
        #expect(read.doubleClickAction == .open && read.previewsDoubleClickAction == .open)
        let chosen = try self.read(#"{"doubleClickAction":"viewer","previewsDoubleClickAction":"viewer"}"#)
        #expect(chosen.doubleClickAction(in: .files) == .viewer && chosen.doubleClickAction(in: .previews) == .viewer)
    }

    // Settings → Shortcuts says under Rename where Return renames too, and Rename shows Return while it renames in
    // the view a menu is for.
    @Test func renamesHintAndKeyFollowWhereReturnRenames() {
        #expect(ShortcutSettingsText.hint(.renameSelection) == "Return renames too: Settings → Files.")
        #expect(
            ShortcutSettingsText.hint(.renameSelection, returnRenamesIn: [.files])
                == "Return renames too in Icons, List and Compact List: Settings → Files.")
        #expect(
            ShortcutSettingsText.hint(.renameSelection, returnRenamesIn: [.previews])
                == "Return renames too in Preview Grid and Rows: Settings → Files.")
        #expect(ShortcutSettingsText.hint(.renameSelection, returnRenamesIn: []) == nil)
        var preferences = AppPreferences.defaults()
        preferences.returnKeyAction = .viewer
        #expect(preferences.viewsWhereReturnRenames == [.previews])
        #expect(preferences.returnKeyActionForHelp == .rename)
        preferences.previewsReturnKeyAction = .viewer
        #expect(preferences.returnKeyActionForHelp == .viewer)
        let shortcuts = ShortcutCommands.defaultResolved
        #expect(ShortcutDisplay(shortcuts: shortcuts, returnKeyAction: .rename).label(.renameSelection) == "↩")
        #expect(ShortcutDisplay(shortcuts: shortcuts, returnKeyAction: .viewer).label(.renameSelection) == "F2")
    }
}
