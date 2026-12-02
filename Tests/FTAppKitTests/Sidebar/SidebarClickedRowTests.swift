// The folder clicked in the tree stays under the pointer while the tree changes around it
import AppKit
import FTFileSystem
import FTFoundation
import Foundation
import Testing

@testable import FTAppKit

/// A sidebar laid out on its own, in no window, over a disk by hand, with the tree at its top.
@MainActor
private final class ClickRig {
    let controller = SidebarViewController()
    var asked: [(String, SidebarOpen)] = []
    /// The disk: what each folder lists when read.
    var listed: [String: [String]] = [:]
    static let top = "/Volumes/Probe"

    init(
        _ folders: [String: [String]], shortens: Bool = false, folds: Bool = false, height: Double = 900,
        placement: FavoritesPlacement = .separate
    ) {
        controller.view.frame = NSRect(x: 0, y: 0, width: 260, height: height)
        var options = FolderTreeOptions.defaults
        options.shortensLongFolders = shortens
        options.foldsLeftFolders = folds
        controller.model.options = options
        // Favorites and Locations in a list of their own unless asked, so the tree holds only the folders.
        controller.model.placement = placement
        // No favorites: the tree's own height is the sidebar's, near enough.
        controller.model.favorites = []
        listed = folders
        controller.model.readChildren = { [unowned self] path, _ in
            (listed[path] ?? []).map {
                TreePaths.Child(path: path + "/" + $0, name: $0, isHidden: false, isSymlink: false)
            }
        }
        controller.model.hasHiddenFlag = { _ in false }
        controller.model.openFolder = { [unowned self] path, open in asked.append((path, open)) }
    }

    var tree: SidebarListView { controller.tree }
    var model: SidebarModel { controller.model }

    func show(_ path: String) async {
        await model.folderOpened(path, .other)
        controller.view.layoutSubtreeIfNeeded()
        controller.refresh()
    }

    func open(_ path: String) async {
        await model.loadChildren(path, expandOnSuccess: true)
        controller.refresh()
    }

    /// Where the row of `path` is in the tree's view now.
    func offset(_ path: String) -> Double? { tree.offsetInView(ofItem: .filesystem(path)) }

    /// Where the row of `path` is in the sidebar, as the person sees it: the tree's own view moves when the label
    /// above it narrows, so a row is kept in place there, not only in the tree.
    func onScreen(_ path: String) -> Double? {
        offset(path).map { Double(controller.view.convert(NSPoint(x: 0, y: $0), from: tree).y) }
    }

    /// A click on the row of `path`, as the pointer makes it: the row is noted where it is, then its folder opens.
    func click(_ path: String) async throws {
        #expect(controller.holdInPlace(.filesystem(path)))
        model.selectItem(.filesystem(path), byClick: true)
        controller.refresh()
        if let (opened, open) = asked.last { await model.folderOpened(opened, open) }
        controller.refresh()
    }

    func shows(_ path: String) -> Bool { tree.index(ofItem: .filesystem(path)) != nil }

    /// Whether the row of `path` is where it was, `before`, on screen: to under half a point, as scrolling lands on
    /// whole pixels.
    func stayed(_ path: String, at before: Double?) -> Bool {
        guard let before, let now = onScreen(path) else { return false }
        return abs(now - before) < 0.5
    }

    /// The first of `paths` whose row is fully in view, as a person would click.
    func inView(_ paths: [String]) -> String? {
        paths.first { path in
            offset(path).map { $0 >= 0 && $0 + layoutRow <= tree.visibleHeight } == true
        }
    }

    var layoutRow: Double { controller.layout.rowHeight }

    /// The pointer leaves the tree.
    func leave() { controller.sidebarList(tree, pointerInside: false) }

    /// A scroll by hand of `by` points (down when positive), as a wheel makes it.
    func wheel(_ by: Double) {
        tree.scrollTop += by
        controller.sidebarListScrolledByHand(tree)
    }

    /// A key pressed in the tree.
    func key(_ code: UInt16, _ characters: String = "") async {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!
        _ = controller.sidebarList(tree, keyDown: event)
        if let (opened, open) = asked.last { await model.folderOpened(opened, open) }
        controller.refresh()
    }

    /// Scrolls the tree to `rows` rows down from its top.
    func scroll(rows: Double) {
        tree.scrollTop = rows * layoutRow
        controller.refresh()
    }
}

