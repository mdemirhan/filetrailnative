// How the folder tree folds the folders left and shortens long folders
import FTFoundation
import FTTestSupport
import Foundation
import Testing

struct TreeTidyTests {
    private static let home = "/Users/demo"

    private static func path(_ relative: String) -> String { "\(home)/\(relative)" }

    /// A tidy that has opened each folder in turn.
    private static func moved(_ relatives: [String]) -> TreeTidy {
        var tidy = TreeTidy()
        for relative in relatives { tidy.moved(to: path(relative), ownRowOpen: false) }
        return tidy
    }

    // MARK: Folders moved

    @Test func whatIsKnownOfAFolderGoesWithItWhenItIsRenamed() {
        var tidy = Self.moved(["src/app/ui", "Desktop", "Documents"])
        let from = Self.path("src")
        let to = Self.path("code")
        tidy.follow { $0 == from || $0.hasPrefix(from + "/") ? to + $0.dropFirst(from.count) : $0 }
        #expect(tidy.lastInside(Self.path("code")) == Self.path("code/app/ui"))
        #expect(tidy.trail(of: Self.path("code")) == ["app", "ui"])
        #expect(tidy.lastInside(Self.path("src")) == nil)
        // Folded as it was: used as long ago under its new name.
        #expect(tidy.isFolded(Self.path("code"), onScreen: Self.path("Documents"), otherPane: nil))
    }

    // MARK: Folding

    @Test func aBranchFoldsAfterTwoMovesAwayNotOne() {
        var tidy = Self.moved(["src/app"])
        let onScreen = Self.path("docs")
        tidy.moved(to: onScreen, ownRowOpen: false)
        #expect(!tidy.isFolded(Self.path("src"), onScreen: onScreen, otherPane: nil))
        tidy.moved(to: Self.path("music"), ownRowOpen: false)
        #expect(tidy.isFolded(Self.path("src"), onScreen: Self.path("music"), otherPane: nil))
        #expect(tidy.isFolded(Self.path("src/app"), onScreen: Self.path("music"), otherPane: nil))
    }

    @Test func theFoldersAboveTheOneOnScreenNeverFold() {
        let tidy = Self.moved(["a", "b", "c", "src/app/lib"])
        let onScreen = Self.path("src/app/lib")
        for folder in ["src", "src/app"] {
            #expect(!tidy.isFolded(Self.path(folder), onScreen: onScreen, otherPane: nil))
        }
        #expect(!tidy.isFolded(Self.home, onScreen: onScreen, otherPane: nil))
        #expect(!tidy.isFolded("/", onScreen: onScreen, otherPane: nil))
    }

    @Test func theOtherPanesBranchNeverFolds() {
        let tidy = Self.moved(["photos/2024", "a", "b"])
        let onScreen = Self.path("b")
        #expect(!tidy.isFolded(Self.path("photos"), onScreen: onScreen, otherPane: Self.path("photos/2024")))
        // The other pane's own folder folds by the same rule as the folder on screen: opening a folded row in the
        // other pane (⌥-click) leaves it folded.
        #expect(tidy.isFolded(Self.path("photos"), onScreen: onScreen, otherPane: Self.path("photos")))
        #expect(tidy.isFolded(Self.path("photos"), onScreen: onScreen, otherPane: nil))
        #expect(tidy.isFolded(Self.path("photos"), onScreen: onScreen, otherPane: ""))
    }

