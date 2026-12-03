// Typing in the folder tree filters it: which rows the filter keeps, how they are drawn, and which it selects
import FTFoundation
import Foundation
import Testing

struct TreeFilterTests {
    private static let home = "/Users/demo"
    private static func path(_ relative: String) -> String { relative.isEmpty ? home : "\(home)/\(relative)" }
    private static func id(_ relative: String) -> TreeItemID { .filesystem(path(relative)) }

    /// Home with Desktop, Documents (Taxes, 2024 and 2025 inside, open), docs, src (app, lib, Notes, open) and Café
    /// (spelled with a decomposed accent); `folded` folds Documents, `more` stands in for `src`'s last two folders.
    private static func tree(
        folded: Bool = false, more: Bool = false, favorites: [String] = [], integrated: Bool = false
    ) -> TreePresentation {
        var nodes = TreeNodes()
        func add(_ relative: String, _ children: [String], expanded: Bool) {
            let full = path(relative)
            var node = TreeNodeState(path: full, expanded: expanded)
            node.loaded = true
            node.childPaths = children.map { "\(full)/\($0)" }
            nodes[full] = node
            for child in children where nodes["\(full)/\(child)"] == nil {
                nodes["\(full)/\(child)"] = TreeNodeState(path: "\(full)/\(child)", expanded: false)
            }
        }
        add("", ["Desktop", "Documents", "docs", "src", "Cafe\u{301}"], expanded: true)
        add("Documents", ["Taxes"], expanded: true)
        add("Documents/Taxes", ["2024", "2025"], expanded: true)
        add("src", ["app", "lib", "Notes"], expanded: true)
        var input = Favorites.PresentationInput(
            favorites: favorites.map { FavoritePreference(path: $0, icon: .folder) }, favoritesExpanded: true,
            homePath: home, rootPath: home, nodes: nodes, includeFavorites: integrated,
            locations: integrated ? [SidebarLocation(path: home, label: "demo", icon: .home)] : [])
        if folded || more {
            let documents = path("Documents")
            let src = path("src")
            input.shape = TreeShape(
                isFolded: { folded && TreePaths.same($0, documents) },
                trail: { TreePaths.same($0, documents) ? ["Taxes", "2025"] : nil },
                rows: { parent, children in
                    guard more, TreePaths.same(parent, src) else { return children.map { .folder($0) } }
                    return [.folder(children[0]), .more(count: 2, first: 1)]
                })
        }
        return Favorites.presentation(input)
    }

    private static func labels(_ presentation: TreePresentation) -> [String] {
        presentation.visibleItems.map { item in
            String(repeating: " ", count: item.depth) + (item.isFilterContext ? "·" : "") + item.label
        }
    }

    // MARK: What is kept

    @Test func fuzzyKeepsTheNamesWithTheLettersInOrderAndTheRowsAboveThem() {
        let shown = TreeFilter.presentation(Self.tree(), query: "tx", mode: .fuzzy, onScreen: "")
        #expect(Self.labels(shown) == ["·demo", " ·Documents", "  Taxes"])
        // The rows above a match are drawn open; the match, with nothing kept under it, closed.
        #expect(shown.items[Self.id("Documents")]?.expanded == true)
        #expect(shown.items[Self.id("Documents/Taxes")]?.expanded == false)
        #expect(shown.items[Self.id("Documents/Taxes")]?.marks == [.init(start: 0, end: 1), .init(start: 2, end: 3)])
    }

    @Test func containsKeepsTheLettersSideBySideOnly() {
        #expect(Self.labels(TreeFilter.presentation(Self.tree(), query: "tx", mode: .contains, onScreen: "")).isEmpty)
        let shown = TreeFilter.presentation(Self.tree(), query: "ax", mode: .contains, onScreen: "")
        #expect(Self.labels(shown) == ["·demo", " ·Documents", "  Taxes"])
        #expect(shown.items[Self.id("Documents/Taxes")]?.marks == [.init(start: 1, end: 3)])
    }

    @Test func aRowThatMatchesIsNotDimmedThoughRowsUnderItMatchToo() {
        let shown = TreeFilter.presentation(Self.tree(), query: "doc", mode: .contains, onScreen: "")
        #expect(Self.labels(shown) == ["·demo", " Documents", " docs"])
        #expect(shown.items[Self.id("Documents")]?.isFilterContext == false)
    }

    @Test func theWayToTheFolderOnScreenIsKeptDimmed() {
        let shown = TreeFilter.presentation(
            Self.tree(), query: "desk", mode: .fuzzy, onScreen: Self.path("src/lib"))
        #expect(Self.labels(shown) == ["·demo", " Desktop", " ·src", "  ·lib"])
    }

