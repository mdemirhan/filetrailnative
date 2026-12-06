import Foundation

/// The app's two looks, macOS light and macOS dark.
public enum ThemeMode: String, Codable, Sendable, Hashable {
    case light, dark
}

/// "auto" follows the macOS appearance; "light" or "dark" pins the app to one.
public enum ThemePreference: String, Codable, CaseIterable, Sendable, Hashable {
    case auto, light, dark
}

/// The file list's views. "details" is the one called List, the table; "list" is Compact List, names in columns;
/// "previewGrid" and "previewRows" show large previews of the files' content, in a grid or in rows; "viewer" shows the
/// selection's lead file large, over a filmstrip of the folder's items.
public enum ExplorerViewMode: String, Codable, CaseIterable, Sendable, Hashable {
    case icons, list, details, previewGrid, previewRows, viewer

    /// The views in the order every menu lists them.
    public static let menuOrder: [ExplorerViewMode] = [.icons, .details, .list, .previewGrid, .previewRows, .viewer]

    /// The names the menus give the views.
    public var menuName: String {
        switch self {
        case .icons: "Icons"
        case .details: "List"
        case .list: "Compact List"
        case .previewGrid: "Preview Grid"
        case .previewRows: "Preview Rows"
        case .viewer: "Viewer"
        }
    }

    /// One of the two preview views, Preview Grid and Preview Rows, which show the files as large previews.
    public var isPreviews: Bool { previewsLayout != nil }

    /// Which preview view it is; nil for the others.
    public var previewsLayout: PreviewsLayout? {
        switch self {
        case .previewGrid: .grid
        case .previewRows: .rows
        default: nil
        }
    }

    /// The view a file names: one of today's, or the one Previews view of before, with the layout it kept (`grid` or
    /// `rows`; Preview Grid when it kept none).
    public init?(saved raw: String, layout: String? = nil) {
        if raw == "previews" {
            self = layout == PreviewsLayout.rows.rawValue ? .previewRows : .previewGrid
        } else if let mode = ExplorerViewMode(rawValue: raw) {
            self = mode
        } else {
            return nil
        }
    }

    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        guard let mode = ExplorerViewMode(saved: raw) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "no view \(raw)"))
        }
        self = mode
    }
}

/// How the search text is matched.
public enum SearchPatternModePreference: String, Codable, CaseIterable, Sendable, Hashable {
    case text, glob, regex

    /// The mode's name in the search options menu.
    public var label: String {
        switch self {
        case .text: "Plain Text"
        case .glob: "Glob"
        case .regex: "Regex"
        }
    }
}

public enum SearchMatchScopePreference: String, Codable, CaseIterable, Sendable, Hashable {
    case name, path
}

/// Search results sort by name, by the folder they are in or by category, from what each result carries; or by a date,
/// the size, the kind or the tags, read for every result while they are sorted by it.
public enum SearchResultsSortByPreference: String, Codable, CaseIterable, Sendable, Hashable {
    case name, path, kind, category, modified, created, lastOpened, added, dateTaken, size, tags

    /// Whether the order needs a value read for every result (a date, the size, the kind, the tags).
    public var readsEveryResult: Bool { ![.name, .path, .category].contains(self) }

    /// Whether a click on its column's heading starts it the other way round: the newest dates and the largest sizes
    /// first, as Finder does, and the tags as search results have always started them. Names, folders, kinds and
    /// categories start A to Z.
    public var startsDescending: Bool {
        [.modified, .created, .lastOpened, .added, .dateTaken, .size, .tags].contains(self)
    }

    /// The field a View ▸ Sort By command orders results by: Folder is `path`.
    public init?(command: AppCommand) {
        switch command {
        case .sortByName: self = .name
        case .sortByFolder: self = .path
        case .sortByKind: self = .kind
        case .sortByCategory: self = .category
        case .sortByModified: self = .modified
        case .sortByCreated: self = .created
        case .sortByLastOpened: self = .lastOpened
        case .sortByAdded: self = .added
        case .sortByDateTaken: self = .dateTaken
        case .sortBySize: self = .size
        case .sortByTags: self = .tags
        default: return nil
        }
    }

    /// The View ▸ Sort By command for this field.
    public var command: AppCommand {
        switch self {
        case .name: .sortByName
        case .path: .sortByFolder
        case .kind: .sortByKind
        case .category: .sortByCategory
        case .modified: .sortByModified
        case .created: .sortByCreated
        case .lastOpened: .sortByLastOpened
        case .added: .sortByAdded
        case .dateTaken: .sortByDateTaken
        case .size: .sortBySize
        case .tags: .sortByTags
        }
    }

    /// The order the menus list them in: a folder's fields', with Folder after Name.
    public static let menuOrder: [SearchResultsSortByPreference] = [
        .name, .path, .modified, .created, .lastOpened, .added, .dateTaken, .size, .kind, .category, .tags,
    ]

    /// What every menu calls it.
    public var title: String {
        switch self {
        case .path: "Folder"
        case .name: SortByPreference.name.title
        case .kind: SortByPreference.kind.title
        case .category: SortByPreference.category.title
        case .modified: SortByPreference.modified.title
        case .created: SortByPreference.created.title
        case .lastOpened: SortByPreference.lastOpened.title
        case .added: SortByPreference.added.title
        case .dateTaken: SortByPreference.dateTaken.title
        case .size: SortByPreference.size.title
        case .tags: SortByPreference.tags.title
        }
    }
}

public enum SortDirectionPreference: String, Codable, CaseIterable, Sendable, Hashable {
    case asc, desc
}

/// What the file list can be sorted by.
public enum SortByPreference: String, Codable, CaseIterable, Sendable, Hashable {
    case name, modified, kind, category, size, added, lastOpened, created, dateTaken, tags

    /// The order every menu lists the fields in: the List's columns' order.
    public static let menuOrder: [SortByPreference] = [
        .name, .modified, .created, .lastOpened, .added, .dateTaken, .size, .kind, .category, .tags,
    ]

