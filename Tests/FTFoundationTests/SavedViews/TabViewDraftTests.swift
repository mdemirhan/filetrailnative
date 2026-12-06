// Checks Tab View Options' draft: what it starts with for a new tab view and for one edited, what each choice keeps,
// and Reset
import Foundation
import Testing

@testable import FTFoundation

struct TabViewDraftTests {
    static func tab(_ folders: [String], active: Int = 0, split: Double = 0.5) -> TabState {
        TabState(panes: folders.map { TabViewsTests.pane($0) }, active: active, split: split)
    }

    @Test func aNewTabViewKeepsThePanesAndEachPanesViewToBeginWith() {
        let draft = TabViewDraft(tab: Self.tab(["/a", "/b"]), columnWidth: 1009)
        #expect(
            draft.keeps
                == TabViewKeeps(
                    panes: 2, left: PaneKeeps(view: FolderViewKeeps(view: .icons)),
                    right: PaneKeeps(view: FolderViewKeeps(view: .icons))))
        #expect(draft.paneGroups == [.left, .right])
        // Each folder row offers the folders shown now, by pane.
        #expect(draft.foldersNow.map(\.path) == ["/a", "/b"])
        #expect(draft.foldersNow.map(\.pane) == ["the Left Pane Now", "the Right Pane Now"])
    }

    /// What a pane in the Viewer keeps of the Viewer's lines to begin with: its look, Read or Edit, Follow and the
    /// picture tools, the pointer tool and RAW files, every line.
    static func viewerKept(follows: Bool, editing: Bool, view: ExplorerViewMode? = nil, opens: Bool = false)
        -> PaneKeeps
    {
        PaneKeeps(
            view: FolderViewKeeps(view: view, viewer: ViewerKeeps.first.look), opensViewer: opens,
            viewerFollows: follows, viewerEditing: editing, pictureTools: PictureToolsShown(),
            pointerTool: PictureToolsShown().pointer, rawFiles: RawFilesOptions())
    }

    // A pane showing the Viewer view now, following the other pane or on its own, starts in it to begin with, closing to
    // the view under it, and keeps the Viewer's row as it is; any pane can start in it, each on its own. Starting in the
    // Viewer is opening it over the view it closes to.
    @Test func startingInTheViewerOpensItOverTheViewItClosesTo() {
        var state = Self.tab(["/a", "/b"])
        state.panes[1].viewer = PaneViewer(follows: true, editing: true)
        state.panes[1].viewerDefaults = PaneViewer(follows: false, editing: true)
        var draft = TabViewDraft(tab: state, columnWidth: 1009)
        #expect(draft.right.values.view == .viewer && draft.right.values.viewerClosesTo == .icons)
        #expect(draft.keeps.right == Self.viewerKept(follows: true, editing: true, view: .icons, opens: true))
        #expect(draft.keeps.left == PaneKeeps(view: FolderViewKeeps(view: .icons)))
        // Both panes can: into the Viewer, it closes to the view it started in until then.
        draft[.left].set(.view) { $0.setView(.viewer, closingTo: $0.view) }
        #expect(draft.left.values.viewerClosesTo == .icons)
        #expect(draft.keeps.left == PaneKeeps(view: FolderViewKeeps(view: .icons), opensViewer: true))
        // Closes To chosen: the view it opens over.
        draft[.left].set(.view) { $0.setViewerClosesTo(.details) }
        #expect(draft.keeps.left == PaneKeeps(view: FolderViewKeeps(view: .details), opensViewer: true))
        // Starts In unchecked: it neither starts in the Viewer nor keeps a view.
        draft[.left].keep(.view, false)
        #expect(draft.keeps.left == nil)
        // Another view chosen: no Viewer, nothing it closes to.
        draft[.left].set(.view) { $0.setView(.list) }
        #expect(draft.left.values.viewerClosesTo == nil)
        #expect(draft.keeps.left == PaneKeeps(view: FolderViewKeeps(view: .list)))
        // One pane: its Viewer view as a passing look starts in the Viewer, on its own selection.
        var one = Self.tab(["/a"])
        one.panes[0].viewerInPlace = true
        let single = TabViewDraft(tab: one, columnWidth: 1009)
        #expect(single.keeps.pane == Self.viewerKept(follows: false, editing: false, view: .icons, opens: true))
        // Edited, a saved tab view that opens the Viewer starts in it, closing to the view the pane has.
        let saved = TabView(
            id: "v", name: "V", keeps: TabViewKeeps(panes: 2, right: PaneKeeps(opensViewer: true, viewerEditing: true)))
        let edited = TabViewDraft(tab: Self.tab(["/a", "/b"]), columnWidth: 1009, editing: saved)
        #expect(edited.right.values.view == .viewer && edited.right.values.viewerClosesTo == .icons)
        #expect(edited.right.kept == [.view, .viewerEditing] && !edited.right.keepsFollows)
        #expect(edited.right.values.viewer?.editing == true && edited.right.follows)
    }

    // A pane in the Viewer view chosen as its view, from an earlier tab view or now, starts in the Viewer closing to the
    // view the pane would leave it for; saved, it opens the Viewer over that view.
    @Test func aPaneInTheViewerChosenStartsInItClosingToTheViewBefore() {
        var state = Self.tab(["/a"])
        state.panes[0].settings.setView(.viewer, closingTo: .previewGrid)
        let draft = TabViewDraft(tab: state, columnWidth: 1009)
        #expect(draft.active.values.view == .viewer && draft.active.values.viewerClosesTo == .previewGrid)
        // On its own selection, kept so: applied, it doesn't start following the other pane.
        #expect(draft.keeps.pane == Self.viewerKept(follows: false, editing: false, view: .previewGrid, opens: true))
        let earlier = TabView(
            id: "e", name: "E", keeps: TabViewKeeps(pane: PaneKeeps(view: FolderViewKeeps(view: .viewer))))
        let edited = TabViewDraft(tab: Self.tab(["/a"]), columnWidth: 1009, editing: earlier)
        #expect(edited.active.values.view == .viewer)
        #expect(edited.active.values.viewerClosesTo == FolderViewKeeps.viewerClosesToFirst)
        #expect(edited.keeps.pane == PaneKeeps(view: FolderViewKeeps(view: .details), opensViewer: true))
    }

    // Each of the Viewer's lines is kept on its own: a value chosen in one keeps that line alone, Follow too; the
    // view's checkbox keeps every line or none; an earlier tab view keeping one shows that line checked.
    @Test func eachOfTheViewersLinesIsKeptOnItsOwn() {
        var draft = TabViewDraft(tab: Self.tab(["/a"]), columnWidth: 1009)
        draft[.onePane].keep(.view, false)
        draft[.onePane].set(.viewerBackground) { $0.viewer?.background = .black }
        #expect(draft.keeps.pane == PaneKeeps(view: FolderViewKeeps(viewer: ViewerKeeps(background: .black))))
        draft[.onePane].set(follows: false)
        #expect(draft.keeps.pane?.viewerFollows == false)
        #expect(draft.keeps.pane?.viewerEditing == nil && draft.keeps.pane?.pictureTools == nil)
        #expect(draft[.onePane].keptLines(of: .viewer) == (kept: 2, of: 7))
        draft[.onePane].keep(linesOf: .viewer, true)
        #expect(
            draft.keeps.pane
                == PaneKeeps(
                    view: FolderViewKeeps(viewer: ViewerKeeps(background: .black, sidecars: .fold)),
                    viewerFollows: false, viewerEditing: false, pictureTools: PictureToolsShown(),
                    pointerTool: PictureToolsShown().pointer, rawFiles: RawFilesOptions()))
        draft[.onePane].keep(linesOf: .viewer, false)
        #expect(draft.keeps.pane == nil)
        let earlier = TabView(
            id: "f", name: "F", keeps: TabViewKeeps(pane: PaneKeeps(viewerFollows: false)))
        let edited = TabViewDraft(tab: Self.tab(["/a"]), columnWidth: 1009, editing: earlier)
        #expect(edited.active.kept.isEmpty && edited.active.keepsFollows && !edited.active.follows)
    }

    // Each view's size is kept apart: a value chosen keeps that view's alone.
    @Test func eachViewsSizeIsKeptApart() {
        var draft = TabViewDraft(tab: Self.tab(["/a"]), columnWidth: 1009)
        draft[.onePane].set(.icons, 96)
        let sizes = draft.keeps.pane?.sizes
        #expect(sizes?.kept == [.icons])
        #expect(sizes?.iconSize == 96)
        #expect(draft.keeps.pane?.view.sizes.isEmpty == true)
        draft[.onePane].keep(linesOf: .previewRows, true)
        #expect(draft.keeps.pane?.sizes?.kept == [.icons, .previewRows])
        draft[.onePane].keep(.icons, false)
        #expect(draft.keeps.pane?.sizes?.kept == [.previewRows])
        // Edited, each size kept shows checked, with its value; the others as the pane has them.
        let saved = TabView(
            id: "s", name: "S",
            keeps: TabViewKeeps(
                pane: PaneKeeps(sizes: ViewSizesKeeps(compactListWidth: 400))))
        let edited = TabViewDraft(tab: Self.tab(["/a"]), columnWidth: 1009, editing: saved)
        #expect(edited.active.kept == [.compactList])
        #expect(edited.active.values.sizes.compactListWidth == 400)
        #expect(edited.active.values.sizes.iconSize == TabViewsTests.pane("/a").settings.sizes.iconSize)
        #expect(FolderViewSetting.eachView.allSatisfy { $0.size == nil || edited.active.values.keeps($0) })
    }

    @Test func aValueChosenIsKeptAndAKeepUncheckedIsNot() {
        var draft = TabViewDraft(tab: Self.tab(["/a"]), columnWidth: 1009)
        draft[.onePane].set(.sort) { $0.sort = FolderViewSort(by: .size, direction: .desc) }
        draft[.onePane].keep(.view, false)
        #expect(draft.keeps.pane?.view == FolderViewKeeps(sort: FolderViewSort(by: .size, direction: .desc)))
        draft[.onePane].folder = "/x"
        #expect(draft.keeps.pane?.folder == nil)
        draft[.onePane].keepsFolder = true
        #expect(draft.keeps.pane?.folder == "/x")
    }

    @Test func eachDividerChoiceKeepsWhatItSays() {
        var draft = TabViewDraft(tab: Self.tab(["/a", "/b"], split: 0.62), columnWidth: 1009)
        draft.keepsDivider = true
        #expect(draft.keeps.divider == .share(0.62))
        draft.divider = .widthNow
        #expect(draft.keeps.divider == .leftWidth(620))
        draft.divider = .even
        #expect(draft.keeps.divider == .even)
        draft.divider = .custom
        draft.customShare = 0.05
        // Held within what a drag of the divider allows.
        #expect(draft.keeps.divider == .share(PaneSplit.minimum))
        // No divider without two panes kept.
        draft.panes = 1
        #expect(draft.keeps.divider == nil)
    }

    @Test func panesNotKeptGiveTheActivePanesRows() {
        var draft = TabViewDraft(tab: Self.tab(["/a", "/b"], active: 1), columnWidth: 1009)
        draft.keepsPanes = false
        #expect(draft.paneGroups == [.activePane])
        #expect(draft.keeps.panes == nil && draft.keeps.left == nil && draft.keeps.pane != nil)
    }

    @Test func editingShowsWhatIsSavedOverWhatTheTabShows() {
        let saved = TabView(
            id: "t", name: "Saved",
            keeps: TabViewKeeps(
                panes: 2, divider: .leftWidth(400),
                left: PaneKeeps(folder: "/saved", view: FolderViewKeeps(view: .details))))
        let draft = TabViewDraft(tab: Self.tab(["/a"]), columnWidth: 1009, editing: saved)
        #expect(draft.name == "Saved" && draft.editingID == "t")
        #expect(draft.divider == .saved && draft.savedDivider == .leftWidth(400))
        #expect(draft.left.folder == "/saved" && draft.left.keepsFolder)
        #expect(draft.left.values.view == .details && draft.left.kept == [.view])
        // What isn't kept shows the tab's.
        #expect(draft.right.kept.isEmpty && draft.right.values.view == .icons)
        // Saved again unchanged, it keeps what it kept.
        #expect(draft.keeps == saved.keeps)
    }

    @Test func resetKeepsNothing() {
        var draft = TabViewDraft(tab: Self.tab(["/a", "/b"]), columnWidth: 1009)
        draft.keepsHidden = true
        draft.left.set(.view) { $0.setView(.viewer) }
        draft.left.set(follows: false)
        draft.left.keep(.icons, true)
        draft.left.keepsSearchResults = true
        draft.left.keepsFilters = true
        draft.right.keepsFilters = true
        draft.reset()
        #expect(draft.keeps.isEmpty)
        #expect(!draft.left.keepsFilters && !draft.right.keepsFilters)
    }

    @Test func whatAKeepsSaysOfItself() {
        let keeps = TabViewKeeps(
            panes: 2, divider: .share(0.62),
            left: PaneKeeps(folder: "/u/Downloads", view: FolderViewKeeps(view: .details)),
            right: PaneKeeps(view: FolderViewKeeps(foldersFirst: false)))
        #expect(
            SavedViewText.parts(keeps) == [
                "Two panes", "Divider 62% / 38%", "Left: opens \u{201C}Downloads\u{201D}", "Left: List",
                "Right: folders mixed in",
            ])
        #expect(
            SavedViewText.parts(TabViewKeeps(pane: PaneKeeps(view: FolderViewKeeps(view: .previewGrid))))
                == ["Active pane: Preview Grid", "Folders from the tab"])
        #expect(
            SavedViewText.parts(TabViewKeeps(panes: 2, right: PaneKeeps(opensViewer: true, viewerEditing: true)))
                == ["Two panes", "Right: Viewer", "Right: edit", "Folders from the tab"])
        #expect(
            SavedViewText.parts(
                TabViewKeeps(
                    panes: 2,
                    left: PaneKeeps(
                        view: FolderViewKeeps(view: .icons), opensViewer: true, viewerFollows: false,
                        viewerEditing: false)))
                == [
                    "Two panes", "Left: Viewer, closing to Icons", "Left: viewer shows its own selection", "Left: read",
                    "Folders from the tab",
                ])
        let sizes = ViewSizesKeeps(
            iconSize: AppPreferenceLimits.iconSizeDefault,
            previewRows: PreviewViewKeeps(
                size: AppPreferenceLimits.previewSizeDefault(.rows), look: PreviewLooks.defaults.rows))
        #expect(
            SavedViewText.parts(TabViewKeeps(pane: PaneKeeps(sizes: sizes)))
                == [
                    "Active pane: icon size", "Active pane: Preview Rows' size, captions, background and sidecars",
                    "Folders from the tab",
                ])
    }

    // The pane groups are called by the pane they set, plainly.
    @Test func eachPaneGroupIsCalledByItsPane() {
        #expect(
            [TabViewDraft.PaneGroup.left, .right, .onePane, .activePane].map(\.title) == [
                "Left Pane", "Right Pane", "The Pane", "The Active Pane",
            ])
    }
}

