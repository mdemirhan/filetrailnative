// The folder tree's behaviour as the owner confirmed it, one test for each line of the list in
// docs/decisions/windows-and-panes.md ("How the folder tree behaves"), numbered as the list is
import AppKit
import FTFileSystem
import FTFoundation
import Foundation
import Testing

@testable import FTAppKit

/// A sidebar on its own, in no window, over a home folder by hand, driven through its own click and key handlers:
/// events are made and handed to it, never posted.
@MainActor
final class BehaviourRig {
    let controller = SidebarViewController.withoutDisks()
    var asked: [(String, SidebarOpen)] = []
    private var delivered = 0
    static let home = "/Users/demo"
    static let long = (1...20).map { String(format: "f%02d", $0) }

    /// `more`: folders added to the disk, each parent's path with its subfolders' names; a parent in Home is listed in
    /// Home too.
    init(
        folds: Bool = false, shortens: Bool = false, integrated: Bool = false, favorites: [String] = [],
        more: [String: [String]] = [:]
    ) {
        controller.view.frame = NSRect(x: 0, y: 0, width: 260, height: 1400)
        var folders: [String: [String]] = [
            "/": ["Applications", "Users"], "/Users": ["demo"],
            Self.home: ["Desktop", "Documents", "big", "src", "tmp"],
            Self.home + "/Documents": ["Taxes", "Invoices"], Self.home + "/big": Self.long,
            Self.home + "/big/f10": ["deep"], Self.home + "/src": ["app", "lib"], Self.home + "/src/app": ["ui"],
        ]
        for (parent, names) in more {
            folders[parent] = names
            if TreePaths.parent(of: parent) == Self.home, let name = parent.split(separator: "/").last.map(String.init),
                folders[Self.home]?.contains(name) == false
            {
                folders[Self.home]?.append(name)
            }
        }
        controller.model.homePath = Self.home
        controller.model.placement = integrated ? .integrated : .separate
        controller.model.favorites = favorites.map { FavoritePreference(path: $0, icon: .folder) }
        var options = FolderTreeOptions.defaults
        options.foldsLeftFolders = folds
        options.shortensLongFolders = shortens
        controller.model.options = options
        controller.model.readChildren = { path, _ in
            (folders[path] ?? []).map {
                TreePaths.Child(
                    path: path == "/" ? "/\($0)" : "\(path)/\($0)", name: $0, isHidden: false, isSymlink: false)
            }
        }
        controller.model.hasHiddenFlag = { _ in false }
        // The folders of this disk, not of the Mac's.
        let all = Set(folders.flatMap { parent, names in names.map { parent == "/" ? "/\($0)" : "\(parent)/\($0)" } })
        controller.model.folderExists = { all.contains($0) || folders[$0] != nil }
        controller.model.openFolder = { [unowned self] path, open in asked.append((path, open)) }
        controller.whenPointerIsFree = { work in work() }
    }

    var model: SidebarModel { controller.model }
    var tree: SidebarListView { controller.tree }
    static func path(_ relative: String) -> String { relative.isEmpty ? home : "\(home)/\(relative)" }

    /// The pane shows `relative`, as the window tells the tree.
    func show(_ relative: String) async {
        await model.folderOpened(Self.path(relative), .other)
        await settle()
    }

    /// The window opens what the sidebar asked for, as it does, and tells the tree.
    func deliver() async {
        while delivered < asked.count {
            let (path, open) = asked[delivered]
            delivered += 1
            await model.folderOpened(path, open)
        }
        await settle()
    }

    func settle() async {
        for _ in 0..<80 { await Task.yield() }
        controller.view.layoutSubtreeIfNeeded()
        controller.refresh()
    }

    /// The pointer leaves the tree: what its clicks left waiting tidies.
    func leave() async {
        controller.sidebarList(tree, pointerInside: false)
        await settle()
    }