struct SidebarClickedRowTests {
    private static func long(_ count: Int) -> [String] { (1...count).map { String(format: "n%02d", $0) } }

    /// A click remakes a long folder's run around the folder clicked in full, two on each side, even with the tree at
    /// its top and so unable to scroll for the folders it hides above: the row stays where it was, over empty room,
    /// which closes once the pointer leaves the tree.
    @Test @MainActor func aClickRemakesTheRunInFullAndLeavesRoomAbove() async throws {
        let b = ClickRig.top + "/a/b"
        let rig = ClickRig([ClickRig.top: ["a"], ClickRig.top + "/a": ["b"], b: Self.long(60)], shortens: true)
        await rig.show(b + "/n30")
        await rig.open(b)
        rig.scroll(rows: 0)
        #expect(rig.shows(b + "/n28") && !rig.shows(b + "/n27"))
        let before = try #require(rig.onScreen(b + "/n32"))
        try await rig.click(b + "/n32")
        #expect(rig.stayed(b + "/n32", at: before))
        // Made again around n32: n30…n34, n28 and n29 now behind "N more".
        #expect(!rig.shows(b + "/n28") && !rig.shows(b + "/n29"))
        #expect(rig.shows(b + "/n30") && rig.shows(b + "/n34") && !rig.shows(b + "/n35"))
        #expect(rig.controller.hasRoomAbove)
        // A row's height for each of the two folders gone above.
        #expect(abs(rig.controller.slack.top - 2 * rig.layoutRow) < 0.5)
        // The pointer leaves: the room closes, the rows go up into it, and the tree stays as tidied.
        rig.leave()
        #expect(!rig.controller.hasSlack)
        #expect(abs((rig.onScreen(b + "/n32") ?? 0) - (before - 2 * rig.layoutRow)) < 0.5)
        #expect(!rig.shows(b + "/n28"))
    }

    /// Rows that vanish above the clicked row, with no hidden folders to fill their place, leave as much room as the
    /// row needs to stay where it is, however much; the room closes once the pointer leaves the tree.
    @Test @MainActor func theRowStaysHoweverMuchRoomItNeeds() async throws {
        let a = ClickRig.top + "/a"
        let b = ClickRig.top + "/b"
        let rig = ClickRig([ClickRig.top: ["a", "b"], a: Self.long(12), b: ["c1", "c2", "c3"]])
        await rig.show(b)
        await rig.open(a)
        await rig.open(b)
        rig.tree.scrollTop = 0
        rig.controller.refresh()
        let before = try #require(rig.onScreen(b + "/c3"))
        #expect(rig.controller.holdInPlace(.filesystem(b + "/c3")))
        // Twelve rows above it go at once.
        rig.model.toggle(a)
        rig.controller.refresh()
        #expect(rig.stayed(b + "/c3", at: before))
        #expect(rig.controller.hasSlack)
        rig.controller.sidebarList(rig.tree, pointerInside: false)
        #expect(!rig.controller.hasSlack)
    }

    /// A branch above the clicked row that folds on the click folds even with the tree at its top: the row stays,
    /// over room as tall as the rows that went, until the pointer leaves.
    @Test @MainActor func aFoldAboveTheClickHappensWithTheTreeAtItsTop() async throws {
        let a = ClickRig.top + "/a"
        let b = ClickRig.top + "/b"
        let rig = ClickRig([ClickRig.top: ["a", "b"], a: ["a1", "a2", "a3"], b: ["c1", "c2", "c3"]], folds: true)
        await rig.show(a + "/a1")
        await rig.open(b)
        try await rig.click(b + "/c1")
        rig.scroll(rows: 0)
        let before = try #require(rig.onScreen(b + "/c3"))
        // The second move away from a: it folds.
        try await rig.click(b + "/c3")
        #expect(rig.model.treePresentation.items[.filesystem(a)]?.folded == true)
        #expect(!rig.shows(a + "/a2"))
        #expect(rig.stayed(b + "/c3", at: before))
        #expect(abs(rig.controller.slack.top - 3 * rig.layoutRow) < 0.5)
        rig.leave()
        #expect(!rig.controller.hasSlack)
        #expect(rig.model.treePresentation.items[.filesystem(a)]?.folded == true)
    }

