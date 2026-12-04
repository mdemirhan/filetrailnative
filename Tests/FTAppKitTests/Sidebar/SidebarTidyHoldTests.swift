// A click in the folder tree waits to tidy it until the pointer or the keyboard leaves the tree
import AppKit
import FTFileSystem
import FTFoundation
import Foundation
import Testing

@testable import FTAppKit

/// A sidebar laid out on its own, over a disk by hand, with the tree at its top. What waits for the pointer to be
/// free runs at once.
@MainActor
private final class HoldRig {
    let controller = SidebarViewController.withoutDisks()
    var asked: [(String, SidebarOpen)] = []
    private var delivered = 0
    /// The disk: what each folder lists when read.
    var listed: [String: [String]] = [:]
    /// Folders that can't be read.
    var unreadable: Set<String> = []
    /// The window the sidebar is in when asked, never shown but drawn: the tree's rows are layers only in one.
    private(set) var window: NSWindow?
    nonisolated static let top = "/Volumes/Probe"

    init(
        _ folders: [String: [String]], shortens: Bool = false, folds: Bool = false, height: Double = 900,
        placement: FavoritesPlacement = .separate, inWindow: Bool = false
    ) {
        controller.view.frame = NSRect(x: 0, y: 0, width: 260, height: height)
        if inWindow {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 260, height: height), styleMask: [], backing: .buffered,
                defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = controller.view
            self.window = window
        }
        var options = FolderTreeOptions.defaults
        options.shortensLongFolders = shortens
        options.foldsLeftFolders = folds
        controller.model.options = options
        controller.model.placement = placement
        controller.model.favorites = []
        listed = folders
        controller.model.readChildren = { [unowned self] path, _ in
            if unreadable.contains(path) { throw CocoaError(.fileReadNoPermission) }
            return (listed[path] ?? []).map {
                TreePaths.Child(path: path + "/" + $0, name: $0, isHidden: $0.hasPrefix("."), isSymlink: false)
            }
        }
        controller.model.hasHiddenFlag = { _ in false }
        controller.model.folderExists = { [unowned self] path in
            listed[path] != nil || listed.contains { parent, names in names.contains { parent + "/" + $0 == path } }
        }
        controller.model.openFolder = { [unowned self] path, open in asked.append((path, open)) }
        controller.whenPointerIsFree = { work in work() }
    }

    var tree: SidebarListView { controller.tree }
    var model: SidebarModel { controller.model }

    /// The pane shows `path`, opened from elsewhere (the path bar, the pane, Go).
    func show(_ path: String) async {
        await model.folderOpened(path, .other)
        await settle()
    }

    /// Opens the branch of `path`, as its chevron does.
    func open(_ path: String) async {
        await model.loadChildren(path, expandOnSuccess: true)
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

    /// The folders asked for are read, and the tree drawn again.
    func settle() async {
        for _ in 0..<80 { await Task.yield() }
        controller.view.layoutSubtreeIfNeeded()
        controller.refresh()
    }

    private func state(_ id: TreeItemID) -> SidebarRowState? {
        guard let index = tree.index(ofItem: id), case .item(let state)? = tree.row(at: index) else { return nil }
        return state
    }

    /// A click on the row `id`, as the pointer makes one: pressed, then let go.
    func click(_ id: TreeItemID, count: Int = 1) async {
        guard let state = state(id) else {
            Issue.record("no row of \(id.rawValue)")
            return
        }
        let event = NSEvent.mouseEvent(
            with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
            eventNumber: 0, clickCount: count, pressure: 1)!
        controller.sidebarList(tree, pointerDown: state, event: event)
        controller.sidebarList(tree, click: state, event: event, clickCount: count)
        if count == 2 { controller.sidebarList(tree, doubleClick: state) }
        await deliver()
    }

    func click(_ path: String) async { await click(.filesystem(path)) }

    /// A click on a folded row's trail.
    func clickTrail(_ path: String) async {
        guard let state = state(.filesystem(path)) else {
            Issue.record("no row of \(path)")
            return
        }
        let event = NSEvent.mouseEvent(
            with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
            eventNumber: 0, clickCount: 1, pressure: 1)!
        controller.sidebarList(tree, pointerDown: state, event: event)
        controller.sidebarList(tree, openTrail: state)
        await deliver()
    }

    /// A key pressed in the tree.
    func key(_ code: UInt16, _ characters: String = "") async {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!
        _ = controller.sidebarList(tree, keyDown: event)
        await deliver()
    }

    /// The pointer leaves the tree.
    func leave() { controller.sidebarList(tree, pointerInside: false) }

    var rows: [TreeItemID] { model.treePresentation.visibleItemIDs }
    func shows(_ path: String) -> Bool { rows.contains(.filesystem(path)) }

    /// Where the row of `path` is in the sidebar, as the person sees it.
    func onScreen(_ path: String) -> Double? {
        tree.offsetInView(ofItem: .filesystem(path)).map {
            Double(controller.view.convert(NSPoint(x: 0, y: $0), from: tree).y)
        }
    }

    /// Where every row in view is on screen, by its id.
    var rowsOnScreen: [TreeItemID: Double] {
        var found: [TreeItemID: Double] = [:]
        for id in rows {
            if let offset = tree.offsetInView(ofItem: id), offset >= 0, offset < tree.visibleHeight {
                found[id] = Double(controller.view.convert(NSPoint(x: 0, y: offset), from: tree).y)
            }
        }
        return found
    }

    var layoutRow: Double { controller.layout.rowHeight }

    /// Scrolls the tree to `rows` rows down from its top.
    func scroll(rows: Double) {
        tree.scrollTop = rows * layoutRow
        controller.refresh()
    }
}