    /// A key pressed in the tree.
    @discardableResult
    func key(_ code: UInt16, _ characters: String = "", _ modifiers: NSEvent.ModifierFlags = []) async -> Bool {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!
        let taken = controller.sidebarList(tree, keyDown: event)
        await deliver()
        return taken
    }

    func down() async { await key(125) }
    func up() async { await key(126) }
    func left() async { await key(123) }
    func right() async { await key(124) }
    func returnKey() async { await key(36, "\r") }
    func space() async { await key(49, " ") }
    func escape() async { await key(53, "\u{1B}") }
    func backspace(_ modifiers: NSEvent.ModifierFlags = []) async { await key(51, "\u{7F}", modifiers) }
    func type(_ text: String) async { for character in text { await key(0, String(character)) } }

    func state(_ id: TreeItemID) -> SidebarRowState? {
        guard let index = tree.index(ofItem: id), case .item(let state)? = tree.row(at: index) else { return nil }
        return state
    }

    /// A click on the row `id`, as the pointer makes one: pressed, then let go.
    func click(_ id: TreeItemID, count: Int = 1, modifiers: NSEvent.ModifierFlags = []) async {
        guard let state = state(id) else {
            Issue.record("no row of \(id.rawValue)")
            return
        }
        let event = NSEvent.mouseEvent(
            with: .leftMouseDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0,
            context: nil, eventNumber: 0, clickCount: count, pressure: 1)!
        controller.sidebarList(tree, pointerDown: state, event: event)
        controller.sidebarList(tree, click: state, event: event, clickCount: count)
        if count == 2 { controller.sidebarList(tree, doubleClick: state) }
        await deliver()
    }

    func click(_ relative: String) async { await click(.filesystem(Self.path(relative))) }

    func doubleClick(_ relative: String) async {
        await click(.filesystem(Self.path(relative)))
        await click(.filesystem(Self.path(relative)), count: 2)
    }

    var rows: [String] { model.treePresentation.visibleItemIDs.map(\.rawValue) }
    /// The rows drawn: while the tree is filtered, the rows the filter keeps.
    var shownRows: [String] { model.shownPresentation.visibleItemIDs.map(\.rawValue) }
    func shownItem(_ relative: String) -> TreePresentationItem? {
        model.shownPresentation.items[.filesystem(Self.path(relative))]
    }
    func shows(_ relative: String) -> Bool { rows.contains("fs:\(Self.path(relative))") }
    func item(_ relative: String) -> TreePresentationItem? {
        model.treePresentation.items[.filesystem(Self.path(relative))]
    }
    var selected: TreeItemID? { model.selected }
    func isSelected(_ relative: String) -> Bool { selected == .filesystem(Self.path(relative)) }
    var lastOpened: String? { asked.last?.0 }
    var moreRows: [TreeItemID] { model.treePresentation.visibleItemIDs.filter(\.isMore) }
    /// The folders of `big` shown, by name.
    var bigShown: [String] {
        rows.compactMap { row in
            row.hasPrefix("fs:\(Self.path("big"))/") ? (row as NSString).lastPathComponent : nil
        }.filter { $0.hasPrefix("f") }
    }

    /// `big` open, with the pane in `big/f10/deep` and then in Desktop: its run is f08…f12, "7 more" and "8 more".
    func bigShortenedAroundF10() async {
        await show("big/f10/deep")
        await show("Desktop")
    }

    /// The branch of `src` opened down to `src/app` and left two moves ago: it folds, with a trail.
    func srcFolded() async {
        await show("src/app")
        model.toggleByHand(Self.path("src/app"))
        await settle()
        await show("Desktop")
        await show("Documents")
    }
}

@MainActor
struct FolderTreeBehaviourTests {
    // MARK: Opening and the keyboard

