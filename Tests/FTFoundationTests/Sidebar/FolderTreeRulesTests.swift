// The folder tree's options: where its top goes back to, how the options are read, and the keys on its new rows
import FTFoundation
import Foundation
import Testing

struct FolderTreeRulesTests {
    private static let home = "/Users/demo"

    // MARK: Return to Home Automatically

    @Test func aTreeAboveHomeGoesBackForAFolderInHome() {
        #expect(TreePaths.returnsHome(opening: "/Users/demo/Documents", rootPath: "/", homePath: Self.home))
        #expect(TreePaths.returnsHome(opening: "/Users/demo", rootPath: "/Users", homePath: Self.home))
    }

    @Test func nothingMovesForAFolderOutsideHomeOrATreeAtOrBelowHome() {
        // Outside Home: the tree stays where it is.
        #expect(!TreePaths.returnsHome(opening: "/Applications", rootPath: "/", homePath: Self.home))
        #expect(!TreePaths.returnsHome(opening: "/Users/other", rootPath: "/Users", homePath: Self.home))
        // Already at Home, or below it (a root set by hand inside Home).
        #expect(!TreePaths.returnsHome(opening: "/Users/demo/src", rootPath: Self.home, homePath: Self.home))
        #expect(!TreePaths.returnsHome(opening: "/Users/demo/src/a", rootPath: "/Users/demo/src", homePath: Self.home))
        // A tree on another disk holds no Home.
        #expect(!TreePaths.returnsHome(opening: "/Users/demo/a", rootPath: "/Volumes/Backup", homePath: Self.home))
        // No home, or no tree yet.
        #expect(!TreePaths.returnsHome(opening: "/Users/demo/a", rootPath: "/", homePath: ""))
        #expect(!TreePaths.returnsHome(opening: "/Users/demo/a", rootPath: "", homePath: Self.home))
    }

    @Test func aFolderWhoseNameOnlyStartsLikeHomeIsNotInHome() {
        #expect(!TreePaths.returnsHome(opening: "/Users/demo2/a", rootPath: "/", homePath: Self.home))
    }

    // MARK: The options as saved

    @Test func theDefaultsAreThoseDecided() {
        let options = FolderTreeOptions.defaults
        #expect(!options.returnsHome)
        #expect(!options.foldsLeftFolders)
        #expect(!options.shortensLongFolders)
        #expect(options.pinsParents)
        #expect(options.showsBackButton)
        #expect(!options.marksScrollBar)
        #expect(AppPreferences.defaults().folderTree == .defaults)
        #expect(!AppPreferences.defaults().singleClickExpandTreeItems)
    }

    @Test func aSavedRecordKeepsWhatItHasAndTheRestIsTheDefault() throws {
        let node = try JSONNode.parse(Data(#"{"returnsHome": true, "pinsParents": false, "marksScrollBar": 3}"#.utf8))
        let options = FolderTreeOptions.sanitize(node)
        #expect(options.returnsHome)
        #expect(!options.pinsParents)
        // A value of another type is the default.
        #expect(!options.marksScrollBar)
        #expect(options.showsBackButton)
        #expect(FolderTreeOptions.sanitize(nil) == .defaults)
        #expect(FolderTreeOptions.sanitize(try JSONNode.parse(Data("[1]".utf8))) == .defaults)
    }

    @Test func theOptionsGoAndComeBackThroughJSON() throws {
        var options = FolderTreeOptions.defaults
        options.foldsLeftFolders = true
        options.showsBackButton = false
        let data = try JSONEncoder().encode(options)
        #expect(try JSONDecoder().decode(FolderTreeOptions.self, from: data) == options)
        // A record with missing or odd values decodes to the defaults for them.
        let partial = try JSONDecoder().decode(
            FolderTreeOptions.self, from: Data(#"{"shortensLongFolders": true, "pinsParents": "yes"}"#.utf8))
        #expect(partial.shortensLongFolders)
        #expect(partial.pinsParents)
    }

    @Test func eachOptionHasItsCommandNameAndAWayToTurnIt() {
        for option in FolderTreeOption.allCases {
            #expect(FolderTreeOption(command: option.command) == option)
            #expect(!option.title.isEmpty && !option.summary.isEmpty)
            guard option != .singleClickExpands else { continue }
            var options = FolderTreeOptions.defaults
            let was = option.isOn(in: options, singleClick: false)
            option.set(!was, in: &options)
            #expect(option.isOn(in: options, singleClick: false) == !was)
        }
        #expect(FolderTreeOption.singleClickExpands.isOn(in: .defaults, singleClick: true))
        // Every option is in one group, once.
        #expect(
            FolderTreeOption.groups.flatMap(\.options).sorted { $0.rawValue < $1.rawValue }
                == FolderTreeOption.allCases.sorted { $0.rawValue < $1.rawValue })
    }

    // MARK: The keys on folded rows and "N more"

    private static func context(
        _ ids: [TreeItemID], items: [TreePresentationItem], nodes: TreeNodes, selected: TreeItemID
    )
        -> SidebarKeyContext
    {
        SidebarKeyContext(
            separate: false, subview: .tree, selected: selected, favoriteList: [],
            presentation: TreePresentation(
                items: Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) }), visibleItemIDs: ids),
            nodes: nodes, rootPath: Self.home)
    }