    @Test func nothingIsShownWhenNothingMatchesNotEvenTheWayToTheFolderOnScreen() {
        #expect(
            TreeFilter.presentation(Self.tree(), query: "zzz", mode: .fuzzy, onScreen: Self.path("src/lib"))
                .visibleItemIDs.isEmpty)
        #expect(TreeFilter.presentation(Self.tree(), query: "", mode: .fuzzy, onScreen: "").visibleItemIDs.isEmpty)
    }

    @Test func aFoldedRowMatchesByItsNameAloneAndNothingInItIsLookedIn() {
        let folded = Self.tree(folded: true)
        #expect(TreeFilter.presentation(folded, query: "2025", mode: .contains, onScreen: "").visibleItemIDs.isEmpty)
        #expect(TreeFilter.presentation(folded, query: "taxes", mode: .contains, onScreen: "").visibleItemIDs.isEmpty)
        let shown = TreeFilter.presentation(folded, query: "docu", mode: .contains, onScreen: "")
        #expect(Self.labels(shown) == ["·demo", " Documents"])
        // Still folded, drawn closed, and without its trail: the filter opens nothing a trail would go to.
        let item = shown.items[Self.id("Documents")]
        #expect(item?.folded == true)
        #expect(item?.expanded == false)
        #expect(item?.trail == nil)
    }

    @Test func aMoreRowIsNeverKeptAndWhatItStandsForIsLookedInOnlyWhenListed() {
        // The model lists long folders whole while filtering; a "N more" left in the rows is passed by.
        let short = TreeFilter.presentation(Self.tree(more: true), query: "lib", mode: .contains, onScreen: "")
        #expect(short.visibleItemIDs.isEmpty)
        let more = TreeFilter.presentation(Self.tree(more: true), query: "a", mode: .contains, onScreen: "")
        #expect(!more.visibleItemIDs.contains { $0.isMore })
        let whole = TreeFilter.presentation(Self.tree(), query: "lib", mode: .contains, onScreen: "")
        #expect(Self.labels(whole) == ["·demo", " ·src", "  lib"])
    }

    @Test func favoritesAndPlacesMatchByTheirLabelsUnderTheirHeadings() {
        let tree = Self.tree(favorites: [Self.path("Desktop"), Self.path("src")], integrated: true)
        let shown = TreeFilter.presentation(tree, query: "desk", mode: .contains, onScreen: "")
        #expect(Self.labels(shown) == ["Favorites", " Desktop", "·demo", " Desktop"])
        // A heading is no match, and is not dimmed: it only stands over its rows.
        #expect(shown.items[.favoritesRoot]?.isFilterContext == false)
        #expect(TreeFilter.presentation(tree, query: "favor", mode: .contains, onScreen: "").visibleItemIDs.isEmpty)
        #expect(TreeFilter.presentation(tree, query: "locat", mode: .contains, onScreen: "").visibleItemIDs.isEmpty)
        let place = TreeFilter.presentation(tree, query: "dem", mode: .contains, onScreen: "")
        #expect(place.visibleItemIDs.contains(.location(Self.home)))
        #expect(TreeFilter.steps(in: place).allSatisfy { !$0.isHeading })
    }

    @Test func aPlainLetterFindsItsAccentedFormsHoweverTheNameStoresThem() {
        let shown = TreeFilter.presentation(Self.tree(), query: "cafe", mode: .contains, onScreen: "")
        #expect(shown.visibleItemIDs.contains(Self.id("Cafe\u{301}")))
        let accented = TreeFilter.presentation(Self.tree(), query: "caf\u{E9}", mode: .contains, onScreen: "")
        #expect(accented.visibleItemIDs.contains(Self.id("Cafe\u{301}")))
    }

    @Test func theMatchesAreTheRowsWithMarks() {
        let shown = TreeFilter.presentation(Self.tree(), query: "doc", mode: .contains, onScreen: Self.path("src/app"))
        #expect(TreeFilter.matches(in: shown) == [Self.id("Documents"), Self.id("docs")])
        #expect(TreeFilter.steps(in: shown).count == 5)
    }

    // MARK: What is selected

    private static func select(
        _ query: String, _ mode: NameMatchMode = .fuzzy, from: String?, in tree: TreePresentation = tree()
    ) -> TreeItemID? {
        let shown = TreeFilter.presentation(tree, query: query, mode: mode, onScreen: "")
        return TreeFilter.selection(
            in: shown, query: query, mode: mode, from: from.map(id), order: tree.visibleItemIDs)
    }

    @Test func aNameThatStartsWithTheTextComesBeforeOneThatHoldsItAndThatBeforeAFit() {
        // "s": src starts with it, though Desktop, which holds it, comes first.
        #expect(Self.select("s", from: "") == Self.id("src"))
        // "es" from Documents, whose letters only fit: Taxes, after it, holds it.
        #expect(Self.select("es", from: "Documents") == Self.id("Documents/Taxes"))
        // Nothing holds "dsk": the name it fits.
        #expect(Self.select("dsk", from: "") == Self.id("Desktop"))
    }

    @Test func theNearestMatchFromTheRowTheKeyboardIsOnComesFirst() {
        // Documents and docs both start with "doc": from Desktop, Documents; from Taxes, docs; from src, round to
        // Documents.
        #expect(Self.select("doc", from: "Desktop") == Self.id("Documents"))
        #expect(Self.select("doc", from: "Documents/Taxes") == Self.id("docs"))
        #expect(Self.select("doc", from: "src") == Self.id("Documents"))
        // The row it is on comes first itself: a longer text stays on it while it matches.
        #expect(Self.select("docs", from: "docs") == Self.id("docs"))
        #expect(Self.select("doc", from: "docs") == Self.id("docs"))
    }

    @Test func nothingIsSelectedWhenNothingMatches() {
        #expect(Self.select("zzz", from: "src") == nil)
    }
}
