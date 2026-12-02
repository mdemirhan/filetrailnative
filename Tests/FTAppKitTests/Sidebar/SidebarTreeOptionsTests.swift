// The folder tree's options in the sidebar's model, through the moves a person makes
import FTFileSystem
import FTFoundation
import Foundation
import Testing

@testable import FTAppKit

/// A disk by hand, with Home, Applications and a long folder, and a model reading it.
@MainActor
private final class TreeRig {
    let model = SidebarModel()
    var children: [String: [String]] = [:]
    var reads: [String] = []
    var opened: [(String, SidebarOpen)] = []
    /// Folders deleted from the disk by hand.
    var gone: Set<String> = []
    static let home = "/Users/demo"
    static let long = (1...20).map { String(format: "f%02d", $0) }

    init(options: FolderTreeOptions = FolderTreeOptions()) {
        model.homePath = Self.home
        folder("/", ["Applications", "Library", "Users"])
        folder("/Applications", ["Utilities"])
        folder("/Library", ["Fonts", "Logs"])
        folder("/Users", ["demo", "other"])
        folder(Self.home, ["Desktop", "Documents", "big", "src"])
        folder("\(Self.home)/src", ["app", "lib"])
        folder("\(Self.home)/src/app", ["ui"])
        folder("\(Self.home)/Documents", ["Taxes", "Invoices"])
        folder("\(Self.home)/big", Self.long)
        folder("\(Self.home)/big/f10", ["deep"])
        model.options = options
        model.readChildren = { [unowned self] path, _ in
            reads.append(path)
            return (children[path] ?? []).map {
                TreePaths.Child(
                    path: path == "/" ? "/\($0)" : "\(path)/\($0)", name: $0, isHidden: false, isSymlink: false)
            }
        }
        model.openFolder = { [unowned self] path, open in opened.append((path, open)) }
        model.schedule = { _, _ in {} }
        model.folderExists = { [unowned self] path in !gone.contains(path) }
    }

    func folder(_ path: String, _ names: [String]) { children[path] = names }

    static func path(_ relative: String) -> String { "\(home)/\(relative)" }

    /// Opens a folder in the pane, as the window tells the tree it did.
    func go(_ path: String, _ open: SidebarOpen = .other) async {
        await model.folderOpened(path, open)
        await settle()
    }

    /// Selects a row, as a click on it does, and lets the window open its folder.
    func select(_ id: TreeItemID) async {
        model.selectItem(id, byClick: true)
        if let (path, open) = opened.last { await go(path, open) }
    }

    func settle() async { for _ in 0..<80 { await Task.yield() } }

    var rows: [String] { model.treePresentation.visibleItemIDs.map(\.rawValue) }

    func item(_ path: String) -> TreePresentationItem? { model.treePresentation.items[.filesystem(path)] }
}

struct SidebarTreeOptionsTests {
    // MARK: The tree's top

    @Test @MainActor func aTripOutsideHomeLeavesTheTreeAtTheDisk() async {
        let rig = TreeRig()
        await rig.go(TreeRig.path("src"))
        #expect(rig.model.rootPath == TreeRig.home)
        await rig.go("/Applications/Utilities")
        #expect(rig.model.rootPath == "/")
        await rig.go(TreeRig.path("Documents"))
        #expect(rig.model.rootPath == "/")
    }

    @Test @MainActor func homeInLocationsRootsTheTreeAtHome() async {
        let rig = TreeRig()
        await rig.go("/Applications")
        await rig.go(TreeRig.home, SidebarOpen(origin: .location(.location(TreeRig.home))))
        #expect(rig.model.rootPath == TreeRig.home)
    }

    /// The home folder kept as a favorite roots the tree at Home as Home in Locations does; another favorite doesn't
    /// move the tree's top.
    @Test @MainActor func homeAsAFavoriteRootsTheTreeAtHome() async {
        let rig = TreeRig()
        await rig.go("/Applications")
        await rig.go(TreeRig.path("src"), SidebarOpen(origin: .favorite(.favorite(TreeRig.path("src")))))
        #expect(rig.model.rootPath == "/")
        await rig.go(TreeRig.home, SidebarOpen(origin: .favorite(.favorite(TreeRig.home))))
        #expect(rig.model.rootPath == TreeRig.home)
    }

    @Test @MainActor func useAsTreeRootLastsUntilAFolderOutsideItOpens() async {
        let rig = TreeRig()
        await rig.go("/Users", SidebarOpen(origin: .other, rerootTree: true))
        #expect(rig.model.rootPath == "/Users")
        await rig.go(TreeRig.path("src"))
        #expect(rig.model.rootPath == "/Users")
        await rig.go("/Applications")
        #expect(rig.model.rootPath == "/")
        // Nothing takes it back to Home by itself.
        await rig.go(TreeRig.path("src"))
        #expect(rig.model.rootPath == "/")
    }

