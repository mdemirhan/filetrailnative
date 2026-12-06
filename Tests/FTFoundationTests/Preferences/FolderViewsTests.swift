import Foundation
import Testing

@testable import FTFoundation

struct FolderViewsTests {
    private static let previews = FolderViewKeeps(
        view: .previewGrid, sort: FolderViewSort(by: .modified, direction: .desc), foldersFirst: true)

    private func views() -> FolderViews {
        FolderViews([
            FolderView(path: "/Users/me/Pictures", subfolders: true, keeps: Self.previews),
            FolderView(path: "/Users/me/Pictures/Scans", keeps: FolderViewKeeps(view: .previewGrid)),
            FolderView(path: "/Users/me/Pictures/Work", subfolders: true),
        ])
    }

    @Test func aFolderUsesItsOwnViewOrTheNearestOneAboveThatCoversTheFoldersInside() {
        let views = views()
        #expect(views.use(for: "/Users/me/Pictures")?.own == true)
        let trip = views.use(for: "/Users/me/Pictures/Iceland 2026/Day 1")
        #expect(trip?.own == false)
        #expect(trip?.view.path == "/Users/me/Pictures")
        #expect(views.use(for: "/Users/me/Pictures/Scans")?.view.keeps == FolderViewKeeps(view: .previewGrid))
        // Scans' view doesn't cover its folders, so Receipts uses Pictures'.
        #expect(views.use(for: "/Users/me/Pictures/Scans/Receipts")?.view.path == "/Users/me/Pictures")
        // Work's view keeps nothing and covers its folders: its branch stops using Pictures'.
        let client = views.use(for: "/Users/me/Pictures/Work/Client A")
        #expect(client?.view.path == "/Users/me/Pictures/Work")
        #expect(client?.view.keeps.isEmpty == true)
        #expect(views.use(for: "/Users/me/Downloads") == nil)
        #expect(views.use(for: "/Users/me/PicturesOld") == nil)
    }