struct SidebarTidyHoldTests {
    private static func long(_ count: Int) -> [String] { (1...count).map { String(format: "n%02d", $0) } }
    private static let b = HoldRig.top + "/a/b"
    private static func longFolder(_ count: Int = 60) -> [String: [String]] {
        [HoldRig.top: ["a"], HoldRig.top + "/a": ["b"], b: long(count)]
    }

    /// A click in a long folder's run opens the folder at once and selects it, but the run stays as it is: nothing
    /// above or below goes behind "N more" while the pointer is on the tree. Leaving, the run is made around it.
    @Test @MainActor func aClickWaitsToRemakeTheRunUntilThePointerLeaves() async throws {
        let rig = HoldRig(Self.longFolder(), shortens: true)
        await rig.show(Self.b + "/n30")
        await rig.open(Self.b)
        await rig.show(HoldRig.top + "/a")
        #expect(rig.shows(Self.b + "/n28") && rig.shows(Self.b + "/n32") && !rig.shows(Self.b + "/n33"))
        await rig.click(Self.b + "/n32")
        #expect(rig.asked.last?.0 == Self.b + "/n32")
        #expect(rig.model.selected == .filesystem(Self.b + "/n32"))
        #expect(rig.model.holdsTidy)
        #expect(rig.shows(Self.b + "/n28") && !rig.shows(Self.b + "/n33"))
        rig.leave()
        #expect(!rig.model.holdsTidy)
        #expect(!rig.shows(Self.b + "/n29") && rig.shows(Self.b + "/n30") && rig.shows(Self.b + "/n34"))
    }

    /// Clicks one after another only add rows: the folders they open come in below each, and no row goes, nor moves,
    /// above the one clicked.
    @Test @MainActor func clicksOnlyAddRowsAndNoneAboveMoves() async throws {
        let rig = HoldRig(
            [
                HoldRig.top: ["a", "c", "d"], HoldRig.top + "/a": Self.long(3), HoldRig.top + "/c": ["c1", "c2"],
                HoldRig.top + "/c/c2": ["x", "y"], HoldRig.top + "/d": ["d1"],
            ], folds: true)
        await rig.show(HoldRig.top + "/a/n02")
        await rig.show(HoldRig.top)
        for path in [HoldRig.top + "/c", HoldRig.top + "/c/c2", HoldRig.top + "/d", HoldRig.top + "/a/n01"] {
            let before = rig.rowsOnScreen
            let rowsBefore = Set(rig.rows)
            let clicked = try #require(rig.tree.index(ofItem: .filesystem(path)))
            await rig.click(.filesystem(path), count: 2)
            #expect(rowsBefore.isSubset(of: Set(rig.rows)), "\(path)")
            for (id, was) in before {
                guard let index = rig.tree.index(ofItem: id), index <= clicked else { continue }
                #expect(rig.rowsOnScreen[id] == was, "\(id.rawValue) after \(path)")
            }
        }
        #expect(rig.model.holdsTidy)
    }

    /// Folders left don't fold while the pointer is on the tree, however many clicks; leaving, those not used for two
    /// moves fold.
    @Test @MainActor func foldingWaitsForThePointerToLeave() async throws {
        let rig = HoldRig(
            [
                HoldRig.top: ["a", "c", "d"], HoldRig.top + "/a": ["a1"], HoldRig.top + "/c": ["c1"],
                HoldRig.top + "/d": ["d1"],
            ], folds: true)
        await rig.show(HoldRig.top + "/a/a1")
        await rig.click(.filesystem(HoldRig.top + "/c"), count: 2)
        await rig.click(HoldRig.top + "/c/c1")
        await rig.click(.filesystem(HoldRig.top + "/d"), count: 2)
        await rig.click(HoldRig.top + "/d/d1")
        #expect(rig.model.holdsTidy)
        #expect(rig.model.treePresentation.items[.filesystem(HoldRig.top + "/a")]?.folded == false)
        #expect(rig.shows(HoldRig.top + "/a/a1"))
        rig.leave()
        #expect(rig.model.treePresentation.items[.filesystem(HoldRig.top + "/a")]?.folded == true)
        #expect(!rig.shows(HoldRig.top + "/a/a1"))
        #expect(rig.shows(HoldRig.top + "/d/d1"))
    }