    /// A pane switch takes the tree back to where it started for that pane, while the pane's folder is inside it.
    @Test @MainActor func aPaneSwitchTakesTheTreeBackToThePanesOwnTop() async {
        let rig = TreeRig()
        await rig.go(TreeRig.path("src"))
        // The other pane goes to Applications: the tree starts at the disk.
        await rig.go("/Applications")
        #expect(rig.model.rootPath == "/")
        // Back to the first pane, which had the tree at Home.
        await rig.model.activePaneChanged(to: TreeRig.path("src"), root: TreeRig.home)
        await rig.settle()
        #expect(rig.model.rootPath == TreeRig.home)
        #expect(rig.model.selected == .filesystem(TreeRig.path("src")))
        // A top the pane's folder has since left is no top for it.
        await rig.model.activePaneChanged(to: "/Applications", root: TreeRig.home)
        await rig.settle()
        #expect(rig.model.rootPath == "/")
    }

    /// A pane with no top of its own (a pane never left) keeps the tree where it is when its folder is inside it, and
    /// starts it where opening the folder would when it is outside.
    @Test @MainActor func aPaneWithNoTopOfItsOwnMovesTheTreeOnlyForAFolderOutsideIt() async {
        let rig = TreeRig()
        await rig.go("/Applications")
        await rig.model.activePaneChanged(to: TreeRig.path("src"))
        await rig.settle()
        #expect(rig.model.rootPath == "/")
        await rig.go(TreeRig.path("src"), SidebarOpen(origin: .other, rerootTree: true))
        #expect(rig.model.rootPath == TreeRig.path("src"))
        await rig.model.activePaneChanged(to: "/Applications")
        await rig.settle()
        #expect(rig.model.rootPath == "/")
    }

    /// A branch kept while the tree was rooted elsewhere is read again when it comes back into the tree.
    @Test @MainActor func aKeptBranchComingBackIsReadAgain() async {
        let rig = TreeRig()
        await rig.go(TreeRig.path("src/app"))
        await rig.go("/Applications")
        #expect(rig.model.rootPath == "/")
        rig.folder(TreeRig.path("src"), ["app", "lib", "new"])
        await rig.go(TreeRig.path("Desktop"))
        await rig.settle()
        #expect(rig.model.rootPath == "/")
        #expect(rig.rows.contains("fs:\(TreeRig.path("src/new"))"))
    }

    @Test @MainActor func whereYouWereInAFolderGoesWithItRenamed() async {
        let rig = TreeRig(options: FolderTreeOptions(foldsLeftFolders: true))
        await rig.go(TreeRig.path("src/app"))
        await rig.go(TreeRig.path("Documents"))
        let moves = [PathMove(from: TreeRig.path("src"), to: TreeRig.path("code"))]
        rig.model.followMoves { ExplorerTabs.followMovedPath($0, moves) }
        #expect(rig.model.tidy.lastInside(TreeRig.path("code")) == TreeRig.path("code/app"))
    }

    @Test @MainActor func homeInLocationsReadsItsKeptBranchesAgain() async {
        let rig = TreeRig()
        await rig.go(TreeRig.path("src/app"))
        await rig.go("/Applications")
        rig.folder(TreeRig.home, ["Desktop", "Documents", "big", "new", "src"])
        rig.folder(TreeRig.path("src"), ["app", "lib", "added"])
        await rig.go(TreeRig.home, SidebarOpen(origin: .location(.location(TreeRig.home))))
        await rig.settle()
        #expect(rig.model.rootPath == TreeRig.home)
        #expect(rig.rows.contains("fs:\(TreeRig.path("new"))"))
        #expect(rig.rows.contains("fs:\(TreeRig.path("src/added"))"))
    }

    @Test @MainActor func aDiskAtAnEjectedDisksPlaceShowsItsOwnFolders() async {
        let rig = TreeRig()
        rig.folder("/Volumes/Stick", ["old1", "old2"])
        await rig.go(TreeRig.path("src"))
        await rig.go("/Volumes/Stick", SidebarOpen(origin: .location(.location("/Volumes/Stick"))))
        await rig.go(TreeRig.home, SidebarOpen(origin: .location(.location(TreeRig.home))))
        rig.folder("/Volumes/Stick", ["fresh"])
        await rig.go("/Volumes/Stick", SidebarOpen(origin: .location(.location("/Volumes/Stick"))))
        await rig.settle()
        #expect(rig.rows.contains("fs:/Volumes/Stick/fresh"))
        #expect(!rig.rows.contains("fs:/Volumes/Stick/old1"))
    }

