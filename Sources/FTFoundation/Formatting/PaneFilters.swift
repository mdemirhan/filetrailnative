import Foundation

/// A name kept as one of the pane's filters (Add to Filters): its text, how it matches, and whether it keeps the names
/// it matches or the others ("Doesn't match").
public struct NameFilter: Codable, Equatable, Hashable, Sendable {
    public var text: String
    public var mode: NameMatchMode
    /// Keeps the names it doesn't match instead: to hide every "copy", or `._` files.
    public var excludes: Bool

    public init(text: String, mode: NameMatchMode, excludes: Bool = false) {
        self.text = text
        self.mode = mode
        self.excludes = excludes
    }

    /// "Name is “img”", "Name isn’t “copy” (contains)": what the bar's chip and the Names menu say.
    public var title: String {
        let verb = excludes ? "isn’t" : "is"
        let how = mode == .contains ? " (contains)" : ""
        return "Name \(verb) “\(text)”\(how)"
    }
}

/// A group of the filter bar's menus.
/// Saved as a JSON object's keys, so `chosen` reads as `{"tags": [...]}`: Category is saved as "kind", as it was
/// named before Kind came to mean what the system calls an item.
public enum FilterGroup: String, CaseIterable, Codable, CodingKeyRepresentable, Hashable, Sendable {
    case tags
    /// A picture's rating, as its XMP says (the owner, 2026-12-03: "add the filter, no sort or group"), beside Tags,
    /// the other menu culling is done by.
    case rating
    case category = "kind"
    case date, fileExtension

    /// What one value of the group is called in a count: "2 tags".
    var countedWord: String {
        switch self {
        case .tags: "tag"
        case .category: "category"
        case .date: "date"
        case .fileExtension: "extension"
        case .rating: "rating"
        }
    }

    /// The start every id of the group's values has.
    var idPrefix: String {
        switch self {
        case .tags: "tag:"
        case .category: "kind:"
        case .date: "date:"
        case .fileExtension: "ext:"
        case .rating: "rating:"
        }
    }

    /// The menu's title while nothing in it is chosen.
    public var title: String {
        switch self {
        case .tags: "Tags"
        case .category: "Category"
        case .date: "Date"
        case .fileExtension: "Extension"
        case .rating: "Rating"
        }
    }
}

/// One value of a group as an item has it: what is kept when it is chosen (`id`), what the menu says (`title`), and
/// where it goes in the menu (`rank`, smaller first).
public struct FilterValue: Hashable, Sendable {
    public var id: String
    public var title: String
    public var rank: [Double]

    public init(id: String, title: String, rank: [Double]) {
        self.id = id
        self.title = title
        self.rank = rank
    }

    // MARK: The values the app gives each group

    /// A group's value left unread for a pass that doesn't ask it: no menu lists it, and nothing chosen is it.
    public static let unread = FilterValue(id: "", title: "", rank: [])

    /// The value of an item without tags.
    public static let noTags = FilterValue(id: "tag:none", title: "No Tags", rank: [3])
    /// Finder's color tags, in the order of its row of colors.
    public static let colorTagNames = ["Red", "Orange", "Yellow", "Green", "Blue", "Purple", "Gray"]

    /// A tag by its name: one's own tags first, A to Z, then the seven colors in the color row's order, as Tags…
    /// lists them; a tag is its name, case aside.
    public static func tag(_ name: String) -> FilterValue {
        let key = name.lowercased()
        if let color = colorTagNames.firstIndex(where: { $0.lowercased() == key }) {
            return FilterValue(id: FilterGroup.tags.idPrefix + key, title: name, rank: [2, Double(color)])
        }
        return FilterValue(id: FilterGroup.tags.idPrefix + key, title: name, rank: [1])
    }

    /// An item's category (`FileCategory`): Folders first, then the others in their order, Other last.
    public static func category(_ category: FileCategory) -> FilterValue {
        let position = FileCategory.allCases.firstIndex(of: category) ?? FileCategory.allCases.count
        return FilterValue(
            id: FilterGroup.category.idPrefix + category.rawValue, title: category.title,
            rank: category == .folders ? [0] : [1, Double(position)])
    }