    /// The folders shown as the folder on screen is, while a click keeps the tree's shape (`showing`): none above them
    /// folds, as none above the folder on screen does.
    @Test func noFolderAboveOneShownFolds() {
        let tidy = Self.moved(["photos/2024", "a", "b"])
        let onScreen = Self.path("b")
        #expect(tidy.isFolded(Self.path("photos"), onScreen: onScreen, otherPane: nil))
        #expect(
            !tidy.isFolded(Self.path("photos"), onScreen: onScreen, otherPane: nil, showing: [Self.path("photos/2024")])
        )
    }

    /// Opening a folder never opens its own row: one drawn folded stays folded, however it was opened, until it is
    /// opened by hand.
    @Test func aFolderOpenedWhileFoldedStaysFoldedUntilOpenedByHand() {
        var tidy = Self.moved(["src/app", "a", "b"])
        let src = Self.path("src")
        #expect(tidy.isFolded(src, onScreen: Self.path("b"), otherPane: nil))
        tidy.moved(to: src, ownRowOpen: false)
        #expect(tidy.isFolded(src, onScreen: src, otherPane: nil))
        tidy.used(src)
        #expect(!tidy.isFolded(src, onScreen: src, otherPane: nil))
    }

    /// One drawn open counts as used as it is opened, and stays open.
    @Test func aFolderOpenedWhileOpenStaysOpen() {
        var tidy = Self.moved(["src/app", "a"])
        let src = Self.path("src")
        tidy.moved(to: src, ownRowOpen: true)
        tidy.moved(to: Self.path("src/app"), ownRowOpen: false)
        #expect(!tidy.isFolded(src, onScreen: Self.path("src/app"), otherPane: nil))
        // Two moves on, it folds as any other.
        tidy.moved(to: Self.path("x"), ownRowOpen: false)
        tidy.moved(to: Self.path("y"), ownRowOpen: false)
        #expect(tidy.isFolded(src, onScreen: Self.path("y"), otherPane: nil))
    }

    @Test func unfoldingBringsBackTheFoldersKeptOpenInside() {
        var tidy = Self.moved(["src/app/lib", "a", "b"])
        let onScreen = Self.path("b")
        let kept = [Self.path("src"), Self.path("src/app"), Self.path("src/app/lib")]
        tidy.unfold(Self.path("src"), keptOpen: kept)
        for folder in kept { #expect(!tidy.isFolded(folder, onScreen: onScreen, otherPane: nil)) }
    }

    // MARK: Trails

    @Test func aTrailNamesTheFoldersDownToTheOneLastOpenedInside() {
        let tidy = Self.moved(["lighthouse/infra/k8s", "a"])
        #expect(tidy.trail(of: Self.path("lighthouse")) == ["infra", "k8s"])
        #expect(tidy.trail(of: Self.path("lighthouse/infra")) == ["k8s"])
        #expect(tidy.lastInside(Self.path("lighthouse")) == Self.path("lighthouse/infra/k8s"))
        // The folder itself, and one never been in, have no trail.
        #expect(tidy.trail(of: Self.path("lighthouse/infra/k8s")) == nil)
        #expect(tidy.trail(of: Self.path("elsewhere")) == nil)
    }

    @Test func theTopOfTheDiskHasATrailToo() {
        var tidy = TreeTidy()
        tidy.moved(to: "/Applications/Utilities", ownRowOpen: false)
        #expect(tidy.trail(of: "/") == ["Applications", "Utilities"])
    }

    // MARK: Long folders

    private static let children = (1...20).map { path("big/\(String(format: "f%02d", $0))") }

    private static func rows(
        _ tidy: TreeTidy, onScreen: String, other: String? = nil, open: Set<String> = []
    ) -> [TreeTidy.Row] {
        tidy.rows(
            of: path("big"), children: children, onScreen: onScreen, otherPane: other, home: home,
            isOpen: { open.contains($0) })
    }

    @Test func aLongFolderOnTheWayShowsTwoOnEachSideOfThePath() {
        let onScreen = Self.path("big/f10/deep")
        let tidy = TreeTidy()
        #expect(
            Self.rows(tidy, onScreen: onScreen) == [
                .more(count: 7, first: 0), .folder(Self.children[7]), .folder(Self.children[8]),
                .folder(Self.children[9]), .folder(Self.children[10]), .folder(Self.children[11]),
                .more(count: 8, first: 12),
            ])
    }

    @Test func theFolderOnScreenListsAllItsSubfolders() {
        let rows = Self.rows(TreeTidy(), onScreen: Self.path("big"))
        #expect(rows == Self.children.map { .folder($0) })
    }

    /// A folder shown as the folder on screen is (`showing`) lists all its subfolders too, and a long folder on the way
    /// to one takes it in.
    @Test func aFolderShownListsAllAndTheWayToItIsTakenIn() {
        var tidy = TreeTidy()
        tidy.moved(to: Self.path("big/f10"), ownRowOpen: false)
        tidy.moved(to: Self.path("Desktop"), ownRowOpen: false)
        let shownWhole = tidy.rows(
            of: Self.path("big"), children: Self.children, onScreen: Self.path("Desktop"), otherPane: nil,
            showing: [Self.path("big")])
        #expect(shownWhole == Self.children.map { .folder($0) })
        let way = tidy.rows(
            of: Self.path("big"), children: Self.children, onScreen: Self.path("Desktop"), otherPane: nil,
            showing: [Self.path("big/f16")])
        #expect(way.contains(.folder(Self.children[15])))
        #expect(way.first == .more(count: 7, first: 0))
    }

    @Test func nineSubfoldersAreNotLongButTenAre() {
        let nine = Array(Self.children.prefix(9))
        let ten = Array(Self.children.prefix(10))
        let onScreen = Self.path("big/f01")
        let tidy = TreeTidy()
        #expect(
            tidy.rows(of: Self.path("big"), children: nine, onScreen: onScreen, otherPane: nil)
                == nine.map { .folder($0) })
        #expect(
            tidy.rows(of: Self.path("big"), children: ten, onScreen: onScreen, otherPane: nil)
                == [
                    .folder(ten[0]), .folder(ten[1]), .folder(ten[2]), .more(count: 7, first: 3),
                ])
    }

    @Test func aSingleFolderLeftOutIsShownNotCountedAsMore() {
        // f04 is the path: f02…f06 show, f01 alone is shown, f07… are left out.
        let rows = Self.rows(TreeTidy(), onScreen: Self.path("big/f04"))
        #expect(rows.first == .folder(Self.children[0]))
        #expect(rows.contains(.more(count: 14, first: 6)))
    }

    /// The run stretches to take in the folders open in it (folded ones too) and the other pane's way, and stays one
    /// run: one "N more" above it and one below, never one between. A branch you opened never goes behind "N more".
    @Test func theRunStretchesForOpenFoldersAndTheOtherPaneAndStaysWhole() {
        let rows = Self.rows(
            TreeTidy(), onScreen: Self.path("big/f10"), other: Self.children[14] + "/x", open: [Self.children[17]])
        #expect(
            rows == [.more(count: 7, first: 0)] + (7...17).map { .folder(Self.children[$0]) } + [
                .more(count: 2, first: 18)
            ])
    }

    /// The run takes in the way to each folder shown, however many there are: one inside a subfolder, one that is a
    /// subfolder, none for a folder elsewhere or one whose name only starts like a subfolder's.
    @Test func theRunTakesInTheWayToEachFolderShown() {
        var tidy = TreeTidy()
        tidy.moved(to: Self.path("big/f10"), ownRowOpen: false)
        tidy.moved(to: Self.path("Desktop"), ownRowOpen: false)
        let showing = [
            Self.children[4] + "/deep/er", Self.children[13], Self.path("Desktop/x"), Self.path("big/f1"),
            Self.path("big/f19 copy"),
        ]
        let rows = tidy.rows(
            of: Self.path("big"), children: Self.children, onScreen: Self.path("Desktop"), otherPane: nil,
            showing: showing)
        #expect(
            rows == [.more(count: 4, first: 0)] + (4...13).map { .folder(Self.children[$0]) } + [
                .more(count: 6, first: 14)
            ])
    }

    /// A folder of 3,000 with hundreds of folders shown in it lists its run in a time that doesn't grow with each
    /// folder shown: each subfolder is looked up once, not held against every folder shown. Walking a long folder with
    /// the arrows shows each folder stepped on, so the tree drew slower at every step (0.4 s, then over 1 s each).
    @Test func aLongFolderWithHundredsOfFoldersShownListsQuickly() {
        let parent = Self.path("huge")
        let children = (0..<3_000).map { "\(parent)/" + String(format: "project-%04d", $0) }
        let showing = stride(from: 1_000, to: 1_500, by: 1).map { children[$0] + "/src" }
        var tidy = TreeTidy()
        tidy.moved(to: children[1_000], ownRowOpen: false)
        tidy.moved(to: Self.path("Desktop"), ownRowOpen: false)
        let (rows, seconds) = CPUTime.measureThread {
            (0..<10).map { _ in
                tidy.rows(
                    of: parent, children: children, onScreen: Self.path("Desktop"), otherPane: children[2_000] + "/x",
                    showing: showing)
            }
        }
        #expect(rows.allSatisfy { $0 == rows[0] })
        #expect(rows[0].first == .more(count: 998, first: 0))
        #expect(rows[0].last == .more(count: 999, first: 2_001))
        #expect(rows[0].count == 2 + (998...2_000).count)
        // Ten of them take 0.03 s; holding each subfolder against every folder shown took 1.1 s with paths compared
        // as bytes, and longer with them compared as characters.
        #expect(seconds < 0.3)
    }

    /// A closed folder far from the path is left out like the others; an open one isn't.
    @Test func aClosedFolderFarFromThePathIsLeftOutAnOpenOneShows() {
        let rows = Self.rows(TreeTidy(), onScreen: Self.path("big/f10"))
        #expect(!rows.contains(.folder(Self.children[0])))
        #expect(rows.filter { if case .more = $0 { true } else { false } }.count == 2)
        let opened = Self.rows(TreeTidy(), onScreen: Self.path("big/f10"), open: [Self.children[0]])
        #expect(opened.first == .folder(Self.children[0]))
        #expect(opened.filter { if case .more = $0 { true } else { false } }.count == 1)
    }

    /// The home folder lists all its subfolders wherever the tree starts: it is where a person comes back to, and the
    /// folded rows in it are their way back.
    @Test func theHomeFolderIsNeverShortened() {
        let homeChildren = (1...28).map { Self.path(String(format: "h%02d", $0)) }
        let rows = TreeTidy().rows(
            of: Self.home, children: homeChildren, onScreen: Self.path("h14/x"), otherPane: nil, home: Self.home)
        #expect(rows == homeChildren.map { .folder($0) })
    }

    @Test func aLongFolderLeftStaysShortAroundWhereYouWere() {
        var tidy = TreeTidy()
        tidy.moved(to: Self.path("big/f16"), ownRowOpen: false)
        tidy.moved(to: Self.path("other"), ownRowOpen: false)
        let rows = Self.rows(tidy, onScreen: Self.path("other"))
        #expect(rows.contains(.folder(Self.children[15])))
        #expect(rows.contains(.more(count: 13, first: 0)))
        #expect(!rows.contains(.folder(Self.children[0])))
    }

    /// Has the way go to `relative` (in `big`, whose folders are `children`), as a move does.
    private static func enter(_ tidy: inout TreeTidy, _ relative: String, keepingShown: Bool = true) {
        tidy.enterRuns(
            toward: path(relative), keepingShown: keepingShown, children: { $0 == path("big") ? children : nil },
            otherPane: nil,
            isOpen: { _ in false })
    }

    private static func run(_ range: ClosedRange<Int>) -> [TreeTidy.Row] {
        (range.lowerBound > 0 ? [.more(count: range.lowerBound, first: 0)] : [])
            + range.map { .folder(children[$0]) }
            + (range.upperBound < children.count - 1
                ? [.more(count: children.count - 1 - range.upperBound, first: range.upperBound + 1)] : [])
    }

    /// A long folder's run is made around the way in, and stays while the keyboard steps among the folders it shows.
    @Test func aRunStaysWhileTheWayMovesAmongItsFolders() {
        var tidy = TreeTidy()
        Self.enter(&tidy, "big/f10")
        #expect(Self.rows(tidy, onScreen: Self.path("big/f10")) == Self.run(7...11))
        for name in ["f11", "f12", "f08", "f09"] {
            Self.enter(&tidy, "big/\(name)")
            #expect(Self.rows(tidy, onScreen: Self.path("big/\(name)")) == Self.run(7...11), "\(name)")
        }
    }

    /// A click (not a step of the keyboard) shows the folders around the folder clicked: the run is made again.
    @Test func aClickMakesTheRunAgainAroundTheFolder() {
        var tidy = TreeTidy()
        Self.enter(&tidy, "big/f10")
        Self.enter(&tidy, "big/f12", keepingShown: false)
        #expect(Self.rows(tidy, onScreen: Self.path("big/f12")) == Self.run(9...13))
    }

    /// The way to a folder the run doesn't show makes the run again around it; one shown by "N more" joins the run.
    @Test func aFolderOutsideTheRunMakesItAgainAndOneShownJoinsIt() {
        var tidy = TreeTidy()
        Self.enter(&tidy, "big/f10")
        Self.enter(&tidy, "big/f16")
        #expect(Self.rows(tidy, onScreen: Self.path("big/f16")) == Self.run(13...17))
        tidy.reveal(Array(Self.children[18...]))
        Self.enter(&tidy, "big/f20")
        #expect(Self.rows(tidy, onScreen: Self.path("big/f20")) == Self.run(13...19))
        // Closing the folder forgets its run.
        tidy.closed(Self.path("big"))
        Self.enter(&tidy, "big/f05")
        #expect(Self.rows(tidy, onScreen: Self.path("big/f05")) == Self.run(2...6))
    }

    @Test func aLongFolderNeverBeenInShowsInFull() {
        #expect(Self.rows(TreeTidy(), onScreen: Self.path("other")) == Self.children.map { .folder($0) })
    }

    /// "N more" shows what it stands for alone: the other run stays as it was.
    @Test func aMoreRowShowsOnlyItsOwnFolders() {
        var tidy = TreeTidy()
        let onScreen = Self.path("big/f10")
        tidy.reveal(Array(Self.children[0..<7]))
        #expect(
            Self.rows(tidy, onScreen: onScreen)
                == (0...11).map { .folder(Self.children[$0]) } + [.more(count: 8, first: 12)])
    }

    /// What "N more" showed stays while the path moves and leaves, until its folder is closed by hand.
    @Test func whatAMoreRowShowedStaysUntilItsFolderIsClosed() {
        var tidy = TreeTidy()
        tidy.moved(to: Self.path("big/f10"), ownRowOpen: false)
        tidy.reveal(Array(Self.children[12...]))
        tidy.moved(to: Self.path("elsewhere"), ownRowOpen: false)
        #expect(Self.rows(tidy, onScreen: Self.path("elsewhere")).last == .folder(Self.children[19]))
        tidy.closed(Self.path("big"))
        #expect(Self.rows(tidy, onScreen: Self.path("elsewhere")).last == .more(count: 8, first: 12))
    }

    /// Closing another folder hides nothing of this one's.
    @Test func closingAnotherFolderLeavesWhatThisOneShowed() {
        var tidy = TreeTidy()
        tidy.reveal(Array(Self.children[12...]))
        tidy.closed(Self.path("other"))
        tidy.closed(Self.children[3])
        #expect(Self.rows(tidy, onScreen: Self.path("big/f10")).last == .folder(Self.children[19]))
    }

    // MARK: The shape the options give

    private static func shape(_ tidy: TreeTidy, folds: Bool, shortens: Bool, onScreen: String) -> TreeShape {
        tidy.shape(
            folds: folds, shortens: shortens, onScreen: onScreen, otherPane: nil, home: home, isOpen: { _ in false })
    }

    @Test func theShapeFoldsAndShortensOnlyWhileTheirOptionsAreOn() {
        let tidy = Self.moved(["big/f10", "a", "b"])
        let onScreen = Self.path("b")
        let off = Self.shape(tidy, folds: false, shortens: false, onScreen: onScreen)
        #expect(!off.isFolded(Self.path("big")))
        #expect(off.rows(Self.path("big"), Self.children) == Self.children.map { .folder($0) })
        let on = Self.shape(tidy, folds: true, shortens: true, onScreen: onScreen)
        #expect(on.isFolded(Self.path("big")))
        #expect(on.rows(Self.path("big"), Self.children) != Self.children.map { .folder($0) })
    }

    /// A folder with no trail and nothing open inside folds too, drawn as a closed row with no trail: it doesn't stay
    /// open for ever.
    @Test func aFolderWithNoTrailFoldsToo() {
        let tidy = Self.moved(["big/f10", "a", "b"])
        let shape = Self.shape(tidy, folds: true, shortens: false, onScreen: Self.path("b"))
        #expect(shape.isFolded(Self.path("big/f10")))
        #expect(shape.trail(Self.path("big/f10")) == nil)
    }

    // MARK: The presentation

    @Test func aFoldedFolderIsDrawnClosedWithItsTrailAndHidesWhatItKeeps() {
        var nodes = TreeNodes()
        func open(_ path: String, _ children: [String]) {
            var node = TreeNodeState(path: path, name: (path as NSString).lastPathComponent, expanded: true)
            node.loaded = true
            node.childPaths = children
            nodes[path] = node
            for child in children where nodes[child] == nil {
                nodes[child] = TreeNodeState(path: child, name: (child as NSString).lastPathComponent)
            }
        }
        open(Self.home, [Self.path("src"), Self.path("b")])
        open(Self.path("src"), [Self.path("src/app")])
        open(Self.path("src/app"), [])
        let tidy = Self.moved(["src/app", "x", "b"])
        var input = Favorites.PresentationInput(
            favorites: [], favoritesExpanded: false, homePath: Self.home, rootPath: Self.home, nodes: nodes,
            includeFavorites: false)
        input.shape = Self.shape(tidy, folds: true, shortens: false, onScreen: Self.path("b"))
        let presentation = Favorites.presentation(input)
        let src = presentation.items[.filesystem(Self.path("src"))]
        #expect(src?.folded == true)
        #expect(src?.expanded == false)
        #expect(src?.trail == ["app"])
        #expect(!presentation.visibleItemIDs.contains(.filesystem(Self.path("src/app"))))
        // The top of the tree never folds.
        #expect(presentation.items[.filesystem(Self.home)]?.folded == false)
    }

    @Test func aMoreRowStandsForTheFoldersLeftOut() {
        var nodes = TreeNodes()
        var big = TreeNodeState(path: Self.path("big"), name: "big", expanded: true)
        big.loaded = true
        big.childPaths = Self.children
        nodes[Self.path("big")] = big
        for child in Self.children {
            nodes[child] = TreeNodeState(path: child, name: (child as NSString).lastPathComponent)
        }
        nodes[Self.home] = TreeNodeState(
            path: Self.home, name: "demo", expanded: true, loaded: true, childPaths: [Self.path("big")])
        var input = Favorites.PresentationInput(
            favorites: [], favoritesExpanded: false, homePath: Self.home, rootPath: Self.home, nodes: nodes,
            includeFavorites: false)
        input.shape = Self.shape(TreeTidy(), folds: false, shortens: true, onScreen: Self.path("big/f10/deep"))
        let presentation = Favorites.presentation(input)
        let more = presentation.items[.more(parent: Self.path("big"), first: 0)]
        #expect(more?.kind == .more)
        #expect(more?.moreCount == 7)
        #expect(more?.label == "7 more")
        #expect(more?.path == nil)
        // The top of the tree lists all its folders, however many: they are where a person goes from.
        input.rootPath = Self.path("big")
        #expect(!Favorites.presentation(input).visibleItemIDs.contains { $0.isMore })
    }

    /// A folded row whose name is clicked opens its folder and stays folded, keeping its trail: the way back to where
    /// you were inside it isn't lost by opening the folder itself.
    @Test func theFolderOnScreenFoldedKeepsItsTrail() {
        var tidy = Self.moved(["src/app", "a", "b"])
        let src = Self.path("src")
        tidy.moved(to: src, ownRowOpen: false)
        let shape = Self.shape(tidy, folds: true, shortens: false, onScreen: src)
        #expect(shape.isFolded(src))
        #expect(shape.trail(src) == ["app"])
        #expect(shape.trail(Self.path("a")) == nil)
    }

    @Test func aMoreRowsIdentityReadsBack() {
        let id = TreeItemID.more(parent: "/Users/demo/a:b", first: 12)
        #expect(id.rawValue == "more:12:/Users/demo/a:b")
        #expect(TreeItemID(rawValue: id.rawValue) == id)
        #expect(id.isMore)
        #expect(id.path == nil)
        #expect(!id.isHeading)
    }
}
