// The filter bar's choices: names added, values chosen in its menus, the folder rule, and the menus' counts
import Foundation
import Testing

@testable import FTFoundation

struct PaneFiltersTests {
    private static let today = EntryGroupKey(group: EntryGroup(id: "today", title: "Today"), rank: .number(300))
    private static let older = EntryGroupKey(group: EntryGroup(id: "month-3", title: "March"), rank: .number(100))

    private static func item(
        _ name: String, folder: Bool = false, tags: [String] = [], category: FileCategory = .pictures,
        today: Bool = true
    ) -> FilterFacts {
        let ext = folder ? nil : String(name.split(separator: ".").last ?? "")
        return FilterFacts(
            name: name, isFolder: folder, tags: tags.map(FilterValue.tag),
            category: .category(folder ? .folders : category), date: .date(today ? Self.today : Self.older),
            fileExtension: ext.map(FilterValue.fileExtension))
    }

    private let items = [
        item("Exports", folder: true, tags: ["Green"]),
        item("Receipts", folder: true),
        item("IMG_1.CR3", tags: ["Green"]),
        item("IMG_2.CR3", tags: ["Red"]),
        item("IMG_3.HEIC", tags: ["Green", "Print"], today: false),
        item("itinerary.pdf", tags: ["Orange"], category: .pdfs),
        item("notes.md", category: .text, today: false),
    ]

    private func kept(_ filters: PaneFilters) -> [String] {
        filters.filter(items, facts: { $0 }).map(\.name)
    }

    private func shown(_ configure: (inout PaneFilters) -> Void) -> PaneFilters {
        var filters = PaneFilters(isShown: true)
        configure(&filters)
        return filters
    }

    @Test func nothingChosenKeepsEverything() {
        #expect(kept(PaneFilters(isShown: true)) == items.map(\.name))
    }

    @Test func hiddenFiltersFilterNothingButAreKept() {
        var filters = shown { $0.toggle(FilterValue.tag("Green").id, in: .tags) }
        filters.isShown = false
        #expect(kept(filters) == items.map(\.name))
        #expect(filters.hasChoices)
        #expect(!filters.isFiltering)
    }

    @Test func valuesInAMenuAreOrAndMenusAreAnd() {
        let filters = shown {
            $0.toggle(FilterValue.tag("Green").id, in: .tags)
            $0.toggle(FilterValue.tag("Red").id, in: .tags)
            $0.toggle(FilterValue.fileExtension("cr3").id, in: .fileExtension)
        }
        // Folders are filtered as files are: a folder has no extension, so CR3 hides them.
        #expect(kept(filters) == ["IMG_1.CR3", "IMG_2.CR3"])
    }

    @Test func noTagsIsAValue() {
        let filters = shown { $0.toggle(FilterValue.noTags.id, in: .tags) }
        // The green folder goes with the tagged files; the untagged one stays.
        #expect(kept(filters) == ["Receipts", "notes.md"])
    }

    @Test func aTagIsItsNameCaseAside() {
        #expect(FilterValue.tag("green").id == FilterValue.tag("Green").id)
    }

    @Test func kindWithoutFoldersHidesThem() {
        let filters = shown { $0.toggle(FilterValue.category(.pictures).id, in: .category) }
        #expect(kept(filters) == ["IMG_1.CR3", "IMG_2.CR3", "IMG_3.HEIC"])
    }

    @Test func kindFoldersFiltersFoldersByTagsAndDate() {
        let filters = shown {
            $0.toggle(FilterValue.category(.folders).id, in: .category)
            $0.toggle(FilterValue.tag("Green").id, in: .tags)
        }
        #expect(kept(filters) == ["Exports"])
    }

    @Test func aNameAppliesToFoldersToo() {
        // "rts" has its letters in order in both folders' names and in no file's.
        let filters = shown { $0.names = [NameFilter(text: "rts", mode: .fuzzy)] }
        #expect(kept(filters) == ["Exports", "Receipts"])
    }

    @Test func aNameCanExclude() {
        let filters = shown { $0.names = [NameFilter(text: "img", mode: .contains, excludes: true)] }
        #expect(kept(filters) == ["Exports", "Receipts", "itinerary.pdf", "notes.md"])
    }

    @Test func everyNameMustHold() {
        let filters = shown {
            $0.names = [NameFilter(text: "img", mode: .fuzzy), NameFilter(text: "heic", mode: .contains)]
        }
        #expect(kept(filters) == ["IMG_3.HEIC"])
    }

    @Test func toggleTakesAValueOffAndDropsAnEmptyMenu() {
        var filters = PaneFilters(isShown: true)
        let id = FilterValue.tag("Green").id
        filters.toggle(id, in: .tags)
        #expect(filters.isChosen(id, in: .tags))
        filters.toggle(id, in: .tags)
        #expect(!filters.hasChoices)
        #expect(filters.chosen[.tags] == nil)
    }