extension TabViewDraftTests {
    // The Filters row starts unchecked, showing the pane's bar now; checked, the bar is kept whole, and a tab view
    // edited shows the bar it keeps.
    @Test func theFiltersRowKeepsThePanesBarWhole() {
        var state = Self.tab(["/a"])
        var now = PaneFilters(isShown: true)
        now.toggle(FilterValue.category(.pictures).id, in: .category)
        state.panes[0].filters = now
        var draft = TabViewDraft(tab: state, columnWidth: 1009)
        #expect(!draft[.onePane].keepsFilters && draft[.onePane].filters == now)
        #expect(draft.keeps.pane?.filters == nil)
        draft[.onePane].keepsFilters = true
        #expect(draft.keeps.pane?.filters == now)
        #expect(SavedViewText.parts(draft.keeps).contains("filters shown, 1 category"))

        let saved = TabView(id: "t", name: "Saved", keeps: TabViewKeeps(pane: PaneKeeps(filters: PaneFilters())))
        let edited = TabViewDraft(tab: state, columnWidth: 1009, editing: saved)
        #expect(edited[.activePane].keepsFilters && edited[.activePane].filters == PaneFilters())
        #expect(edited.keeps == saved.keeps)
    }

    // Each preview view's lines: its size, captions, background and sidecars, each kept on its own, and apart from
    // the other view's.
    @Test func eachPreviewViewKeepsItsLinesEachOnItsOwn() {
        var draft = TabViewDraft(tab: Self.tab(["/a"]), columnWidth: 1009)
        draft[.onePane].set(.previewRows, 288)
        #expect(draft.keeps.pane?.sizes?.kept == [.previewRows])
        #expect(draft.keeps.pane?.sizes?.previewRows == PreviewViewKeeps(size: 288))
        #expect(draft.keeps.pane?.sizes?.previewGrid == nil)
        draft[.onePane].set(.sidecars, of: .rows) { $0.sidecars = .fold }
        #expect(draft.keeps.pane?.sizes?.previewRows == PreviewViewKeeps(size: 288, sidecars: .fold))
        #expect(SavedViewText.parts(draft.keeps).contains("Preview Rows' size and sidecars"))
        draft[.onePane].keep(linesOf: .previewRows, true)
        #expect(SavedViewText.parts(draft.keeps).contains("Preview Rows' size, captions, background and sidecars"))
        draft[.onePane].keep(linesOf: .previewRows, false)
        #expect(draft.keeps.pane?.sizes == nil)
    }