    /// 1. A click opens the folder and leaves its row as it is; a double-click also opens or closes its branch; with
    /// "Expand with a single click" a click does that too.
    @Test func b01ClickOpensDoubleClickToggles() async {
        let rig = BehaviourRig()
        await rig.show("")
        await rig.click("Documents")
        #expect(rig.lastOpened == BehaviourRig.path("Documents"))
        #expect(rig.item("Documents")?.expanded == false)
        await rig.doubleClick("Documents")
        #expect(rig.item("Documents")?.expanded == true)
        rig.model.singleClickExpand = true
        await rig.click("src")
        #expect(rig.lastOpened == BehaviourRig.path("src"))
        #expect(rig.item("src")?.expanded == true)
    }

    /// 2. ↑ ↓ move one row and open it, past the Favorites and Locations headings, and stop on "N more", which opens
    /// nothing.
    @Test func b02ArrowsMoveOneRowPastHeadingsAndStopOnMore() async {
        let rig = BehaviourRig(shortens: true, integrated: true, favorites: [BehaviourRig.path("Desktop")])
        await rig.show("")
        rig.model.selectItem(.favorite(BehaviourRig.path("Desktop")))
        await rig.deliver()
        await rig.down()
        // Past the Locations heading, to its first place.
        #expect(rig.selected == .location(BehaviourRig.home))
        await rig.bigShortenedAroundF10()
        await rig.click("big")
        let opened = rig.asked.count
        await rig.down()
        #expect(rig.selected?.isMore == true)
        #expect(rig.asked.count == opened)
        await rig.down()
        #expect(rig.isSelected("big/f08"))
        #expect(rig.lastOpened == BehaviourRig.path("big/f08"))
    }

    /// 3. → opens a closed branch, goes into an open one, unfolds a folded row, and on "N more" shows its folders and
    /// goes to the first.
    @Test func b03Right() async {
        let rig = BehaviourRig(folds: true, shortens: true)
        await rig.show("")
        await rig.click("Documents")
        await rig.right()
        #expect(rig.item("Documents")?.expanded == true)
        await rig.right()
        #expect(rig.isSelected("Documents/Taxes"))
        await rig.srcFolded()
        await rig.click("src")
        #expect(rig.item("src")?.folded == true)
        await rig.right()
        #expect(rig.item("src")?.folded == false)
        #expect(rig.shows("src/app/ui"))
        await rig.bigShortenedAroundF10()
        await rig.click("big")
        await rig.down()
        await rig.right()
        #expect(rig.isSelected("big/f01"))
        #expect(rig.bigShown.contains("f02"))
    }

    /// 4. ← closes an open folder, even an empty one; on a closed one goes to its parent; on a folded row closes it,
    /// and also goes to the parent when it looks closed (no trail); on "N more" goes to its folder.
    @Test func b04Left() async {
        let rig = BehaviourRig(folds: true, shortens: true)
        await rig.show("")
        await rig.click("tmp")
        rig.model.toggleByHand(BehaviourRig.path("tmp"))
        await rig.settle()
        #expect(rig.item("tmp")?.expanded == true)
        await rig.left()
        #expect(rig.item("tmp")?.expanded == false)
        #expect(rig.isSelected("tmp"))
        await rig.left()
        #expect(rig.selected == .filesystem(BehaviourRig.home))
        // A folded row with a trail: ← closes it, and stays.
        await rig.srcFolded()
        await rig.click("src")
        await rig.left()
        #expect(rig.item("src")?.expanded == false)
        #expect(rig.isSelected("src"))
        // A folded row with no trail, nothing open inside: it looks closed, and ← also goes to its parent.
        await rig.show("Documents")
        rig.model.toggleByHand(BehaviourRig.path("Documents"))
        await rig.settle()
        await rig.show("Desktop")
        await rig.show("tmp")
        #expect(rig.item("Documents")?.folded == true && rig.item("Documents")?.trail == nil)
        rig.model.selectItem(.filesystem(BehaviourRig.path("Documents")))
        await rig.deliver()
        await rig.left()
        #expect(rig.selected == .filesystem(BehaviourRig.home))
        // "N more": its folder.
        await rig.bigShortenedAroundF10()
        await rig.click("big")
        await rig.down()
        await rig.left()
        #expect(rig.isSelected("big"))
    }