    // MARK: Fold Folders You've Left

    @Test @MainActor func aBranchLeftFoldsAfterTwoMovesAndUnfoldsWithWhatItKept() async {
        let rig = TreeRig(options: FolderTreeOptions(foldsLeftFolders: true))
        await rig.go(TreeRig.path("src/app/ui"))
        await rig.go(TreeRig.path("Documents/Taxes"))
        #expect(rig.item(TreeRig.path("src"))?.folded == false)
        await rig.go(TreeRig.path("Documents/Invoices"))
        let src = rig.item(TreeRig.path("src"))
        #expect(src?.folded == true)
        #expect(src?.trail == ["app", "ui"])
        #expect(!rig.rows.contains("fs:\(TreeRig.path("src/app"))"))
        // Unfolded by hand, what it kept open comes back with it.
        rig.model.toggleByHand(TreeRig.path("src"))
        #expect(rig.item(TreeRig.path("src"))?.folded == false)
        #expect(rig.rows.contains("fs:\(TreeRig.path("src/app/ui"))"))
    }

    /// Opening a folder, by a click, a key, Favorites or Go, never opens its own row.
    @Test @MainActor func openingAFoldedFolderLeavesItFolded() async {
        let rig = TreeRig(options: FolderTreeOptions(foldsLeftFolders: true))
        await rig.go(TreeRig.path("src/app"))
        await rig.go(TreeRig.path("Desktop"))
        await rig.go(TreeRig.path("Documents"))
        #expect(rig.item(TreeRig.path("src"))?.folded == true)
        await rig.select(.filesystem(TreeRig.path("src")))
        let src = rig.item(TreeRig.path("src"))
        #expect(src?.folded == true)
        // Its trail stays: opening the folder doesn't lose the way back to where you were in it.
        #expect(src?.trail == ["app"])
        #expect(!rig.rows.contains("fs:\(TreeRig.path("src/app"))"))
        // A closed folder opened stays closed.
        await rig.select(.filesystem(TreeRig.path("Desktop")))
        #expect(rig.item(TreeRig.path("Desktop"))?.expanded == false)
    }

    @Test @MainActor func theTrailOpensTheFolderLastUsedInside() async {
        let rig = TreeRig(options: FolderTreeOptions(foldsLeftFolders: true))
        await rig.go(TreeRig.path("src/app/ui"))
        await rig.go(TreeRig.path("Desktop"))
        await rig.go(TreeRig.path("Documents"))
        rig.model.openTrail(of: TreeRig.path("src"))
        #expect(rig.opened.last?.0 == TreeRig.path("src/app/ui"))
        await rig.go(TreeRig.path("src/app/ui"), rig.opened.last?.1 ?? .other)
        #expect(rig.item(TreeRig.path("src"))?.folded == false)
        #expect(rig.model.selected == .filesystem(TreeRig.path("src/app/ui")))
    }

    @Test @MainActor func aTrailToAFolderGoneOpensTheDeepestFolderLeft() async {
        let rig = TreeRig(options: FolderTreeOptions(foldsLeftFolders: true))
        await rig.go(TreeRig.path("src/app/ui"))
        await rig.go(TreeRig.path("Desktop"))
        await rig.go(TreeRig.path("Documents"))
        rig.gone = [TreeRig.path("src/app/ui")]
        rig.folder(TreeRig.path("src/app"), [])
        rig.model.openTrail(of: TreeRig.path("src"))
        #expect(rig.opened.last?.0 == TreeRig.path("src/app"))
        // The folded row is read again.
        await rig.settle()
        #expect(rig.model.nodes[TreeRig.path("src/app")]?.childPaths.isEmpty == true)
    }

    @Test @MainActor func backInAPaneItsBranchCountsAsUsed() async {
        let rig = TreeRig(options: FolderTreeOptions(foldsLeftFolders: true))
        await rig.go(TreeRig.path("src/app"))
        // The other pane opens a folder, then the first pane is active again and opens another.
        rig.model.otherPanePath = TreeRig.path("src/app")
        await rig.model.activePaneChanged(to: "/Applications")
        await rig.go("/Applications/Utilities")
        rig.model.otherPanePath = "/Applications/Utilities"
        await rig.model.activePaneChanged(to: TreeRig.path("src/app"))
        await rig.settle()
        rig.model.otherPanePath = nil
        await rig.go(TreeRig.path("Documents"))
        #expect(rig.item(TreeRig.path("src"))?.folded == false)
    }