    /// The tree tidies with the selected row where it is on screen, the tree scrolling for it.
    @Test(arguments: [FavoritesPlacement.separate, .integrated])
    @MainActor func tidyingKeepsTheSelectedRowWhereItIs(placement: FavoritesPlacement) async throws {
        // Forty folders above the long one, so the tree can scroll for the row.
        var folders = Self.longFolder()
        folders[HoldRig.top] = (1...40).map { String(format: "p%02d", $0) } + ["a"]
        let rig = HoldRig(folders, shortens: true, height: 600, placement: placement)
        await rig.show(Self.b)
        await rig.open(Self.b)
        #expect(rig.shows(Self.b + "/n01") && rig.shows(Self.b + "/n60"))
        rig.scroll(rows: 70)
        await rig.click(Self.b + "/n40")
        let before = try #require(rig.onScreen(Self.b + "/n40"))
        rig.leave()
        // Shortened around n40, with the rest behind "N more".
        #expect(!rig.shows(Self.b + "/n37") && rig.shows(Self.b + "/n38"))
        let after = try #require(rig.onScreen(Self.b + "/n40"))
        #expect(abs(after - before) < 0.5)
    }

    /// Near the top of the tree, which can't scroll that far, the selected row moves by what it can't scroll.
    @Test @MainActor func nearTheTopTheSelectedRowMovesOnlyByWhatTheTreeCantScroll() async throws {
        // Integrated, with no label over the tree to follow its height.
        let rig = HoldRig(Self.longFolder(), shortens: true, height: 900, placement: .integrated)
        await rig.show(Self.b)
        await rig.open(Self.b)
        rig.scroll(rows: 0)
        await rig.click(Self.b + "/n12")
        let before = try #require(rig.onScreen(Self.b + "/n12"))
        rig.leave()
        let after = try #require(rig.onScreen(Self.b + "/n12"))
        #expect(rig.tree.scrollTop == 0)
        // n01…n09 went behind one "9 more" row: eight rows up.
        #expect(abs((before - after) - 8 * rig.layoutRow) < 0.5)
    }

    /// The keyboard leaving the sidebar tidies the tree, the pointer still on it.
    @Test @MainActor func theKeyboardLeavingTidies() async throws {
        let rig = HoldRig(Self.longFolder(), shortens: true)
        await rig.show(Self.b)
        await rig.open(Self.b)
        rig.controller.sidebarList(rig.tree, focusChanged: true)
        await rig.click(Self.b + "/n40")
        #expect(rig.model.holdsTidy)
        rig.controller.sidebarList(rig.tree, focusChanged: false)
        for _ in 0..<20 { await Task.yield() }
        #expect(!rig.model.holdsTidy)
        #expect(!rig.shows(Self.b + "/n01"))
    }

    /// Arrow keys after a click keep it waiting, and so does a name typed.
    @Test @MainActor func arrowsAndTypingKeepWaiting() async throws {
        let rig = HoldRig(Self.longFolder(), shortens: true)
        await rig.show(Self.b)
        await rig.open(Self.b)
        await rig.click(Self.b + "/n40")
        await rig.key(125)
        await rig.key(125)
        #expect(rig.model.selected == .filesystem(Self.b + "/n42"))
        #expect(rig.model.holdsTidy)
        #expect(rig.shows(Self.b + "/n01"))
        // A text typed filters, opening nothing: still waiting, the long folder whole.
        await rig.key(0, "n")
        #expect(rig.model.isFiltering)
        #expect(rig.model.selected == .filesystem(Self.b + "/n42"))
        #expect(rig.model.holdsTidy)
        #expect(rig.shows(Self.b + "/n01"))
        // Ended with Esc it tidies nothing; the pointer leaving does, the long folder short again.
        await rig.key(53, "\u{1B}")
        #expect(rig.model.holdsTidy)
        #expect(rig.shows(Self.b + "/n01"))
        rig.leave()
        #expect(!rig.model.holdsTidy)
        #expect(!rig.shows(Self.b + "/n01"))
    }

    /// Keys with no click before them wait too: ↓ from a long folder listed whole into its first folder leaves the list
    /// whole until the keyboard leaves the sidebar.
    @Test @MainActor func keysWithoutAClickWait() async throws {
        let rig = HoldRig(Self.longFolder(), shortens: true)
        await rig.show(Self.b)
        await rig.open(Self.b)
        rig.controller.sidebarList(rig.tree, focusChanged: true)
        let rows = rig.rows
        #expect(rig.shows(Self.b + "/n60"))
        await rig.key(125)
        #expect(rig.model.selected == .filesystem(Self.b + "/n01"))
        #expect(rig.model.holdsTidy)
        #expect(rig.rows == rows)
        // A text typed and gone to with Return waits too.
        await rig.key(0, "n")
        await rig.key(0, "2")
        await rig.key(0, "0")
        #expect(rig.model.filterSelection == .filesystem(Self.b + "/n20"))
        await rig.key(36, "\r")
        #expect(rig.model.selected == .filesystem(Self.b + "/n20"))
        #expect(rig.model.holdsTidy)
        #expect(rig.rows == rows)
        rig.controller.sidebarList(rig.tree, focusChanged: false)
        for _ in 0..<20 { await Task.yield() }
        #expect(!rig.model.holdsTidy)
        #expect(!rig.shows(Self.b + "/n60"))
    }