    /// 5. Return opens or closes the branch, and on "N more" shows its folders; ⌘↓ does the same, but on a folded row
    /// with a trail goes to the trail's folder.
    @Test func b05ReturnAndCommandDown() async {
        let rig = BehaviourRig(folds: true, shortens: true)
        await rig.show("")
        await rig.click("Documents")
        await rig.returnKey()
        #expect(rig.item("Documents")?.expanded == true)
        await rig.returnKey()
        #expect(rig.item("Documents")?.expanded == false)
        #expect(rig.controller.openSelectedItem())
        await rig.deliver()
        #expect(rig.item("Documents")?.expanded == true)
        await rig.srcFolded()
        rig.model.selectItem(.filesystem(BehaviourRig.path("src")))
        await rig.deliver()
        #expect(rig.item("src")?.trail == ["app"])
        #expect(rig.controller.openSelectedItem())
        await rig.deliver()
        #expect(rig.lastOpened == BehaviourRig.path("src/app"))
        await rig.bigShortenedAroundF10()
        await rig.click("big")
        await rig.down()
        await rig.returnKey()
        #expect(rig.isSelected("big/f01"))
    }

    /// 6. Space on "N more" does what → does, on a folder what a click does; Page Up/Down move a page, ⌘↑ goes to the
    /// parent.
    @Test func b06SpacePageAndCommandUp() async {
        let rig = BehaviourRig(shortens: true)
        await rig.bigShortenedAroundF10()
        await rig.click("big")
        await rig.down()
        await rig.space()
        #expect(rig.isSelected("big/f01"))
        await rig.space()
        #expect(rig.lastOpened == BehaviourRig.path("big/f01"))
        #expect(rig.controller.movePage(forward: true, size: .full))
        await rig.deliver()
        #expect(!rig.isSelected("big/f01"))
        rig.model.selectItem(.filesystem(BehaviourRig.path("big/f03")))
        await rig.deliver()
        #expect(rig.controller.selectParent())
        await rig.deliver()
        #expect(rig.isSelected("big"))
    }