    @Test func clearEmptiesButKeepsTheBarShown() {
        var filters = shown {
            $0.names = [NameFilter(text: "a", mode: .fuzzy)]
            $0.toggle(FilterValue.noTags.id, in: .tags)
        }
        filters.clear()
        #expect(!filters.hasChoices)
        #expect(filters.isShown)
    }

    // MARK: Menus

    @Test func tagsMenuListsOwnTagsThenColorsThenNoTags() {
        let rows = PaneFilters(isShown: true).menu(.tags, items: items)
        #expect(rows.map(\.value.title) == ["Print", "Red", "Orange", "Green", "No Tags"])
    }

    @Test func countsIncludeFolders() {
        let rows = PaneFilters(isShown: true).menu(.tags, items: items)
        let green = rows.first { $0.value.title == "Green" }
        // Two green files and the green folder: what choosing Green leaves on screen.
        #expect(green?.count == 3)
        #expect(shown { $0.toggle(FilterValue.tag("Green").id, in: .tags) }.filter(items, facts: { $0 }).count == 3)
        let withFolders = shown { $0.toggle(FilterValue.category(.folders).id, in: .category) }
        #expect(withFolders.menu(.tags, items: items).first { $0.value.title == "Green" }?.count == 1)
    }

    // Kind's Folders counts the folders choosing it would leave: with Green chosen, the green one.
    @Test func kindsFoldersCountsWhatTagsAndDateLeave() {
        let filters = shown { $0.toggle(FilterValue.tag("Green").id, in: .tags) }
        #expect(filters.menu(.category, items: items).first { $0.value.title == "Folders" }?.count == 1)
        #expect(
            PaneFilters(isShown: true).menu(.category, items: items).first { $0.value.title == "Folders" }?.count == 2)
    }

    @Test func countsApplyTheOtherMenusButNotTheirOwn() {
        let filters = shown {
            $0.toggle(FilterValue.tag("Green").id, in: .tags)
            $0.toggle(FilterValue.category(.pictures).id, in: .category)
        }
        let tags = filters.menu(.tags, items: items)
        #expect(tags.first { $0.value.title == "Red" }?.count == 1)
        #expect(tags.first { $0.value.title == "Orange" }?.count == 0)
        #expect(tags.first { $0.value.title == "Green" }?.isChosen == true)
        let kinds = filters.menu(.category, items: items)
        #expect(kinds.map(\.value.title) == ["Folders", "Pictures", "PDFs", "Text"])
        #expect(kinds.first { $0.value.title == "Pictures" }?.count == 2)
    }

    @Test func aChosenValueNoItemHasIsListedLast() {
        let filters = shown { $0.toggle(FilterValue.tag("Paid").id, in: .tags) }
        let rows = filters.menu(.tags, items: items, titles: [FilterValue.tag("Paid").id: "Paid"])
        #expect(rows.last == FilterMenuRow(value: rows.last!.value, count: 0, isChosen: true, isMissing: true))
        #expect(rows.last?.value.title == "Paid")
    }

    @Test func datesNewestFirstAndExtensionsAToZ() {
        let filters = PaneFilters(isShown: true)
        #expect(filters.menu(.date, items: items).map(\.value.title) == ["Today", "March"])
        #expect(filters.menu(.fileExtension, items: items).map(\.value.title) == ["cr3", "heic", "md", "pdf"])
    }

    @Test func savedAndReadBack() throws {
        let filters = shown {
            $0.names = [NameFilter(text: "img", mode: .contains, excludes: true)]
            $0.toggle(FilterValue.tag("Green").id, in: .tags)
        }
        let data = try JSONEncoder().encode(filters)
        #expect(try JSONDecoder().decode(PaneFilters.self, from: data) == filters)
    }

    // Category is saved as "kind", as it was before Kind came to mean what the system calls an item: a filter saved
    // then reads back as the same category, Folders among them.
    @Test func aCategoryIsSavedAsItWasBefore() throws {
        let saved = #"{"isShown": true, "names": [], "chosen": {"kind": ["kind:pictures", "kind:folders"]}}"#
        let read = try JSONDecoder().decode(PaneFilters.self, from: Data(saved.utf8))
        #expect(read.chosen[.category] == [FilterValue.category(.pictures).id, FilterValue.category(.folders).id])
        let written = String(decoding: try JSONEncoder().encode(read), as: UTF8.self)
        #expect(written.contains(#""kind":["kind:pictures","kind:folders"]"#))
        #expect(FilterGroup.category.title == "Category")
    }
}