    // The viewer's picture tools are kept all together where their line is checked: as the pane has them to begin with, the
    // values chosen kept, and shown again when the tab view is edited.
    @Test func thePictureToolsAreKeptWithTheViewersRow() {
        var state = Self.tab(["/a"])
        var tools = PictureToolsShown()
        tools.histogram = true
        state.panes[0].pictureTools = tools
        var draft = TabViewDraft(tab: state, columnWidth: 1009)
        #expect(!draft[.onePane].kept.contains(.pictureTools) && draft[.onePane].values.viewer?.pictureTools == tools)
        #expect(draft.keeps.pane?.pictureTools == nil)
        draft[.onePane].set(.pictureTools) { $0.viewer?.pictureTools?.filmstrip = false }
        var kept = tools
        kept.filmstrip = false
        #expect(draft.keeps.pane?.pictureTools == kept)
        #expect(SavedViewText.parts(draft.keeps).contains("picture tools: histogram, navigator, sync"))

        let saved = TabView(id: "t", name: "Saved", keeps: draft.keeps)
        let edited = TabViewDraft(tab: Self.tab(["/a"]), columnWidth: 1009, editing: saved)
        #expect(edited[.activePane].kept.contains(.pictureTools))
        #expect(edited[.activePane].values.viewer?.pictureTools == kept)
        draft.reset()
        #expect(draft.keeps.pane?.pictureTools == nil)
    }