    /// The View ▸ Sort By command for this field.
    public var command: AppCommand {
        switch self {
        case .name: .sortByName
        case .kind: .sortByKind
        case .category: .sortByCategory
        case .modified: .sortByModified
        case .created: .sortByCreated
        case .added: .sortByAdded
        case .lastOpened: .sortByLastOpened
        case .dateTaken: .sortByDateTaken
        case .size: .sortBySize
        case .tags: .sortByTags
        }
    }

    /// What every menu calls it.
    public var title: String {
        switch self {
        case .name: "Name"
        case .modified: "Date Modified"
        case .kind: "Kind"
        case .category: "Category"
        case .size: "Size"
        case .added: "Date Added"
        case .lastOpened: "Date Last Opened"
        case .created: "Date Created"
        case .dateTaken: "Date Taken"
        case .tags: "Tags"
        }
    }
}

/// What the items of a folder, or search results, are put in groups by (View ▸ Group By). None shows one list.
public enum GroupByPreference: String, Codable, CaseIterable, Sendable, Hashable {
    case none, name, modified, created, lastOpened, added, dateTaken, size, kind, category, tags, folder

    /// The fields a folder is grouped by, as the menus list them: the order of fields and columns, Category after Kind,
    /// Tags after them.
    public static let menuOrder: [GroupByPreference] = [
        .name, .modified, .created, .lastOpened, .added, .dateTaken, .size, .kind, .category, .tags,
    ]

    /// The fields search results are grouped by: every field, Folder after Name. A date, the size, the kind or the tags
    /// are read for every result while the results are grouped by it.
    public static let searchMenuOrder: [GroupByPreference] = [
        .name, .folder, .modified, .created, .lastOpened, .added, .dateTaken, .size, .kind, .category, .tags,
    ]

    /// What every menu calls it.
    public var title: String {
        switch self {
        case .none: "None"
        case .name: "Name"
        case .modified: "Date Modified"
        case .created: "Date Created"
        case .lastOpened: "Date Last Opened"
        case .added: "Date Added"
        case .dateTaken: "Date Taken"
        case .size: "Size"
        case .kind: "Kind"
        case .category: "Category"
        case .tags: "Tags"
        case .folder: "Folder"
        }
    }

    /// Whether its groups are of dates counted from today (Today, Yesterday…), which change at midnight. Date Taken's
    /// are days by their own dates, which don't.
    public var isDate: Bool { [.modified, .created, .lastOpened, .added].contains(self) }

    /// Whether a folder can be grouped by it (Folder is search results' own).
    public var isForFolders: Bool { self != .folder }

    /// Whether search results can be grouped by it: by every field.
    public var isForSearch: Bool { true }

    /// Whether groups of search results by it need a value read for every result (a date, the size, the kind, the tags).
    public var readsEveryResult: Bool { ![.none, .name, .folder, .category].contains(self) }

    /// The View ▸ Group By item that groups by it.
    public var command: AppCommand {
        switch self {
        case .none: .groupByNone
        case .name: .groupByName
        case .modified: .groupByModified
        case .created: .groupByCreated
        case .lastOpened: .groupByLastOpened
        case .added: .groupByAdded
        case .dateTaken: .groupByDateTaken
        case .size: .groupBySize
        case .kind: .groupByKind
        case .category: .groupByCategory
        case .tags: .groupByTags
        case .folder: .groupByFolder
        }
    }

    /// The field a View ▸ Group By item groups by; nil for another command.
    public init?(command: AppCommand) {
        guard let field = Self.allCases.first(where: { $0.command == command }) else { return nil }
        self = field
    }

    /// As a pane is saved with it: nil for none, and for a field the folders (or the results) can't be grouped by.
    public static func saved(_ groupBy: GroupByPreference?, search: Bool) -> GroupByPreference? {
        guard let groupBy, groupBy != .none, search ? groupBy.isForSearch : groupBy.isForFolders else { return nil }
        return groupBy
    }
}

public enum FavoritesPlacement: String, Codable, CaseIterable, Sendable, Hashable {
    case integrated, separate
}

/// Where a disk image's disk opens once it is mounted.
public enum DiskImageOpensIn: String, Codable, CaseIterable, Sendable, Hashable {
    case window, tab
}

/// What Return does to the selected file in a view (Settings → Files → Opening Files): renames it, as Finder's
/// Return does, or shows it in the viewer. A file saved with "open", Return's choice until 2026-11-30, reads as the
/// viewer, which opens a folder, an app or what the viewer doesn't show as Open did.
public enum ReturnKeyAction: String, Codable, CaseIterable, Sendable, Hashable {
    case rename, viewer

    public init?(rawValue: String) {
        switch rawValue {
        case "rename": self = .rename
        case "viewer", "open": self = .viewer
        default: return nil
        }
    }
}

/// What a double-click does to a file in a view (Settings → Files → Opening Files): opens it in its app, as Finder
/// does, or shows it in the viewer. Either way an app, a folder, an installer, a disk image or a script opens
/// (`ViewerContent`).
public enum DoubleClickAction: String, Codable, CaseIterable, Sendable, Hashable {
    case open, viewer

    /// The other choice, which ⌥-double-click makes once.
    public var other: DoubleClickAction { self == .open ? .viewer : .open }
}

/// The views Opening Files sets apart: the file views (Icons, List, Compact List), and the preview views (Preview Grid
/// and Preview Rows), where a double-click shows a picture in the viewer at first.
public enum OpeningViews: String, CaseIterable, Sendable, Hashable {
    case files, previews

    public init(_ mode: ExplorerViewMode) {
        self = mode.isPreviews ? .previews : .files
    }

    /// The column's title in Settings.
    public var title: String {
        switch self {
        case .files: "Icons, List, Compact List"
        case .previews: "Preview Grid and Rows"
        }
    }
}