extension PaneFiltersTests {
    // A name typed changes the counts, never which values a menu lists.
    @Test func itemsLeftOutOfTheCountsStillGiveTheirValues() {
        let counted = items.map { $0.name.hasPrefix("IMG") }
        let rows = PaneFilters(isShown: true).menu(.category, items: items, counted: counted)
        #expect(rows.map(\.value.title) == ["Folders", "Pictures", "PDFs", "Text"])
        #expect(rows.map(\.count) == [0, 3, 0, 0])
    }
}

// Saved with a tab, a second pane and a tab view, and read back from a file that may be damaged.
extension PaneFiltersTests {
    private static func node(_ json: String) throws -> JSONNode {
        try JSONDecoder().decode(JSONNode.self, from: Data(json.utf8))
    }

    @Test func theMenusAreSavedAsAnObject() throws {
        var filters = PaneFilters(isShown: true)
        filters.toggle(FilterValue.fileExtension("cr3").id, in: .fileExtension)
        let json = String(decoding: try JSONEncoder().encode(filters), as: UTF8.self)
        #expect(json.contains(#""chosen":{"fileExtension":["ext:cr3"]}"#))
        #expect(PaneFilters.sanitize(try JSONDecoder().decode(JSONNode.self, from: Data(json.utf8))) == filters)
    }

