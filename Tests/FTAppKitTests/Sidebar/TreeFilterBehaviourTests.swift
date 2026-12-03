// The folder tree filtered by a text typed in it, driven through the sidebar's own key and click handlers, as the
// owner set it out (docs/decisions/windows-and-panes.md, "Typing in the tree filters it"; the list's lines 7 and 24–27)
import AppKit
import FTFileSystem
import FTFoundation
import Foundation
import Testing

@testable import FTAppKit

@MainActor
struct TreeFilterBehaviourTests {
    private func id(_ relative: String) -> TreeItemID { .filesystem(BehaviourRig.path(relative)) }

    /// Home with Documents open (Taxes, Invoices) and the pane in Desktop.
    private func rig(
        folds: Bool = false, shortens: Bool = false, integrated: Bool = false, favorites: [String] = []
    ) async -> BehaviourRig {
        let rig = BehaviourRig(folds: folds, shortens: shortens, integrated: integrated, favorites: favorites)
        await rig.show("Desktop")
        rig.model.toggleByHand(BehaviourRig.path("Documents"))
        await rig.settle()
        return rig
    }

    // MARK: 24. The keys while the tree is filtered

    /// 24. ↑ ↓ go through every row shown, the dimmed ones too, and open nothing; Home and End go to the ends; ← does
    /// nothing; Page Up/Down move among the rows shown.
    @Test func b24ArrowsMoveAmongTheRowsShownAndOpenNothing() async {
        let rig = await rig()
        let opened = rig.asked.count
        await rig.type("o")
        // Desktop (on screen, and "o" in it), Documents, Taxes, Invoices, src? no: "src" holds no "o".
        let steps = TreeFilter.steps(in: rig.model.shownPresentation)
        #expect(steps.first == id(""))
        #expect(steps.contains(id("Documents/Invoices")))
        #expect(!steps.contains(id("src")))
        for _ in steps { await rig.down() }
        #expect(rig.model.filterSelection == steps.last)
        for _ in steps { await rig.up() }
        // The dimmed top of the tree is a row the keys stop on too.
        #expect(rig.model.filterSelection == id(""))
        await rig.key(119)
        #expect(rig.model.filterSelection == steps.last)
        await rig.key(115)
        #expect(rig.model.filterSelection == steps.first)
        await rig.left()
        #expect(rig.model.filterSelection == steps.first)
        #expect(rig.model.isFiltering)
        rig.model.pageInFilter(forward: true, lines: 2)
        #expect(rig.model.filterSelection == steps[2])
        #expect(rig.asked.count == opened)
        #expect(rig.isSelected("Desktop"))
    }

    /// 24. The row drawn selected is the one the keys move to, after a double-click too: its second press opens
    /// nothing, and leaves no pressed row drawn in place of the keyboard's.
    @Test func b24TheRowDrawnSelectedFollowsTheKeysAfterADoubleClick() async {
        let rig = await rig()
        await rig.doubleClick("src")
        #expect(rig.model.optimistic == nil)
        #expect(rig.isSelected("src"))
        await rig.type("o")
        let steps = TreeFilter.steps(in: rig.model.shownPresentation)
        #expect(steps.count > 2)
        for _ in 0..<3 {
            await rig.down()
            let row = rig.model.filterSelection
            #expect(row != id("src"))
            #expect(row.flatMap { rig.state($0)?.selection } != SidebarRowState.Selection.none)
        }
        await rig.type("c")
        #expect(rig.model.filterSelection.flatMap { rig.state($0)?.selection } != SidebarRowState.Selection.none)
    }