    /// The keys after the pointer has left, and the tree has tidied, wait again: nothing slides as they step.
    @Test @MainActor func keysAfterTheTreeTidiedWaitAgain() async throws {
        let rig = HoldRig(Self.longFolder(), shortens: true)
        await rig.show(Self.b)
        await rig.open(Self.b)
        await rig.click(Self.b + "/n40")
        rig.leave()
        #expect(!rig.model.holdsTidy)
        let rows = rig.rows
        for _ in 0..<6 { await rig.key(125) }
        for _ in 0..<6 { await rig.key(126) }
        #expect(rig.model.holdsTidy)
        #expect(rig.rows == rows)
    }

    /// A folder opened from elsewhere (the pane, the path bar, Go) tidies what the clicks left waiting first.
    @Test @MainActor func aFolderOpenedElsewhereTidies() async throws {
        let rig = HoldRig(Self.longFolder(), shortens: true)
        await rig.show(Self.b)
        await rig.open(Self.b)
        await rig.click(Self.b + "/n40")
        #expect(rig.model.holdsTidy)
        await rig.show(Self.b + "/n41")
        #expect(!rig.model.holdsTidy)
        #expect(!rig.shows(Self.b + "/n01"))
    }

    /// Another pane becoming the active one, or the tab put away, tidies at once.
    @Test @MainActor func anotherPaneOrTabTidies() async throws {
        let rig = HoldRig(Self.longFolder(), shortens: true)
        await rig.show(Self.b)
        await rig.open(Self.b)
        await rig.click(Self.b + "/n40")
        await rig.model.activePaneChanged(to: Self.b + "/n40")
        await rig.settle()
        #expect(!rig.model.holdsTidy)
        await rig.click(Self.b + "/n41")
        #expect(rig.model.holdsTidy)
        rig.controller.viewWillDisappear()
        #expect(!rig.model.holdsTidy)
    }

    /// "N more" clicked while the tree waits shows its folders where it was, and nothing else changes.
    @Test @MainActor func showingMoreWhileWaitingOnlyShowsItsFolders() async throws {
        let rig = HoldRig(Self.longFolder(), shortens: true)
        await rig.show(Self.b + "/n30")
        await rig.open(Self.b)
        await rig.show(HoldRig.top + "/a")
        await rig.click(Self.b + "/n29")
        let rowsBefore = Set(rig.rows)
        let more = try #require(rig.rows.first { if case .more(_, let first) = $0 { first > 0 } else { false } })
        await rig.click(more)
        #expect(rig.model.holdsTidy)
        #expect(rowsBefore.subtracting([more]).isSubset(of: Set(rig.rows)))
        #expect(rig.shows(Self.b + "/n33"))
    }

    /// A folded row's trail clicked while the tree waits: the way to the folder opened is drawn, the row unfolding,
    /// though the rest of the tree keeps its shape.
    @Test @MainActor func aTrailClickedWhileWaitingShowsTheWayToItsFolder() async throws {
        let rig = HoldRig(
            [
                HoldRig.top: ["a", "c", "d"], HoldRig.top + "/a": ["a1"], HoldRig.top + "/a/a1": ["a2"],
                HoldRig.top + "/c": ["c1"], HoldRig.top + "/d": ["d1"],
            ], folds: true)
        await rig.show(HoldRig.top + "/a/a1/a2")
        await rig.show(HoldRig.top + "/c/c1")
        await rig.show(HoldRig.top + "/d/d1")
        #expect(rig.model.treePresentation.items[.filesystem(HoldRig.top + "/a")]?.folded == true)
        await rig.clickTrail(HoldRig.top + "/a")
        #expect(rig.model.holdsTidy)
        #expect(rig.model.selected == .filesystem(HoldRig.top + "/a/a1/a2"))
        #expect(rig.shows(HoldRig.top + "/a/a1/a2"))
        // The folders left don't fold meanwhile.
        #expect(rig.shows(HoldRig.top + "/d/d1"))
    }

    /// What a tab keeps of its tree counts the moves still waiting, as a tab started from it shows.
    @Test @MainActor func aTabKeepsTheMovesStillWaiting() async throws {
        let rig = HoldRig(
            [HoldRig.top: ["a", "c", "d"], HoldRig.top + "/a": ["a1"], HoldRig.top + "/c": ["c1"]], folds: true)
        await rig.show(HoldRig.top + "/a/a1")
        await rig.open(HoldRig.top + "/c")
        let before = rig.model.tidy.moves
        await rig.click(HoldRig.top + "/c")
        await rig.click(HoldRig.top + "/c/c1")
        #expect(rig.model.tidy.moves == before)
        #expect(rig.controller.treeTidy.moves == before + 2)
        rig.leave()
        #expect(rig.model.tidy == rig.controller.treeTidy)
    }