    @Test func aDamagedRecordKeepsWhatMakesSense() throws {
        let read = PaneFilters.sanitize(
            try Self.node(
                """
                {"isShown": "yes", "names": [{"text": ""}, {"text": "img", "mode": "odd"}, 3,
                 {"text": "copy", "mode": "contains", "excludes": true}],
                 "chosen": {"tags": ["tag:green", "kind:pictures", "tag:green", 7], "colour": ["tag:red"],
                 "kind": "kind:pictures"}}
                """))
        #expect(
            read
                == PaneFilters(
                    isShown: false,
                    names: [
                        NameFilter(text: "img", mode: .fuzzy),
                        NameFilter(text: "copy", mode: .contains, excludes: true),
                    ],
                    chosen: [.tags: ["tag:green"]]))
        // Hidden with nothing chosen is nothing to keep; not a record is none.
        #expect(PaneFilters.sanitize(try Self.node(#"{"isShown": false, "chosen": {"tags": []}}"#)) == nil)
        #expect(PaneFilters.sanitize(try Self.node("[1]")) == nil)
        // A tab view keeps an empty bar, to take a pane's filters off.
        #expect(PaneFilters.keeps(try Self.node("{}")) == PaneFilters())
        #expect(PaneFilters.keeps(nil) == nil)
    }

    @Test func aLongListIsReadBackOnlyInPart() throws {
        let ids = (0..<150).map { "\"tag:t\($0)\"" }.joined(separator: ",")
        let names = (0..<150).map { #"{"text": "n\#($0)"}"# }.joined(separator: ",")
        let read = PaneFilters.sanitize(try Self.node(#"{"names": [\#(names)], "chosen": {"tags": [\#(ids)]}}"#))
        #expect(read?.names.count == PaneFilters.savedLimit)
        #expect(read?.chosenIDs(.tags).count == PaneFilters.savedLimit)
    }

    @Test func aSavedTabAndItsSecondPaneKeepTheirBars() throws {
        var first = PaneFilters(isShown: true, names: [NameFilter(text: "scr", mode: .contains)])
        first.toggle(FilterValue.category(.pictures).id, in: .category)
        let second = PaneFilters(isShown: true)
        let pane = OpenPanePreference(
            path: "/Users/demo/Desk", viewMode: .details, searchViewMode: .details, sortBy: .name,
            sortDirection: .asc, includeHidden: false, foldersFirst: true, filters: second)
        let tab = OpenTabPreference(
            path: "/Users/demo", treeRootPath: "/Users/demo", favoritePath: nil, viewMode: .details,
            searchViewMode: .details, sortBy: .name, sortDirection: .asc, includeHidden: false, foldersFirst: true,
            favoritesExpanded: true, locationsExpanded: true, secondPane: pane, filters: first)
        let read = PreferencesSanitizer.openTabs(
            try JSONDecoder().decode(JSONNode.self, from: try JSONEncoder().encode([tab])), includeHidden: false,
            foldersFirst: true, favoritesExpanded: true, locationsExpanded: true)
        #expect(read.first?.filters == first)
        #expect(read.first?.secondPane?.filters == second)
        // A bar never shown and empty isn't written; a window from the tab starts without one.
        let plain = OpenTabPreference(
            path: "/Users/demo", treeRootPath: nil, favoritePath: nil, viewMode: .details, searchViewMode: .details,
            sortBy: .name, sortDirection: .asc, includeHidden: false, foldersFirst: true, favoritesExpanded: true,
            locationsExpanded: true, filters: PaneFilters())
        #expect(plain.filters == nil)
        #expect(tab.activePaneAlone.filters == nil)
    }

    @Test func aTabViewKeepsTheBarWhole() throws {
        var filters = PaneFilters(isShown: false)
        filters.toggle(FilterValue.tag("Green").id, in: .tags)
        let keeps = PaneKeeps(filters: filters)
        #expect(!keeps.isEmpty)
        let read = try JSONDecoder().decode(PaneKeeps.self, from: try JSONEncoder().encode(keeps))
        #expect(read.filters == filters)
        let emptyBar = try JSONEncoder().encode(PaneKeeps(filters: PaneFilters()))
        let empty = try JSONDecoder().decode(PaneKeeps.self, from: emptyBar)
        #expect(empty.filters == PaneFilters())
        #expect(filters.summary == "hidden, 1 tag")
        #expect(
            PaneFilters(isShown: true, names: [NameFilter(text: "a", mode: .fuzzy)], chosen: [.date: ["date:today"]])
                .summary == "shown, 1 name, 1 date")
    }

    // The Rating menu: a picture with stars is in every "or More" up to its own, so a value chosen keeps the pictures
    // of at least its stars; Unrated and Rejected keep their own; folders and other files have no rating and go while
    // a rating is chosen. The menu lists what the pictures here have, in order, counted.
    @Test func theRatingMenuKeepsAtLeastItsStars() {
        func picture(_ name: String, _ rating: XMPRating?) -> FilterFacts {
            var facts = Self.item(name)
            facts.rating = FilterValue.ratings(rating)
            return facts
        }
        let shoot = [
            picture("a.ARW", .stars(5)), picture("b.ARW", .stars(3)), picture("c.ARW", .stars(1)),
            picture("d.ARW", nil), picture("e.ARW", .rejected), Self.item("Exports", folder: true),
            Self.item("notes.md", category: .text),
        ]
        var filters = PaneFilters(isShown: true)
        let rows = filters.menu(.rating, items: shoot)
        #expect(
            rows.map(\.value.title) == [
                "Unrated", "\u{2605} or More", "\u{2605}\u{2605} or More", "\u{2605}\u{2605}\u{2605} or More",
                "\u{2605}\u{2605}\u{2605}\u{2605} or More", "\u{2605}\u{2605}\u{2605}\u{2605}\u{2605}", "Rejected",
            ])
        #expect(rows.map(\.count) == [1, 3, 2, 2, 1, 1, 1])
        func kept() -> [String] { filters.filter(shoot, facts: { $0 }).map(\.name) }
        filters.toggle(FilterValue.rating(atLeast: 3).id, in: .rating)
        #expect(kept() == ["a.ARW", "b.ARW"])
        // A second value in the menu is OR: Rejected too.
        filters.toggle(FilterValue.rejected.id, in: .rating)
        #expect(kept() == ["a.ARW", "b.ARW", "e.ARW"])
        filters.clear()
        filters.toggle(FilterValue.unrated.id, in: .rating)
        #expect(kept() == ["d.ARW"])
        // Saved and read back, the choice keeps; a value of another menu's under Rating doesn't.
        filters.toggle("tag:red", in: .rating)
        let saved = PaneFilters.sanitize(
            .object([
                "isShown": .bool(true),
                "chosen": .object(["rating": .array([.string("rating:none"), .string("tag:red")])]),
            ]))
        #expect(saved?.chosenIDs(.rating) == ["rating:none"])
        #expect(PaneFilters(isShown: true, chosen: [.rating: ["rating:3"]]).summary == "shown, 1 rating")
    }

    // The Rating menu lists its choices whatever the pictures' ratings, as the Tags menu lists its tags, in their
    // order: before any rating is read, every one is there; and a choice brought from another folder keeps its title.
    @Test func theRatingMenuListsItsChoicesBeforeAnyIsRead() {
        var unread = Self.item("a.jpg")
        unread.rating = []
        let rows = PaneFilters().menu(.rating, items: [unread], listing: FilterValue.ratingChoices)
        #expect(
            rows.map(\.value.title) == [
                "Unrated", "★ or More", "★★ or More", "★★★ or More", "★★★★ or More", "★★★★★", "Rejected",
            ])
        #expect(rows.allSatisfy { $0.count == 0 && !$0.isMissing && $0.countKnown })
        #expect(PaneFilters.fallbackTitle("rating:3") == "★★★ or More")
        #expect(PaneFilters.fallbackTitle("rating:none") == "Unrated")
        #expect(PaneFilters.fallbackTitle("rating:rejected") == "Rejected")
        #expect(PaneFilters.fallbackTitle("kind:pdf") == "Pdf")
    }
}