    /// A folder whose row was opened to look in, and never gone into, folds like any other after two moves: drawn
    /// closed, with no trail. It doesn't stay open for ever.
    @Test @MainActor func aFolderOpenedOnlyToLookInFoldsAfterTwoMoves() async {
        let rig = TreeRig(options: FolderTreeOptions(foldsLeftFolders: true))
        await rig.go(TreeRig.path("src"))
        rig.model.toggleByHand(TreeRig.path("src"))
        await rig.settle()
        #expect(rig.item(TreeRig.path("src"))?.expanded == true)
        await rig.go(TreeRig.path("Desktop"))
        await rig.go(TreeRig.path("Documents"))
        let src = rig.item(TreeRig.path("src"))
        #expect(src?.folded == true)
        #expect(src?.expanded == false)
        #expect(src?.trail == nil)
        #expect(!rig.rows.contains("fs:\(TreeRig.path("src/app"))"))
    }

    @Test @MainActor func closingAFoldedRowClosesWhatItKept() async {
        let rig = TreeRig(options: FolderTreeOptions(foldsLeftFolders: true))
        await rig.go(TreeRig.path("src/app"))
        await rig.go(TreeRig.path("Desktop"))
        await rig.go(TreeRig.path("Documents"))
        #expect(rig.item(TreeRig.path("src"))?.folded == true)
        rig.model.close(TreeRig.path("src"))
        #expect(rig.item(TreeRig.path("src"))?.folded == false)
        #expect(rig.item(TreeRig.path("src"))?.expanded == false)
        // Its kept folders closed with it: opened again, it shows its subfolders closed.
        rig.model.toggleByHand(TreeRig.path("src"))
        #expect(rig.item(TreeRig.path("src/app"))?.expanded == false)
    }

    @Test @MainActor func rightOrReturnOnAFolderNeverReadOpensItWithFoldingOn() async {
        // → and Return.
        let presses: [@MainActor (SidebarModel) -> Bool] = [{ $0.handle(.right) }, { $0.openSelected() }]
        for press in presses {
            let rig = TreeRig(options: FolderTreeOptions(foldsLeftFolders: true))
            await rig.go(TreeRig.path("src"))
            await rig.go(TreeRig.path("Desktop"))
            await rig.go(TreeRig.path("Documents"))
            #expect(rig.model.nodes[TreeRig.path("Documents")]?.loaded == false)
            #expect(press(rig.model))
            await rig.settle()
            #expect(rig.item(TreeRig.path("Documents"))?.expanded == true)
            #expect(rig.item(TreeRig.path("Documents"))?.folded == false)
        }
    }

    @Test @MainActor func turningFoldingOffShowsEverythingAsBeforeAndOnAgainFoldsAtOnce() async {
        let rig = TreeRig(options: FolderTreeOptions(foldsLeftFolders: true))
        await rig.go(TreeRig.path("src/app"))
        await rig.go(TreeRig.path("Desktop"))
        await rig.go(TreeRig.path("Documents"))
        #expect(rig.item(TreeRig.path("src"))?.folded == true)
        rig.model.options.foldsLeftFolders = false
        #expect(rig.item(TreeRig.path("src"))?.folded == false)
        #expect(rig.rows.contains("fs:\(TreeRig.path("src/app"))"))
        rig.model.options.foldsLeftFolders = true
        #expect(rig.item(TreeRig.path("src"))?.folded == true)
    }

    @Test @MainActor func theOtherPanesBranchStaysOpen() async {
        let rig = TreeRig(options: FolderTreeOptions(foldsLeftFolders: true))
        await rig.go(TreeRig.path("src/app"))
        await rig.go(TreeRig.path("Desktop"))
        await rig.go(TreeRig.path("Documents"))
        rig.model.otherPanePath = TreeRig.path("src/app")
        #expect(rig.item(TreeRig.path("src"))?.folded == false)
    }

    // MARK: Shorten Long Folders

    @Test @MainActor func aLongFolderOnThePathShowsOneRunWithMoreAboveAndBelow() async {
        let rig = TreeRig(options: FolderTreeOptions(shortensLongFolders: true))
        await rig.go(TreeRig.path("big/f10/deep"))
        let more = rig.rows.filter { $0.hasPrefix("more:") }
        #expect(more == ["more:0:\(TreeRig.path("big"))", "more:12:\(TreeRig.path("big"))"])
        let shown = rig.rows.filter { $0.hasPrefix("fs:\(TreeRig.path("big"))/") && !$0.contains("deep") }
        #expect(shown == (8...12).map { "fs:\(TreeRig.path("big/\(TreeRig.long[$0 - 1])"))" })
    }

