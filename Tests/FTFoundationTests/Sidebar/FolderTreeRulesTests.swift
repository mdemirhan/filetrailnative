// The folder tree's options: how they are read, and the keys on its new rows
import FTFoundation
import Foundation
import Testing

struct FolderTreeRulesTests {
    private static let home = "/Users/demo"

    // MARK: The options as saved

    @Test func theDefaultsAreThoseDecided() {
        let options = FolderTreeOptions.defaults
        #expect(!options.foldsLeftFolders)
        #expect(!options.shortensLongFolders)
        #expect(!options.pinsParents)
        #expect(!options.showsBackButton)
        #expect(AppPreferences.defaults().folderTree == .defaults)
        #expect(!AppPreferences.defaults().singleClickExpandTreeItems)
    }

    @Test func aSavedRecordKeepsWhatItHasAndTheRestIsTheDefault() throws {
        let node = try JSONNode.parse(
            Data(#"{"foldsLeftFolders": true, "pinsParents": true, "showsBackButton": 3}"#.utf8))
        let options = FolderTreeOptions.sanitize(node)
        #expect(options.foldsLeftFolders)
        #expect(options.pinsParents)
        // A value of another type is the default.
        #expect(!options.showsBackButton)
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
        #expect(!partial.pinsParents)
    }

    @Test func eachOptionHasItsCommandNameAndAWayToTurnIt() {
        for option in FolderTreeOption.allCases {
            #expect(FolderTreeOption(command: option.command) == option)
            #expect(!option.title.isEmpty && !option.summary.isEmpty)
            // Each turns its own preference on and off, and no other option.
            let defaults = AppPreferences.defaults()
            var preferences = defaults
            option.set(true, in: &preferences)
            #expect(option.isOn(in: preferences))
            #expect(FolderTreeOption.allCases.filter { $0.isOn(in: preferences) } == [option])
            option.set(false, in: &preferences)
            #expect(preferences == defaults)
        }
        // Favorites in Their Own Section is the placement of the favorites.
        var separate = AppPreferences.defaults()
        FolderTreeOption.favoritesApart.set(true, in: &separate)
        #expect(separate.favoritesPlacement == .separate)
        #expect(
            FolderTreeOption.singleClickExpands.isOn(in: .defaults, singleClick: true, favoritesApart: false)
                && FolderTreeOption.favoritesApart.isOn(in: .defaults, singleClick: false, favoritesApart: true))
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

    /// ← on a folded row drawn as a closed one (no trail, nothing open inside) closes it and goes to its parent in
    /// one press, as on a closed row; one with a trail only closes.
    @Test func leftOnAFoldedRowThatLooksClosedGoesToItsParent() {
        var tree = Self.folderTree()
        let src = TreeItemID.filesystem("\(Self.home)/src")
        tree.items = tree.items.map { item in
            guard item.id == src else { return item }
            var plain = item
            plain.trail = nil
            return plain
        }
        let context = Self.context(tree.ids, items: tree.items, nodes: tree.nodes, selected: src)
        #expect(
            SidebarKeyboard.decide(.left, context)
                == .closeAndSelectParent(path: "\(Self.home)/src", parent: .filesystem(Self.home)))
    }

    @Test func theArrowsStopOnAMoreRow() {
        let tree = Self.folderTree()
        let src = TreeItemID.filesystem("\(Self.home)/src")
        let more = TreeItemID.more(parent: Self.home, first: 2)
        let context = Self.context(tree.ids, items: tree.items, nodes: tree.nodes, selected: src)
        #expect(SidebarKeyboard.decide(.down, context) == .select(more, subview: nil))
        let onMore = Self.context(tree.ids, items: tree.items, nodes: tree.nodes, selected: more)
        #expect(SidebarKeyboard.decide(.down, onMore) == .select(.filesystem("\(Self.home)/docs"), subview: nil))
        #expect(SidebarKeyboard.decide(.up, onMore) == .select(src, subview: nil))
        // → and Return show what it stands for; ← and ⌘↑ go to its folder.
        #expect(SidebarKeyboard.decide(.right, onMore) == .showMore(more))
        #expect(SidebarKeyboard.decideOpen(onMore) == .showMore(more))
        #expect(SidebarKeyboard.decide(.left, onMore) == .select(.filesystem(Self.home), subview: nil))
        #expect(SidebarKeyboard.decideParent(onMore) == .select(.filesystem(Self.home), subview: nil))
    }

    @Test func rightGoesIntoTheFirstRowAsDrawn() {
        let tree = Self.folderTree()
        let home = TreeItemID.filesystem(Self.home)
        let context = Self.context(tree.ids, items: tree.items, nodes: tree.nodes, selected: home)
        #expect(SidebarKeyboard.decide(.right, context) == .select(.filesystem("\(Self.home)/src"), subview: nil))
    }

    /// Typing in the tree filters it (`TreeFilterTests`): the prefix match of the Favorites list finds nothing there.
    @Test func typingInTheTreeSelectsNothingByPrefix() {
        let tree = Self.folderTree()
        let context = Self.context(tree.ids, items: tree.items, nodes: tree.nodes, selected: .filesystem(Self.home))
        #expect(SidebarKeyboard.typeaheadMatch("do", context) == nil)
    }
}