    /// A folder double-clicked open after other clicks counts as used after them: it doesn't fold as the tree tidies.
    @Test @MainActor func aFolderDoubleClickedOpenWhileWaitingStaysOpen() async throws {
        let rig = HoldRig(
            [
                HoldRig.top: ["a", "b", "c"], HoldRig.top + "/a": ["a1"], HoldRig.top + "/b": ["b1"],
                HoldRig.top + "/c": ["c1"],
            ], folds: true)
        await rig.show(HoldRig.top)
        await rig.click(HoldRig.top + "/a")
        await rig.click(HoldRig.top + "/c")
        await rig.click(HoldRig.top + "/b")
        await rig.click(.filesystem(HoldRig.top + "/b"), count: 2)
        #expect(rig.shows(HoldRig.top + "/b/b1"))
        rig.leave()
        #expect(rig.model.treePresentation.items[.filesystem(HoldRig.top + "/b")]?.folded == false)
        #expect(rig.shows(HoldRig.top + "/b/b1"))
    }

    /// A chevron pressed after two clicks: the folder it opens counts as used then, and stays open as the tree tidies;
    /// what a tab keeps counts it so too.
    @Test @MainActor func aChevronPressedWhileWaitingCountsAfterTheClicks() async throws {
        let rig = HoldRig(
            [
                HoldRig.top: ["a", "b", "c"], HoldRig.top + "/a": ["a1"], HoldRig.top + "/b": ["b1"],
                HoldRig.top + "/c": ["c1"],
            ], folds: true)
        await rig.show(HoldRig.top)
        await rig.click(HoldRig.top + "/a")
        await rig.click(HoldRig.top + "/c")
        rig.model.toggleByHand(HoldRig.top + "/b")
        await rig.settle()
        #expect(rig.shows(HoldRig.top + "/b/b1"))
        #expect(!rig.controller.treeTidy.isFolded(HoldRig.top + "/b", onScreen: HoldRig.top + "/c", otherPane: nil))
        rig.leave()
        #expect(rig.model.treePresentation.items[.filesystem(HoldRig.top + "/b")]?.folded == false)
        #expect(rig.shows(HoldRig.top + "/b/b1"))
    }

    /// The "Folders" label keeps its height while the tree waits, so a branch opened doesn't move the rows by
    /// narrowing it; once the tree tidies, it follows the tree's height again.
    @Test @MainActor func theFoldersLabelHoldsWhileTheTreeWaits() async throws {
        let rig = HoldRig(
            [HoldRig.top: ["a", "c"], HoldRig.top + "/a": Self.long(40), HoldRig.top + "/c": ["c1"]], height: 700)
        await rig.show(HoldRig.top)
        rig.scroll(rows: 0)
        let label = rig.controller.foldersHeaderHeightNow
        let before = try #require(rig.onScreen(HoldRig.top + "/a"))
        await rig.click(.filesystem(HoldRig.top + "/a"), count: 2)
        #expect(rig.shows(HoldRig.top + "/a/n40"))
        #expect(rig.controller.foldersHeaderHeightNow == label)
        #expect(rig.onScreen(HoldRig.top + "/a") == before)
        rig.leave()
        #expect(rig.controller.heldFoldersHeader == nil)
    }

    /// The "Folders" label stays whole only while the tree fits under it, the options bar at its foot taken out of the
    /// room they share: a tree that runs under the bar narrows it. Whole, it is the heading's line under its padding,
    /// in the heading's font from the first layout, before the sidebar is in a window or the appearance changes (it
    /// once took a text field's own font until then, so a change of appearance made by another test meanwhile gave
    /// one sidebar a label of another height).
    @Test @MainActor func theFoldersLabelNarrowsOnceTheTreeRunsUnderTheBar() async throws {
        let layout = DesignTokens.sidebar
        let line = SidebarText.lineHeight(ChromeColors.font(size: layout.headingFontSize, weight: 600))
        let full = CGFloat(
            ((layout.foldersTitlePadding.top + line + layout.foldersTitlePadding.bottom) * 2).rounded() / 2)
        for count in 1...30 {
            let rig = HoldRig([HoldRig.top: Self.long(count)], height: 500)
            await rig.show(HoldRig.top)
            let header = rig.controller.foldersHeaderHeightNow
            let state = "\(count) folders: tree \(rig.tree.contentHeight) in \(rig.tree.frame.height)"
            if rig.tree.contentHeight > Double(rig.tree.frame.height) + 0.5 {
                #expect(header < full, "\(state)")
            } else {
                #expect(header == full, "\(state)")
            }
        }
    }