    /// With the tree scrolled down far enough to make up for it, the branch above folds on the click, and the tree
    /// scrolls by as much: the row still doesn't move.
    @Test @MainActor func aFoldAboveTheClickHappensWhenTheTreeCanScrollForIt() async throws {
        let a = ClickRig.top + "/a"
        let b = ClickRig.top + "/b"
        let rig = ClickRig(
            [ClickRig.top: ["a", "b"], a: ["a1", "a2", "a3"], b: Self.long(40)], folds: true, height: 500)
        await rig.show(a + "/a1")
        await rig.open(b)
        try await rig.click(b + "/n01")
        rig.scroll(rows: 4)
        let target = try #require(rig.inView((2...9).map { b + String(format: "/n%02d", $0) }))
        let before = try #require(rig.onScreen(target))
        try await rig.click(target)
        #expect(rig.model.treePresentation.items[.filesystem(a)]?.folded == true)
        #expect(rig.stayed(target, at: before))
        #expect(!rig.controller.hasSlack)
    }

    /// A long folder above the click is shortened in full however little the tree can scroll: scrolled two rows down,
    /// it scrolls those two, and the rest of what went is room above the rows.
    @Test @MainActor func shorteningAboveTheClickIsInFull() async throws {
        let b = ClickRig.top + "/a/b"
        let rig = ClickRig([ClickRig.top: ["a"], ClickRig.top + "/a": ["b"], b: Self.long(60)], shortens: true)
        await rig.show(b)
        await rig.open(b)
        // Listed whole, as the folder on screen; scrolled two rows down.
        rig.scroll(rows: 2)
        let target = b + "/n10"
        let before = try #require(rig.onScreen(target))
        try await rig.click(target)
        #expect(rig.stayed(target, at: before))
        // n08…n12 is the run; the seven folders before it are one "7 more" row.
        #expect(!rig.shows(b + "/n01") && !rig.shows(b + "/n07"))
        #expect(rig.shows(b + "/n08") && rig.shows(b + "/n12") && !rig.shows(b + "/n13"))
        #expect(rig.tree.scrollTop == 0)
        // Seven rows went for one: six rows' worth, two of them scrolled away, four left as room.
        #expect(abs(rig.controller.slack.top - 4 * rig.layoutRow) < 0.5)
    }

    /// A branch below the click folds in full on it: that never moves the row.
    @Test @MainActor func aFoldBelowTheClickHappensInFull() async throws {
        let a = ClickRig.top + "/a"
        let z = ClickRig.top + "/z"
        let rig = ClickRig([ClickRig.top: ["a", "z"], a: ["a1", "a2", "a3"], z: ["z1", "z2", "z3"]], folds: true)
        await rig.show(z + "/z1")
        await rig.open(a)
        try await rig.click(a + "/a1")
        rig.scroll(rows: 0)
        let before = try #require(rig.onScreen(a + "/a3"))
        try await rig.click(a + "/a3")
        #expect(rig.model.treePresentation.items[.filesystem(z)]?.folded == true)
        #expect(!rig.shows(z + "/z2"))
        #expect(rig.stayed(a + "/a3", at: before))
        #expect(!rig.controller.hasSlack)
    }

    /// Clicks one after another, with the pointer kept in the tree: each keeps its row where it is, the room above
    /// worked out again for it, never more than it needs.
    @Test @MainActor func clicksOneAfterAnotherEachKeepTheirRow() async throws {
        let b = ClickRig.top + "/a/b"
        let rig = ClickRig([ClickRig.top: ["a"], ClickRig.top + "/a": ["b"], b: Self.long(60)], shortens: true)
        await rig.show(b + "/n30")
        await rig.open(b)
        rig.scroll(rows: 0)
        // Down the run, each time the folder just past the last one shown being out of reach: the last one shown.
        var path = b + "/n32"
        for _ in 0..<6 {
            let before = try #require(rig.onScreen(path))
            try await rig.click(path)
            #expect(rig.stayed(path, at: before), "\(path)")
            let index = try #require(Int(path.suffix(2)))
            #expect(rig.shows(b + String(format: "/n%02d", index + 2)), "\(path)")
            #expect(!rig.shows(b + String(format: "/n%02d", index - 3)), "\(path)")
            path = b + String(format: "/n%02d", index + 2)
        }
        // Each click's room is what it needed: two rows a click, as each hid two more folders above.
        #expect(abs(rig.controller.slack.top - 12 * rig.layoutRow) < 0.5)
        rig.leave()
        #expect(!rig.controller.hasSlack)
    }