    private static func folderTree() -> (ids: [TreeItemID], items: [TreePresentationItem], nodes: TreeNodes) {
        let homeID = TreeItemID.filesystem(Self.home)
        let src = "\(Self.home)/src"
        let docs = "\(Self.home)/docs"
        var homeItem = TreePresentationItem(
            id: homeID, kind: .filesystem, label: "demo", depth: 0, path: Self.home, parentID: nil, expanded: true,
            canExpand: true)
        homeItem.childIDs = [.filesystem(src), .filesystem(docs)]
        var srcItem = TreePresentationItem(
            id: .filesystem(src), kind: .filesystem, label: "src", depth: 1, path: src, parentID: homeID,
            expanded: false, canExpand: true)
        srcItem.folded = true
        srcItem.trail = ["app"]
        var more = TreePresentationItem(
            id: .more(parent: Self.home, first: 2), kind: .more, label: "12 more", depth: 1, path: nil,
            parentID: homeID, expanded: false, canExpand: false)
        more.moreCount = 12
        let docsItem = TreePresentationItem(
            id: .filesystem(docs), kind: .filesystem, label: "docs", depth: 1, path: docs, parentID: homeID,
            expanded: false, canExpand: true)
        var nodes = TreeNodes()
        nodes[Self.home] = TreeNodeState(
            path: Self.home, name: "demo", expanded: true, loaded: true, childPaths: [src, docs])
        nodes[src] = TreeNodeState(path: src, name: "src", expanded: true, loaded: true, childPaths: ["\(src)/app"])
        nodes[docs] = TreeNodeState(path: docs, name: "docs", loaded: true)
        return ([homeID, .filesystem(src), more.id, .filesystem(docs)], [homeItem, srcItem, more, docsItem], nodes)
    }

    @Test func rightOpensAFoldedRowAndLeftClosesIt() {
        let tree = Self.folderTree()
        let src = TreeItemID.filesystem("\(Self.home)/src")
        let context = Self.context(tree.ids, items: tree.items, nodes: tree.nodes, selected: src)
        #expect(SidebarKeyboard.decide(.right, context) == .toggle(path: "\(Self.home)/src"))
        #expect(SidebarKeyboard.decide(.left, context) == .close(path: "\(Self.home)/src"))
    }

    @Test func theArrowsPassAMoreRowBy() {
        let tree = Self.folderTree()
        let src = TreeItemID.filesystem("\(Self.home)/src")
        let context = Self.context(tree.ids, items: tree.items, nodes: tree.nodes, selected: src)
        #expect(SidebarKeyboard.decide(.down, context) == .select(.filesystem("\(Self.home)/docs"), subview: nil))
        let docs = Self.context(
            tree.ids, items: tree.items, nodes: tree.nodes, selected: .filesystem("\(Self.home)/docs"))
        #expect(SidebarKeyboard.decide(.up, docs) == .select(src, subview: nil))
    }

    @Test func rightGoesIntoTheFirstRowAsDrawn() {
        let tree = Self.folderTree()
        let home = TreeItemID.filesystem(Self.home)
        let context = Self.context(tree.ids, items: tree.items, nodes: tree.nodes, selected: home)
        #expect(SidebarKeyboard.decide(.right, context) == .select(.filesystem("\(Self.home)/src"), subview: nil))
    }

    @Test func typingNeverLandsOnAMoreRow() {
        let tree = Self.folderTree()
        let context = Self.context(tree.ids, items: tree.items, nodes: tree.nodes, selected: .filesystem(Self.home))
        #expect(SidebarKeyboard.typeaheadMatch("1", context) == nil)
        #expect(SidebarKeyboard.typeaheadMatch("do", context) == .filesystem("\(Self.home)/docs"))
    }

    // MARK: A tab's tree as saved

    @Test func aSavedTabKeepsItsFixedTopAndPins() throws {
        let tab = OpenTabPreference(
            path: "/Users/demo/src", treeRootPath: "/Users/demo/src", favoritePath: nil, viewMode: .list,
            searchViewMode: .details, sortBy: .name, sortDirection: .asc, includeHidden: false, foldersFirst: true,
            favoritesExpanded: true, locationsExpanded: true, treeRootFixed: true,
            treePins: ["/Users/demo/src/app"])
        let encoded = try JSONEncoder().encode(tab)
        let object = try #require(try JSONNode.parse(encoded).object)
        #expect(object["treeRootFixed"]?.bool == true)
        #expect(object["treePins"]?.array?.compactMap(\.string) == ["/Users/demo/src/app"])
        // A tab that fixed nothing and pinned nothing writes neither.
        let plain = OpenTabPreference(
            path: "/a", treeRootPath: "/a", favoritePath: nil, viewMode: .list, searchViewMode: .details, sortBy: .name,
            sortDirection: .asc, includeHidden: false, foldersFirst: true, favoritesExpanded: true,
            locationsExpanded: true)
        let plainObject = try #require(try JSONNode.parse(try JSONEncoder().encode(plain)).object)
        #expect(plainObject["treeRootFixed"] == nil || plainObject["treeRootFixed"] == .null)
        #expect(plainObject["treePins"] == nil || plainObject["treePins"] == .null)
    }

    @Test func aPinnedFolderIsRespelledWithTheTab() {
        let tab = OpenTabPreference(
            path: "/Users/demo/caf\u{E9}", treeRootPath: "/Users/demo", favoritePath: nil, viewMode: .list,
            searchViewMode: .details, sortBy: .name, sortDirection: .asc, includeHidden: false, foldersFirst: true,
            favoritesExpanded: true, locationsExpanded: true, treePins: ["/Users/demo/caf\u{E9}"])
        let respelled = SavedSpellings.tab(
            tab, from: DiskPath("/Users/demo/caf\u{E9}"), to: DiskPath("/Users/demo/cafe\u{301}"))
        #expect(respelled?.treePins.map { $0.map(DiskPath.init) } == [DiskPath("/Users/demo/cafe\u{301}")])
    }
}