    // How RAW files show is a line of its own, as the picture tools are: as the pane has it to begin with, the value
    // chosen kept, alone, listed, and shown again when the tab view is edited.
    @Test func theRawFilesAreKeptOnALineOfTheirOwn() {
        var state = Self.tab(["/a"])
        state.panes[0].rawFiles = RawFilesOptions(show: .rawOnly)
        var draft = TabViewDraft(tab: state, columnWidth: 1009)
        #expect(draft[.onePane].values.viewer?.rawFiles == RawFilesOptions(show: .rawOnly))
        #expect(draft.keeps.pane?.rawFiles == nil)
        draft[.onePane].set(.rawFiles) { $0.viewer?.rawFiles?.savedEdits = true }
        let kept = RawFilesOptions(show: .rawOnly, savedEdits: true)
        #expect(draft.keeps.pane?.rawFiles == kept)
        #expect(draft.keeps.pane?.pictureTools == nil && draft.keeps.pane?.pointerTool == nil)
        #expect(SavedViewText.parts(draft.keeps).contains("RAW files: RAW only, saved edits"))

        let saved = TabView(id: "t", name: "Saved", keeps: draft.keeps)
        let edited = TabViewDraft(tab: Self.tab(["/a"]), columnWidth: 1009, editing: saved)
        #expect(edited[.activePane].kept.contains(.rawFiles) && !edited[.activePane].kept.contains(.pictureTools))
        #expect(edited[.activePane].values.viewer?.rawFiles == kept)
        // A tab view saved before RAW files were kept keeps none: the pane's own stay.
        let earlier = TabView(id: "e", name: "E", keeps: TabViewKeeps(pane: PaneKeeps(viewerFollows: false)))
        let before = TabViewDraft(tab: state, columnWidth: 1009, editing: earlier)
        #expect(before.active.values.viewer?.rawFiles == RawFilesOptions(show: .rawOnly))
    }