    /// 7. Typing filters the tree: the rows that match, Fuzzy or Contains, each with the rows above it dimmed, and the
    /// way to your folder; the keyboard goes to the best match, and nothing opens.
    @Test func b07TypingFilters() async {
        let rig = BehaviourRig(shortens: true, integrated: true, favorites: [BehaviourRig.path("Desktop")])
        await rig.bigShortenedAroundF10()
        rig.model.toggleByHand(BehaviourRig.path("Documents"))
        await rig.settle()
        let opened = rig.asked.count
        await rig.type("in")
        #expect(rig.model.isFiltering)
        // The tree's rows; "Macintosh HD" in Locations has the letters too.
        #expect(
            rig.shownRows.filter { $0.hasPrefix("fs:") }
                == ["", "Desktop", "Documents", "Documents/Invoices"].map { "fs:" + BehaviourRig.path($0) })
        #expect(rig.shownRows.contains(TreeItemID.location("/").rawValue))
        #expect(rig.shownItem("Documents")?.isFilterContext == true)
        #expect(rig.shownItem("Desktop")?.isFilterContext == true)
        #expect(rig.shownItem("Documents/Invoices")?.marks.isEmpty == false)
        #expect(rig.model.filterSelection == .filesystem(BehaviourRig.path("Documents/Invoices")))
        // Nothing opened: the folder on screen is still Desktop.
        #expect(rig.asked.count == opened)
        #expect(rig.isSelected("Desktop"))
        // A folder behind "N more" is found, and the headings never are.
        await rig.escape()
        await rig.type("f01")
        #expect(rig.model.filterSelection == .filesystem(BehaviourRig.path("big/f01")))
        await rig.escape()
        await rig.type("cations")
        #expect(rig.shownRows.isEmpty)
    }

    /// 8. An arrow onto a favorite or a place in Locations opens it and leaves the tree's top; a click on Home or a
    /// disk roots the tree there, and so does Home kept as a favorite.
    @Test func b08ShortcutsAndTheTreesTop() async {
        let rig = BehaviourRig(integrated: true, favorites: [BehaviourRig.home])
        await rig.show("")
        rig.model.selectItem(.location(BehaviourRig.home))
        await rig.deliver()
        await rig.down()
        #expect(rig.selected == .location("/"))
        #expect(rig.model.rootPath == BehaviourRig.home)
        await rig.click(.location("/"))
        #expect(rig.model.rootPath == "/")
        await rig.click(.location(BehaviourRig.home))
        #expect(rig.model.rootPath == BehaviourRig.home)
        await rig.click(.location("/"))
        await rig.click(.favorite(BehaviourRig.home))
        #expect(rig.model.rootPath == BehaviourRig.home)
    }

    // MARK: Folding

    /// 9. An open folder folds after two moves away; steps of the keyboard aren't moves.
    @Test func b09FoldsAfterTwoMovesNotKeySteps() async {
        let rig = BehaviourRig(folds: true)
        await rig.show("src/app")
        rig.model.toggleByHand(BehaviourRig.path("src/app"))
        await rig.settle()
        await rig.click("Desktop")
        #expect(rig.item("src")?.folded == false)
        await rig.down()
        await rig.down()
        #expect(rig.item("src")?.folded == false)
        await rig.click("Desktop")
        // It folds as the tree tidies, once the pointer leaves it.
        #expect(rig.item("src")?.folded == false)
        await rig.leave()
        #expect(rig.item("src")?.folded == true)
    }

    /// 9, filtered: going to a match (Return, →) is one move, which waits to tidy as a key does; typing and the
    /// arrows before it are none.
    @Test func b09GoingToAMatchIsOneMoveAndWaits() async {
        let rig = BehaviourRig(folds: true)
        await rig.show("src/app")
        rig.model.toggleByHand(BehaviourRig.path("src/app"))
        await rig.settle()
        await rig.type("doc")
        await rig.down()
        await rig.up()
        #expect(rig.model.filterSelection == .filesystem(BehaviourRig.path("Documents")))
        await rig.returnKey()
        #expect(!rig.model.isFiltering)
        #expect(rig.lastOpened == BehaviourRig.path("Documents"))
        #expect(rig.asked.last?.1.byKey == true)
        #expect(rig.model.holdsTidy)
        #expect(rig.item("src")?.folded == false)
        await rig.leave()
        #expect(!rig.model.holdsTidy)
        // One move away: not yet folded.
        #expect(rig.item("src")?.folded == false)
        await rig.click("Desktop")
        await rig.leave()
        #expect(rig.item("src")?.folded == true)
    }

    /// 10. Folders above your folder, and above the other pane's, never fold.
    @Test func b10NeverFoldedOnTheWay() async {
        let rig = BehaviourRig(folds: true)
        await rig.show("src/app/ui")
        await rig.show("src/lib")
        await rig.show("src/app/ui")
        #expect(rig.item("src")?.folded == false)
        rig.controller.otherPaneFolder = BehaviourRig.path("src/app/ui")
        await rig.show("Desktop")
        await rig.show("Documents")
        #expect(rig.item("src")?.folded == false)
        #expect(rig.item("src/app")?.folded == false)
    }

    /// 11. A folded row: a closed row's chevron and a trail to where you last were, which a click (or ⌘↓) opens; →, its
    /// chevron or a double-click unfolds it with what was open; opening its folder keeps it folded, and its trail.
    @Test func b11FoldedRow() async {
        let rig = BehaviourRig(folds: true)
        await rig.srcFolded()
        #expect(rig.item("src")?.folded == true)
        #expect(rig.item("src")?.expanded == false)
        #expect(rig.item("src")?.trail == ["app"])
        await rig.click("src")
        #expect(rig.item("src")?.folded == true)
        #expect(rig.item("src")?.trail == ["app"])
        rig.model.openTrail(of: BehaviourRig.path("src"))
        await rig.deliver()
        #expect(rig.lastOpened == BehaviourRig.path("src/app"))
        await rig.show("Desktop")
        await rig.show("Documents")
        await rig.doubleClick("src")
        #expect(rig.item("src")?.folded == false)
        #expect(rig.shows("src/app/ui"))
    }

    // MARK: Shortening

    /// 12. A long folder you pass through shows two on each side of the way, one "N more" above and one below; a
    /// single folder left out is shown, not counted.
    @Test func b12TwoOnEachSide() async {
        let rig = BehaviourRig(shortens: true)
        await rig.bigShortenedAroundF10()
        #expect(rig.bigShown == ["f08", "f09", "f10", "f11", "f12"])
        #expect(rig.moreRows.count == 2)
        await rig.show("big/f02")
        #expect(rig.bigShown.first == "f01")
        #expect(rig.moreRows.count == 1)
    }

    /// 13. A click in the list makes it again around the folder clicked, two on each side, as the tree tidies.
    @Test func b13ClickRecentres() async {
        let rig = BehaviourRig(shortens: true)
        await rig.bigShortenedAroundF10()
        await rig.click("big/f12")
        #expect(rig.bigShown == ["f08", "f09", "f10", "f11", "f12"])
        await rig.leave()
        #expect(rig.bigShown == ["f10", "f11", "f12", "f13", "f14"])
    }

    /// 14. Steps of the keyboard keep the list as it is, so ↓ reaches the "N more" below.
    @Test func b14KeyStepsKeepTheList() async {
        let rig = BehaviourRig(shortens: true)
        await rig.bigShortenedAroundF10()
        // f12's run is f10…f14 (f10 open, its "deep" listed under it).
        await rig.click("big/f12")
        await rig.leave()
        let shown = rig.bigShown
        #expect(shown == ["f10", "f11", "f12", "f13", "f14"])
        await rig.down()
        await rig.down()
        #expect(rig.isSelected("big/f14"))
        #expect(rig.bigShown == shown)
        await rig.down()
        #expect(rig.selected?.isMore == true)
    }

    /// 14, with no click before: ↓ from your folder, listed whole, into its first folder keeps it whole; it is drawn
    /// short only as the tree tidies.
    @Test func b14KeyStepsWithoutAClickKeepTheList() async {
        let rig = BehaviourRig(shortens: true)
        await rig.show("big")
        rig.model.toggleByHand(BehaviourRig.path("big"))
        await rig.settle()
        #expect(rig.bigShown.count == 20)
        await rig.down()
        #expect(rig.isSelected("big/f01"))
        await rig.down()
        #expect(rig.isSelected("big/f02"))
        #expect(rig.bigShown.count == 20)
        await rig.leave()
        #expect(rig.bigShown.count < 20)
    }

    /// 15. A folder the list doesn't show, reached another way (typed, the pane, Go), makes the list again around it; one
    /// it shows keeps the list.
    @Test func b15AFolderNotShownMakesTheListAgain() async {
        let rig = BehaviourRig(shortens: true)
        await rig.bigShortenedAroundF10()
        // f10 closed, so the list doesn't stretch for it (17).
        rig.model.toggleByHand(BehaviourRig.path("big/f10"))
        await rig.settle()
        await rig.show("big/f17")
        // f15…f19, and f20, the single folder left out after it, shown rather than counted (12).
        #expect(rig.bigShown == ["f15", "f16", "f17", "f18", "f19", "f20"])
    }

    /// 15, its second half: a folder the list shows, reached another way than a click (typed, the pane), keeps the list
    /// as it is; only a click makes it again around a folder it shows.
    @Test func b15AFolderShownKeepsTheList() async {
        let rig = BehaviourRig(shortens: true)
        await rig.bigShortenedAroundF10()
        #expect(rig.bigShown == ["f08", "f09", "f10", "f11", "f12"])
        await rig.show("big/f12")
        #expect(rig.bigShown == ["f08", "f09", "f10", "f11", "f12"])
        await rig.click("Desktop")
        await rig.type("f11")
        await rig.returnKey()
        #expect(rig.isSelected("big/f11"))
        await rig.leave()
        #expect(rig.bigShown == ["f08", "f09", "f10", "f11", "f12"])
        // A click does make it again.
        await rig.click("big/f12")
        await rig.leave()
        #expect(rig.bigShown == ["f10", "f11", "f12", "f13", "f14"])
    }

    /// 16. "N more" shows its folders by a click, →, Return or Space, until the folder is closed.
    @Test func b16MoreShowsUntilClosed() async {
        let rig = BehaviourRig(shortens: true)
        await rig.bigShortenedAroundF10()
        let above = TreeItemID.more(parent: BehaviourRig.path("big"), first: 0)
        await rig.click(above)
        #expect(rig.bigShown.first == "f01")
        await rig.show("Documents")
        #expect(rig.bigShown.first == "f01")
        rig.model.toggleByHand(BehaviourRig.path("big"))
        rig.model.toggleByHand(BehaviourRig.path("big"))
        await rig.settle()
        await rig.show("big/f10")
        #expect(rig.bigShown.first == "f08")
    }

    /// 17. The list stretches for open subfolders, the other pane's way and folders shown from "N more".
    @Test func b17TheListStretches() async {
        let rig = BehaviourRig(shortens: true)
        // f03 open: two folders before it (not one, which would be shown rather than counted).
        await rig.show("big/f03")
        rig.model.toggleByHand(BehaviourRig.path("big/f03"))
        await rig.settle()
        await rig.show("big/f10")
        #expect(rig.bigShown.first == "f03")
        #expect(rig.moreRows.first == .more(parent: BehaviourRig.path("big"), first: 0))
        rig.controller.otherPaneFolder = BehaviourRig.path("big/f18")
        await rig.settle()
        #expect(rig.bigShown.last == "f18" || rig.bigShown.last == "f20")
    }

    /// 18. Your folder lists all its subfolders, unless its list was short when you opened it; a folded row is no list,
    /// so a folded long folder double-clicked lists everything.
    @Test func b18YourFolderListsAll() async {
        let rig = BehaviourRig(folds: true, shortens: true)
        await rig.show("big")
        rig.model.toggleByHand(BehaviourRig.path("big"))
        await rig.settle()
        #expect(rig.bigShown.count == 20)
        await rig.bigShortenedAroundF10()
        await rig.click("big")
        await rig.leave()
        #expect(rig.bigShown.count == 5)
        await rig.click("big/f10")
        await rig.click("Desktop")
        await rig.click("Documents")
        await rig.leave()
        #expect(rig.item("big")?.folded == true)
        await rig.doubleClick("big")
        #expect(rig.bigShown.count == 20)
    }

    /// 19. Home, the tree's top, and a folder never been in list everything.
    @Test func b19ListsEverything() async {
        let rig = BehaviourRig(shortens: true)
        await rig.show("Desktop")
        rig.model.toggleByHand(BehaviourRig.path("big"))
        await rig.settle()
        #expect(rig.bigShown.count == 20)
        await rig.show("big/f10")
        rig.model.selectItem(.location(BehaviourRig.home))
        await rig.deliver()
        #expect(rig.model.rootPath == BehaviourRig.home)
        #expect(rig.rows.contains("fs:\(BehaviourRig.path("tmp"))"))
    }

    /// 20. A long folder you've left, while still open, shows the run around where you last were.
    @Test func b20ALongFolderLeftShowsItsRun() async {
        let rig = BehaviourRig(shortens: true)
        await rig.bigShortenedAroundF10()
        await rig.show("Documents")
        #expect(rig.bigShown == ["f08", "f09", "f10", "f11", "f12"])
    }

    // MARK: Rows staying put

    /// 21. A click or a key in the tree waits to tidy: until the pointer or the keyboard leaves the tree, nothing folds or
    /// shortens and no row moves; then it tidies, the selected row staying where it is as far as the tree can scroll for
    /// it. Its scenarios are in `SidebarTidyHoldTests`; this is the plainest.
    @Test func b21AClickWaitsToTidy() async throws {
        let rig = BehaviourRig(shortens: true)
        await rig.bigShortenedAroundF10()
        rig.tree.scrollTop = 0
        rig.controller.refresh()
        let id = TreeItemID.filesystem(BehaviourRig.path("big/f12"))
        let before = try #require(rig.tree.offsetInView(ofItem: id))
        let rows = rig.rows
        await rig.click(id)
        #expect(rig.tree.offsetInView(ofItem: id) == before)
        #expect(rig.rows == rows)
        await rig.leave()
        #expect(rig.bigShown == ["f10", "f11", "f12", "f13", "f14"])
    }

    // MARK: Panes, tabs and the bar

    // 22. Each pane has its own tree top, and each tab its own tree: `PaneTreeTopTests` and `TwoPanesTests`.

    /// 23. The bar names the tree's top, or the Trash while it is on screen; its menu lists the places in Locations
    /// and "Use … as Tree Root", dimmed where it would do nothing.
    @Test func b23TheBar() async {
        let rig = BehaviourRig()
        await rig.show("Documents")
        #expect(rig.controller.optionsBar.rootButton.title == "demo")
        var menu = rig.controller.rootMenu()
        let titles = menu.items.map(\.title)
        #expect(titles.contains("demo") && titles.contains("Macintosh HD") && titles.contains("Trash"))
        let use = menu.items.first { $0.title.hasPrefix("Use ") }
        #expect(use?.title == "Use \u{201C}Documents\u{201D} as Tree Root")
        #expect(use?.isEnabled == true)
        await rig.show("")
        menu = rig.controller.rootMenu()
        #expect(menu.items.first { $0.title.hasPrefix("Use ") }?.isEnabled == false)
        #expect(rig.controller.optionsBar.rootButton.toolTip == "The folder tree starts at \u{201C}demo\u{201D}")
        await rig.show(".Trash")
        #expect(rig.controller.optionsBar.rootButton.title == "Trash")
        #expect(rig.controller.optionsBar.rootButton.toolTip == "In the Trash: the folder tree stays where it starts")
        menu = rig.controller.rootMenu()
        #expect(menu.items.first { $0.title.hasPrefix("Use ") }?.isEnabled == false)
    }

    /// 23. A tree top that is none of the places in Locations heads the bar's menu, and chosen, opens, as they do.
    @Test func b23ATreeTopOfItsOwnOpensFromTheMenu() async {
        let rig = BehaviourRig()
        await rig.show("Documents")
        rig.model.rootTree(at: BehaviourRig.path("Documents"))
        await rig.deliver()
        #expect(rig.model.rootPath == BehaviourRig.path("Documents"))
        await rig.show("Documents/Taxes")
        let menu = rig.controller.rootMenu()
        #expect(menu.items.first?.title == "Documents")
        let asked = rig.asked.count
        menu.performActionForItem(at: 0)
        #expect(rig.asked.count == asked + 1)
        #expect(rig.asked.last?.0 == BehaviourRig.path("Documents"))
    }
}