    /// Opening a long folder drawn short leaves it short, from the click until the pane has read it and after: no
    /// full list flashes in between (the first click of a double-click that closes it would show one).
    @Test @MainActor func aLongFolderOpenedWhileShortStaysShort() async {
        let rig = TreeRig(options: FolderTreeOptions(shortensLongFolders: true))
        await rig.go(TreeRig.path("big/f10/deep"))
        await rig.go(TreeRig.path("Desktop"))
        let short = rig.rows
        #expect(short.contains { $0.hasPrefix("more:") })
        rig.model.selectItem(.filesystem(TreeRig.path("big")))
        #expect(rig.opened.last?.0 == TreeRig.path("big"))
        #expect(rig.rows == short)
        await rig.go(TreeRig.path("big"), rig.opened.last?.1 ?? .other)
        #expect(rig.rows.filter { $0.hasPrefix("more:") } == short.filter { $0.hasPrefix("more:") })
        // Closed and opened again, while on screen, it lists everything.
        rig.model.toggleByHand(TreeRig.path("big"))
        rig.model.toggleByHand(TreeRig.path("big"))
        await rig.settle()
        #expect(!rig.rows.contains { $0.hasPrefix("more:") })
    }

    /// A long folder lists everything while it is on screen, if it was drawn whole as it was opened; gone back up to
    /// from inside it, it was drawn short around the way, and stays so.
    @Test @MainActor func goingBackUpToALongFolderKeepsItsRun() async {
        let rig = TreeRig(options: FolderTreeOptions(shortensLongFolders: true))
        await rig.go(TreeRig.path("big"))
        #expect(!rig.rows.contains { $0.hasPrefix("more:") })
        await rig.go(TreeRig.path("big/f10"))
        #expect(rig.rows.contains { $0.hasPrefix("more:") })
        await rig.go(TreeRig.path("big"))
        // It was drawn short around f10 as it was opened: it stays so.
        #expect(rig.rows.contains { $0.hasPrefix("more:") })
    }

    /// A folder that doesn't open (unreadable, or gone) leaves the tree shaped for the folder still on screen.
    @Test @MainActor func aFolderThatDoesntOpenLeavesTheTreeAsItWas() async {
        let rig = TreeRig(options: FolderTreeOptions(shortensLongFolders: true))
        await rig.go(TreeRig.path("big"))
        rig.model.toggleByHand(TreeRig.path("big"))
        await rig.settle()
        let whole = rig.rows
        #expect(!whole.contains { $0.hasPrefix("more:") })
        rig.model.selectItem(.filesystem(TreeRig.path("big/f10")))
        rig.model.openFailed()
        #expect(rig.rows == whole)
    }

    /// Presses a key in the tree, and lets the window open what it selected.
    @MainActor private func press(_ rig: TreeRig, _ key: SidebarKeyboard.Key) async {
        let opened = rig.opened.count
        _ = rig.model.handle(key)
        if rig.opened.count > opened, let last = rig.opened.last {
            await rig.go(last.0, last.1)
        } else {
            await rig.settle()
        }
    }

    /// The arrows walk a long folder's rows as drawn, "N more" among them: each key moves the selection one row, and
    /// no row changes under it.
    @Test @MainActor func theArrowsWalkALongFolderWithoutMovingItsRows() async {
        let rig = TreeRig(options: FolderTreeOptions(shortensLongFolders: true))
        await rig.go(TreeRig.path("big/f10/deep"))
        await rig.go(TreeRig.path("Desktop"))
        await rig.select(.filesystem(TreeRig.path("big")))
        let rows = rig.rows
        var index = rows.firstIndex(of: "fs:\(TreeRig.path("big"))")
        #expect(index != nil)
        for _ in 0..<8 {
            await press(rig, .down)
            index = index.map { $0 + 1 }
            #expect(rig.rows == rows)
            #expect(rig.model.selected?.rawValue == index.map { rows[$0] })
        }
        // Up again, through "N more" too, to the folder.
        for _ in 0..<8 { await press(rig, .up) }
        #expect(rig.rows == rows)
        #expect(rig.model.selected == .filesystem(TreeRig.path("big")))
    }