    /// 24. A press marks its row selected until its folder opens; a key in the filter moves the keyboard's row, drawn
    /// selected at once, with the folder still to open.
    @Test func b24AKeyTakesTheSelectionFromARowPressedStillOpening() async {
        let rig = await rig()
        await rig.type("o")
        let pressed = id("Documents")
        guard let state = rig.state(pressed) else {
            Issue.record("no row of Documents")
            return
        }
        let event = NSEvent.mouseEvent(
            with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
            eventNumber: 0, clickCount: 1, pressure: 1)!
        rig.controller.sidebarList(rig.tree, pointerDown: state, event: event)
        rig.controller.sidebarList(rig.tree, click: state, event: event, clickCount: 1)
        #expect(rig.model.optimistic == pressed)
        // The folder hasn't opened yet when ↓ goes.
        let down = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
            characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 125)!
        _ = rig.controller.sidebarList(rig.tree, keyDown: down)
        rig.controller.refresh()
        let row = rig.model.filterSelection
        #expect(row != pressed)
        #expect(rig.model.optimistic == nil)
        #expect(row.flatMap { rig.state($0)?.selection } != SidebarRowState.Selection.none)
        await rig.deliver()
        #expect(rig.model.isFiltering)
    }

    /// 24. → and Return, and ⌘↓, go to the row the keyboard is on: the filter ends and its folder opens, a move that
    /// waits to tidy as a key does.
    @Test func b24RightReturnAndCommandDownGoToTheRow() async {
        for go in 0..<3 {
            let rig = await rig()
            await rig.type("tax")
            #expect(rig.model.filterSelection == id("Documents/Taxes"))
            switch go {
            case 0: await rig.right()
            case 1: await rig.returnKey()
            default:
                #expect(rig.controller.openSelectedItem())
                await rig.deliver()
            }
            #expect(!rig.model.isFiltering)
            #expect(rig.lastOpened == BehaviourRig.path("Documents/Taxes"))
            #expect(rig.asked.last?.1.byKey == true)
            #expect(rig.isSelected("Documents/Taxes"))
            #expect(rig.model.holdsTidy)
            // Return and ⌘↓ leave the row's branch as it was (→ opening it: b24RightAlsoOpensTheRowsBranch).
            if go > 0 { #expect(rig.item("Documents/Taxes")?.expanded == false) }
        }
    }

    /// 24. → goes to the row and opens its branch too, as → opens a row drawn closed, so its subfolders are there to go
    /// on into: a folder read and closed, one never read, and a folded row with what it kept open. Return and ⌘↓ go
    /// there alone.
    @Test func b24RightAlsoOpensTheRowsBranch() async {
        // A folder read and closed.
        for key in 0..<3 {
            let rig = await rig()
            rig.model.toggleByHand(BehaviourRig.path("Documents"))
            await rig.settle()
            #expect(rig.item("Documents")?.expanded == false)
            await rig.type("docu")
            #expect(rig.model.filterSelection == id("Documents"))
            switch key {
            case 0: await rig.right()
            case 1: await rig.returnKey()
            default:
                #expect(rig.controller.openSelectedItem())
                await rig.deliver()
            }
            #expect(!rig.model.isFiltering)
            #expect(rig.isSelected("Documents"))
            #expect(rig.lastOpened == BehaviourRig.path("Documents"))
            #expect(rig.item("Documents")?.expanded == (key == 0))
            #expect(rig.shows("Documents/Taxes") == (key == 0))
            #expect(rig.model.holdsTidy)
        }
        // A folder never read: read, then opened.
        do {
            let rig = await rig()
            #expect(rig.model.nodes[BehaviourRig.path("src")]?.loaded == false)
            await rig.type("src")
            #expect(rig.model.filterSelection == id("src"))
            await rig.right()
            #expect(rig.isSelected("src"))
            #expect(rig.item("src")?.expanded == true)
            #expect(rig.shows("src/app"))
            #expect(rig.shows("src/lib"))
        }
        // A folded row opens with what it kept open.
        do {
            let rig = await rig(folds: true)
            await rig.srcFolded()
            #expect(rig.item("src")?.folded == true)
            await rig.type("src")
            #expect(rig.model.filterSelection == id("src"))
            await rig.right()
            #expect(rig.isSelected("src"))
            #expect(rig.item("src")?.folded == false)
            #expect(rig.item("src")?.expanded == true)
            #expect(rig.shows("src/app"))
        }
    }

    /// 24. → counts as Return then → do: the move to the folder, then its branch opened by hand, so the branch folds
    /// after two moves away, not one, as anywhere in the tree. A folded row, with the folder kept open inside it, and a
    /// folder never read, whose read may come after the window shows it.
    @Test func b24RightCountsAsReturnThenRight() async {
        func folding(srcFolded: Bool, returnFirst: Bool) async -> [Bool?] {
            let rig = await rig(folds: true)
            if srcFolded { await rig.srcFolded() }
            await rig.type("src")
            #expect(rig.model.filterSelection == id("src"))
            if returnFirst { await rig.returnKey() }
            await rig.right()
            #expect(!rig.model.isFiltering)
            #expect(rig.item("src")?.expanded == true)
            #expect(rig.item("src")?.folded == false)
            await rig.leave()
            var seen: [Bool?] = []
            for away in ["Desktop", "Documents"] {
                await rig.show(away)
                seen += [rig.item("src")?.folded, rig.item("src/app")?.folded]
            }
            return seen
        }
        for srcFolded in [true, false] {
            let right = await folding(srcFolded: srcFolded, returnFirst: false)
            let returnThenRight = await folding(srcFolded: srcFolded, returnFirst: true)
            #expect(right == returnThenRight, "src folded first: \(srcFolded)")
            // One move away, nothing has folded yet.
            #expect(right[0] == false)
            #expect(right[1] != true)
        }
    }

    /// 24. The tree tidying before the window has shown the folder → went to (a folder slow to read) leaves the branch
    /// → opened open, then and once the folder comes: the hand's opening counts with the moves the tree let go of.
    @Test func b24RightsBranchStaysOpenWhenTheTreeTidiesBeforeTheFolderComes() async {
        let rig = await rig(folds: true)
        await rig.srcFolded()
        await rig.click(id("Desktop"))
        await rig.click(id("Documents"))
        await rig.type("src")
        #expect(rig.model.filterSelection == id("src"))
        let right = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
            characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 124)!
        #expect(rig.controller.sidebarList(rig.tree, keyDown: right))
        #expect(rig.item("src")?.folded == false)
        // The pointer leaves before the folder has come.
        await rig.leave()
        #expect(!rig.model.holdsTidy)
        #expect(rig.item("src")?.folded == false)
        #expect(rig.shows("src/app"))
        await rig.deliver()
        #expect(rig.isSelected("src"))
        #expect(rig.item("src")?.folded == false)
        #expect(rig.shows("src/app"))
    }

    /// 24. Space opens the row's folder and keeps the filter: no move, as a step of the arrows.
    @Test func b24SpaceOpensAndKeepsTheFilter() async {
        let rig = await rig(folds: true)
        await rig.show("src/app")
        rig.model.toggleByHand(BehaviourRig.path("src/app"))
        await rig.settle()
        let moves = rig.model.keptTidy.moves
        await rig.type("inv")
        await rig.space()
        #expect(rig.model.isFiltering)
        #expect(rig.lastOpened == BehaviourRig.path("Documents/Invoices"))
        #expect(rig.asked.last?.1.isArrowStep == true)
        #expect(rig.asked.last?.1.fromFilter == true)
        #expect(rig.isSelected("Documents/Invoices"))
        #expect(rig.model.keptTidy.moves == moves)
        // The way to the folder now on screen is kept.
        #expect(rig.shownItem("Documents") != nil)
    }

    /// ⇧Space types a space; ⌫ takes a letter back and ⌥⌫ a word; the text gone, the filter ends.
    @Test func spacesAndBackspaces() async {
        let rig = await rig()
        await rig.type("tax")
        await rig.key(49, " ", .shift)
        #expect(rig.model.filter.query == "tax ")
        await rig.type("es")
        await rig.backspace()
        #expect(rig.model.filter.query == "tax e")
        // A word back: the letters, then on the next the space and the word before it.
        await rig.backspace(.option)
        #expect(rig.model.filter.query == "tax ")
        await rig.backspace(.option)
        #expect(rig.model.filter.query == "")
        #expect(!rig.model.isFiltering)
        await rig.type("ta")
        await rig.backspace()
        await rig.backspace()
        #expect(!rig.model.isFiltering)
    }

    /// The tree keeps the row the keyboard is on in view as the arrows move it through a long filtered list.
    @Test func theRowTheKeyboardIsOnStaysInView() async {
        let rig = await rig(shortens: true)
        await rig.bigShortenedAroundF10()
        rig.controller.view.frame = NSRect(x: 0, y: 0, width: 260, height: 420)
        await rig.settle()
        await rig.type("f")
        for _ in 0..<30 { await rig.down() }
        #expect(rig.model.filterSelection == id("big/f20"))
        #expect(rig.tree.scrollTop > 0)
        let index = rig.tree.index(ofItem: id("big/f20"))
        #expect(index.map(rig.tree.isFullyVisible) == true)
        await rig.key(115)
        let first = rig.tree.index(ofItem: rig.model.filterSelection ?? id(""))
        #expect(first.map(rig.tree.isFullyVisible) == true)
    }

    /// ⌘↑ has no parent to go to while filtered, and ⌥Return opens the row in the other pane, the filter kept.
    @Test func commandUpAndOptionReturn() async {
        let rig = await rig()
        var other: String?
        rig.controller.openInOtherPane = { other = $0 }
        await rig.type("inv")
        let opened = rig.asked.count
        #expect(rig.controller.selectParent())
        await rig.key(36, "\r", .option)
        #expect(other == BehaviourRig.path("Documents/Invoices"))
        #expect(rig.asked.count == opened)
        #expect(rig.model.isFiltering)
    }

    // MARK: 25. What the filter looks in

    /// 25. The filter looks in every "N more": they show their folders from the first letter and stay shown after the
    /// filter, until the tree next tidies.
    @Test func b25LongFoldersAreListedWholeUntilTheNextTidy() async {
        let rig = await rig(shortens: true)
        await rig.bigShortenedAroundF10()
        #expect(rig.bigShown == ["f08", "f09", "f10", "f11", "f12"])
        await rig.type("f1")
        #expect(rig.model.longFoldersWhole)
        #expect(rig.shownRows.contains("fs:" + BehaviourRig.path("big/f19")))
        await rig.escape()
        #expect(!rig.model.isFiltering)
        #expect(rig.bigShown.count == 20)
        #expect(rig.moreRows.isEmpty)
        // Typing again and erasing doesn't shorten them either.
        await rig.type("x")
        await rig.backspace()
        #expect(rig.bigShown.count == 20)
        await rig.leave()
        #expect(!rig.model.longFoldersWhole)
        #expect(rig.bigShown == ["f08", "f09", "f10", "f11", "f12"])
    }

    /// 25. Long folders listed whole for a filter, ended after the pointer left, shorten when the keyboard leaves.
    @Test func b25LongFoldersShortenWhenTheKeyboardLeavesAfterThePointer() async {
        let rig = await rig(shortens: true)
        await rig.bigShortenedAroundF10()
        rig.controller.sidebarList(rig.tree, focusChanged: true)
        await rig.type("f1")
        // The pointer leaving tidies nothing while a text is typed.
        await rig.leave()
        #expect(rig.model.holdsTidy)
        await rig.escape()
        #expect(rig.model.longFoldersWhole)
        rig.controller.sidebarList(rig.tree, focusChanged: false)
        for _ in 0..<20 { await Task.yield() }
        await rig.settle()
        #expect(!rig.model.longFoldersWhole)
        #expect(rig.bigShown == ["f08", "f09", "f10", "f11", "f12"])
    }

    /// 25. The pointer leaving while the text is still typed tidies, but the long folders stay whole while the filter
    /// looks in them.
    @Test func b25LongFoldersStayWholeWhileFiltering() async {
        let rig = await rig(shortens: true)
        await rig.bigShortenedAroundF10()
        await rig.type("f19")
        await rig.leave()
        #expect(rig.model.isFiltering)
        #expect(rig.model.longFoldersWhole)
        #expect(rig.model.filterSelection == id("big/f19"))
    }

    /// 25. A folded row is matched by its own name only: it doesn't unfold, and what it keeps isn't looked in.
    @Test func b25AFoldedRowIsNotLookedIn() async {
        let rig = await rig(folds: true)
        await rig.srcFolded()
        #expect(rig.item("src")?.folded == true)
        await rig.type("ui")
        #expect(rig.shownRows.isEmpty)
        await rig.escape()
        await rig.type("src")
        #expect(rig.shownItem("src")?.folded == true)
        #expect(rig.shownItem("src")?.trail == nil)
        #expect(rig.model.filterSelection == id("src"))
        await rig.escape()
        #expect(rig.item("src")?.folded == true)
        #expect(rig.item("src")?.trail != nil)
    }

    /// 25. With nothing matching, nothing is shown and the keys that go do nothing; the bar turns red.
    @Test func nothingMatching() async {
        let rig = await rig()
        await rig.type("zzz")
        #expect(rig.shownRows.isEmpty)
        let opened = rig.asked.count
        await rig.returnKey()
        await rig.space()
        await rig.down()
        #expect(rig.asked.count == opened)
        #expect(rig.model.isFiltering)
        #expect(rig.controller.filterBar.nothingMatches)
        #expect(rig.controller.filterBar.state.shown == 0)
    }

    /// In the integrated layout the favorites and the places in Locations are filtered too, by their names; Return on
    /// one opens it as Return opens it.
    @Test func favoritesAndPlacesAreFilteredByName() async {
        let rig = await rig(integrated: true, favorites: [BehaviourRig.path("Documents")])
        await rig.type("docu")
        #expect(rig.shownRows.first == TreeItemID.favoritesRoot.rawValue)
        // The nearest match from the folder on screen down: the tree's Documents, after Desktop.
        #expect(rig.model.filterSelection == id("Documents"))
        // The favorite is the first row the keys reach, the heading passed by.
        await rig.key(115)
        #expect(rig.model.filterSelection == .favorite(BehaviourRig.path("Documents")))
        await rig.returnKey()
        #expect(!rig.model.isFiltering)
        #expect(rig.lastOpened == BehaviourRig.path("Documents"))
        #expect(rig.selected == .favorite(BehaviourRig.path("Documents")))
    }

    // MARK: 26. How the filter ends

    /// 26. Esc ends it on the folder on screen: the last one Space opened, whatever row the arrows reached since.
    @Test func b26EscEndsOnTheFolderSpaceOpened() async {
        let rig = await rig()
        // "a": Taxes, Invoices? no; the rows over Taxes and the way to Desktop, dimmed.
        await rig.type("a")
        for _ in 0..<10 where rig.model.filterSelection != id("Documents/Taxes") { await rig.down() }
        #expect(rig.model.filterSelection == id("Documents/Taxes"))
        await rig.space()
        // Taxes is the last row shown: up to the dimmed rows above it.
        await rig.up()
        await rig.up()
        #expect(rig.model.filterSelection == id(""))
        await rig.escape()
        #expect(!rig.model.isFiltering)
        #expect(rig.isSelected("Documents/Taxes"))
        #expect(rig.lastOpened == BehaviourRig.path("Documents/Taxes"))
        // Without Space, Esc leaves the folder on screen as it was.
        let opened = rig.asked.count
        await rig.type("inv")
        await rig.escape()
        #expect(rig.isSelected("Documents/Taxes"))
        #expect(rig.asked.count == opened)
    }

    /// 26. The bar's ✕ ends it as Esc does.
    @Test func b26TheBarsCloseEndsIt() async {
        let rig = await rig()
        await rig.type("inv")
        #expect(!rig.controller.filterBar.isHidden)
        rig.controller.filterBar.close.performClick(nil)
        await rig.settle()
        #expect(!rig.model.isFiltering)
        #expect(rig.controller.filterBar.isHidden)
    }

    /// 26. A click opens its row and keeps the filter while the pointer is on the tree; it ends, and the tree tidies,
    /// when the pointer leaves. A click is a move.
    @Test func b26AClickKeepsTheFilterUntilThePointerLeaves() async {
        let rig = await rig(shortens: true)
        await rig.bigShortenedAroundF10()
        let moves = rig.model.keptTidy.moves
        await rig.type("f1")
        await rig.click(id("big/f15"))
        #expect(rig.model.isFiltering)
        #expect(rig.lastOpened == BehaviourRig.path("big/f15"))
        #expect(rig.model.filterSelection == id("big/f15"))
        #expect(rig.model.keptTidy.moves == moves + 1)
        // A second click on another match, still filtered.
        await rig.click(id("big/f12"))
        #expect(rig.model.isFiltering)
        await rig.leave()
        #expect(!rig.model.isFiltering)
        #expect(!rig.model.longFoldersWhole)
        #expect(rig.isSelected("big/f12"))
        #expect(rig.bigShown.contains("f12"))
        #expect(!rig.moreRows.isEmpty)
    }

    /// 26. A click on a heading, a chevron or a double-click opens or closes nothing while filtered; ⌘-click opens a
    /// new tab, the filter kept.
    @Test func b26ChevronsHeadingsAndDoubleClicks() async {
        let rig = await rig(integrated: true, favorites: [BehaviourRig.path("Documents")])
        var newTab: String?
        rig.controller.openInNewTab = { newTab = $0 }
        await rig.type("doc")
        let favoritesOpen = rig.model.favoritesExpanded
        if let heading = rig.state(.favoritesRoot) {
            let event = NSEvent.mouseEvent(
                with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                eventNumber: 0, clickCount: 1, pressure: 1)!
            rig.controller.sidebarList(rig.tree, click: heading, event: event, clickCount: 1)
        }
        #expect(rig.model.favoritesExpanded == favoritesOpen)
        if let documents = rig.state(id("Documents")) { rig.controller.sidebarList(rig.tree, toggle: documents) }
        #expect(rig.item("Documents")?.expanded == true)
        await rig.click(id("Documents"), count: 2)
        #expect(rig.item("Documents")?.expanded == true)
        await rig.click(id("Documents"), modifiers: .command)
        #expect(newTab == BehaviourRig.path("Documents"))
        #expect(rig.model.isFiltering)
    }

    /// 26. The keyboard leaving the sidebar ends the filter, and the tree tidies.
    @Test func b26TheKeyboardLeavingEndsIt() async {
        let rig = await rig(shortens: true)
        await rig.bigShortenedAroundF10()
        rig.controller.sidebarList(rig.tree, focusChanged: true)
        await rig.type("f1")
        rig.controller.sidebarList(rig.tree, focusChanged: false)
        for _ in 0..<20 { await Task.yield() }
        await rig.settle()
        #expect(!rig.model.isFiltering)
        #expect(!rig.model.longFoldersWhole)
        #expect(!rig.model.holdsTidy)
    }

    /// 26. A folder opened another way (the pane, Go, Back) ends the filter; the folder on screen read again doesn't.
    @Test func b26AFolderOpenedElsewhereEndsIt() async {
        let rig = await rig()
        await rig.type("inv")
        await rig.model.folderOpened(
            BehaviourRig.path("Desktop"), rig.model.openReadingAgain(BehaviourRig.path("Desktop")))
        #expect(rig.model.isFiltering)
        await rig.show("src")
        #expect(!rig.model.isFiltering)
        #expect(rig.isSelected("src"))
    }

    /// 26. Another pane in front ends it.
    @Test func b26AnotherPaneEndsIt() async {
        let rig = await rig()
        await rig.type("inv")
        await rig.model.activePaneChanged(to: BehaviourRig.path("src"))
        await rig.settle()
        #expect(!rig.model.isFiltering)
    }

    /// While a text is typed nothing folds under the filter: the pointer leaving or the window going to the back
    /// tidies nothing, and the tree tidies once the filter ends.
    @Test func nothingFoldsUnderTheFilter() async {
        let rig = await rig(folds: true)
        await rig.show("src/app")
        rig.model.toggleByHand(BehaviourRig.path("src/app"))
        await rig.settle()
        await rig.click(id("Desktop"))
        await rig.click(id("Documents"))
        await rig.type("ap")
        #expect(rig.model.filterSelection == id("src/app"))
        rig.controller.tidyTree(animated: false)
        await rig.leave()
        #expect(rig.model.holdsTidy)
        #expect(rig.shownItem("src/app") != nil)
        #expect(rig.model.filterSelection == id("src/app"))
        await rig.escape()
        await rig.leave()
        #expect(rig.item("src")?.folded == true)
    }

    /// The window's commands act on the row drawn selected: while filtered, the filter's.
    @Test func commandsActOnTheRowDrawnSelected() async {
        let rig = await rig(integrated: true, favorites: [BehaviourRig.path("Documents")])
        #expect(rig.controller.selectedTreeTargetPath == BehaviourRig.path("Desktop"))
        await rig.type("inv")
        #expect(rig.controller.selectedTreeTargetPath == BehaviourRig.path("Documents/Invoices"))
        #expect(rig.controller.selectedTreeTargetKind == .filesystemFolder)
        await rig.key(115)
        #expect(rig.controller.selectedTreeTargetPath == BehaviourRig.path(""))
        await rig.escape()
        await rig.type("docu")
        await rig.key(115)
        #expect(rig.controller.selectedTreeTargetKind == .favorite)
        #expect(rig.controller.selectedTreeTargetPath == BehaviourRig.path("Documents"))
        // Nothing shown: nothing to act on.
        await rig.type("zzz")
        #expect(rig.controller.selectedTreeTargetPath == nil)
        await rig.escape()
        #expect(rig.controller.selectedTreeTargetPath == BehaviourRig.path("Desktop"))
    }

    /// A press on the empty space of the filtered tree keeps the folder on screen and the filter.
    @Test func aPressOnEmptySpaceKeepsTheFolderOnScreen() async {
        let rig = await rig()
        var released = 0
        rig.model.releaseFolder = { released += 1 }
        await rig.type("inv")
        rig.controller.sidebarList(rig.tree, pressEmptySpaceIn: .tree)
        #expect(released == 0)
        #expect(rig.model.isFiltering)
        #expect(rig.isSelected("Desktop"))
    }

    /// The pointer on the filter's bar is on the tree: going from a row clicked to the bar keeps the filter; leaving
    /// the bar out of the sidebar ends it.
    @Test func thePointerOnTheBarIsOnTheTree() async {
        let rig = await rig()
        await rig.type("inv")
        await rig.click(id("Documents/Invoices"))
        rig.controller.filterBar.pointer(inside: true)
        await rig.leave()
        #expect(rig.model.isFiltering)
        rig.controller.filterBar.pointer(inside: false)
        await rig.settle()
        #expect(!rig.model.isFiltering)
        #expect(!rig.model.holdsTidy)
    }

    /// A long folder opened from the filter is short again once the tree tidies, as the tree would have drawn it.
    @Test func aLongFolderOpenedFromTheFilterIsShortAfterTheTidy() async {
        let rig = await rig(shortens: true)
        await rig.show("big/f10/deep")
        rig.model.toggleByHand(BehaviourRig.path("big/f10"))
        await rig.settle()
        await rig.show("Desktop")
        #expect(rig.bigShown == ["f08", "f09", "f10", "f11", "f12"])
        await rig.type("big")
        await rig.space()
        #expect(rig.isSelected("big"))
        await rig.escape()
        #expect(rig.bigShown.count == 20)
        await rig.leave()
        #expect(!rig.model.longFoldersWhole)
        #expect(!rig.moreRows.isEmpty)
    }

    /// A place in Locations clicked in the filtered tree opens, and leaves the tree's top where it is.
    @Test func aPlaceClickedInTheFilterLeavesTheTreesTop() async {
        let rig = await rig(integrated: true)
        let top = rig.model.rootPath
        await rig.type("macin")
        #expect(rig.model.filterSelection == .location("/"))
        await rig.click(.location("/"))
        #expect(rig.lastOpened == "/")
        #expect(rig.model.rootPath == top)
        #expect(rig.model.isFiltering)
    }

    /// ⌥Return with nothing matching opens nothing in the other pane.
    @Test func optionReturnWithNothingMatching() async {
        let rig = await rig()
        var other: String?
        rig.controller.openInOtherPane = { other = $0 }
        await rig.type("invzz")
        await rig.key(36, "\r", .option)
        #expect(other == nil)
    }

    /// Shorten Long Folders turned on while a text is typed: the filter still looks in everything.
    @Test func shorteningTurnedOnWhileFiltering() async {
        let rig = await rig()
        await rig.show("big/f10/deep")
        await rig.show("Desktop")
        await rig.type("f19")
        #expect(rig.model.filterSelection == id("big/f19"))
        var options = rig.model.options
        options.shortensLongFolders = true
        rig.model.options = options
        await rig.settle()
        #expect(rig.shownRows.contains("fs:" + BehaviourRig.path("big/f19")))
        #expect(!rig.shownRows.contains { $0.hasPrefix("more:") })
    }

    /// A folder the tree opened just before the first letter, which the window shows only after it (a slow read),
    /// doesn't end the filter as it arrives; another folder opened elsewhere still does.
    @Test func aFolderOpenedJustBeforeTypingKeepsTheFilter() async {
        let rig = await rig()
        // ↓ asks for the next row's folder; the window hasn't shown it yet when the letters come.
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
            characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 125)!
        _ = rig.controller.sidebarList(rig.tree, keyDown: event)
        let pending = rig.asked.last
        rig.model.typeInFilter("i")
        rig.model.typeInFilter("n")
        if let pending { await rig.model.folderOpened(pending.0, pending.1) }
        await rig.settle()
        #expect(rig.model.isFiltering)
        #expect(rig.model.filter.query == "in")
        await rig.show("src")
        #expect(!rig.model.isFiltering)
    }

    /// Return on a match, then a new name typed at once: the folder Return opened, arriving after, keeps the new
    /// filter.
    @Test func typingRightAfterReturnKeepsTheNewFilter() async {
        let rig = await rig()
        rig.model.typeInFilter("tax")
        #expect(rig.model.goToFilterSelection())
        let pending = rig.asked.last
        rig.model.typeInFilter("inv")
        if let pending { await rig.model.folderOpened(pending.0, pending.1) }
        await rig.settle()
        #expect(rig.model.filter.query == "inv")
        #expect(rig.isSelected("Documents/Taxes"))
    }

    /// An ⌥-click in the filtered tree opens the row in the other pane and leaves the keyboard's row drawn selected,
    /// the one the keys and the commands act on.
    @Test func anOptionClickLeavesTheKeyboardsRow() async {
        let rig = await rig()
        var other: String?
        rig.controller.openInOtherPane = { other = $0 }
        await rig.type("a")
        let keyRow = rig.model.filterSelection
        await rig.click(id("Desktop"), modifiers: .option)
        #expect(other == BehaviourRig.path("Desktop"))
        #expect(rig.model.optimistic == nil)
        #expect(rig.model.filterSelection == keyRow)
        if let keyRow { #expect(rig.state(keyRow)?.selection != SidebarRowState.Selection.none) }
        #expect(rig.state(id("Desktop"))?.selection != .focused)
        #expect(rig.model.commandRow == keyRow)
    }

    /// Typed further after a click, the filter is the keyboard's again: the pointer leaving doesn't end it.
    @Test func typingAfterAClickKeepsTheFilterWhenThePointerLeaves() async {
        let rig = await rig()
        await rig.type("t")
        await rig.click(id("Documents/Taxes"))
        await rig.type("a")
        await rig.leave()
        #expect(rig.model.isFiltering)
        #expect(rig.model.filter.query == "ta")
        // A click, and nothing typed after it: the pointer leaving ends it.
        await rig.click(id("Documents/Taxes"))
        await rig.leave()
        #expect(!rig.model.isFiltering)
    }

    /// ⌥Return with the filter's row gone from the rows shown opens nothing in the other pane.
    @Test func optionReturnWithTheRowGone() async {
        let rig = await rig()
        var other: String?
        rig.controller.openInOtherPane = { other = $0 }
        await rig.type("invzz")
        await rig.backspace()
        await rig.backspace()
        // Back to "inv": the filter's row is Invoices again; a row gone (renamed elsewhere) is followed.
        rig.model.followMoves {
            $0 == BehaviourRig.path("Documents/Invoices") ? BehaviourRig.path("Documents/Bills") : $0
        }
        #expect(rig.model.filterSelection == id("Documents/Bills"))
        await rig.key(36, "\r", .option)
        #expect(other == nil)
        #expect(rig.model.isFiltering)
    }

    /// The bar hidden under the pointer is off it: the next filter's click, the pointer leaving, ends that filter.
    @Test func theBarHiddenIsNoLongerUnderThePointer() async {
        let rig = await rig()
        await rig.type("inv")
        rig.controller.filterBar.pointer(inside: true)
        rig.controller.filterBar.close.performClick(nil)
        await rig.settle()
        #expect(!rig.controller.filterBar.isPointerInside)
        await rig.type("tax")
        await rig.click(id("Documents/Taxes"))
        await rig.leave()
        #expect(!rig.model.isFiltering)
    }

    /// A click on a row of the filtered tree only adds rows: the way to the folder that was on screen stays shown
    /// until the filter ends or a text is typed, so the row clicked doesn't move under the pointer.
    @Test func aClickKeepsTheWayOfTheFolderThatWasOnScreen() async {
        let rig = await rig()
        await rig.type("a")
        #expect(rig.shownItem("Desktop")?.isFilterContext == true)
        let rows = rig.shownRows
        await rig.click(id("Documents/Taxes"))
        #expect(rig.isSelected("Documents/Taxes"))
        #expect(rig.shownRows == rows)
        await rig.type("x")
        await rig.backspace()
        #expect(rig.shownItem("Desktop") == nil)
    }

    /// The filter ending keeps the folder on screen's row where it was drawn, as far as the tree can scroll for it.
    @Test func theFolderOnScreenStaysPutAsTheFilterEnds() async {
        let rig = await rig()
        rig.controller.view.frame = NSRect(x: 0, y: 0, width: 260, height: 420)
        await rig.show("big/f17")
        await rig.settle()
        await rig.type("f1")
        // Where the row is in the sidebar: the bar gives way to the "Folders" label, which moves the tree.
        func place() -> Double? {
            rig.tree.offsetInView(ofItem: id("big/f17")).map { Double(rig.tree.frame.minY) + $0 }
        }
        let before = place()
        await rig.escape()
        let after = place()
        #expect(before != nil)
        if let before, let after { #expect(abs(before - after) < 1) }
        #expect(rig.tree.scrollTop > 0)
    }

    // MARK: 27. Fuzzy or Contains

    /// 27. Fuzzy or Contains is chosen in the bar: the text is matched again, and the window is told, to save it with
    /// the tab and start new tabs with it.
    @Test func b27TheModeIsChosenInTheBar() async {
        let rig = await rig()
        var told: [NameMatchMode] = []
        rig.model.onFilterModeChanged = { told.append($0) }
        await rig.type("txs")
        #expect(rig.model.filterSelection == id("Documents/Taxes"))
        #expect(rig.controller.filterBar.state.mode == .fuzzy)
        rig.controller.filterBar.chooseMode(.contains)
        await rig.settle()
        #expect(rig.model.filterMode == .contains)
        #expect(told == [.contains])
        #expect(rig.shownRows.isEmpty)
        #expect(rig.controller.filterBar.state.mode == .contains)
        // The mode stays for the next text typed.
        await rig.escape()
        await rig.type("tax")
        #expect(rig.model.filterMode == .contains)
        #expect(rig.model.filterSelection == id("Documents/Taxes"))
        // The menu checks the mode in use.
        let menu = rig.controller.filterBar.modeMenu()
        #expect(menu.items.map(\.title) == ["Fuzzy", "Contains"])
        #expect(menu.items.map(\.state) == [.off, .on])
    }

    // MARK: How it is drawn

    /// The bar takes the place of the "Folders" label in the separate layout, and is over the list in the integrated
    /// one; it says the text, how many rows match of those it looked through, and the mode.
    @Test func theBarIsShownWhileFiltering() async {
        for integrated in [false, true] {
            let rig = await rig(integrated: integrated)
            #expect(rig.controller.filterBar.isHidden)
            await rig.type("inv")
            #expect(!rig.controller.filterBar.isHidden)
            #expect(rig.controller.foldersHeaderHiddenForTests)
            #expect(rig.controller.filterBar.state.query == "inv")
            #expect(rig.controller.filterBar.state.shown == 1)
            #expect(rig.controller.filterBar.state.total > 1)
            #expect(rig.controller.filterBar.frame.maxY <= rig.tree.frame.minY + 0.5)
            await rig.escape()
            #expect(rig.controller.filterBar.isHidden)
            #expect(rig.controller.foldersHeaderHiddenForTests == integrated)
        }
    }

    /// The row the keyboard is on is drawn selected, and the folder on screen, where it is another row, as an inactive
    /// selection; a dimmed row is told as one.
    @Test func theRowsSelectedWhileFiltering() async {
        let rig = await rig()
        await rig.type("inv")
        #expect(rig.state(id("Documents/Invoices"))?.selection != SidebarRowState.Selection.none)
        #expect(rig.state(id("Desktop"))?.selection == .inactive)
        #expect(rig.state(id("Documents"))?.item.isFilterContext == true)
        #expect(rig.state(id("Documents"))?.selection == SidebarRowState.Selection.none)
    }

    /// While filtered no parent is pinned and there is no button back: the dimmed parents and the way to your folder
    /// say where a row is.
    @Test func noPinnedParentsOrButtonBackWhileFiltering() async {
        let rig = BehaviourRig()
        var options = FolderTreeOptions.defaults
        options.pinsParents = true
        options.showsBackButton = true
        rig.model.options = options
        await rig.show("Desktop")
        await rig.type("d")
        #expect(!rig.controller.wayFinder.options.pinsParents)
        #expect(!rig.controller.wayFinder.options.showsBackButton)
        await rig.escape()
        #expect(rig.controller.wayFinder.options.pinsParents)
        #expect(rig.controller.wayFinder.options.showsBackButton)
    }

    /// In the separate Favorites list, which hides nothing, typing still selects the first favorite it starts.
    @Test func theSeparateFavoritesListSelectsByPrefix() async {
        let rig = await rig(favorites: [BehaviourRig.path("Documents"), BehaviourRig.path("src")])
        rig.model.setSubview(.favorites)
        rig.model.type("s")
        await rig.deliver()
        #expect(!rig.model.isFiltering)
        #expect(rig.selected == .favorite(BehaviourRig.path("src")))
    }
}