/// The columns of the List view, in display order.
public enum DetailColumnKey: String, Codable, CaseIterable, Sendable, Hashable {
    case name, modified, size, kind, category, created, added, lastOpened, dateTaken, permissions, tags

    /// The column's title.
    public var label: String {
        switch self {
        case .name: "Name"
        case .modified: "Date Modified"
        case .size: "Size"
        case .kind: "Kind"
        case .category: "Category"
        case .created: "Date Created"
        case .added: "Date Added"
        case .lastOpened: "Date Last Opened"
        case .dateTaken: "Date Taken"
        case .permissions: "Permissions"
        case .tags: "Tags"
        }
    }

    /// The least and the greatest width the column can be given, in points.
    public var widthLimits: ClosedRange<Int> {
        switch self {
        case .name: 140...1000
        case .modified: 80...280
        case .size: 60...240
        case .kind: 60...320
        case .category: 60...240
        case .created, .added, .lastOpened, .dateTaken: 80...280
        case .permissions: 36...260
        case .tags: 60...600
        }
    }
}

/// The List's columns but Name, which is always shown: the ones that can be hidden and moved.
public enum OptionalDetailColumnKey: String, Codable, CaseIterable, Sendable, Hashable {
    case modified, size, kind, category, created, added, lastOpened, dateTaken, permissions, tags

    /// The order the menus list them in (the column header's right-click menu, View ▸ Columns): Finder's, the dates
    /// together after Date Modified (Date Taken, which Finder doesn't have, last of them), Category after Kind and Tags
    /// after them, then Permissions, which Finder doesn't have.
    public static let menuOrder: [OptionalDetailColumnKey] = [
        .modified, .created, .lastOpened, .added, .dateTaken, .size, .kind, .category, .tags, .permissions,
    ]
}

/// The columns of search results' List view (SearchColumnKey).
public enum SearchColumnKey: String, Codable, CaseIterable, Sendable, Hashable {
    case name, folder, modified, size, kind, category, created, added, lastOpened, dateTaken, permissions, tags

    /// The column's title: Folder's own, the others as in a folder's List.
    public var label: String {
        self == .folder ? "Folder" : DetailColumnKey(rawValue: rawValue)?.label ?? rawValue
    }

    /// The least and the greatest width the column can be given: Folder's own, the others as in a folder's List.
    public var widthLimits: ClosedRange<Int> {
        self == .folder ? 80...1000 : DetailColumnKey(rawValue: rawValue)?.widthLimits ?? 80...1000
    }
}

/// Search results' columns but Name, which is always shown, in the order of the columns.
public enum OptionalSearchColumnKey: String, Codable, CaseIterable, Sendable, Hashable {
    case folder, modified, size, kind, category, created, added, lastOpened, dateTaken, permissions, tags

    /// The order the column header's right-click menu lists them in: Folder, then a folder's columns in their order.
    public static let menuOrder: [OptionalSearchColumnKey] = [
        .folder, .modified, .created, .lastOpened, .added, .dateTaken, .size, .kind, .category, .tags, .permissions,
    ]
}

/// `name` is always visible, so only optional columns are persisted as booleans.
public struct DetailColumnVisibility: Codable, Equatable, Sendable {
    public var modified: Bool
    public var size: Bool
    public var kind: Bool
    public var category: Bool = false
    public var created: Bool
    public var added: Bool = false
    public var lastOpened: Bool = false
    public var dateTaken: Bool = false
    public var permissions: Bool
    public var tags: Bool = false

    /// Before any is changed: Finder's list view columns; the other dates, Tags and Permissions are opt-in.
    public static let defaults = DetailColumnVisibility(
        modified: true, size: true, kind: true, created: false, added: false, lastOpened: false,
        permissions: false, tags: false)

    public subscript(key: OptionalDetailColumnKey) -> Bool {
        get {
            switch key {
            case .modified: modified
            case .size: size
            case .kind: kind
            case .category: category
            case .created: created
            case .added: added
            case .lastOpened: lastOpened
            case .dateTaken: dateTaken
            case .permissions: permissions
            case .tags: tags
            }
        }
        set {
            switch key {
            case .modified: modified = newValue
            case .size: size = newValue
            case .kind: kind = newValue
            case .category: category = newValue
            case .created: created = newValue
            case .added: added = newValue
            case .lastOpened: lastOpened = newValue
            case .dateTaken: dateTaken = newValue
            case .permissions: permissions = newValue
            case .tags: tags = newValue
            }
        }
    }
}

public struct DetailColumnWidths: Codable, Equatable, Sendable {
    public var name: Int
    public var modified: Int
    public var size: Int
    public var kind: Int
    public var category: Int = 120
    public var created: Int
    public var added: Int = 152
    public var lastOpened: Int = 152
    public var dateTaken: Int = 152
    public var permissions: Int
    public var tags: Int = 190

    /// The widths before any column is resized.
    public static let defaults = DetailColumnWidths(
        name: 320, modified: 152, size: 108, kind: 148, created: 152, added: 152, lastOpened: 152,
        permissions: 108, tags: 190)

    public subscript(key: DetailColumnKey) -> Int {
        get {
            switch key {
            case .name: name
            case .modified: modified
            case .size: size
            case .kind: kind
            case .category: category
            case .created: created
            case .added: added
            case .lastOpened: lastOpened
            case .dateTaken: dateTaken
            case .permissions: permissions
            case .tags: tags
            }
        }
        set {
            switch key {
            case .name: name = newValue
            case .modified: modified = newValue
            case .size: size = newValue
            case .kind: kind = newValue
            case .category: category = newValue
            case .created: created = newValue
            case .added: added = newValue
            case .lastOpened: lastOpened = newValue
            case .dateTaken: dateTaken = newValue
            case .permissions: permissions = newValue
            case .tags: tags = newValue
            }
        }
    }
}