    /// A date group, as Group By's (Today, Previous 7 Days, a month, a year): the newest first, no date last.
    public static func date(_ key: EntryGroupKey) -> FilterValue {
        let newest: Double
        switch key.rank {
        case .number(let value): newest = -Double(value)
        case .text: newest = 0
        }
        return FilterValue(
            id: FilterGroup.date.idPrefix + key.group.id, title: key.group.title, rank: [key.isLast ? 1 : 0, newest])
    }

    /// A picture without a rating.
    public static let unrated = FilterValue(id: "rating:none", title: "Unrated", rank: [0])
    /// A picture another app rejected.
    public static let rejected = FilterValue(id: "rating:rejected", title: "Rejected", rank: [2])

    /// "★★★ or More": the pictures with at least `stars` stars; five is "★★★★★".
    public static func rating(atLeast stars: Int) -> FilterValue {
        let marks = String(repeating: "\u{2605}", count: stars)
        return FilterValue(
            id: FilterGroup.rating.idPrefix + "\(stars)", title: stars >= 5 ? marks : "\(marks) or More",
            rank: [1, Double(stars)])
    }

    /// A picture's values in the Rating menu: one with four stars is in "★ or More" to "★★★★ or More", so a value
    /// chosen keeps every picture of at least its stars; Rejected and Unrated their own.
    /// The Rating menu's choices, listed whatever the pictures' ratings, as the Tags menu lists its tags: Unrated,
    /// ★ or More to ★★★★★, Rejected.
    public static let ratingChoices: [FilterValue] = [unrated] + (1...5).map(rating(atLeast:)) + [rejected]

    public static func ratings(_ rating: XMPRating?) -> [FilterValue] {
        switch rating {
        case nil: [unrated]
        case .rejected?: [rejected]
        case .stars(let count)?: (1...max(1, min(count, 5))).map { FilterValue.rating(atLeast: $0) }
        }
    }

    /// A file's extension, A to Z, files without one last.
    public static func fileExtension(_ name: String) -> FilterValue {
        guard !name.isEmpty else {
            return FilterValue(id: FilterGroup.fileExtension.idPrefix, title: "No Extension", rank: [1])
        }
        let lowered = name.lowercased()
        return FilterValue(id: FilterGroup.fileExtension.idPrefix + lowered, title: lowered, rank: [0])
    }
}

/// What the filters ask of one item: whether it is a folder, and its value in each group. Made by whoever lists the
/// items, from what the folder read gave.
public struct FilterFacts: Sendable {
    public var name: String
    public var isFolder: Bool
    public var tags: [FilterValue]
    public var category: FilterValue
    public var date: FilterValue
    public var fileExtension: FilterValue?
    /// A picture's values in the Rating menu (`FilterValue.ratings`); none for a folder or any other file, which a
    /// rating chosen hides.
    public var rating: [FilterValue]

    public init(
        name: String, isFolder: Bool, tags: [FilterValue], category: FilterValue, date: FilterValue,
        fileExtension: FilterValue?, rating: [FilterValue] = []
    ) {
        self.name = name
        self.isFolder = isFolder
        self.tags = tags.isEmpty ? [.noTags] : tags
        self.category = category
        self.date = date
        self.fileExtension = fileExtension
        self.rating = rating
    }

    /// The item's values in `group`: none for a folder's extension.
    public func values(_ group: FilterGroup) -> [FilterValue] {
        switch group {
        case .tags: tags
        case .category: [category]
        case .date: [date]
        case .fileExtension: fileExtension.map { [$0] } ?? []
        case .rating: rating
        }
    }
}

/// A row of a filter menu: a value the folder's items have, or one chosen that none here has, with how many items
/// choosing it would leave.
public struct FilterMenuRow: Equatable, Sendable {
    public var value: FilterValue
    public var count: Int
    public var isChosen: Bool
    /// None of the items here has it: a value chosen in another folder, listed so it can be taken off.
    public var isMissing: Bool
    /// The count is every item's: false while some items' values aren't read yet (the Rating menu's before a rating
    /// is chosen), when no count is shown.
    public var countKnown: Bool

    public init(value: FilterValue, count: Int, isChosen: Bool, isMissing: Bool, countKnown: Bool = true) {
        self.value = value
        self.count = count
        self.isChosen = isChosen
        self.isMissing = isMissing
        self.countKnown = countKnown
    }
}