    // A view is its path's and nothing else's: the same path on another disk of the same name uses it too.
    @Test func aViewIsFoundByItsPathAloneAndGoesWithAMoveToAnotherDisk() {
        var views = views()
        views.moved(from: "/Users/me/Pictures", to: "/Volumes/Photos/Pictures")
        #expect(
            views.all.map(\.path) == [
                "/Volumes/Photos/Pictures", "/Volumes/Photos/Pictures/Scans", "/Volumes/Photos/Pictures/Work",
            ])
        #expect(views.use(for: "/Volumes/Photos/Pictures")?.own == true)
        #expect(views.use(for: "/Volumes/Photos/Pictures/Iceland")?.view.path == "/Volumes/Photos/Pictures")
        #expect(views.use(for: "/Users/me/Pictures") == nil)
    }

    @Test func anEmptyViewIsNotKept() {
        var views = views()
        views.set(FolderView(path: "/Users/me/Downloads"))
        #expect(views.own("/Users/me/Downloads") == nil)
        views.set(FolderView(path: "/Users/me/Pictures/Scans"))
        #expect(views.own("/Users/me/Pictures/Scans") == nil)
        #expect(views.own("/Users/me/Pictures/Work") != nil)
    }

    @Test func aMovedFolderTakesItsViewAndEveryViewInsideIt() {
        var views = views()
        views.moved(from: "/Users/me/Pictures", to: "/Users/me/Photos")
        #expect(
            views.all.map(\.path) == ["/Users/me/Photos", "/Users/me/Photos/Scans", "/Users/me/Photos/Work"])
        views.moved(from: "/Users/me/Photos/Scans", to: "/Users/me/Archive/Scans")
        #expect(views.own("/Users/me/Archive/Scans") != nil)
        #expect(views.inside("/Users/me/Photos").map(\.path) == ["/Users/me/Photos/Work"])
    }

    // One operation's moves all start from where the folders were before it: a batch rename that hands names along.
    @Test func foldersRenamedOneOntoTheNextEachKeepTheirOwnView() {
        var views = FolderViews([
            FolderView(path: "/d/A1", keeps: FolderViewKeeps(view: .icons)),
            FolderView(path: "/d/A2", keeps: FolderViewKeeps(view: .details)),
        ])
        views.moved([(from: "/d/A1", to: "/d/A2"), (from: "/d/A2", to: "/d/A3")])
        #expect(views.all.map(\.path) == ["/d/A2", "/d/A3"])
        #expect(views.own("/d/A2")?.keeps.view == .icons)
        #expect(views.own("/d/A3")?.keeps.view == .details)
        // In the other order too: what the moves are listed in decides nothing.
        views.moved([(from: "/d/A3", to: "/d/A4"), (from: "/d/A2", to: "/d/A3")])
        #expect(views.own("/d/A3")?.keeps.view == .icons)
        #expect(views.own("/d/A4")?.keeps.view == .details)
        #expect(views.own("/d/A2") == nil)
    }

    @Test func foldersThatSwapNamesSwapTheirViewsAndTheViewsInsideThem() {
        var views = FolderViews([
            FolderView(path: "/d/A1", subfolders: true, keeps: FolderViewKeeps(view: .icons)),
            FolderView(path: "/d/A1/Inner", keeps: FolderViewKeeps(view: .previewGrid)),
            FolderView(path: "/d/A2", keeps: FolderViewKeeps(view: .details)),
            FolderView(path: "/d/A2/Inner", keeps: FolderViewKeeps(view: .list)),
            FolderView(path: "/d/A2/Other", keeps: FolderViewKeeps(foldersFirst: false)),
            FolderView(path: "/d/A20", keeps: FolderViewKeeps(view: .list)),
        ])
        views.moved([(from: "/d/A1", to: "/d/A2"), (from: "/d/A2", to: "/d/A1")])
        #expect(
            views.all.map(\.path) == ["/d/A1", "/d/A1/Inner", "/d/A1/Other", "/d/A2", "/d/A2/Inner", "/d/A20"])
        #expect(views.own("/d/A1")?.keeps.view == .details && views.own("/d/A1")?.subfolders == false)
        #expect(views.own("/d/A1/Inner")?.keeps.view == .list)
        #expect(views.own("/d/A1/Other")?.keeps.foldersFirst == false)
        #expect(views.own("/d/A2")?.keeps.view == .icons && views.own("/d/A2")?.subfolders == true)
        #expect(views.own("/d/A2/Inner")?.keeps.view == .previewGrid)
        // A folder whose name only starts the same is no part of it.
        #expect(views.own("/d/A20")?.keeps.view == .list)
    }

    // The deepest move that holds a view's folder is the one it goes with, and where a move ended is asked only of
    // the moves that carry a view, once each.
    @Test func aFolderMovedOutOfAFolderRenamedInTheSameOperationGoesWhereItWent() {
        var views = views()
        var asked: [String] = []
        views.moved(
            [
                (from: "/Users/me/Pictures", to: "/Users/me/Photos"),
                (from: "/Users/me/Pictures/Scans", to: "/Users/me/Archive/Scans"),
                (from: "/Users/me/Music", to: "/Users/me/Songs"),
            ],
            destination: {
                asked.append($0)
                return $0 == "/Users/me/Photos" ? "/Volumes/Real/Photos" : $0
            })
        #expect(
            views.all.map(\.path) == ["/Users/me/Archive/Scans", "/Volumes/Real/Photos", "/Volumes/Real/Photos/Work"])
        #expect(asked.sorted() == ["/Users/me/Archive/Scans", "/Users/me/Photos"])
        // No view among the moved: nothing is asked, and nothing changes.
        let before = views
        asked = []
        views.moved(
            [(from: "/Users/me/Music", to: "/Users/me/Songs")],
            destination: {
                asked.append($0)
                return $0
            })
        #expect(asked.isEmpty && views == before)
    }

    @Test func differencesNameTheSettingsWithAnotherValueOrKeptInOneOnly() {
        var changed = Self.previews
        changed.setView(.icons)
        #expect(changed.differences(from: Self.previews) == [.view])
        #expect(Self.previews.differences(from: Self.previews).isEmpty)
        // Kept on one side only: a Keep box checked or unchecked and not saved.
        changed = Self.previews
        changed.foldersFirst = nil
        #expect(changed.differences(from: Self.previews) == [.foldersFirst])
        #expect(Self.previews.differences(from: changed) == [.foldersFirst])
    }

    // A hidden column's place shows nowhere: columns that differ only in it are no change of each other; shown, its
    // place is one, and so is which show and their widths.
    @Test func columnsDifferOnlyInWhatShows() {
        var visibility = DetailColumnVisibility.defaults
        visibility.permissions = false
        let order = OptionalDetailColumnKey.menuOrder
        var moved = order.filter { $0 != .permissions }
        moved.insert(.permissions, at: 0)
        let saved = FolderViewKeeps(columns: FolderViewColumns(visibility: visibility, order: order, widths: .defaults))
        var shown = saved
        shown.columns?.order = moved
        #expect(shown.differences(from: saved).isEmpty)
        // Shown, its place is seen.
        shown.columns?.visibility.permissions = true
        var placed = saved
        placed.columns?.visibility.permissions = true
        #expect(shown.differences(from: placed) == [.columns])
        // Another width, or another column shown, is a change.
        var wider = saved
        wider.columns?.widths.name += 10
        #expect(wider.differences(from: saved) == [.columns])
        var more = saved
        more.columns?.visibility.permissions = true
        #expect(more.differences(from: saved) == [.columns])
    }

    // Each line of each view's own options is a setting apiece: a change of one is that one's alone; the View with the
    // Viewer is a change with the view it closes to.
    @Test func eachViewsOptionsDifferOneByOne() {
        let saved = FolderViewKeeps(
            view: .viewer, viewerClosesTo: .icons, sizes: ViewSizesKeeps(FolderViewSizes.defaults))
        var shown = saved
        shown.sizes[.grid]?.background = .neutralGrey
        #expect(shown.differences(from: saved) == [.previewGridBackground])
        shown.sizes.iconSize = 96
        #expect(shown.differences(from: saved) == [.icons, .previewGridBackground])
        shown = saved
        shown.setViewerClosesTo(.list)
        #expect(shown.differences(from: saved) == [.view])
        shown.setViewerClosesTo(.icons)
        #expect(shown.differences(from: saved).isEmpty)
        // Out of the Viewer, the view it closed to goes; back in it, it closes to the one given.
        shown.setView(.details)
        #expect(shown.viewerClosesTo == nil && shown.differences(from: saved) == [.view])
        shown.setView(.viewer, closingTo: .icons)
        #expect(shown.differences(from: saved).isEmpty)
        shown.forget(.previewRowsCaptions)
        #expect(shown.differences(from: saved) == [.previewRowsCaptions] && shown.keeps(.previewRowsSize))
        for setting in FolderViewSetting.options(of: .previewRows) { shown.forget(setting) }
        #expect(shown.differences(from: saved) == FolderViewSetting.options(of: .previewRows))
        #expect(shown.sizes.previewRows == nil && shown.keeps(.previewGridSize))
    }

    // The Viewer always closes to one of the other views, kept with the view: never the Viewer, never with another
    // view; where none is given, List. Written only with the Viewer, and read back as written.
    @Test func theViewTheViewerClosesToIsKeptWithTheView() throws {
        var keeps = FolderViewKeeps(view: .viewer)
        #expect(keeps.viewerClosesTo == FolderViewKeeps.viewerClosesToFirst)
        #expect(FolderViewKeeps(view: .viewer, viewerClosesTo: .viewer).viewerClosesTo == .details)
        #expect(FolderViewKeeps(view: .icons, viewerClosesTo: .list).viewerClosesTo == nil)
        keeps.setViewerClosesTo(.viewer)
        #expect(keeps.viewerClosesTo == .details)
        keeps.setViewerClosesTo(.previewRows)
        #expect(keeps.viewerClosesTo == .previewRows)
        // Kept as it was where the Viewer is chosen again with none given.
        keeps.setView(.viewer)
        #expect(keeps.viewerClosesTo == .previewRows)
        let data = try JSONEncoder().encode(keeps)
        #expect(String(decoding: data, as: UTF8.self).contains("\"viewerClosesTo\":\"previewRows\""))
        #expect(try JSONDecoder().decode(FolderViewKeeps.self, from: data) == keeps)
        var icons = keeps
        icons.setView(.icons)
        #expect(!String(decoding: try JSONEncoder().encode(icons), as: UTF8.self).contains("viewerClosesTo"))
        // A file written before it was kept: the Viewer closes to List.
        let earlier = try JSONDecoder().decode(FolderViewKeeps.self, from: Data(#"{"view":"viewer"}"#.utf8))
        #expect(earlier.viewerClosesTo == .details)
        let unreadable = try JSONDecoder().decode(
            FolderViewKeeps.self, from: Data(#"{"view":"viewer","viewerClosesTo":"gallery"}"#.utf8))
        #expect(unreadable.viewerClosesTo == .details && unreadable.view == .viewer)
    }

    // A folder's view written before December 2026 kept every size whole: it is read as keeping each view's, and
    // written again as each view's apart. One written since keeps only those it names.
    @Test func sizesKeptWholeAreReadAsEachViewsKept() throws {
        let whole = try JSONDecoder().decode(
            FolderViewKeeps.self, from: Data(#"{"size":{"iconSize":96,"compactListWidth":400}}"#.utf8))
        #expect(
            whole.kept
                == [.icons, .compactList] + FolderViewSetting.options(of: .previewGrid)
                + FolderViewSetting.options(of: .previewRows))
        #expect(whole.sizes.iconSize == 96 && whole.sizes.compactListWidth == 400)
        let written = String(decoding: try JSONEncoder().encode(whole), as: UTF8.self)
        #expect(written.contains("\"sizes\"") && !written.contains("\"size\":{"))
        let some = try JSONDecoder().decode(FolderViewKeeps.self, from: Data(#"{"sizes":{"iconSize":80}}"#.utf8))
        #expect(some.kept == [.icons] && some.sizes.iconSize == 80)
        // Nothing of the sizes kept: none written.
        #expect(
            !String(decoding: try JSONEncoder().encode(FolderViewKeeps(view: .icons)), as: UTF8.self).contains("sizes"))
    }

    @Test func aDraftIsAViewNotSavedThatKeepsItsChangesOnlyOnScreen() {
        var draft = FolderViewOnScreen.draft(FolderView(path: "/Users/me/New", keeps: FolderViewKeeps()))
        #expect(draft.isDraft && !draft.isOwnSaved && !draft.hasUnsavedChanges)
        draft.shown.setView(.previewGrid)
        draft.shownSubfolders = true
        #expect(draft.unsaved == [.view] && draft.subfoldersUnsaved && draft.hasUnsavedChanges)
        // Saved in another window: what is changed here stays on screen, the rest is what is saved.
        let saved = FolderView(path: "/Users/me/New", keeps: FolderViewKeeps(view: .icons, foldersFirst: false))
        let next = draft.taking(FolderViewUse(view: saved, own: true))
        #expect(!next.isDraft && next.shown.view == .previewGrid && next.shown.foldersFirst == false)
        #expect(next.shownSubfolders)
    }

    @Test func theFileIsReadBackAsWrittenAndAViewThatCantBeReadIsLeftOut() throws {
        let views = views()
        let text = views.serialize()
        #expect(FolderViews.parse(Data(text.utf8)) == views)
        #expect(views.serialize() == FolderViews.parse(Data(text.utf8)).serialize())
        let broken = """
            {"version":1,"views":[{"path":"/a","subfolders":false,"keeps":{"view":"list"}},{"path":3},
            {"path":"relative","subfolders":false,"keeps":{"view":"list"}}]}
            """
        #expect(FolderViews.parse(Data(broken.utf8)).all.map(\.path) == ["/a"])
        #expect(FolderViews.parse(Data("not json".utf8)).isEmpty)
        #expect(throws: (any Error).self) { try FolderViews.read(Data("not json".utf8)) }
        #expect(throws: (any Error).self) { try FolderViews.read(Data("[1, 2]".utf8)) }
    }

    // A file written while a view was found by its disk and file ID has both with each view: it loads, without them.
    @Test func aFileThatKeptADiskAndAFileIDWithEachViewLoadsWithoutThem() throws {
        let old = """
            {"version":1,"views":[
            {"path":"/Users/me/Pictures","volume":"6B1F2C1E-0000-4000-8000-000000000001","fileID":4242,
             "subfolders":true,"keeps":{"view":"previews","sort":{"by":"modified","direction":"desc"}}},
            {"path":"/Volumes/Photos/Scans","fileID":7,"subfolders":false,"keeps":{"foldersFirst":false}}]}
            """
        let views = try FolderViews.read(Data(old.utf8))
        #expect(
            views.own("/Users/me/Pictures")
                == FolderView(
                    path: "/Users/me/Pictures", subfolders: true,
                    keeps: FolderViewKeeps(view: .previewGrid, sort: FolderViewSort(by: .modified, direction: .desc))))
        #expect(views.own("/Volumes/Photos/Scans")?.keeps == FolderViewKeeps(foldersFirst: false))
        // Written again, neither is there any more.
        #expect(!views.serialize().contains("volume") && !views.serialize().contains("fileID"))
    }

    // A view keeps its grouping as a sixth setting; one saved before groups keeps none, and one naming a grouping this
    // build doesn't know, or search results' own Folder, keeps none either while the rest of it loads.
    @Test func aViewKeepsItsGroupingAndOneSavedBeforeKeepsNone() throws {
        let saved = """
            {"version":1,"views":[
            {"path":"/a","subfolders":false,"keeps":{"view":"list","groupBy":"modified"}},
            {"path":"/b","subfolders":false,"keeps":{"view":"icons"}},
            {"path":"/c","subfolders":false,"keeps":{"view":"icons","groupBy":"color"}},
            {"path":"/d","subfolders":false,"keeps":{"view":"icons","groupBy":"folder"}}]}
            """
        let views = try FolderViews.read(Data(saved.utf8))
        #expect(views.own("/a")?.keeps == FolderViewKeeps(view: .list, groupBy: .modified))
        #expect(views.own("/a")?.keeps.kept == [.view, .groupBy])
        for path in ["/b", "/c", "/d"] { #expect(views.own(path)?.keeps == FolderViewKeeps(view: .icons), "\(path)") }
        #expect(FolderViewKeeps(groupBy: .folder).isEmpty)
        // Taken, forgotten and told apart as the other settings are.
        var keeps = FolderViewKeeps(view: .list)
        keeps.take(.groupBy, from: FolderViewKeeps(groupBy: .size))
        #expect(keeps.groupBy == .size && keeps.keeps(.groupBy))
        #expect(keeps.differences(from: FolderViewKeeps(view: .list)) == [.groupBy])
        keeps.forget(.groupBy)
        #expect(keeps == FolderViewKeeps(view: .list))
        #expect(FolderViewSetting.allCases.prefix(3) == [.view, .groupBy, .sort])
        // The groups' direction goes with the grouping: kept, written and taken with it, and only when reversed.
        let reversed = FolderViewKeeps(groupBy: .size, groupReversed: true)
        #expect(reversed.groupReversed == true && FolderViewKeeps(groupReversed: true).groupReversed == nil)
        var taken = FolderViewKeeps()
        taken.take(.groupBy, from: reversed)
        #expect(taken == reversed)
        #expect(reversed.differences(from: FolderViewKeeps(groupBy: .size)) == [.groupBy])
        let written = FolderViews([
            FolderView(path: "/r", keeps: reversed), FolderView(path: "/n", keeps: FolderViewKeeps(groupBy: .size)),
        ])
        let text = written.serialize()
        #expect(text.components(separatedBy: "groupReversed").count == 2)
        #expect(try FolderViews.read(Data(text.utf8)) == written)
    }

    // A column added to the app later is missing from every view saved before it: such a view keeps its columns, the
    // new ones as they first are, and the views beside it are kept too.
    @Test func aViewWhoseColumnsLackTheNewerOnesLoadsWithTheOthersKept() throws {
        let saved = """
            {"version":1,"views":[
            {"path":"/a","subfolders":false,"keeps":{"view":"details","columns":{
              "visibility":{"modified":false,"size":true,"kind":false,"created":true,"permissions":true},
              "order":["size","created","permissions","modified","kind","someday"],
              "widths":{"name":410,"modified":160,"size":90,"kind":148,"created":152,"permissions":108,"someday":50}}}},
            {"path":"/b","subfolders":true,"keeps":{"view":"someday","size":{"iconSizes":{"standard":96}}}},
            {"path":"/c","subfolders":false,"keeps":{"view":"list"}}]}
            """
        let views = try FolderViews.read(Data(saved.utf8))
        #expect(views.all.map(\.path) == ["/a", "/b", "/c"])
        let columns = try #require(views.own("/a")?.keeps.columns)
        var visibility = DetailColumnVisibility.defaults
        visibility.modified = false
        visibility.kind = false
        visibility.created = true
        visibility.permissions = true
        #expect(columns.visibility == visibility)
        #expect(!columns.visibility.added && !columns.visibility.lastOpened && !columns.visibility.tags)
        // The order saved first, then the columns it doesn't have, in the menus' order.
        #expect(
            columns.order == [
                .size, .created, .permissions, .modified, .kind, .lastOpened, .added, .dateTaken, .category, .tags,
            ])
        #expect(!columns.visibility.category && columns.widths.category == DetailColumnWidths.defaults.category)
        #expect(columns.widths.name == 410 && columns.widths.size == 90)
        #expect(columns.widths.added == DetailColumnWidths.defaults.added)
        #expect(views.own("/a")?.keeps.view == .details)
        // A view the app doesn't know is not kept; the size beside it is, the sizes it lacks as they first are.
        let other = try #require(views.own("/b"))
        #expect(other.subfolders && other.keeps.view == nil)
        #expect(other.keeps.wholeSizes?.iconSize == 96)
        #expect(other.keeps.wholeSizes?.previewSizes == .defaults)
    }

    // No groups have no order: Reverse left on from an earlier grouping is no setting beside Group By ▸ None, so
    // choosing None where a folder isn't grouped is no change.
    @Test func noGroupsKeepNoReverse() {
        #expect(
            FolderViewKeeps(groupBy: GroupByPreference.none, groupReversed: true)
                == FolderViewKeeps(groupBy: GroupByPreference.none))
        #expect(FolderViewKeeps(groupBy: GroupByPreference.none, groupReversed: true).groupReversed == nil)
        #expect(FolderViewKeeps(groupBy: .kind, groupReversed: true).groupReversed == true)
    }

    // A number of any size can stand in a file edited by hand: a Previews size is brought into its range, and the
    // app still starts.
    @Test func aPreviewsSizeOfAnyNumberIsBroughtIntoItsRange() throws {
        let saved = """
            {"version":1,"views":[{"path":"/a","keeps":{"size":{"previewSizes":{"standard":1e30,"finder":-1e30}}}}]}
            """
        let sizes = try #require(try FolderViews.read(Data(saved.utf8)).own("/a")?.keeps.wholeSizes)
        let range = AppPreferenceLimits.previewSizeRange
        #expect(
            sizes.previewSizes == PreviewSizes(both: range.upperBound)
        )
        #expect(sizes.previewLooks == .defaults)
        let perLayout = """
            {"version":1,"views":[{"path":"/a","keeps":{"size":{"previewSizes":{"grid":{"standard":1e30},"rows":{"finder":-1e30}}}}}]}
            """
        let each = try #require(try FolderViews.read(Data(perLayout.utf8)).own("/a")?.keeps.wholeSizes)
        #expect(
            each.previewSizes == PreviewSizes(both: range.upperBound))
    }

    // A preview view's parts are each kept on its own: one not written isn't kept, and one that keeps none is no view
    // kept. One written before each part was kept apart (with `look`) kept every part, captions that can't be read
    // being that layout's own: Rows' none, Grid's the name.
    @Test func aPreviewViewKeepsOnlyThePartsWritten() throws {
        let saved = #"{"previewGrid":{"background":"black"},"previewRows":{}}"#
        let keeps = try JSONDecoder().decode(ViewSizesKeeps.self, from: Data(saved.utf8))
        #expect(keeps.previewGrid == PreviewViewKeeps(background: .black))
        #expect(keeps.previewRows == nil)
        let written = String(decoding: try JSONEncoder().encode(keeps), as: UTF8.self)
        #expect(written == #"{"previewGrid":{"background":"black"}}"#)
        let earlier = #"{"previewGrid":{"size":200},"previewRows":{"look":"unreadable"}}"#
        let read = try JSONDecoder().decode(ViewSizesKeeps.self, from: Data(earlier.utf8))
        #expect(read.previewGrid == PreviewViewKeeps(size: 200))
        #expect(
            read.previewRows
                == PreviewViewKeeps(
                    size: AppPreferenceLimits.previewSizeDefault(.rows), look: PreviewLooks.defaults.rows,
                    sidecars: .files))
        #expect(PreviewLooks.defaults.rows != PreviewLooks.defaults.grid)
        // The captions are what they show: a place alone, or with a caption not understood, keeps none.
        let place =
            #"{"previewGrid":{"caption":"later","captionPlace":"over","size":200},"previewRows":{"captionPlace":"over"}}"#
        let placeOnly = try JSONDecoder().decode(ViewSizesKeeps.self, from: Data(place.utf8))
        #expect(placeOnly.previewGrid == PreviewViewKeeps(size: 200) && placeOnly.previewRows == nil)
    }

    // A folder's view saved with one Previews size starts both layouts at it; one saved with each layout's keeps each.
    @Test func aFolderViewKeepsEachLayoutsPreviewsSize() throws {
        let saved = """
            {"version":1,"views":[{"path":"/a","keeps":{"size":{"previewSizes":{"standard":240,"finder":96}}}},
            {"path":"/b","keeps":{"size":{"previewSizes":{"grid":{"standard":120,"finder":96},"rows":{"standard":320,"finder":200}},
            "previewLook":{"layout":"rows"}}}}]}
            """
        let views = try FolderViews.read(Data(saved.utf8))
        #expect(
            views.own("/a")?.keeps.wholeSizes?.previewSizes == PreviewSizes(both: 240))
        let both = try #require(views.own("/b")?.keeps.wholeSizes)
        #expect(both.previewSizes.grid == 120)
        #expect(both.previewSizes.rows == 320)
        // Each preview view's size by its kind.
        #expect(both[.previewRows] == 320)
        #expect(both[.previewGrid] == 120)
        // Written as each layout's, and read back the same.
        let written = views.serialize()
        #expect(written.contains("\"previewGrid\"") && written.contains("\"previewRows\""))
        #expect(try FolderViews.read(Data(written.utf8)) == views)
    }

    // A folder's view an earlier build wrote kept how many previews filled the pane: each count is read once as a
    // size, nine as each layout's default, four as 256, two and one as 512, and the layout and captions are as they
    // first are.
    @Test func anEarlierBuildsPreviewsCountIsReadAsASize() throws {
        let saved = """
            {"version":1,"views":[{"path":"/a","keeps":{"size":{"previewCounts":{"standard":4,"finder":1}}}},
            {"path":"/b","keeps":{"size":{"previewCounts":{"standard":9,"finder":2}}}}]}
            """
        let views = try FolderViews.read(Data(saved.utf8))
        #expect(
            views.own("/a")?.keeps.wholeSizes?.previewSizes == PreviewSizes(both: 256))
        #expect(
            views.own("/b")?.keeps.wholeSizes?.previewSizes
                == PreviewSizes(
                    grid: 160, rows: 192))
        #expect(views.own("/a")?.keeps.wholeSizes?.previewLooks == .defaults)
        // Written again, the count is gone and the size stays.
        let written = views.serialize()
        #expect(!written.contains("previewCounts") && written.contains("\"previewGrid\""))
        #expect(try FolderViews.read(Data(written.utf8)) == views)
    }

    @Test func aViewThatKeepsColumnsAndSizeIsReadBackAsWritten() throws {
        var visibility = DetailColumnVisibility.defaults
        visibility.added = true
        visibility.size = false
        var widths = DetailColumnWidths.defaults
        widths.name = 512
        widths.lastOpened = 201
        let view = FolderView(
            path: "/Users/me/Downloads", subfolders: true,
            keeps: FolderViewKeeps(
                view: .details, sort: FolderViewSort(by: .added, direction: .desc), foldersFirst: false,
                columns: FolderViewColumns(
                    visibility: visibility,
                    order: [
                        .added, .modified, .created, .lastOpened, .dateTaken, .size, .kind, .category, .tags,
                        .permissions,
                    ],
                    widths: widths),
                sizes: ViewSizesKeeps(
                    FolderViewSizes(
                        iconSize: 96,
                        compactListWidth: 400,
                        previewSizes: PreviewSizes(
                            grid: 320, rows: 200),
                        previewLooks: PreviewLooks(
                            grid: PreviewLook(caption: .details, captionPlace: .over), rows: PreviewLook(caption: .name)
                        ),
                        previewSidecars: PreviewSidecars(grid: .files, rows: .fold)))))
        let views = FolderViews([view])
        let read = try FolderViews.read(Data(views.serialize().utf8))
        #expect(read.own("/Users/me/Downloads") == view)
        #expect(read.serialize() == views.serialize())
    }

    /// Every order of `keys`.
    /// `count` orders of `keys`, spread over all of them: each is the order numbered `number` × a prime that shares no
    /// factor with how many orders there are, so they fall far apart. Every order would be 9! of them, 362,880.
    private func orders(_ keys: [OptionalDetailColumnKey], count: Int) -> [[OptionalDetailColumnKey]] {
        let all = (1...keys.count).reduce(1, *)
        return (0..<count).map { number in
            var rest = keys
            var index = number * 1_000_003 % all
            var order: [OptionalDetailColumnKey] = []
            for place in stride(from: keys.count, to: 0, by: -1) {
                let others = (1..<place).reduce(1, *)
                order.append(rest.remove(at: index / others))
                index %= others
            }
            return order
        }
    }

    // Reading checks each width and size against its limits and takes a setting it can't read as not kept, so the
    // next write would leave that setting out. Neither may touch what the app writes itself: every width a column can
    // have, every icon size, Compact List width and Previews size, orders of the columns
    // with every choice of which are shown, and every view and order are read back as they were written.
    @Test func everythingTheAppCanWriteIsReadBackAsWritten() throws {
        var views: [FolderView] = []
        func add(_ keeps: FolderViewKeeps, subfolders: Bool = false) {
            views.append(FolderView(path: "/folder/\(views.count)", subfolders: subfolders, keeps: keeps))
        }
        let standard = OptionalDetailColumnKey.menuOrder
        // Each column from its least width to its greatest, a point at a time.
        let widest = DetailColumnKey.allCases.map(\.widthLimits.count).max() ?? 0
        for step in 0..<widest {
            var widths = DetailColumnWidths.defaults
            for key in DetailColumnKey.allCases {
                widths[key] = min(key.widthLimits.lowerBound + step, key.widthLimits.upperBound)
            }
            add(FolderViewKeeps(columns: FolderViewColumns(visibility: .defaults, order: standard, widths: widths)))
        }
        // Orders spread over all of them, each with another choice of the columns shown: every choice comes by eight
        // times over.
        let choices = 1 << OptionalDetailColumnKey.allCases.count
        for (number, order) in orders(standard, count: 8 * choices).enumerated() {
            var visibility = DetailColumnVisibility.defaults
            for (bit, key) in OptionalDetailColumnKey.allCases.enumerated() { visibility[key] = number >> bit & 1 == 1 }
            add(FolderViewKeeps(columns: FolderViewColumns(visibility: visibility, order: order, widths: .defaults)))
        }
        // Every size.
        let icons = Array(
            stride(
                from: AppPreferenceLimits.iconSizeRange.lowerBound,
                through: AppPreferenceLimits.iconSizeRange.upperBound,
                by: AppPreferenceLimits.iconSizeStep))
        let range = AppPreferenceLimits.compactListWidthRange
        let previews = Array(
            stride(
                from: AppPreferenceLimits.previewSizeRange.lowerBound,
                through: AppPreferenceLimits.previewSizeRange.upperBound, by: AppPreferenceLimits.previewSizeStep))
        let one = PreviewCaption.allCases.flatMap { caption in
            PreviewCaptionPlace.allCases.map { PreviewLook(caption: caption, captionPlace: $0) }
        }
        let looks = one.flatMap { grid in one.map { PreviewLooks(grid: grid, rows: $0) } }
        for (number, width) in range.enumerated() {
            add(
                FolderViewKeeps(
                    sizes: ViewSizesKeeps(
                        FolderViewSizes(
                            iconSize: icons[number % icons.count], compactListWidth: width,
                            previewSizes: PreviewSizes(
                                grid: previews[number % previews.count],
                                rows: previews[(number + 1) % previews.count]),
                            previewLooks: looks[number % looks.count]))))
        }
        // The sizes before any is set: the Compact List's are between two steps.
        add(
            FolderViewKeeps(sizes: ViewSizesKeeps(FolderViewSizes.defaults)))
        // Every view, in every order, folders first or not, covering the folders inside or not.
        for view in ExplorerViewMode.allCases {
            for field in SortByPreference.allCases {
                for direction in SortDirectionPreference.allCases {
                    for foldersFirst in [true, false] {
                        add(
                            FolderViewKeeps(
                                view: view, sort: FolderViewSort(by: field, direction: direction),
                                foldersFirst: foldersFirst), subfolders: foldersFirst)
                    }
                }
            }
        }
        // Every grouping a folder can keep.
        for field in [GroupByPreference.none] + GroupByPreference.menuOrder {
            add(FolderViewKeeps(groupBy: field))
            add(FolderViewKeeps(groupBy: field, groupReversed: true))
        }
        // Every look of the Viewer's.
        for background in PictureBackground.allCases {
            for sidecars in SidecarMode.allCases {
                add(FolderViewKeeps(viewer: ViewerKeeps(background: background, sidecars: sidecars)))
            }
        }
        // Read or Edit and each picture tool on its own, kept with the look.
        for editing in [false, true] {
            for row in PictureToolsShown.rows {
                var tools = PictureToolsShown()
                tools[keyPath: row.tool].toggle()
                add(FolderViewKeeps(viewer: ViewerKeeps(editing: editing, pictureTools: tools)))
            }
        }
        // A view that keeps nothing and covers the folders inside is kept too.
        add(FolderViewKeeps(), subfolders: true)

        let written = FolderViews(views)
        #expect(written.all.count == views.count)
        let read = try FolderViews.read(Data(written.serialize().utf8))
        #expect(read == written)
        #expect(read.serialize() == written.serialize())
    }

    // The Viewer's lines are settings of their own, last of all: a view saved before them keeps none, so the pane's
    // show; a part the app doesn't know isn't kept, the rest kept.
    @Test func aViewKeepsTheViewersLookAndOneSavedBeforeKeepsNone() throws {
        #expect(
            FolderViewSetting.allCases.suffix(6) == [
                .viewerBackground, .viewerSidecars, .viewerEditing, .pictureTools, .pointerTool, .rawFiles,
            ])
        let before = """
            {"version":1,"views":[{"path":"/a","subfolders":false,"keeps":{"view":"previewGrid"}}]}
            """
        let earlier = try FolderViews.read(Data(before.utf8))
        #expect(earlier.all.first?.keeps.viewer == nil)
        #expect(earlier.all.first?.keeps.kept == [.view])
        let unknown = """
            {"version":1,"views":[{"path":"/a","subfolders":false,
            "keeps":{"viewer":{"background":"purple","sidecars":"fold"}}}]}
            """
        let read = try FolderViews.read(Data(unknown.utf8))
        #expect(read.all.first?.keeps.viewer == ViewerKeeps(sidecars: .fold))
        #expect(read.all.first?.keeps.viewer?.editing == nil && read.all.first?.keeps.viewer?.pictureTools == nil)
        // Picture tools read tool by tool: one missing (a tool the app gained since) is as it first is.
        let fewer = """
            {"version":1,"views":[{"path":"/a","subfolders":false,
            "keeps":{"viewer":{"background":"black","editing":true,"pictureTools":{"filmstrip":false}}}}]}
            """
        let tools = try #require(try FolderViews.read(Data(fewer.utf8)).all.first?.keeps.viewer)
        var expected = PictureToolsShown()
        expected.filmstrip = false
        #expect(tools.editing == true && tools.pictureTools == expected && tools.pointerTool == nil)
        // The pointer tool saved with the picture tools, before it had a line of its own: kept with them.
        let together = """
            {"version":1,"views":[{"path":"/a","subfolders":false,
            "keeps":{"viewer":{"background":"black","pictureTools":{"filmstrip":false,"pointer":"zoom"}}}}]}
            """
        let both = try #require(try FolderViews.read(Data(together.utf8)).all.first?.keeps)
        #expect(both.viewer?.pointerTool == .zoom && both.viewer?.pictureTools == expected)
        #expect(both.kept == [.viewerBackground, .pictureTools, .pointerTool])
        // Written again, each on its own: the tools without it, and read back as written.
        let apart = FolderViews([FolderView(path: "/a", keeps: both)])
        #expect(!apart.serialize().contains("\"pointer\""))
        #expect(try FolderViews.read(Data(apart.serialize().utf8)).all.first?.keeps == both)
        var alone = FolderViewKeeps()
        alone.viewer = ViewerKeeps(pictureTools: expected)
        let toolsAlone = FolderViews([FolderView(path: "/a", keeps: alone)]).serialize()
        #expect(try FolderViews.read(Data(toolsAlone.utf8)).all.first?.keeps.kept == [.pictureTools])
        var keeps = FolderViewKeeps(view: .icons)
        keeps.take(.viewerBackground, from: FolderViewKeeps(viewer: ViewerKeeps(background: .black)))
        #expect(keeps.kept == [.view, .viewerBackground])
        #expect(keeps.differences(from: FolderViewKeeps(view: .icons)) == [.viewerBackground])
        keeps.forget(.viewerBackground)
        #expect(keeps.viewer == nil)
    }

    // MARK: A path is its bytes

    /// "café" with its "é" as one scalar and with the accent apart: one path to Swift's `==`, and two names a disk
    /// can keep side by side.
    private static let composed = "/Volumes/Card/caf\u{E9}"
    private static let decomposed = "/Volumes/Card/cafe\u{301}"

    private func bytes(_ paths: [String?]) -> [[UInt8]?] { paths.map { $0.map { Array($0.utf8) } } }

    @Test func twoFoldersWhosePathsDifferOnlyInAnAccentsEncodingHaveAViewEach() {
        let icons = FolderViewKeeps(view: .icons)
        var views = FolderViews([
            FolderView(path: Self.decomposed, subfolders: true, keeps: Self.previews),
            FolderView(path: Self.composed, keeps: icons),
        ])

        #expect(views.all.count == 2)
        #expect(views.own(Self.decomposed)?.keeps == Self.previews)
        #expect(views.own(Self.composed)?.keeps == icons)
        // Each covers its own folders, and no other's.
        #expect(bytes([views.use(for: Self.decomposed + "/2019")?.view.path]) == bytes([Self.decomposed]))
        #expect(views.use(for: Self.composed + "/2019") == nil)
        #expect(bytes(views.inside("/Volumes/Card").map(\.path)) == bytes([Self.decomposed, Self.composed]))
        #expect(views.inside(Self.composed).isEmpty)

        // A change of one leaves the other.
        views.set(FolderView(path: Self.composed, keeps: FolderViewKeeps(view: .list)))
        #expect(views.own(Self.decomposed)?.keeps == Self.previews)
        views.remove(Self.composed)
        #expect(views.own(Self.composed) == nil)
        #expect(views.own(Self.decomposed)?.keeps == Self.previews)
        #expect(views.all.count == 1)
    }

    @Test func aMoveCarriesTheViewsOfItsOwnSpellingOnly() {
        var views = FolderViews([
            FolderView(path: Self.decomposed, keeps: Self.previews),
            FolderView(path: Self.decomposed + "/2019", keeps: Self.previews),
            FolderView(path: Self.composed, keeps: FolderViewKeeps(view: .icons)),
            FolderView(path: Self.composed + "/2019", keeps: FolderViewKeeps(view: .icons)),
        ])

        views.moved(from: Self.composed, to: "/Volumes/Card/bistro")

        #expect(views.own("/Volumes/Card/bistro")?.keeps.view == .icons)
        #expect(views.own("/Volumes/Card/bistro/2019")?.keeps.view == .icons)
        #expect(views.own(Self.composed) == nil)
        #expect(views.own(Self.decomposed)?.keeps == Self.previews)
        #expect(views.own(Self.decomposed + "/2019")?.keeps == Self.previews)
        #expect(views.all.count == 4)
    }

    // What an earlier launch kept under another spelling of a folder's path goes to the path its listing gives.
    @Test func aViewKeptUnderAnotherSpellingGoesToTheListingsOnce() {
        var views = FolderViews([
            FolderView(path: "/Volumes/Card", keeps: Self.previews),
            FolderView(path: Self.decomposed, subfolders: true, keeps: Self.previews),
        ])

        let went = views.respell(from: Self.decomposed, to: Self.composed)

        #expect(went)
        #expect(views.own(Self.decomposed) == nil)
        #expect(bytes([views.own(Self.composed)?.path]) == bytes([Self.composed]))
        #expect(views.own(Self.composed)?.subfolders == true)
        #expect(views.own(Self.composed)?.keeps == Self.previews)
        #expect(bytes([views.use(for: Self.composed + "/2019")?.view.path]) == bytes([Self.composed]))
        #expect(views.all.count == 2)
        // Once: nothing is left under the old spelling.
        let taken = views
        let again = [
            views.respell(from: Self.decomposed, to: Self.composed),
            views.respell(from: Self.composed, to: Self.composed),
        ]
        #expect(again == [false, false])
        #expect(views == taken)

        // A folder with a view of its own keeps it; the one under the old spelling, never to be found again, goes.
        views.set(FolderView(path: Self.decomposed, keeps: FolderViewKeeps(view: .list)))
        let dropped = views.respell(from: Self.decomposed, to: Self.composed)
        #expect(dropped)
        #expect(views.own(Self.composed)?.keeps == Self.previews)
        #expect(views.own(Self.decomposed) == nil)
    }

    // The file's order is the order text has in Swift, as it always was, whatever the paths' bytes are: a file with
    // no path respelled is written as it was read. Two paths that order takes for one go by their bytes.
    @Test func theFilesOrderIsWhatItWasAndOneOrderForPathsThatDifferOnlyInEncoding() throws {
        let paths = [
            "/Users/me/Pictures", "/Users/me/Pictures/Scans", "/Users/me/Pictures-old", "/Users/me/Zebra",
            "/Users/me/apple", "/Users/me/\u{C9}t\u{E9}", "/Users/me/Ete\u{301}", "/Users/me/Eu",
        ]
        let views = FolderViews(paths.shuffled().map { FolderView(path: $0, keeps: Self.previews) })

        #expect(bytes(views.all.map(\.path)) == bytes(paths.sorted()))
        let read = try FolderViews.read(Data(views.serialize().utf8))
        #expect(read.serialize() == views.serialize())

        let both = [Self.composed, Self.decomposed].map { FolderView(path: $0, keeps: Self.previews) }
        #expect(bytes(FolderViews(both).all.map(\.path)) == bytes([Self.decomposed, Self.composed]))
        #expect(bytes(FolderViews(both.reversed()).all.map(\.path)) == bytes([Self.decomposed, Self.composed]))
        #expect(FolderViews(both).serialize() == FolderViews(both.reversed()).serialize())
    }

    // A view on screen is the same folder's as one saved since when their paths are the same bytes.
    @Test func whatIsChangedOnScreenStaysOnlyForTheSameSpelling() {
        var onScreen = FolderViewOnScreen(
            FolderViewUse(view: FolderView(path: Self.composed, keeps: Self.previews), own: true))
        onScreen.shown.setView(.icons)
        var saved = FolderView(path: Self.composed, keeps: Self.previews)
        saved.keeps.foldersFirst = false
        #expect(onScreen.taking(FolderViewUse(view: saved, own: true)).shown.view == .icons)
        saved.path = Self.decomposed
        #expect(onScreen.taking(FolderViewUse(view: saved, own: true)).shown.view == .previewGrid)
    }
}

extension FolderViewKeeps {
    /// Every view's size kept, whole, over the sizes as they first are: as a file written before each view's was kept
    /// apart has them. Nil where none is kept.
    fileprivate var wholeSizes: FolderViewSizes? { sizes.isEmpty ? nil : sizes.applied(to: FolderViewSizes.defaults) }
}