/// A view's size as a file has it: a number, or as files before December 2026 kept it, one for each of two sets of
/// sizes the app had (`{"standard": 64, "finder": 64}`), of which `standard` is the app's sizes today.
public enum SavedSize {
    public static func number(_ value: JSONNode?) -> Double? {
        value?.number ?? value?.object?["standard"]?.number
    }
}

public struct SearchColumnVisibility: Codable, Equatable, Sendable {
    public var folder: Bool
    public var modified: Bool
    public var size: Bool
    public var kind: Bool
    public var category: Bool = false
    public var created: Bool
    public var added: Bool = false
    public var lastOpened: Bool = false
    public var dateTaken: Bool = false
    public var permissions: Bool
    public var tags: Bool = false

    /// Before any is changed: Folder, Date Modified and Size.
    public static let defaults = SearchColumnVisibility(
        folder: true, modified: true, size: true, kind: false, created: false, added: false, lastOpened: false,
        permissions: false, tags: false)

    public subscript(key: OptionalSearchColumnKey) -> Bool {
        get {
            switch key {
            case .folder: folder
            case .modified: modified
            case .size: size
            case .kind: kind
            case .category: category
            case .created: created
            case .added: added
            case .lastOpened: lastOpened
            case .dateTaken: dateTaken
            case .permissions: permissions
            case .tags: tags
            }
        }
        set {
            switch key {
            case .folder: folder = newValue
            case .modified: modified = newValue
            case .size: size = newValue
            case .kind: kind = newValue
            case .category: category = newValue
            case .created: created = newValue
            case .added: added = newValue
            case .lastOpened: lastOpened = newValue
            case .dateTaken: dateTaken = newValue
            case .permissions: permissions = newValue
            case .tags: tags = newValue
            }
        }
    }
}

public struct SearchColumnWidths: Codable, Equatable, Sendable {
    public var name: Int
    public var folder: Int
    public var modified: Int
    public var size: Int
    public var kind: Int
    public var category: Int = DetailColumnWidths.defaults.category
    public var created: Int
    public var added: Int = DetailColumnWidths.defaults.added
    public var lastOpened: Int = DetailColumnWidths.defaults.lastOpened
    public var dateTaken: Int = DetailColumnWidths.defaults.dateTaken
    public var permissions: Int
    public var tags: Int = DetailColumnWidths.defaults.tags

    /// The widths before any column is resized: Name and Folder their own, the others as in a folder's List.
    public static let defaults = SearchColumnWidths(
        name: 300, folder: 240, modified: DetailColumnWidths.defaults.modified, size: DetailColumnWidths.defaults.size,
        kind: DetailColumnWidths.defaults.kind, created: DetailColumnWidths.defaults.created,
        added: DetailColumnWidths.defaults.added, lastOpened: DetailColumnWidths.defaults.lastOpened,
        permissions: DetailColumnWidths.defaults.permissions, tags: DetailColumnWidths.defaults.tags)

    public subscript(key: SearchColumnKey) -> Int {
        get {
            switch key {
            case .name: name
            case .folder: folder
            case .modified: modified
            case .size: size
            case .kind: kind
            case .category: category
            case .created: created
            case .added: added
            case .lastOpened: lastOpened
            case .dateTaken: dateTaken
            case .permissions: permissions
            case .tags: tags
            }
        }
        set {
            switch key {
            case .name: name = newValue
            case .folder: folder = newValue
            case .modified: modified = newValue
            case .size: size = newValue
            case .kind: kind = newValue
            case .category: category = newValue
            case .created: created = newValue
            case .added: added = newValue
            case .lastOpened: lastOpened = newValue
            case .dateTaken: dateTaken = newValue
            case .permissions: permissions = newValue
            case .tags: tags = newValue
            }
        }
    }
}

public struct ApplicationSelection: Codable, Equatable, Sendable {
    public var appPath: String
    public var appName: String

    public init(appPath: String, appName: String) {
        self.appPath = appPath
        self.appName = appName
    }
}

/// An app pinned in Open With.
public struct OpenWithApplication: Codable, Equatable, Sendable {
    public var id: String
    public var appPath: String
    public var appName: String

    public init(id: String, appPath: String, appName: String) {
        self.id = id
        self.appPath = appPath
        self.appName = appName
    }
}

/// A favorite: its folder and its icon. The file keeps the icon's symbol (`symbol`) and, for a release from before
/// any symbol could be chosen, the nearest of the icons there were then (`icon`, `FavoriteIconID.savedName`).
public struct FavoritePreference: Codable, Equatable, Sendable {
    @SavedPath public var path: String
    public var icon: FavoriteIconID

    public init(path: String, icon: FavoriteIconID) {
        self.path = path
        self.icon = icon
    }

    private enum CodingKeys: String, CodingKey { case path, icon, symbol }

    /// The symbol, or for a file written before there was one, the icon it names; a folder for one it doesn't know.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        _path = try container.decode(SavedPath.self, forKey: .path)
        icon = Self.icon(
            symbol: try? container.decode(String.self, forKey: .symbol),
            saved: try? container.decode(String.self, forKey: .icon))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(_path, forKey: .path)
        try container.encode(icon.savedName, forKey: .icon)
        try container.encode(icon.symbolName, forKey: .symbol)
    }

    /// The icon a file gives: its `symbol` where a favorite can have it, else the icon `saved` names, else a folder.
    public static func icon(symbol: String?, saved: String?) -> FavoriteIconID {
        symbol.flatMap { FavoriteSymbols.symbol(named: $0)?.icon } ?? saved.flatMap(FavoriteIconID.init(savedName:))
            ?? .folder
    }
}

/// Encodes an absent value as JSON `null`, rather than leaving the key out.
@propertyWrapper
public struct NullEncoded<Value: Codable & Equatable & Sendable>: Codable, Equatable, Sendable {
    public var wrappedValue: Value?