/// The filters of a pane's bar: the names added to it, and the values chosen in its menus. Shown, they apply in every
/// folder the pane goes to; hidden, nothing filters and they are kept for when it is shown again. Values in one menu
/// are OR, the menus and the names AND.
///
/// Folders: a name applies to them as to any item. The other menus leave them showing, so the tree can still be walked,
/// unless Category is chosen: without Folders among its values they are hidden, with it they are filtered by Tags and
/// Date.
public struct PaneFilters: Codable, Equatable, Sendable {
    public var isShown: Bool
    public var names: [NameFilter]
    /// The ids chosen in each menu (`FilterValue.id`), in the order they were chosen.
    public var chosen: [FilterGroup: [String]]

    public init(isShown: Bool = false, names: [NameFilter] = [], chosen: [FilterGroup: [String]] = [:]) {
        self.isShown = isShown
        self.names = names
        self.chosen = chosen.filter { !$0.value.isEmpty }
    }

    /// Something is chosen or added, shown or not.
    public var hasChoices: Bool { !names.isEmpty || !chosen.isEmpty }
    /// The filters are shown and narrow the list.
    public var isFiltering: Bool { isShown && hasChoices }
    /// Worth saving with the pane: shown, or with something chosen to bring back.
    public var isKept: Bool { isShown || hasChoices }

    /// At most this many names, and values in one menu, are read back from a saved file.
    static let savedLimit = 100

    /// What a tab view keeps of a pane's bar: any record read back, an empty hidden bar included, which a tab view
    /// gives a pane to take its filters off.
    static func keeps(_ value: JSONNode?) -> PaneFilters? {
        guard value?.object != nil else { return nil }
        return sanitize(value) ?? PaneFilters()
    }

    /// "shown, 1 name, 2 tags", "hidden": the bar as a tab view's summary and Tab View Options say it.
    public var summary: String {
        var parts: [String] = []
        if !names.isEmpty { parts.append(ReviewCount.pluralize(names.count, "name")) }
        for group in FilterGroup.allCases {
            let count = chosenIDs(group).count
            guard count > 0 else { continue }
            parts.append(ReviewCount.pluralize(count, group.countedWord))
        }
        let shown = isShown ? "shown" : "hidden"
        return ([shown] + parts).joined(separator: ", ")
    }

    /// A saved record read back, or nil for none or one not understood. A name without text and a value that isn't
    /// its menu's are left out, the rest kept.
    public static func sanitize(_ value: JSONNode?) -> PaneFilters? {
        guard let record = value?.object else { return nil }
        let names = (record["names"]?.array ?? []).prefix(savedLimit).compactMap { node -> NameFilter? in
            guard let name = node.object, let text = name["text"]?.string, !text.isEmpty else { return nil }
            let mode = name["mode"]?.string.flatMap(NameMatchMode.init(rawValue:)) ?? .fuzzy
            return NameFilter(text: text, mode: mode, excludes: name["excludes"]?.bool ?? false)
        }
        var chosen: [FilterGroup: [String]] = [:]
        for (key, node) in record["chosen"]?.object ?? [:] {
            guard let group = FilterGroup(rawValue: key) else { continue }
            var ids: [String] = []
            for id in (node.array ?? []).compactMap(\.string) where id.hasPrefix(group.idPrefix) && !ids.contains(id) {
                ids.append(id)
                if ids.count == savedLimit { break }
            }
            chosen[group] = ids
        }
        let filters = PaneFilters(isShown: record["isShown"]?.bool ?? false, names: names, chosen: chosen)
        return filters.isKept ? filters : nil
    }

    public func chosenIDs(_ group: FilterGroup) -> [String] { chosen[group] ?? [] }

    public func isChosen(_ id: String, in group: FilterGroup) -> Bool { chosenIDs(group).contains(id) }

    /// Chooses a value, or takes it off when chosen.
    public mutating func toggle(_ id: String, in group: FilterGroup) {
        var ids = chosenIDs(group)
        if let index = ids.firstIndex(of: id) { ids.remove(at: index) } else { ids.append(id) }
        chosen[group] = ids.isEmpty ? nil : ids
    }