    // The pointer tool is a line of its own, though the pane holds it with the picture tools: either is kept without
    // the other, and a tab view saved while it was kept with them keeps it with them still.
    @Test func thePointerToolIsKeptOnALineOfItsOwn() throws {
        var state = Self.tab(["/a"])
        var tools = PictureToolsShown()
        tools.histogram = true
        tools.pointer = .selectArea
        state.panes[0].pictureTools = tools
        var draft = TabViewDraft(tab: state, columnWidth: 1009)
        #expect(draft[.onePane].values.viewer?.pointerTool == .selectArea)
        draft[.onePane].set(.pointerTool) { $0.viewer?.pointerTool = .zoom }
        #expect(draft.keeps.pane?.pointerTool == .zoom && draft.keeps.pane?.pictureTools == nil)
        #expect(SavedViewText.parts(draft.keeps).contains("pointer tool: zoom"))
        draft[.onePane].keep(.pointerTool, false)
        draft[.onePane].keep(.pictureTools, true)
        // The tools kept hold no pointer tool, written or read.
        #expect(draft.keeps.pane?.pictureTools == tools.with(pointer: .none) && draft.keeps.pane?.pointerTool == nil)
        let written = try JSONEncoder().encode(draft.keeps.pane)
        let node = try JSONDecoder().decode(JSONNode.self, from: written)
        #expect(node.object?["pictureTools"]?.object?["pointer"] == nil)
        #expect(try JSONDecoder().decode(PaneKeeps.self, from: written).pointerTool == nil)
        // Saved with the picture tools, before it had a line: kept with them.
        let earlier = Data(#"{"view":{},"pictureTools":{"histogram":true,"pointer":"liveText"}}"#.utf8)
        let read = try JSONDecoder().decode(PaneKeeps.self, from: earlier)
        #expect(read.pointerTool == .liveText && read.pictureTools?.histogram == true)
        #expect(read.pictureTools?.pointer == PointerTool.none)
    }

    // Written and read back, the picture tools stay; a file without them, or with a part not understood, reads.
    @Test func thePictureToolsAreReadBack() throws {
        var tools = PictureToolsShown()
        tools.info = true
        tools.navigator = false
        let keeps = PaneKeeps(view: FolderViewKeeps(view: .previewGrid), pictureTools: tools)
        let data = try JSONEncoder().encode(keeps)
        #expect(try JSONDecoder().decode(PaneKeeps.self, from: data) == keeps)
        let partial = Data(#"{"view":{"view":"previews"},"pictureTools":{"histogram":true}}"#.utf8)
        var expected = PictureToolsShown()
        expected.histogram = true
        #expect(try JSONDecoder().decode(PaneKeeps.self, from: partial).pictureTools == expected)
        let none = Data(#"{"view":{"view":"previews"}}"#.utf8)
        #expect(try JSONDecoder().decode(PaneKeeps.self, from: none).pictureTools == nil)
    }
}
