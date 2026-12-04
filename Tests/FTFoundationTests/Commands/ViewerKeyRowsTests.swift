import Testing

@testable import FTFoundation

struct ViewerKeyRowsTests {
    // Compare's key in the viewer, C, is on Compare's row in Settings beside its ⌃⌘Y, as each tag key's viewer key is on
    // its own; the viewer's Compare has no row of its own.
    @Test func showsTheViewersKeysOnTheirCommandsRows() {
        #expect(ViewerKeyRows.viewerCommand(of: .compare) == .viewerCompare)
        #expect(ViewerKeyRows.isShownOnItsCommandsRow(.viewerCompare))
        #expect(TagKeys.slotCommands.map(ViewerKeyRows.viewerCommand) == TagKeys.viewerCommands)
        #expect(ViewerKeyRows.viewerCommand(of: .removeAllTags) == .viewerRemoveAllTags)
        #expect(
            ViewerKeyRows.viewerCommand(of: .survey) == nil && ViewerKeyRows.viewerCommand(of: .viewerCompare) == nil)
        #expect(!ViewerKeyRows.isShownOnItsCommandsRow(.compare) && !ViewerKeyRows.isShownOnItsCommandsRow(.viewerZoom))
        let resolved = ShortcutCommands.resolve(nil)
        #expect(resolved.bindings[.compare] == ["Ctrl+Cmd+Y"] && resolved.bindings[.viewerCompare] == ["C"])
    }
}