    public init(wrappedValue: Value?) {
        self.wrappedValue = wrappedValue
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        wrappedValue = container.decodeNil() ? nil : try container.decode(Value.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        if let wrappedValue {
            try container.encode(wrappedValue)
        } else {
            try container.encodeNil()
        }
    }
}

/// What a pane keeps of its own and the app keeps as set last: its sizes (the Icons view's icon size, the Compact
/// List's column width and the Previews view's sizes, Grid's and Rows', with the Previews view's
/// layout and captions), a folder's List
/// columns (which are shown, their order and widths), and its search results' own: their sizes, columns, order, and
/// the options its searches start with, and how a viewer in it starts. Every pane has its own; the app's (in the
/// preferences) are the ones set last
/// in any pane, which a pane with nothing to copy starts from, and a pane opened from another takes that pane's.
public struct PaneViewSizes: Codable, Equatable, Sendable {
    public var iconSize: Int
    public var compactListWidth: Int
    public var previewSizes: PreviewSizes
    public var previewLooks: PreviewLooks
    public var detailColumns: DetailColumnVisibility
    public var detailColumnOrder: [OptionalDetailColumnKey]
    public var detailColumnWidths: DetailColumnWidths
    public var searchIconSize: Int
    public var searchCompactListWidth: Int
    public var searchPreviewSizes: PreviewSizes
    public var searchPreviewLooks: PreviewLooks
    public var searchColumns: SearchColumnVisibility
    public var searchColumnOrder: [OptionalSearchColumnKey]
    public var searchColumnWidths: SearchColumnWidths
    public var searchResultsSortBy: SearchResultsSortByPreference
    public var searchResultsSortDirection: SortDirectionPreference
    public var searchPatternMode: SearchPatternModePreference
    public var searchMatchScope: SearchMatchScopePreference
    public var searchRecursive: Bool
    public var searchSkipGitFolders: Bool
    /// How a viewer in the pane starts: Read or Edit (the app's is the one chosen last in any pane) and Follow (the
    /// pane's alone; on until turned off).
    public var viewerEditing: Bool
    public var viewerFollows: Bool
    /// The viewer's picture tools shown in the pane: the filmstrip, the histogram, the exposure warnings, the info
    /// over the picture and the navigator (the app's are the ones chosen last in any pane).
    public var pictureTools: PictureToolsShown
    /// How the pane's viewer shows RAW files: what it shows of them and what a RAW rendered is adjusted with (the app's
    /// is the one chosen last in any pane).
    public var rawFiles: RawFilesOptions
    /// How each of the pane's preview views shows a picture's sidecar files: as items, or folded into the picture
    /// (View ▸ Sidecar Files).
    public var previewSidecars: PreviewSidecars
    /// The same for search results, apart from folders'.
    public var searchPreviewSidecars: PreviewSidecars
    /// The Viewer view's own background behind pictures, and how its strip shows sidecar files.
    public var viewerBackground: PictureBackground
    public var viewerSidecars: SidecarMode

    /// The app's own: those set last.
    public init(_ preferences: AppPreferences) {
        iconSize = preferences.iconSize
        compactListWidth = preferences.compactListWidth
        previewSizes = preferences.previewPointSizes
        previewLooks = preferences.previewLooks
        detailColumns = preferences.detailColumns
        detailColumnOrder = preferences.detailColumnOrder
        detailColumnWidths = preferences.detailColumnWidths
        searchIconSize = preferences.searchIconSize
        searchCompactListWidth = preferences.searchCompactListWidth
        searchPreviewSizes = preferences.searchPreviewSizes
        searchPreviewLooks = preferences.searchPreviewLooks
        searchColumns = preferences.searchColumns
        searchColumnOrder = preferences.searchColumnOrder
        searchColumnWidths = preferences.searchColumnWidths
        searchResultsSortBy = preferences.searchResultsSortBy
        searchResultsSortDirection = preferences.searchResultsSortDirection
        searchPatternMode = preferences.searchPatternMode
        searchMatchScope = preferences.searchMatchScope
        searchRecursive = preferences.searchRecursive
        searchSkipGitFolders = preferences.searchSkipGitFolders
        viewerEditing = preferences.textViewerSettings.opensForEditing
        viewerFollows = true
        pictureTools = preferences.textViewerSettings.pictureTools
        rawFiles = preferences.textViewerSettings.rawFiles
        previewSidecars = preferences.previewSidecars
        searchPreviewSidecars = preferences.searchPreviewSidecars
        viewerBackground = preferences.viewerBackground
        viewerSidecars = preferences.viewerSidecars
    }