    /// → (or Return) on "N more" shows its folders and goes on to the first of them.
    @Test @MainActor func rightOnAMoreRowShowsItsFoldersAndGoesToTheFirst() async {
        let rig = TreeRig(options: FolderTreeOptions(shortensLongFolders: true))
        await rig.go(TreeRig.path("big/f10/deep"))
        await rig.go(TreeRig.path("Desktop"))
        await rig.select(.filesystem(TreeRig.path("big")))
        await press(rig, .down)
        #expect(rig.model.selected == .more(parent: TreeRig.path("big"), first: 0))
        await press(rig, .right)
        #expect(rig.model.selected == .filesystem(TreeRig.path("big/f01")))
        #expect(!rig.rows.contains("more:0:\(TreeRig.path("big"))"))
        #expect(rig.rows.contains("fs:\(TreeRig.path("big/f02"))"))
        // ← from "N more" goes to its folder. A click on f12 shows the two folders on each side of it; the keys then
        // step past them to the "N more" below.
        await rig.select(.filesystem(TreeRig.path("big/f12")))
        for _ in 0..<3 { await press(rig, .down) }
        #expect(rig.model.selected?.isMore == true)
        await press(rig, .left)
        #expect(rig.model.selected == .filesystem(TreeRig.path("big")))
    }

    /// A click on a folder near the edge of a long folder's run shows the folders around it: the run is made again
    /// around it, two on each side, as clicking has always done.
    @Test @MainActor func aClickShowsTheFoldersAroundTheFolderClicked() async {
        let rig = TreeRig(options: FolderTreeOptions(shortensLongFolders: true))
        await rig.go(TreeRig.path("big/f10/deep"))
        await rig.select(.filesystem(TreeRig.path("big/f12")))
        let shown = rig.rows.filter { $0.hasPrefix("fs:\(TreeRig.path("big"))/") && !$0.contains("deep") }
        #expect(shown == (10...14).map { "fs:\(TreeRig.path("big/\(TreeRig.long[$0 - 1])"))" })
    }

    /// A long folder that folded, opened again by a double-click (the first click opens it, the second unfolds it),
    /// lists everything: its folded row drew none of its subfolders, so nothing keeps it short.
    @Test @MainActor func aLongFolderUnfoldedByADoubleClickListsEverything() async {
        let rig = TreeRig(options: FolderTreeOptions(foldsLeftFolders: true, shortensLongFolders: true))
        // Library opened by a double-click, then one of its folders: it shortens around it.
        await rig.select(.filesystem(TreeRig.path("big")))
        rig.model.toggleByHand(TreeRig.path("big"))
        await rig.settle()
        await rig.select(.filesystem(TreeRig.path("big/f10")))
        #expect(rig.rows.contains { $0.hasPrefix("more:") })
        // Two other folders: it folds.
        await rig.select(.filesystem(TreeRig.path("Desktop")))
        await rig.select(.filesystem(TreeRig.path("Documents")))
        #expect(rig.item(TreeRig.path("big"))?.folded == true)
        // The double-click: the first click opens it, the second unfolds it.
        await rig.select(.filesystem(TreeRig.path("big")))
        rig.model.toggleByHand(TreeRig.path("big"))
        await rig.settle()
        #expect(rig.item(TreeRig.path("big"))?.folded == false)
        #expect(!rig.rows.contains { $0.hasPrefix("more:") })
        #expect(rig.rows.filter { $0.hasPrefix("fs:\(TreeRig.path("big"))/") }.count == TreeRig.long.count)
    }

    /// The everyday way into a long folder: it is opened, so it lists everything, then one of its folders is opened,
    /// by a click or from the pane. It is shortened around that folder then. (With the arrows:
    /// `theArrowsShortenAWholeListOnceThenWalkIt`.)
    @Test @MainActor func aLongFolderShortensWhenAFolderInItIsOpened() async {
        for how in ["click", "pane"] {
            let rig = TreeRig(options: FolderTreeOptions(shortensLongFolders: true))
            await rig.go(TreeRig.path("big"))
            rig.model.toggleByHand(TreeRig.path("big"))
            await rig.settle()
            #expect(!rig.rows.contains { $0.hasPrefix("more:") }, "\(how): the folder on screen lists everything")
            if how == "click" {
                await rig.select(.filesystem(TreeRig.path("big/f10")))
            } else {
                await rig.go(TreeRig.path("big/f10"))
            }
            #expect(rig.model.currentPath == TreeRig.path("big/f10"), "\(how)")
            let shown = rig.rows.filter { $0.hasPrefix("fs:\(TreeRig.path("big"))/") && !$0.contains("deep") }
            #expect(shown == (8...12).map { "fs:\(TreeRig.path("big/\(TreeRig.long[$0 - 1])"))" }, "\(how)")
            #expect(rig.rows.filter { $0.hasPrefix("more:") }.count == 2, "\(how)")
        }
    }