    /// Renamed while the tree waits: what waits goes with the folders.
    @Test @MainActor func aRenameWhileWaitingIsFollowed() async throws {
        let rig = HoldRig(Self.longFolder(), shortens: true)
        await rig.show(Self.b)
        await rig.open(Self.b)
        await rig.click(Self.b + "/n40")
        let renamed = HoldRig.top + "/a/z"
        rig.listed[renamed] = rig.listed[Self.b]
        rig.listed[HoldRig.top + "/a"] = ["z"]
        rig.listed[Self.b] = nil
        rig.model.followMoves { TreePaths.isWithinRoot($0, Self.b) ? renamed + $0.dropFirst(Self.b.count) : $0 }
        rig.leave()
        #expect(rig.controller.treeTidy.lastInside(renamed) == renamed + "/n40")
    }

    /// A folded long folder double-clicked lists all its subfolders, as the folder on screen does, a folded row being
    /// no list to keep; a click on one of them keeps that listing whole while the tree waits, the rows only added to.
    @Test @MainActor func aFolderOpenedWhileWaitingKeepsItsListingThroughLaterClicks() async throws {
        let a = HoldRig.top + "/a"
        let rig = HoldRig(
            [HoldRig.top: ["a", "c", "d"], a: Self.long(20), HoldRig.top + "/c": ["c1"], HoldRig.top + "/d": ["d1"]],
            shortens: true, folds: true)
        await rig.show(a + "/n10")
        await rig.open(a)
        await rig.show(HoldRig.top + "/c/c1")
        await rig.show(HoldRig.top + "/d/d1")
        #expect(rig.model.treePresentation.items[.filesystem(a)]?.folded == true)
        await rig.click(.filesystem(a))
        await rig.click(.filesystem(a), count: 2)
        #expect(rig.shows(a + "/n01") && rig.shows(a + "/n20"))
        await rig.click(a + "/n15")
        #expect(rig.model.holdsTidy)
        #expect(rig.shows(a + "/n01") && rig.shows(a + "/n20"))
        rig.leave()
        #expect(!rig.shows(a + "/n01") && rig.shows(a + "/n15"))
    }

    /// The pointer leaving while a drag or a menu holds it: the tree waits until it is free.
    @Test @MainActor func theTreeWaitsForADragOrAMenuToLetThePointerGo() async throws {
        let rig = HoldRig(Self.longFolder(), shortens: true)
        var pending: [@MainActor () -> Void] = []
        rig.controller.whenPointerIsFree = { pending.append($0) }
        await rig.show(Self.b)
        await rig.open(Self.b)
        await rig.click(Self.b + "/n40")
        rig.leave()
        #expect(rig.model.holdsTidy)
        #expect(pending.count == 1)
        for work in pending { work() }
        #expect(!rig.model.holdsTidy)
    }

    /// With the sidebar in a window, the rows that were in view are drawn sliding to where the tree tidied them, and
    /// those new to the view fading in; where it is laid out, each row is where it ends. The window, never shown, is put
    /// under the pointer of whoever is at the Mac: one not on screen has no pointer over it, which kept the tree from
    /// tidying when someone's pointer rested where the window was.
    @Test @MainActor func theRowsAreDrawnSettlingIntoPlace() async throws {
        let rig = HoldRig(Self.longFolder(), shortens: true, height: 600, placement: .integrated, inWindow: true)
        defer { rig.window?.close() }
        let pointer = NSEvent.mouseLocation
        rig.window?.setFrameOrigin(NSPoint(x: pointer.x - 130, y: pointer.y - 300))
        await rig.show(Self.b)
        await rig.open(Self.b)
        rig.scroll(rows: 0)
        await rig.click(Self.b + "/n12")
        rig.window?.displayIfNeeded()
        rig.leave()
        let outline = rig.tree.outline
        let range = outline.rows(in: rig.tree.scroll.contentView.bounds)
        var sliding = 0
        var fading = 0
        for index in range.lowerBound..<range.upperBound {
            let view = try #require(outline.rowView(atRow: index, makeIfNecessary: false))
            #expect(abs(view.frame.minY - outline.rect(ofRow: index).minY) < 0.5)
            for key in view.layer?.animationKeys() ?? [] {
                guard let animation = view.layer?.animation(forKey: key) as? CABasicAnimation else { continue }
                if animation.keyPath == "transform.translation.y" { sliding += 1 }
                if animation.keyPath == "opacity" { fading += 1 }
            }
        }
        // n10…n14 slide up as n01…n09 go behind "9 more", which fades in.
        #expect(sliding > 0)
        #expect(fading > 0)
    }