    /// With room above the rows, a scroll down takes it away first, the rows moving by just the scroll: no jump.
    @Test @MainActor func aScrollDownTakesTheRoomAboveAwayWithoutAJump() async throws {
        let b = ClickRig.top + "/a/b"
        let rig = ClickRig(
            [ClickRig.top: ["a"], ClickRig.top + "/a": ["b"], b: Self.long(60)], shortens: true, height: 500)
        await rig.show(b)
        await rig.open(b)
        rig.scroll(rows: 0)
        // The lowest folder in view, so the run made around it hides some above.
        let target = try #require(rig.inView((5...20).reversed().map { b + String(format: "/n%02d", $0) }))
        try await rig.click(target)
        let room = rig.controller.slack.top
        #expect(room > 0)
        for step in 1...3 {
            let before = try #require(rig.onScreen(target))
            rig.wheel(5)
            #expect(abs((rig.onScreen(target) ?? 0) - (before - 5)) < 0.5, "step \(step)")
            #expect(abs(rig.controller.slack.top - (room - 5 * Double(step))) < 0.5, "step \(step)")
        }
        // Up again: the tree is at its top, over what room is left; nothing moves.
        let before = try #require(rig.onScreen(target))
        rig.wheel(-5)
        #expect(rig.stayed(target, at: before))
    }

    /// The keys tidy nothing: a step of the arrow keys after a click keeps the room the click left, and nothing moves.
    @Test @MainActor func anArrowStepKeepsTheRoomAndTheRows() async throws {
        let b = ClickRig.top + "/a/b"
        let rig = ClickRig([ClickRig.top: ["a"], ClickRig.top + "/a": ["b"], b: Self.long(60)], shortens: true)
        await rig.show(b + "/n30")
        await rig.open(b)
        rig.scroll(rows: 0)
        try await rig.click(b + "/n32")
        let room = rig.controller.slack.top
        #expect(room > 0)
        let before = try #require(rig.onScreen(b + "/n32"))
        await rig.key(125)
        #expect(rig.model.currentItemID == .filesystem(b + "/n33"))
        #expect(rig.controller.slack.top == room)
        #expect(rig.stayed(b + "/n32", at: before))
        await rig.key(126)
        #expect(rig.stayed(b + "/n32", at: before))
    }

    /// The clicked folder vanishes from the disk while held: the row is let go, and the room stays until the pointer
    /// leaves.
    @Test @MainActor func aClickedRowThatVanishesIsLetGo() async throws {
        let b = ClickRig.top + "/a/b"
        let rig = ClickRig([ClickRig.top: ["a"], ClickRig.top + "/a": ["b"], b: Self.long(60)], shortens: true)
        await rig.show(b + "/n30")
        await rig.open(b)
        rig.scroll(rows: 0)
        try await rig.click(b + "/n32")
        #expect(rig.controller.clickedRow != nil)
        rig.listed[b] = Self.long(60).filter { $0 != "n32" }
        await rig.model.loadChildren(b, expandOnSuccess: true, forceReload: true)
        rig.controller.refresh()
        #expect(!rig.shows(b + "/n32"))
        rig.leave()
        #expect(!rig.controller.hasSlack)
    }