    /// The arrows shorten a long folder listed whole once, on the first step into it; the steps after that walk the
    /// short run without changing it.
    @Test @MainActor func theArrowsShortenAWholeListOnceThenWalkIt() async {
        let rig = TreeRig(options: FolderTreeOptions(shortensLongFolders: true))
        await rig.go(TreeRig.path("big"))
        rig.model.toggleByHand(TreeRig.path("big"))
        await rig.settle()
        await press(rig, .down)
        #expect(rig.model.selected == .filesystem(TreeRig.path("big/f01")))
        let short = rig.rows
        #expect(short.contains { $0.hasPrefix("more:") })
        await press(rig, .down)
        #expect(rig.model.selected == .filesystem(TreeRig.path("big/f02")))
        #expect(rig.rows == short)
    }

    /// ⌘↑ to the parent folder is a step of the keyboard, as ← to it is: it folds nothing.
    @Test @MainActor func commandUpToTheParentFoldsNothing() async {
        let rig = TreeRig(options: FolderTreeOptions(foldsLeftFolders: true))
        await rig.go(TreeRig.path("src/app"))
        let moves = rig.model.tidy.moves
        _ = rig.model.selectParent()
        if let (path, open) = rig.opened.last { await rig.go(path, open) }
        #expect(rig.model.currentPath == TreeRig.path("src"))
        #expect(rig.model.tidy.moves == moves)
    }

    /// Steps of the arrow keys through the tree aren't moves: nothing folds while walking. A folder opened another way
    /// (a click, the pane) is a move, as before.
    @Test @MainActor func anArrowWalkFoldsNothing() async {
        let rig = TreeRig(options: FolderTreeOptions(foldsLeftFolders: true))
        await rig.go(TreeRig.path("src/app"))
        await rig.select(.filesystem(TreeRig.path("Desktop")))
        let moves = rig.model.tidy.moves
        for _ in 0..<2 { await press(rig, .down) }
        #expect(rig.model.tidy.moves == moves)
        #expect(rig.item(TreeRig.path("src"))?.folded == false)
        await rig.go(TreeRig.path("big/f10"))
        #expect(rig.model.tidy.moves == moves + 1)
        #expect(rig.item(TreeRig.path("src"))?.folded == true)
    }

    @Test @MainActor func moreShowsOnlyItsRunUntilTheFolderIsClosed() async {
        let rig = TreeRig(options: FolderTreeOptions(shortensLongFolders: true))
        await rig.go(TreeRig.path("big/f10/deep"))
        rig.model.showMore(.more(parent: TreeRig.path("big"), first: 0))
        #expect(rig.rows.filter { $0.hasPrefix("more:") } == ["more:12:\(TreeRig.path("big"))"])
        #expect(rig.rows.contains("fs:\(TreeRig.path("big/f01"))"))
        // Closed and opened again by hand, it is short again at once.
        rig.model.toggleByHand(TreeRig.path("big"))
        rig.model.toggleByHand(TreeRig.path("big"))
        #expect(rig.rows.filter { $0.hasPrefix("more:") }.count == 2)
    }

    @Test @MainActor func theFolderOnScreenListsAllItsSubfolders() async {
        let rig = TreeRig(options: FolderTreeOptions(shortensLongFolders: true))
        await rig.go(TreeRig.path("big"))
        rig.model.toggleByHand(TreeRig.path("big"))
        await rig.settle()
        #expect(!rig.rows.contains { $0.hasPrefix("more:") })
        #expect(rig.rows.filter { $0.hasPrefix("fs:\(TreeRig.path("big"))/") }.count == 20)
    }

    // MARK: Type to select

    @Test @MainActor func typingFindsAFolderBehindMoreWhenNoRowShowsAMatch() async {
        let rig = TreeRig(options: FolderTreeOptions(shortensLongFolders: true))
        await rig.go(TreeRig.path("big/f10/deep"))
        #expect(!rig.rows.contains("fs:\(TreeRig.path("big/f19"))"))
        rig.model.type("f")
        rig.model.type("1")
        rig.model.type("9")
        #expect(rig.model.selected == .filesystem(TreeRig.path("big/f19")))
        await rig.go(TreeRig.path("big/f19"), rig.opened.last?.1 ?? .other)
        #expect(rig.rows.contains("fs:\(TreeRig.path("big/f19"))"))
    }