    /// Clear: every name and every value goes; whether the bar shows stays.
    public mutating func clear() {
        names = []
        chosen = [:]
    }

    // MARK: Filtering

    /// The names, made into matchers once for a pass over many items; a name that folds to nothing is left out.
    public func nameMatchers() -> [(matcher: NameMatcher, excludes: Bool)] {
        names.compactMap { name in NameMatcher(name.text, mode: name.mode).map { ($0, name.excludes) } }
    }

    /// Whether the filters keep an item, all of them or all but `except` (for a menu's counts). Applies whether shown
    /// or not: the caller asks only while they are shown.
    public func keeps(
        _ facts: FilterFacts, except: FilterGroup? = nil, matchers: [(matcher: NameMatcher, excludes: Bool)],
        cache: FoldedNameCache? = nil
    ) -> Bool {
        for (matcher, excludes) in matchers where matcher.matches(facts.name, cache: cache) == excludes {
            return false
        }
        // A folder is filtered as every item is: by its tags, its kind (Folders), its date; it has no extension, so a
        // value chosen in Extension hides it.
        for group in FilterGroup.allCases where group != except && !holds(facts, group) { return false }
        return true
    }

    private func holds(_ facts: FilterFacts, _ group: FilterGroup) -> Bool {
        let ids = chosenIDs(group)
        guard !ids.isEmpty else { return true }
        return facts.values(group).contains { ids.contains($0.id) }
    }

    /// The items the filters keep, in their order.
    public func filter<T>(_ items: [T], facts: (T) -> FilterFacts, cache: FoldedNameCache? = nil) -> [T] {
        guard isFiltering else { return items }
        let matchers = nameMatchers()
        return items.filter { keeps(facts($0), matchers: matchers, cache: cache) }
    }

    /// A menu's rows for the items here: every value they have, in its order, with how many items choosing it would
    /// leave (the other menus and the names applied), then the values chosen that none of them has. The values come
    /// from every item, so the menu stays the same while a name is typed; `counted` leaves out of the counts the items
    /// the name typed hides (nil: every item is counted). Folders are counted as every item is.
    /// `listing`: values listed though no item has them (the Rating menu's choices).
    public func menu(
        _ group: FilterGroup, items: [FilterFacts], counted: [Bool]? = nil, titles chosenTitles: [String: String] = [:],
        cache: FoldedNameCache? = nil, listing always: [FilterValue] = []
    ) -> [FilterMenuRow] {
        let matchers = nameMatchers()
        var counts: [String: Int] = [:]
        var values: [String: FilterValue] = [:]
        for (index, facts) in items.enumerated() {
            let itemValues = facts.values(group)
            for value in itemValues where values[value.id] == nil { values[value.id] = value }
            if let counted, index < counted.count, !counted[index] { continue }
            guard keeps(facts, except: group, matchers: matchers, cache: cache) else { continue }
            for value in itemValues { counts[value.id, default: 0] += 1 }
        }
        for value in always where values[value.id] == nil { values[value.id] = value }
        let here = values.values.sorted { left, right in
            left.rank != right.rank
                ? left.rank.lexicographicallyPrecedes(right.rank)
                : left.title.localizedStandardCompare(right.title) == .orderedAscending
        }
        let ids = chosenIDs(group)
        var rows = here.map {
            FilterMenuRow(value: $0, count: counts[$0.id] ?? 0, isChosen: ids.contains($0.id), isMissing: false)
        }
        for id in ids where values[id] == nil {
            let title = chosenTitles[id] ?? Self.fallbackTitle(id)
            rows.append(
                FilterMenuRow(
                    value: FilterValue(id: id, title: title, rank: []), count: 0, isChosen: true, isMissing: true))
        }
        return rows
    }

    /// The words of an id chosen in another folder, when its title wasn't kept: the part after its group's prefix.
    public static func fallbackTitle(_ id: String) -> String {
        if let choice = FilterValue.ratingChoices.first(where: { $0.id == id }) { return choice.title }
        guard let colon = id.firstIndex(of: ":") else { return id }
        let rest = String(id[id.index(after: colon)...])
        return rest.isEmpty ? id : rest.prefix(1).uppercased() + rest.dropFirst()
    }
}