    /// `preferences` with what differs between `before` and these set to these: what a change from `before` writes
    /// to the app's, leaving the rest as it is there. Columns, their widths and the sizes go one by one (a column, a
    /// size, a layout of the Previews view), so a column shown from another pane meanwhile stays shown.
    public func changes(from before: PaneViewSizes, appliedTo preferences: AppPreferences) -> AppPreferences {
        var next = preferences
        func take<Value: Equatable>(_ own: KeyPath<PaneViewSizes, Value>, _ app: WritableKeyPath<AppPreferences, Value>)
        {
            if before[keyPath: own] != self[keyPath: own] { next[keyPath: app] = self[keyPath: own] }
        }
        take(\.iconSize, \.iconSize)
        take(\.compactListWidth, \.compactListWidth)
        take(\.searchIconSize, \.searchIconSize)
        take(\.searchCompactListWidth, \.searchCompactListWidth)
        for layout in PreviewsLayout.allCases {
            take(\.previewSizes[layout], \.previewPointSizes[layout])
            take(\.searchPreviewSizes[layout], \.searchPreviewSizes[layout])
            // Each preview view's own, so one changed in another pane meanwhile stays.
            take(\.previewLooks[layout], \.previewLooks[layout])
            take(\.searchPreviewLooks[layout], \.searchPreviewLooks[layout])
            take(\.previewSidecars[layout], \.previewSidecars[layout])
            take(\.searchPreviewSidecars[layout], \.searchPreviewSidecars[layout])
        }
        for key in OptionalDetailColumnKey.allCases where before.detailColumns[key] != detailColumns[key] {
            next.detailColumns[key] = detailColumns[key]
        }
        for key in DetailColumnKey.allCases where before.detailColumnWidths[key] != detailColumnWidths[key] {
            next.detailColumnWidths[key] = detailColumnWidths[key]
        }
        for key in OptionalSearchColumnKey.allCases where before.searchColumns[key] != searchColumns[key] {
            next.searchColumns[key] = searchColumns[key]
        }
        for key in SearchColumnKey.allCases where before.searchColumnWidths[key] != searchColumnWidths[key] {
            next.searchColumnWidths[key] = searchColumnWidths[key]
        }
        take(\.detailColumnOrder, \.detailColumnOrder)
        take(\.searchColumnOrder, \.searchColumnOrder)
        take(\.searchResultsSortBy, \.searchResultsSortBy)
        take(\.searchResultsSortDirection, \.searchResultsSortDirection)
        take(\.searchPatternMode, \.searchPatternMode)
        take(\.searchMatchScope, \.searchMatchScope)
        take(\.searchRecursive, \.searchRecursive)
        take(\.searchSkipGitFolders, \.searchSkipGitFolders)
        take(\.viewerBackground, \.viewerBackground)
        take(\.viewerSidecars, \.viewerSidecars)
        // Follow is the pane's alone: the app has none.
        if before.viewerEditing != viewerEditing { next.textViewerSettings.opensForEditing = viewerEditing }
        next.textViewerSettings.pictureTools = pictureTools.changes(
            from: before.pictureTools, appliedTo: next.textViewerSettings.pictureTools)
        next.textViewerSettings.rawFiles = rawFiles.changes(
            from: before.rawFiles, appliedTo: next.textViewerSettings.rawFiles)
        return next
    }

    /// `preferences` with these in place of the app's.
    public func applied(to preferences: AppPreferences) -> AppPreferences {
        var shown = preferences
        shown.iconSize = iconSize
        shown.compactListWidth = compactListWidth
        shown.previewPointSizes = previewSizes
        shown.previewLooks = previewLooks
        shown.detailColumns = detailColumns
        shown.detailColumnOrder = detailColumnOrder
        shown.detailColumnWidths = detailColumnWidths
        shown.searchIconSize = searchIconSize
        shown.searchCompactListWidth = searchCompactListWidth
        shown.searchPreviewSizes = searchPreviewSizes
        shown.searchPreviewLooks = searchPreviewLooks
        shown.searchColumns = searchColumns
        shown.searchColumnOrder = searchColumnOrder
        shown.searchColumnWidths = searchColumnWidths
        shown.searchResultsSortBy = searchResultsSortBy
        shown.searchResultsSortDirection = searchResultsSortDirection
        shown.searchPatternMode = searchPatternMode
        shown.searchMatchScope = searchMatchScope
        shown.searchRecursive = searchRecursive
        shown.searchSkipGitFolders = searchSkipGitFolders
        shown.previewSidecars = previewSidecars
        shown.searchPreviewSidecars = searchPreviewSidecars
        shown.viewerBackground = viewerBackground
        shown.viewerSidecars = viewerSidecars
        return shown
    }
}

/// A tab as it is remembered between launches: where it was and how it showed its folder.
/// Its history, selection and search are not kept.
public struct OpenTabPreference: Codable, Equatable, Sendable {
    /// Nil for a tab that showed no folder (Favorites selected in the sidebar).
    @NullEncodedPath public var path: String?
    @NullEncodedPath public var treeRootPath: String?
    @NullEncodedPath public var favoritePath: String?
    public var viewMode: ExplorerViewMode
    /// How the tab shows search results, kept apart from how it shows folders.
    public var searchViewMode: ExplorerViewMode
    public var sortBy: SortByPreference
    public var sortDirection: SortDirectionPreference
    public var includeHidden: Bool
    public var foldersFirst: Bool
    public var favoritesExpanded: Bool
    public var locationsExpanded: Bool
    /// The tab's second pane, while it shows two; nil with one. A file saved before panes has none.
    public var secondPane: OpenPanePreference?
    /// The pane the tab has active: 1 for the second; nil for the first.
    public var activePane: Int?
    /// The left pane's share of the room, while the tab shows two.
    public var paneSplit: Double?
    /// The sizes its first pane shows its views at; nil in a file saved before panes kept their own, which then
    /// start from the app's.
    public var viewSizes: PaneViewSizes?
    /// How typing filters its first pane's folders, Fuzzy or Contains; nil in a file saved before panes kept
    /// theirs, and for a tab a new window starts from: the pane then starts with the mode chosen last.
    public var filterMode: NameMatchMode?
    /// What its first pane groups folders by, and search results by; nil for none, as in a file saved before groups.
    public var groupBy: GroupByPreference?
    public var searchGroupBy: GroupByPreference?
    /// Whether those groups are in the reverse of their order; nil for not.
    public var groupReversed: Bool?
    public var searchGroupReversed: Bool?
    /// Its first pane's Viewer view; nil for none, as in a file saved before the viewer.
    public var viewer: ViewerPreference?
    /// Its first pane's filter bar, shown or not, and what is chosen in it; nil for a bar never shown and empty.
    public var filters: PaneFilters?
    /// How typing filters its folder tree, Fuzzy or Contains; nil in a file saved before the tree was filtered, and
    /// for a tab a new window starts from: the tree then starts with the mode chosen last in any tree.
    public var treeFilterMode: NameMatchMode?