    /// A row the tree's foot cuts, clicked, isn't scrolled into view: no row moves.
    @Test @MainActor func aRowCutAtTheFootStaysWhereItIs() async throws {
        let rig = HoldRig(Self.longFolder(), height: 600)
        await rig.show(Self.b)
        await rig.open(Self.b)
        rig.scroll(rows: 0)
        let cut = try #require(
            rig.rows.first { id in
                guard let offset = rig.tree.offsetInView(ofItem: id) else { return false }
                return offset < rig.tree.visibleHeight && offset + rig.layoutRow > rig.tree.visibleHeight
            })
        let top = rig.tree.scrollTop
        await rig.click(cut)
        #expect(rig.model.selected == cut)
        #expect(rig.tree.scrollTop == top)
    }

    /// "N more" shown above the selection while the tree waits pushes the selection down, out of view even, without
    /// scrolling the tree after it: the rows above the "N more" stay.
    @Test @MainActor func showingMoreAboveTheSelectionDoesntScrollAfterIt() async throws {
        let rig = HoldRig(Self.longFolder(), shortens: true, height: 400)
        await rig.show(Self.b + "/n30")
        await rig.open(Self.b)
        await rig.show(HoldRig.top + "/a")
        rig.scroll(rows: 0)
        await rig.click(Self.b + "/n31")
        let above = try #require(rig.rows.first { if case .more(_, 0) = $0 { true } else { false } })
        let top = rig.tree.scrollTop
        await rig.click(above)
        #expect(rig.shows(Self.b + "/n01"))
        #expect(rig.tree.scrollTop == top)
        #expect(rig.model.selected == .filesystem(Self.b + "/n31"))
    }

    /// An arrow key's step while the tree waits brings the new selection into view, as little as it takes.
    @Test @MainActor func anArrowStepWhileWaitingKeepsTheSelectionInView() async throws {
        let rig = HoldRig(Self.longFolder(), height: 400)
        await rig.show(Self.b)
        await rig.open(Self.b)
        rig.scroll(rows: 0)
        await rig.click(Self.b + "/n05")
        for _ in 0..<20 { await rig.key(125) }
        #expect(rig.model.holdsTidy)
        let offset = try #require(rig.tree.offsetInView(ofItem: .filesystem(Self.b + "/n25")))
        #expect(offset >= 0 && offset + rig.layoutRow <= rig.tree.visibleHeight + 0.5)
    }

    /// A chevron pressed in the tree holds its shape as a click does: the label over it keeps its height as the branch
    /// opened grows the tree, and nothing tidies until the pointer leaves.
    @Test @MainActor func aChevronPressHoldsTheTree() async throws {
        let rig = HoldRig(
            [HoldRig.top: ["a", "c"], HoldRig.top + "/a": Self.long(40), HoldRig.top + "/c": ["c1"]], height: 700)
        await rig.show(HoldRig.top)
        rig.scroll(rows: 0)
        let label = rig.controller.foldersHeaderHeightNow
        let state = try #require(
            rig.tree.index(ofItem: .filesystem(HoldRig.top + "/a")).flatMap { index -> SidebarRowState? in
                if case .item(let state)? = rig.tree.row(at: index) { state } else { nil }
            })
        rig.controller.sidebarList(rig.tree, toggle: state)
        await rig.settle()
        #expect(rig.shows(HoldRig.top + "/a/n40"))
        #expect(rig.model.holdsTidy)
        #expect(rig.controller.foldersHeaderHeightNow == label)
        rig.leave()
        #expect(!rig.model.holdsTidy)
    }

    /// A hidden folder listed for the way to the folder on screen stays listed while the tree waits, a click going
    /// elsewhere; it goes as the tree tidies.
    @Test @MainActor func aHiddenFolderOnTheWayStaysUntilTheTreeTidies() async throws {
        let top = HoldRig.top
        let rig = HoldRig(
            [top: [".h", "a", "c"], top + "/.h": ["x"], top + "/a": ["a1"], top + "/c": ["c1"]],
            placement: .integrated)
        await rig.show(top + "/.h/x")
        #expect(rig.shows(top + "/.h"))
        await rig.click(top + "/c")
        await rig.click(.filesystem(top + "/c"), count: 2)
        #expect(rig.model.holdsTidy)
        #expect(rig.shows(top + "/.h") && rig.shows(top + "/c/c1"))
        rig.leave()
        #expect(!rig.shows(top + "/.h"))
        #expect(rig.shows(top + "/c/c1"))
    }

    /// A hidden folder on the way to the folder on screen but not listed (the pane went there without the tree, as an
    /// arrow onto a place in Locations does) isn't listed while the tree waits: waiting only keeps what is shown.
    @Test @MainActor func waitingAddsNoHiddenFolderNotListed() async throws {
        let top = HoldRig.top
        let rig = HoldRig(
            [top: [".h", "a", "c"], top + "/.h": ["x"], top + "/a": ["a1"], top + "/c": ["c1"]],
            placement: .integrated)
        await rig.show(top + "/a/a1")
        #expect(!rig.shows(top + "/.h"))
        // The pane in the hidden folder, the tree not following it.
        rig.model.currentPath = top + "/.h/x"
        await rig.click(top + "/c")
        await rig.click(.filesystem(top + "/c"), count: 2)
        #expect(rig.model.holdsTidy)
        #expect(!rig.shows(top + "/.h"))
    }

    /// A folder above the row pressed, read again while the tree waits (its subfolders changed on the disk), doesn't
    /// move the row: the tree scrolls by what the rows above it lost.
    @Test @MainActor func aReadLandingAboveThePressedRowDoesntMoveIt() async throws {
        let top = HoldRig.top
        var folders: [String: [String]] = [
            top: (1...30).map { String(format: "p%02d", $0) } + ["a", "c"]
                + (1...30).map { String(format: "z%02d", $0) }
        ]
        folders[top + "/a"] = Self.long(6)
        folders[top + "/c"] = ["c1", "c2"]
        let rig = HoldRig(folders, height: 500, placement: .integrated)
        await rig.show(top + "/c/c1")
        await rig.open(top + "/a")
        await rig.open(top + "/c")
        rig.scroll(rows: 34)
        await rig.click(top + "/c/c2")
        let before = try #require(rig.onScreen(top + "/c/c2"))
        #expect(rig.tree.offsetInView(ofItem: .filesystem(top + "/c/c2")).map { $0 < rig.tree.visibleHeight } == true)
        rig.listed[top + "/a"] = Self.long(2)
        await rig.model.refreshBranches()
        await rig.settle()
        #expect(rig.model.holdsTidy)
        #expect(!rig.shows(top + "/a/n03"))
        let after = try #require(rig.onScreen(top + "/c/c2"))
        #expect(abs(after - before) < 0.5)
    }

    /// A branch read above the row pressed, near the foot of the tree, while the tree waits: its rows would push the
    /// row out of view, and the tree scrolls for it all the same.
    @Test @MainActor func aBranchReadAboveThePressedRowDoesntPushItOutOfView() async throws {
        let top = HoldRig.top
        var folders: [String: [String]] = [
            top: (1...30).map { String(format: "p%02d", $0) } + ["a", "c"]
                + (1...30).map { String(format: "z%02d", $0) }
        ]
        folders[top + "/a"] = Self.long(40)
        folders[top + "/c"] = ["c1", "c2"]
        let rig = HoldRig(folders, height: 500, placement: .integrated)
        await rig.show(top + "/c/c1")
        await rig.open(top + "/c")
        rig.scroll(rows: 28)
        await rig.click(top + "/c/c2")
        let before = try #require(rig.onScreen(top + "/c/c2"))
        let offset = try #require(rig.tree.offsetInView(ofItem: .filesystem(top + "/c/c2")))
        // In view, and 40 rows above would push it out.
        #expect(offset >= 0 && offset + rig.layoutRow <= rig.tree.visibleHeight)
        #expect(offset + 40 * rig.layoutRow > rig.tree.visibleHeight)
        await rig.open(top + "/a")
        #expect(rig.model.holdsTidy)
        #expect(rig.shows(top + "/a/n40"))
        let after = try #require(rig.onScreen(top + "/c/c2"))
        #expect(abs(after - before) < 0.5)
    }

    /// A note coming under a row above the one pressed (its folder can't be read any more) doesn't move the row: the
    /// tree scrolls for it in the same step, the note's row taking its height at once.
    @Test @MainActor func aNoteAboveThePressedRowDoesntMoveIt() async throws {
        let top = HoldRig.top
        var folders: [String: [String]] = [
            top: (1...30).map { String(format: "p%02d", $0) } + ["a", "c"]
                + (1...30).map { String(format: "z%02d", $0) }
        ]
        folders[top + "/a"] = Self.long(3)
        folders[top + "/c"] = ["c1", "c2"]
        let rig = HoldRig(folders, height: 500, placement: .integrated, inWindow: true)
        defer { rig.window?.close() }
        await rig.show(top + "/c/c1")
        await rig.open(top + "/a")
        await rig.open(top + "/c")
        rig.scroll(rows: 34)
        rig.window?.displayIfNeeded()
        await rig.click(top + "/c/c2")
        let before = try #require(rig.onScreen(top + "/c/c2"))
        let aIndex = try #require(rig.tree.index(ofItem: .filesystem(top + "/a")))
        let heightBefore = rig.tree.frame(ofRow: aIndex).height
        let rowsBefore = rig.rows
        rig.unreadable = [top + "/a"]
        await rig.model.refreshBranches()
        await rig.settle()
        #expect(rig.model.treePresentation.items[.filesystem(top + "/a")]?.error != nil)
        #expect(rig.tree.frame(ofRow: aIndex).height > heightBefore)
        #expect(rig.rows == rowsBefore)
        #expect(abs((rig.onScreen(top + "/c/c2") ?? 0) - before) < 0.5)
        let outline = rig.tree.outline
        let range = outline.rows(in: rig.tree.scroll.contentView.bounds)
        for index in range.lowerBound..<range.upperBound {
            guard let view = outline.rowView(atRow: index, makeIfNecessary: false) else { continue }
            #expect(abs(view.frame.minY - outline.rect(ofRow: index).minY) < 0.5, "row \(index)")
        }
    }
}