    /// "N more" clicked shows its folders where it was: nothing above it moves, and no room is left.
    @Test @MainActor func showingMoreLeavesTheRowsAboveInPlace() async throws {
        let b = ClickRig.top + "/a/b"
        let rig = ClickRig([ClickRig.top: ["a"], ClickRig.top + "/a": ["b"], b: Self.long(60)], shortens: true)
        await rig.show(b + "/n30")
        await rig.open(b)
        rig.scroll(rows: 0)
        let more = try #require(
            rig.model.treePresentation.visibleItemIDs.last { if case .more(b, _) = $0 { true } else { false } })
        let before = try #require(rig.onScreen(b + "/n32"))
        #expect(rig.controller.holdInPlace(more))
        rig.model.showMore(more)
        rig.controller.refresh()
        #expect(rig.shows(b + "/n33") && rig.shows(b + "/n60"))
        #expect(rig.stayed(b + "/n32", at: before))
        #expect(!rig.controller.hasSlack)
    }

    /// In the separate layout the "Folders" label keeps its height while room is left for a click, so the tree under
    /// it doesn't move; once the room above closes, it follows the tree again.
    @Test @MainActor func theFoldersLabelHoldsWhileRoomIsLeft() async throws {
        let b = ClickRig.top + "/a/b"
        let rig = ClickRig(
            [ClickRig.top: ["a"], ClickRig.top + "/a": ["b"], b: Self.long(60)], shortens: true, height: 500)
        await rig.show(b)
        await rig.open(b)
        rig.scroll(rows: 0)
        rig.controller.view.layoutSubtreeIfNeeded()
        let treeTop = rig.tree.frame.minY
        let target = try #require(rig.inView((5...20).reversed().map { b + String(format: "/n%02d", $0) }))
        let before = try #require(rig.onScreen(target))
        try await rig.click(target)
        rig.controller.view.layoutSubtreeIfNeeded()
        #expect(rig.controller.hasRoomAbove)
        #expect(rig.tree.frame.minY == treeTop)
        #expect(rig.stayed(target, at: before))
        rig.leave()
        rig.controller.view.layoutSubtreeIfNeeded()
        #expect(rig.controller.heldFoldersHeader == nil)
    }

    /// A new height of the sidebar (the window resized) lets go of the clicked row and of the room left for it.
    @Test @MainActor func aResizeLetsGoOfTheRoom() async throws {
        let b = ClickRig.top + "/a/b"
        let rig = ClickRig([ClickRig.top: ["a"], ClickRig.top + "/a": ["b"], b: Self.long(60)], shortens: true)
        await rig.show(b + "/n30")
        await rig.open(b)
        rig.scroll(rows: 0)
        try await rig.click(b + "/n32")
        #expect(rig.controller.hasSlack)
        rig.controller.view.frame.size.height -= 100
        rig.controller.view.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(50))
        #expect(!rig.controller.hasSlack)
        #expect(rig.controller.clickedRow == nil)
    }

    /// Clicking upward through a long folder's run, with the tree scrolled to its end: each click shows more above
    /// the row and hides what is below it past two folders, in full, so the list doesn't grow below. The row never
    /// moves; the space the list leaves after its last row stays, and nothing moves when the pointer leaves.
    @Test @MainActor func clickingUpwardKeepsTheListShortBelowTheClick() async throws {
        let b = ClickRig.top + "/a/b"
        let names = Self.long(60).map { b + "/" + $0 }
        // Folders above the long one, so the tree scrolls and the run sits low in view, room above it to click up.
        let above = (1...20).map { String(format: "x%02d", $0) }
        let rig = ClickRig(
            [ClickRig.top: above + ["a"], ClickRig.top + "/a": ["b"], b: Self.long(60)], shortens: true, height: 640)
        await rig.show(b + "/n30")
        await rig.open(b)
        rig.tree.scrollTop = .greatestFiniteMagnitude
        rig.controller.refresh()
        var clicked: [String] = []
        for _ in 0..<4 {
            // Upward each time: two folders above the last one clicked, in view (the first time, the third from the
            // top of the list in view).
            let shown = names.filter { rig.inView([$0]) != nil }
            let path = try #require(
                clicked.last.flatMap { last in names.firstIndex(of: last).map { names[$0 - 2] } }
                    ?? shown.dropFirst(2).first)
            #expect(rig.inView([path]) != nil, "\(path)")
            let index = try #require(names.firstIndex(of: path))
            let before = try #require(rig.onScreen(path))
            try await rig.click(path)
            #expect(rig.stayed(path, at: before), "\(path)")
            #expect(!rig.controller.hasRoomAbove, "\(path)")
            // Two folders below it, then "N more".
            #expect(rig.shows(names[index + 2]) && !rig.shows(names[index + 3]), "\(path)")
            clicked.append(path)
        }
        // Upward each time.
        #expect(Set(clicked).count == clicked.count)
        // The pointer leaves: the space after the last row stays, and nothing moves.
        let last = try #require(clicked.last)
        let before = rig.onScreen(last)
        let room = rig.controller.roomAfterTheLastRow
        rig.controller.sidebarList(rig.tree, pointerInside: false)
        #expect(rig.stayed(last, at: before))
        #expect(rig.controller.roomAfterTheLastRow == room)
    }

    /// Clicking upward in a long folder's run, in a list shorter than the tree (a tall window, the tree at its top):
    /// the run is made again around the row, one more folder above it, one fewer below. The tree has nothing to scroll,
    /// so room is made after the last row for it to scroll by that folder: the row stays, the top of the tree goes up.
    @Test(arguments: [FavoritesPlacement.separate, .integrated])
    @MainActor func clickingUpwardInAShortListScrollsTheTopAway(placement: FavoritesPlacement) async throws {
        let b = ClickRig.top + "/a/b"
        let rig = ClickRig(
            [ClickRig.top: ["a"], ClickRig.top + "/a": ["b"], b: Self.long(60)], shortens: true, height: 1200,
            placement: placement)
        await rig.show(b + "/n30")
        await rig.open(b)
        try await rig.click(b + "/n30")
        rig.scroll(rows: 0)
        #expect(rig.shows(b + "/n28") && !rig.shows(b + "/n27"))
        // The whole list fits with room to spare.
        #expect(rig.tree.scrollTop == 0)
        for path in [b + "/n29", b + "/n28", b + "/n27"] {
            let before = try #require(rig.onScreen(path))
            try await rig.click(path)
            #expect(rig.stayed(path, at: before), "\(path)")
            #expect(!rig.controller.hasRoomAbove, "\(path)")
            let index = try #require(Int(path.suffix(2)))
            #expect(rig.shows(b + String(format: "/n%02d", index - 2)), "\(path)")
            #expect(!rig.shows(b + String(format: "/n%02d", index + 3)), "\(path)")
        }
        #expect(rig.tree.scrollTop > 0)
    }

    /// After clicks that left room after the last row, a small scroll moves the rows by just that much, either way: the
    /// room shrinks by what scrolled out of view, never closing at once; scrolled back to the top, none is left.
    @Test(arguments: [FavoritesPlacement.separate, .integrated])
    @MainActor func aScrollAfterTheClicksMovesTheRowsByJustTheScroll(placement: FavoritesPlacement) async throws {
        let b = ClickRig.top + "/a/b"
        let rig = ClickRig(
            [ClickRig.top: ["a"], ClickRig.top + "/a": ["b"], b: Self.long(60)], shortens: true, height: 1200,
            placement: placement)
        await rig.show(b + "/n30")
        await rig.open(b)
        try await rig.click(b + "/n30")
        rig.scroll(rows: 0)
        for path in [b + "/n29", b + "/n28", b + "/n27"] { try await rig.click(path) }
        let room = rig.controller.roomAfterTheLastRow
        #expect(room > 0)
        let path = b + "/n27"
        let rows = rig.tree.rowCount
        // Up a little, as a wheel does, a few times.
        for step in 1...3 {
            let before = try #require(rig.onScreen(path))
            rig.tree.scrollTop -= 7
            rig.controller.sidebarListScrolledByHand(rig.tree)
            #expect(abs((rig.onScreen(path) ?? 0) - (before + 7)) < 0.5, "step \(step)")
            #expect(abs(rig.controller.roomAfterTheLastRow - (room - 7 * Double(step))) < 0.5, "step \(step)")
            #expect(rig.tree.rowCount == rows)
        }
        // Down again: nothing jumps, the rows go no further than where they end.
        let before = try #require(rig.onScreen(path))
        rig.tree.scrollTop += 5
        rig.controller.sidebarListScrolledByHand(rig.tree)
        let moved = before - (rig.onScreen(path) ?? 0)
        #expect(moved >= -0.5 && moved <= 5.5)
        // Back to the top: no room is left after the last row.
        rig.tree.scrollTop = 0
        rig.controller.sidebarListScrolledByHand(rig.tree)
        #expect(!rig.controller.hasSlack)
        #expect(rig.tree.scrollTop == 0)
    }

    /// "N more" above the run clicked while room is left above the rows: its folders come in where it was, and the
    /// rows above it and the room stay as they are.
    @Test @MainActor func showingMoreAboveTheRunKeepsTheRoomAndTheRowsAbove() async throws {
        let b = ClickRig.top + "/a/b"
        let rig = ClickRig([ClickRig.top: ["a"], ClickRig.top + "/a": ["b"], b: Self.long(60)], shortens: true)
        await rig.show(b + "/n30")
        await rig.open(b)
        rig.scroll(rows: 0)
        try await rig.click(b + "/n32")
        let room = rig.controller.slack.top
        #expect(room > 0)
        let more = TreeItemID.more(parent: b, first: 0)
        let before = try #require(rig.onScreen(b))
        let moreAt = try #require(rig.tree.offsetInView(ofItem: more))
        #expect(rig.controller.holdInPlace(more))
        // As drawn once the folders are shown.
        rig.model.showMore(more)
        #expect(rig.shows(b + "/n01"))
        #expect(rig.stayed(b, at: before))
        #expect(abs((rig.offset(b + "/n01") ?? 0) - moreAt) < 0.5)
        #expect(rig.controller.slack.top == room)
    }

    /// A row cut off by the tree's foot, clicked, stays where it is, cut off: the tree isn't scrolled to show it whole.
    @Test @MainActor func aRowCutOffAtTheFootStaysWhereItIs() async throws {
        let b = ClickRig.top + "/b"
        let rig = ClickRig([ClickRig.top: ["b"], b: (1...40).map { String(format: "c%02d", $0) }], height: 500)
        await rig.show(b)
        await rig.open(b)
        // Scrolled a little, so a row is cut by the foot of the tree.
        rig.wheel(rig.layoutRow / 2)
        // The first row reaching past the foot of the tree.
        let names = (1...40).map { b + String(format: "/c%02d", $0) }
        let cut = try #require(
            names.first { path in
                rig.offset(path).map { $0 < rig.tree.visibleHeight && $0 + rig.layoutRow > rig.tree.visibleHeight + 1 }
                    == true
            })
        let before = try #require(rig.onScreen(cut))
        // As drawn after each change the click makes: selected, then opened.
        #expect(rig.controller.holdInPlace(.filesystem(cut)))
        rig.model.selectItem(.filesystem(cut), byClick: true)
        #expect(rig.stayed(cut, at: before))
        if let (opened, open) = rig.asked.last { await rig.model.folderOpened(opened, open) }
        #expect(rig.stayed(cut, at: before))
    }

    /// Another pane made the active one, with the room left for a click: the tree follows that pane, and the room and the
    /// row held go at once.
    @Test @MainActor func anotherPaneLetsGoOfTheRoom() async throws {
        let b = ClickRig.top + "/a/b"
        let rig = ClickRig([ClickRig.top: ["a"], ClickRig.top + "/a": ["b"], b: Self.long(60)], shortens: true)
        await rig.show(b + "/n30")
        await rig.open(b)
        rig.scroll(rows: 0)
        try await rig.click(b + "/n32")
        #expect(rig.controller.hasRoomAbove)
        rig.controller.activePaneChanged(to: ClickRig.top + "/a")
        #expect(!rig.controller.hasSlack)
        #expect(rig.controller.clickedRow == nil)
    }

    /// The "Folders" label held through a click whose pointer has since left with no room to close stays as it is when
    /// the pointer comes back and presses another row: the press doesn't move the tree before it holds its row.
    @Test @MainActor func theFoldersLabelStaysWhenThePointerComesBack() async throws {
        let b = ClickRig.top + "/a/b"
        let c = ClickRig.top + "/c"
        // A folder never been in under it, listed whole, so the tree reaches well past its foot.
        let rig = ClickRig(
            [
                ClickRig.top: ["a", "c"], ClickRig.top + "/a": ["b"], b: Self.long(60),
                c: (1...40).map { String(format: "m%02d", $0) },
            ], shortens: true, height: 500)
        await rig.show(b)
        await rig.open(b)
        await rig.open(c)
        rig.controller.sidebarList(rig.tree, pointerInside: true)
        // Scrolled far enough that the click's shortening above is all made up for by scrolling: no room is left.
        rig.scroll(rows: 12)
        let target = try #require(rig.inView((10...30).map { b + String(format: "/n%02d", $0) }))
        try await rig.click(target)
        rig.controller.view.layoutSubtreeIfNeeded()
        #expect(!rig.controller.hasSlack)
        rig.leave()
        rig.controller.view.layoutSubtreeIfNeeded()
        let treeTop = rig.tree.frame.minY
        // Back on the tree, a press on another row.
        rig.controller.sidebarList(rig.tree, pointerInside: true)
        let other = try #require(
            rig.inView([b + "/n01", b + "/n02"] + (3...60).map { b + String(format: "/n%02d", $0) }))
        let index = try #require(rig.tree.index(ofItem: .filesystem(other)))
        guard case .item(let state)? = rig.tree.row(at: index) else {
            Issue.record("no state for \(other)")
            return
        }
        let event = NSEvent.mouseEvent(
            with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
            eventNumber: 0, clickCount: 1, pressure: 1)!
        rig.controller.sidebarList(rig.tree, pointerDown: state, event: event)
        rig.controller.view.layoutSubtreeIfNeeded()
        #expect(rig.tree.frame.minY == treeTop)
    }
}
