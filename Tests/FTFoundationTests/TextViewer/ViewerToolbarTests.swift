import Foundation
import Testing

@testable import FTFoundation

/// Show in Toolbar: which buttons each kind of file can show, the default, and what the app keeps of the ticks.
@Suite struct ViewerToolbarTests {
    private func node(_ json: String) throws -> JSONNode {
        try JSONNode.parse(Data(json.utf8))
    }

    // The default is the bar before Show in Toolbar, with the faces, Sync Pictures, the focus point and the pointer
    // tools: the picture's four tools, the focus point, the Zoom tool, Select Area and Live Text (the owner,
    // 2026-12-06, so the three read as one group), Compare, Sync Pictures, the filmstrip, the faces, the zoom and the
    // turn. Scores and Zoom to Focus Point are Show in Toolbar's to add (the owner, 2026-12-05).
    @Test func theDefaultIsTheBarAsItWasWithTheFaces() {
        #expect(
            ViewerToolbarItem.defaults == [
                .histogram, .exposureWarnings, .focusPeaking, .focusPoint, .info, .zoomTool, .selectArea, .liveText,
                .compare, .sync, .filmstrip, .faces, .zoom, .rotate,
            ])
        #expect(!ViewerToolbarItem.defaults.contains(.scores) && !ViewerToolbarItem.defaults.contains(.focusZoom))
        #expect(ViewerToolbar.shown(nil) == ViewerToolbarItem.defaults)
        #expect(ViewerToolbar.shown([]) == [])
        #expect(ViewerToolbar.shown([.find, .histogram]) == [.find, .histogram])
    }

    // Each kind lists only what its bar can show, under the headings in their order; a section left empty isn't
    // listed, and every item is in exactly one section.
    @Test func eachKindListsWhatItsBarCanShow() {
        func listed(_ kind: ViewerFileKind) -> [String: [ViewerToolbarItem]] {
            Dictionary(uniqueKeysWithValues: ViewerToolbarSection.sections(for: kind).map { ($0.title, $0.items) })
        }
        #expect(
            ViewerToolbarSection.sections(for: .picture).map(\.title) == [
                "Picture Tools", "Pointer Tools", "Compare, Sync and Selection", "Zoom and Turn", "Every File",
            ])
        #expect(listed(.picture)["Pointer Tools"] == [.zoomTool, .selectArea, .liveText])
        #expect(listed(.picture)["Zoom and Turn"] == [.faces, .focusZoom, .zoom, .rotate])
        #expect(
            listed(.picture)["Picture Tools"] == [
                .histogram, .exposureWarnings, .focusPeaking, .focusPoint, .scores, .info, .navigator, .rawPreview,
                .useSavedEdits, .autoAdjust,
            ] && listed(.picture)["Text"] == nil)
        // The RAW switches are Show in Toolbar's to tick: not on the default bar.
        #expect(ViewerToolbarItem.defaults.isDisjoint(with: [.useSavedEdits, .autoAdjust]))
        #expect(ViewerToolbarSection.sections(for: .text).map(\.title) == ["Text", "Every File"])
        #expect(listed(.text)["Text"] == [.find, .wrapLines, .lineNumbers, .textSize, .openInEditor])
        #expect(listed(.pdf)["Text"] == [.find] && listed(.pdf)["Zoom and Turn"] == [.zoom])
        #expect(ViewerToolbarSection.sections(for: .media).map(\.title) == ["Every File"])
        #expect(listed(.other)["Text"] == [.find, .openInEditor] && listed(.other)["Zoom and Turn"] == [.zoom])
        let sectioned = ViewerToolbarSection.all.flatMap(\.items)
        #expect(sectioned.count == Set(sectioned).count && Set(sectioned) == Set(ViewerToolbarItem.allCases))
        // Show in Toolbar lists the items in the bar's order from top to bottom, for every kind of file: what every
        // file has last on the bar too, after the turn.
        for kind in ViewerFileKind.allCases {
            let listed = ViewerToolbarSection.sections(for: kind).flatMap(\.items)
            #expect(listed == ViewerToolbarItem.allCases.filter { $0.kinds.contains(kind) }, "\(kind)")
        }
    }

    // A tick or an untick keeps the items ticked in the bar's order; back to the default's ticks, nothing is kept, so
    // the bar follows the default as later versions add to it.
    @Test func ticksAreKeptUntilTheyAreTheDefaultsAgain() {
        let unticked = ViewerToolbar.setting(.focusPeaking, shown: false, in: nil)
        #expect(
            unticked == [
                .histogram, .exposureWarnings, .focusPoint, .info, .zoomTool, .selectArea, .liveText, .compare, .sync,
                .faces, .zoom, .rotate, .filmstrip,
            ])
        let added = ViewerToolbar.setting(.navigator, shown: true, in: unticked)
        #expect(added?.firstIndex(of: .navigator) == 4 && added?.contains(.focusPeaking) == false)
        #expect(ViewerToolbar.setting(.focusPeaking, shown: true, in: unticked) == nil)
        #expect(ViewerToolbar.setting(.histogram, shown: true, in: nil) == nil)
        #expect(
            ViewerToolbar.toggling(.find, in: nil)
                == ViewerToolbarItem.allCases.filter {
                    ViewerToolbarItem.defaults.contains($0) || $0 == .find
                })
        #expect(ViewerToolbar.toggling(.find, in: ViewerToolbar.toggling(.find, in: nil)) == nil)
        // Every button off is kept as such, not taken for the default.
        var none: [ViewerToolbarItem]? = nil
        for item in ViewerToolbarItem.defaults { none = ViewerToolbar.setting(item, shown: false, in: none) }
        #expect(none == [])
    }

    // Read back, the names are kept in the bar's order, unknown and repeated ones left out; anything not a list is
    // the default, and an empty list is every button off.
    @Test func savedTicksAreReadBack() throws {
        #expect(
            ViewerToolbar.sanitize(try node(#"["zoom", "find", "nope", "find", 3, "histogram"]"#)) == [
                .histogram, .find, .zoom,
            ])
        #expect(ViewerToolbar.sanitize(try node("[]")) == [])
        #expect(ViewerToolbar.sanitize(try node(#""zoom""#)) == nil)
        #expect(ViewerToolbar.sanitize(nil) == nil)
        // As the app writes the settings and reads them back at the next launch.
        var written = TextViewerSettings.defaults
        written.toolbarItems = ViewerToolbar.toggling(.lineNumbers, in: nil)
        let saved = try JSONNode.parse(try JSONEncoder().encode(written))
        #expect(TextViewerSettings.sanitize(saved) == written)
        #expect(saved.object?["toolbarItems"] != nil)
        let untouched = try JSONNode.parse(try JSONEncoder().encode(TextViewerSettings.defaults))
        #expect(untouched.object?["toolbarItems"] == nil && TextViewerSettings.sanitize(untouched) == .defaults)
        let settings = TextViewerSettings.sanitize(try node(#"{"toolbarItems": ["navigator"]}"#))
        #expect(settings.toolbarItems == [.navigator])
        #expect(TextViewerSettings.sanitize(try node("{}")).toolbarItems == nil)
    }

    // A button a later version took away (Copy Text in Picture, 2026-12-06: Select All then Copy does what it did) is
    // left out of what was kept; what is left being the default's ticks, nothing is kept, so the bar follows the
    // default again as later versions add to it, as it does once a tick brings it back to the default's.
    @Test func aButtonTakenAwayIsLeftOutOfTheTicksKept() throws {
        let defaults = ViewerToolbarItem.allCases.filter(ViewerToolbarItem.defaults.contains).map {
            "\"\($0.rawValue)\""
        }
        let withRemoved = "[" + (defaults + [#""copyPictureText""#]).joined(separator: ", ") + "]"
        #expect(ViewerToolbar.sanitize(try node(withRemoved)) == nil)
        #expect(TextViewerSettings.sanitize(try node(#"{"toolbarItems": \#(withRemoved)}"#)).toolbarItems == nil)
        // With another change of the owner's kept beside it, that change stays.
        #expect(
            ViewerToolbar.sanitize(try node(#"["copyPictureText", "liveText", "find"]"#)) == [.liveText, .find])
        // The default's ticks written by hand read as the default too, as `setting` would have kept them.
        #expect(ViewerToolbar.sanitize(try node("[" + defaults.joined(separator: ", ") + "]")) == nil)
    }
}