    public init(
        path: String?, treeRootPath: String?, favoritePath: String?, viewMode: ExplorerViewMode,
        searchViewMode: ExplorerViewMode, sortBy: SortByPreference, sortDirection: SortDirectionPreference,
        includeHidden: Bool, foldersFirst: Bool, favoritesExpanded: Bool, locationsExpanded: Bool,
        secondPane: OpenPanePreference? = nil, activePane: Int? = nil, paneSplit: Double? = nil,
        viewSizes: PaneViewSizes? = nil, filterMode: NameMatchMode? = nil, groupBy: GroupByPreference? = nil,
        searchGroupBy: GroupByPreference? = nil, groupReversed: Bool = false, searchGroupReversed: Bool = false,
        viewer: ViewerPreference? = nil, filters: PaneFilters? = nil, treeFilterMode: NameMatchMode? = nil
    ) {
        self.path = path
        self.treeRootPath = treeRootPath
        self.favoritePath = favoritePath
        self.viewMode = viewMode
        self.searchViewMode = searchViewMode
        self.sortBy = sortBy
        self.sortDirection = sortDirection
        self.includeHidden = includeHidden
        self.foldersFirst = foldersFirst
        self.favoritesExpanded = favoritesExpanded
        self.locationsExpanded = locationsExpanded
        self.secondPane = secondPane
        self.activePane = secondPane == nil ? nil : activePane
        self.paneSplit = secondPane == nil ? nil : paneSplit
        self.viewSizes = viewSizes
        self.filterMode = filterMode
        self.groupBy = GroupByPreference.saved(groupBy, search: false)
        self.searchGroupBy = GroupByPreference.saved(searchGroupBy, search: true)
        self.groupReversed = self.groupBy != nil && groupReversed ? true : nil
        self.searchGroupReversed = self.searchGroupBy != nil && searchGroupReversed ? true : nil
        self.viewer = viewer
        self.filters = filters?.isKept == true ? filters : nil
        self.treeFilterMode = treeFilterMode
    }

    /// The tab with its active pane alone, as a new window starts from it: that pane's folder, view, order and sizes.
    /// Its pane is a new one, which starts with the filter mode chosen last and no filters.
    public var activePaneAlone: OpenTabPreference {
        var alone = self
        if activePane == 1, let second = secondPane {
            alone.path = second.path
            alone.favoritePath = nil
            alone.viewMode = second.viewMode
            alone.searchViewMode = second.searchViewMode
            alone.sortBy = second.sortBy
            alone.sortDirection = second.sortDirection
            alone.includeHidden = second.includeHidden
            alone.foldersFirst = second.foldersFirst
            alone.viewSizes = second.viewSizes
            alone.groupBy = second.groupBy
            alone.searchGroupBy = second.searchGroupBy
            alone.groupReversed = second.groupReversed
            alone.searchGroupReversed = second.searchGroupReversed
            alone.viewer = second.viewer
        }
        // Alone, a Viewer view has no other pane to follow.
        alone.viewer = alone.viewer?.unlinked
        alone.secondPane = nil
        alone.activePane = nil
        alone.paneSplit = nil
        alone.filterMode = nil
        alone.filters = nil
        alone.treeFilterMode = nil
        return alone
    }
}

/// A tab's second pane as it is saved: its folder and how it shows it.
public struct OpenPanePreference: Codable, Equatable, Sendable {
    /// Nil for a pane that showed no folder.
    @SavedPathIfAny public var path: String?
    public var viewMode: ExplorerViewMode
    public var searchViewMode: ExplorerViewMode
    public var sortBy: SortByPreference
    public var sortDirection: SortDirectionPreference
    public var includeHidden: Bool
    public var foldersFirst: Bool
    /// The sizes the pane shows its views at; nil in a file saved before panes kept their own.
    public var viewSizes: PaneViewSizes?
    /// How typing filters the pane's folders; nil in a file saved before panes kept theirs.
    public var filterMode: NameMatchMode?
    /// What the pane groups folders by, and search results by; nil for none.
    public var groupBy: GroupByPreference?
    public var searchGroupBy: GroupByPreference?
    /// Whether those groups are in the reverse of their order; nil for not.
    public var groupReversed: Bool?
    public var searchGroupReversed: Bool?
    /// The pane's Viewer view; nil for none.
    public var viewer: ViewerPreference?
    /// The pane's filter bar, shown or not, and what is chosen in it; nil for a bar never shown and empty.
    public var filters: PaneFilters?

    public init(
        path: String?, viewMode: ExplorerViewMode, searchViewMode: ExplorerViewMode, sortBy: SortByPreference,
        sortDirection: SortDirectionPreference, includeHidden: Bool, foldersFirst: Bool,
        viewSizes: PaneViewSizes? = nil, filterMode: NameMatchMode? = nil, groupBy: GroupByPreference? = nil,
        searchGroupBy: GroupByPreference? = nil, groupReversed: Bool = false, searchGroupReversed: Bool = false,
        viewer: ViewerPreference? = nil, filters: PaneFilters? = nil
    ) {
        self.path = path
        self.viewMode = viewMode
        self.searchViewMode = searchViewMode
        self.sortBy = sortBy
        self.sortDirection = sortDirection
        self.includeHidden = includeHidden
        self.foldersFirst = foldersFirst
        self.viewSizes = viewSizes
        self.filterMode = filterMode
        self.groupBy = GroupByPreference.saved(groupBy, search: false)
        self.searchGroupBy = GroupByPreference.saved(searchGroupBy, search: true)
        self.groupReversed = self.groupBy != nil && groupReversed ? true : nil
        self.searchGroupReversed = self.searchGroupBy != nil && searchGroupReversed ? true : nil
        self.viewer = viewer
        self.filters = filters?.isKept == true ? filters : nil
    }
}

/// The saved shortcuts that differ from their defaults, by command id.
public typealias ShortcutOverrides = [String: [String]]

/// Constants and small functions of the preferences.
public enum AppPreferenceLimits {
    public static let openTabsLimit = 25
    public static let openItemLimitMin = 1
    public static let openItemLimitMax = 50
    public static let treeWidthRange = 220...520
    public static let inspectorWidthRange = 260...480
    public static let compactListWidthRange = 160...600
    /// View ▸ Make Bigger and Make Smaller widen and narrow the Compact List's columns by this many points.
    public static let compactListWidthStep = 40
    /// The Compact List's column width before it is changed.
    public static let compactListWidthDefault = 292
    public static let iconSizeRange = 32...128
    /// Icon sizes go in steps of this many points.
    public static let iconSizeStep = 8
    /// The Icons view's icon size before it is changed.
    public static let iconSizeDefault = 64