    @Test @MainActor func oneTypedNameIsOneMove() async {
        let rig = TreeRig(options: FolderTreeOptions(foldsLeftFolders: true))
        await rig.go(TreeRig.path("src/app"))
        let before = rig.model.tidy.moves
        rig.model.type("d")
        await rig.go(rig.opened.last?.0 ?? "", rig.opened.last?.1 ?? .other)
        rig.model.type("o")
        await rig.go(rig.opened.last?.0 ?? "", rig.opened.last?.1 ?? .other)
        #expect(rig.model.tidy.moves == before + 1)
        // src, left as the typing began, is one move behind, not two: it hasn't folded for the letters.
        #expect(rig.item(TreeRig.path("src"))?.folded == false)
    }

    /// A folder opened another way while a name is still being typed (Go, Back, the pane) ends the name: the typed
    /// match's move stays counted, and the new folder's is its own.
    @Test @MainActor func aFolderOpenedOtherwiseEndsTheTypedName() async {
        let rig = TreeRig(options: FolderTreeOptions(foldsLeftFolders: true))
        await rig.go(TreeRig.path("src/app"))
        let before = rig.model.tidy.moves
        rig.model.type("d")
        await rig.go(rig.opened.last?.0 ?? "", rig.opened.last?.1 ?? .other)
        #expect(rig.model.tidy.moves == before + 1)
        await rig.go(TreeRig.path("src"))
        #expect(rig.model.tidy.moves == before + 2)
    }

    /// ⌘↑ right after a name typed: a step of the keyboard, which takes back nothing the typed match did.
    @Test @MainActor func goingUpRightAfterTypingKeepsTheTypedMove() async {
        let rig = TreeRig(options: FolderTreeOptions(foldsLeftFolders: true))
        await rig.go(TreeRig.path("src/app"))
        let before = rig.model.tidy.moves
        rig.model.type("l")
        await rig.go(rig.opened.last?.0 ?? "", rig.opened.last?.1 ?? .other)
        let typed = rig.opened.last?.0
        #expect(typed == TreeRig.path("src/lib"))
        #expect(rig.model.tidy.moves == before + 1)
        _ = rig.model.selectParent()
        #expect(rig.opened.last?.0 != typed)
        await rig.go(rig.opened.last?.0 ?? "", rig.opened.last?.1 ?? .other)
        #expect(rig.model.tidy.moves == before + 1)
    }

    @Test @MainActor func lettersThatKeepTheSameMatchStillMakeOneMove() async {
        let rig = TreeRig(options: FolderTreeOptions(foldsLeftFolders: true))
        await rig.go(TreeRig.path("src/app"))
        let before = rig.model.tidy.moves
        rig.model.type("d")
        await rig.go(rig.opened.last?.0 ?? "", rig.opened.last?.1 ?? .other)
        let first = rig.opened.last?.0
        rig.model.type("e")
        #expect(rig.opened.last?.0 == first)
        await rig.go(rig.opened.last?.0 ?? "", rig.opened.last?.1 ?? .other)
        #expect(rig.model.tidy.moves == before + 1)
    }

    @Test @MainActor func rightOpensAFoldedRowAndLeftClosesIt() async {
        let rig = TreeRig(options: FolderTreeOptions(foldsLeftFolders: true))
        await rig.go(TreeRig.path("src/app"))
        await rig.go(TreeRig.path("Desktop"))
        await rig.go(TreeRig.path("Documents"))
        await rig.select(.filesystem(TreeRig.path("src")))
        #expect(rig.model.handle(.right))
        #expect(rig.item(TreeRig.path("src"))?.folded == false)
        // Fold it again by moving on, then ← closes it.
        await rig.go(TreeRig.path("Desktop"))
        await rig.go(TreeRig.path("Documents"))
        await rig.select(.filesystem(TreeRig.path("src")))
        #expect(rig.model.handle(.left))
        #expect(rig.item(TreeRig.path("src"))?.expanded == false)
    }

    // MARK: The trail

    @Test @MainActor func aTrailTooLongKeepsTheFolderItOpensWhole() {
        let trail = SidebarTrailView()
        trail.names = ["Developer", "filetrail", "Sources", "FTAppKit", "Sidebar"]
        #expect(trail.shownText(in: 1000) == "\u{203A} \u{2026} \u{203A} FTAppKit \u{203A} Sidebar")
        // Short of room, only the last name follows "…", before it is cut short.
        #expect(trail.shownText(in: 60) == "\u{203A} \u{2026} \u{203A} Sidebar")
        // A single name has nothing to leave out.
        trail.names = ["Taxes"]
        #expect(trail.shownText(in: 10) == "\u{203A} Taxes")
    }
}