    /// An icon size within its range, at a whole step.
    /// A Compact List column width the status bar's slider sets: the nearest step of 40 points, within the range.
    /// Only the slider steps it: Default Size's width (292) is between steps.
    public static func stepCompactListWidth(_ value: Double) -> Int {
        let step = Double(compactListWidthStep)
        let stepped = (value / step).rounded() * step
        return clampRounded(
            stepped, Double(compactListWidthRange.lowerBound), Double(compactListWidthRange.upperBound))
    }

    public static func clampIconSize(_ value: Double) -> Int {
        let step = Double(iconSizeStep)
        let stepped = (value / step).rounded() * step
        return clampRounded(stepped, Double(iconSizeRange.lowerBound), Double(iconSizeRange.upperBound))
    }

    /// The order of the columns before any is moved: the order `OptionalDetailColumnKey` lists them in.
    /// A column shown for the first time takes its place in the menus' order.
    public static let defaultDetailColumnOrder: [OptionalDetailColumnKey] = OptionalDetailColumnKey.menuOrder
    public static let defaultSearchColumnOrder: [OptionalSearchColumnKey] = OptionalSearchColumnKey.menuOrder

    /// macOS's own accents in System Settings order, then the copper the app used to default to.
    public static let accentOptions: [(value: String, label: String)] = [
        ("#007aff", "Blue"), ("#a550a7", "Purple"), ("#f74f9e", "Pink"), ("#e0383e", "Red"), ("#f7821b", "Orange"),
        ("#ffc600", "Yellow"), ("#62ba46", "Green"), ("#8c8c8c", "Graphite"), ("#d4845a", "Copper"),
    ]
    /// The accent that follows the one chosen in System Settings, whatever it is at the time.
    public static let systemAccent = "system"
    /// The app's blue: the first of the colors offered, and the color System gives while System Settings has
    /// Multicolor.
    public static let blueAccent = "#007aff"
    /// A new install, and Restore Defaults, follow System Settings. A color saved before stays as it is: a saved Blue
    /// can't be told from one picked.
    public static let defaultAccent = systemAccent

    /// Auto, Light and Dark, in the order Settings shows them.
    public static let themeOptions: [(value: ThemePreference, label: String)] = [
        (.auto, "Auto"), (.light, "Light"), (.dark, "Dark"),
    ]

    public static let defaultTextEditor = ApplicationSelection(
        appPath: "/System/Applications/TextEdit.app", appName: "TextEdit")
    public static let defaultTerminalApplication = ApplicationSelection(
        appPath: "/System/Applications/Utilities/Terminal.app", appName: "Terminal")

    /// A pane width kept within `range`, then rounded half up.
    public static func clampPaneWidth(_ value: Double, _ range: ClosedRange<Int>) -> Int {
        clampRounded(value, Double(range.lowerBound), Double(range.upperBound))
    }

    public static func clampOpenItemLimit(_ value: Double) -> Int {
        clampRounded(value, Double(openItemLimitMin), Double(openItemLimitMax))
    }

    public static func clampDetailColumnWidth(_ key: DetailColumnKey, _ value: Double) -> Int {
        clampRounded(value, Double(key.widthLimits.lowerBound), Double(key.widthLimits.upperBound))
    }

    public static func clampSearchColumnWidth(_ key: SearchColumnKey, _ value: Double) -> Int {
        clampRounded(value, Double(key.widthLimits.lowerBound), Double(key.widthLimits.upperBound))
    }

    /// The saved order of the List's columns, made whole: unknown and repeated keys are dropped, and columns the saved
    /// order leaves out follow in their default order.
    public static func normalizeDetailColumnOrder(_ value: JSONNode?) -> [OptionalDetailColumnKey] {
        normalizeColumnOrder(value, defaults: OptionalDetailColumnKey.menuOrder)
    }

    public static func normalizeSearchColumnOrder(_ value: JSONNode?) -> [OptionalSearchColumnKey] {
        normalizeColumnOrder(value, defaults: OptionalSearchColumnKey.menuOrder)
    }

    private static func normalizeColumnOrder<Key: RawRepresentable & Equatable>(
        _ value: JSONNode?, defaults: [Key]
    ) -> [Key] where Key.RawValue == String {
        var order: [Key] = []
        for item in value?.array ?? [] {
            if let name = item.string, let key = Key(rawValue: name), !order.contains(key) {
                order.append(key)
            }
        }
        return order + defaults.filter { !order.contains($0) }
    }

    /// `resolveEffectiveTheme`: the look actually painted; "auto" follows the current macOS appearance.
    public static func resolveEffectiveTheme(_ theme: ThemePreference, systemPrefersDark: Bool) -> ThemeMode {
        switch theme {
        case .light: .light
        case .dark: .dark
        case .auto: systemPrefersDark ? .dark : .light
        }
    }

    /// A saved accent: `system`, or a six-digit hex color in lower case; nil for anything else.
    public static func normalizeAccent(_ value: String) -> String? {
        if JSString.trimmed(value).lowercased() == systemAccent { return systemAccent }
        return normalizeAccentColor(value)
    }

    /// `normalizeAccentColor`: a six-digit hex color in lower case, or nil.
    public static func normalizeAccentColor(_ value: String) -> String? {
        let trimmed = JSString.trimmed(value)
        let units = Array(trimmed.utf16)
        guard units.count == 7, units[0] == 0x23 else { return nil }
        for unit in units.dropFirst() {
            switch unit {
            case 0x30...0x39, 0x41...0x46, 0x61...0x66: continue
            default: return nil
            }
        }
        return trimmed.lowercased()
    }
}
