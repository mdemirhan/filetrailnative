import Foundation

/// The settings a folder's view can keep (View ▸ Folder View), in the order Folder View Options lists them: the view
/// (with the one the Viewer closes to, where it is the Viewer), the three that hold in every view, then each view's
/// own options in the toolbar's order: the Icons view's icon size, the List's columns, the Compact List's column width,
/// each preview view's size with its captions, background and sidecars, and the Viewer's.
public enum FolderViewSetting: String, CaseIterable, Sendable, Hashable {
    case view, groupBy, sort, foldersFirst, icons, columns, compactList, previewGrid, previewRows, viewer

    /// What the Folder Views list tags it with.
    public var label: String {
        switch self {
        case .view: "View"
        case .groupBy: "Group By"
        case .sort: "Sort"
        case .foldersFirst: "Folders First"
        case .icons: "Icons"
        case .columns: "Columns"
        case .compactList: "Compact List"
        case .previewGrid: "Preview Grid"
        case .previewRows: "Preview Rows"
        case .viewer: "Viewer"
        }
    }

    /// Each view's own options, one setting a view, in the toolbar's order of the views.
    public static let eachView: [FolderViewSetting] = [
        .icons, .columns, .compactList, .previewGrid, .previewRows, .viewer,
    ]

    /// The view whose own options it is; nil for the settings of every view.
    public var ownView: ExplorerViewMode? {
        switch self {
        case .view, .groupBy, .sort, .foldersFirst: nil
        case .icons: .icons
        case .columns: .details
        case .compactList: .list
        case .previewGrid: .previewGrid
        case .previewRows: .previewRows
        case .viewer: .viewer
        }
    }

    /// The view's own options of `mode`.
    public static func options(of mode: ExplorerViewMode) -> FolderViewSetting {
        switch mode {
        case .icons: .icons
        case .details: .columns
        case .list: .compactList
        case .previewGrid: .previewGrid
        case .previewRows: .previewRows
        case .viewer: .viewer
        }
    }

    /// The size it keeps; nil for a setting that keeps none (the List's are its columns' widths).
    public var size: ViewSizeKind? {
        switch self {
        case .icons: .icons
        case .compactList: .compactList
        case .previewGrid: .previewGrid
        case .previewRows: .previewRows
        case .view, .groupBy, .sort, .foldersFirst, .columns, .viewer: nil
        }
    }

    /// The setting that keeps `size`.
    public init(_ size: ViewSizeKind) {
        switch size {
        case .icons: self = .icons
        case .compactList: self = .compactList
        case .previewGrid: self = .previewGrid
        case .previewRows: self = .previewRows
        }
    }
}

/// The Viewer's own, which a folder's view and a tab view keep: the background behind its pictures and how its strip
/// shows sidecar files, a passing look's as well; and, kept by a folder's view with them, Read or Edit, the picture
/// tools and how RAW files show. A tab view keeps those three on rows of its own
/// (`PaneKeeps.viewerEditing`, `PaneKeeps.pictureTools`, `PaneKeeps.rawFiles`), and leaves them out here.
public struct ViewerKeeps: Codable, Equatable, Sendable {
    public var background: PictureBackground
    public var sidecars: SidecarMode
    /// Whether a text opens to be edited; nil where the pane's own Read or Edit stays.
    public var editing: Bool?
    /// The picture tools shown; nil where the pane's own stay.
    public var pictureTools: PictureToolsShown?
    /// How RAW files show; nil where the pane's own stays.
    public var rawFiles: RawFilesOptions?

    public init(
        background: PictureBackground = .window, sidecars: SidecarMode = .fold, editing: Bool? = nil,
        pictureTools: PictureToolsShown? = nil, rawFiles: RawFilesOptions? = nil
    ) {
        self.background = background
        self.sidecars = sidecars
        self.editing = editing
        self.pictureTools = pictureTools
        self.rawFiles = rawFiles
    }

    /// Each read on its own: one the app doesn't know is as it first is.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            background: (try? container.decode(PictureBackground.self, forKey: .background)) ?? .window,
            sidecars: (try? container.decode(SidecarMode.self, forKey: .sidecars)) ?? .fold,
            editing: try? container.decode(Bool.self, forKey: .editing),
            // Tool by tool, as a tab view reads them: one the app gains later is as it first is, the others kept.
            pictureTools: (try? container.decode(JSONNode.self, forKey: .pictureTools)).flatMap {
                $0.object == nil ? nil : PictureToolsShown.sanitize($0)
            },
            // Part by part, as the pane's own is read: one the app gains later is as it first is, the others kept.
            rawFiles: (try? container.decode(JSONNode.self, forKey: .rawFiles)).flatMap {
                $0.object == nil ? nil : RawFilesOptions.sanitize($0)
            })
    }

    /// The look alone, as a tab view keeps it.
    public var look: ViewerKeeps { ViewerKeeps(background: background, sidecars: sidecars) }
}

/// An order: the field and its direction, kept together.
public struct FolderViewSort: Codable, Equatable, Sendable {
    public var by: SortByPreference
    public var direction: SortDirectionPreference

    public init(by: SortByPreference, direction: SortDirectionPreference) {
        self.by = by
        self.direction = direction
    }
}

/// The List's columns: which are shown, in what order (hidden ones keep their place), and their widths.
public struct FolderViewColumns: Codable, Equatable, Sendable {
    public var visibility: DetailColumnVisibility
    public var order: [OptionalDetailColumnKey]
    public var widths: DetailColumnWidths

    public init(visibility: DetailColumnVisibility, order: [OptionalDetailColumnKey], widths: DetailColumnWidths) {
        self.visibility = visibility
        self.order = order
        self.widths = widths
    }

    /// As the List shows them: the columns shown in their order, and every width. A hidden column's place shows
    /// nowhere (one shown again takes its standard place among those shown), so two that differ only in it look the
    /// same, and the one isn't a change of the other.
    public var asShown: FolderViewColumns {
        FolderViewColumns(visibility: visibility, order: order.filter { visibility[$0] }, widths: widths)
    }

    /// Read column by column, as the app's own columns are: a column the file doesn't have (one added since it was
    /// written) is as it first is, and one the app doesn't know is passed over, so a new column costs no folder the
    /// columns it keeps.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        var visibility = DetailColumnVisibility.defaults
        if let saved = try? container.nestedContainer(keyedBy: FolderViewFileKey.self, forKey: .visibility) {
            for key in OptionalDetailColumnKey.allCases {
                if let shown = try? saved.decode(Bool.self, forKey: FolderViewFileKey(key.rawValue)) {
                    visibility[key] = shown
                }
            }
        }
        var order: [OptionalDetailColumnKey] = []
        for name in (try? container.decode([String].self, forKey: .order)) ?? [] {
            if let key = OptionalDetailColumnKey(rawValue: name), !order.contains(key) { order.append(key) }
        }
        order += OptionalDetailColumnKey.menuOrder.filter { !order.contains($0) }
        var widths = DetailColumnWidths.defaults
        if let saved = try? container.nestedContainer(keyedBy: FolderViewFileKey.self, forKey: .widths) {
            for key in DetailColumnKey.allCases {
                if let width = try? saved.decode(Double.self, forKey: FolderViewFileKey(key.rawValue)) {
                    widths[key] = AppPreferenceLimits.clampDetailColumnWidth(key, width)
                }
            }
        }
        self.init(visibility: visibility, order: order, widths: widths)
    }
}

/// A key of `folder-views.json` read by its name: a column's, or another the types don't name.
private struct FolderViewFileKey: CodingKey {
    var stringValue: String
    var intValue: Int? { nil }

    init(_ name: String) { stringValue = name }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}

/// Every view's size, and each preview view's captions, background and sidecar files, as a pane has them all. A folder's
/// view and a tab view keep each view's apart (`ViewSizesKeeps`); one written before December 2026 kept these whole,
/// and is read as keeping each view's.
public struct FolderViewSizes: Codable, Equatable, Sendable {
    public var iconSize: Int
    public var compactListWidth: Int
    /// Preview Grid's and Preview Rows' sizes.
    public var previewSizes: PreviewSizes
    public var previewLooks: PreviewLooks
    /// How each preview view shows sidecar files: as files, or folded into their pictures. Written only when one folds.
    public var previewSidecars: PreviewSidecars

    private enum CodingKeys: String, CodingKey {
        case iconSize, compactListWidth, previewSizes, previewLooks, previewSidecars
        /// The one Previews view's, in a file written before it was two.
        case previewLook, sidecars
        /// The sizes in a file written before December 2026 (`SavedSize`).
        case iconSizes, compactListWidths
    }

    public init(
        iconSize: Int, compactListWidth: Int, previewSizes: PreviewSizes, previewLooks: PreviewLooks = .defaults,
        previewSidecars: PreviewSidecars = .defaults
    ) {
        self.iconSize = iconSize
        self.compactListWidth = compactListWidth
        self.previewSizes = previewSizes
        self.previewLooks = previewLooks
        self.previewSidecars = previewSidecars
    }

    /// Every view's as it first is.
    public static let defaults = FolderViewSizes(
        iconSize: ViewSizeKind.icons.defaultValue, compactListWidth: ViewSizeKind.compactList.defaultValue,
        previewSizes: .defaults)

    /// Read size by size, each checked as the app's own sizes are; one the file doesn't have is as it first is. An
    /// earlier build's count of previews at a time is read as a size, one Previews size saved before each layout had
    /// its own as both preview views', and the one Previews view's captions and sidecars as both views'.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func read(_ size: ViewSizeKind, _ key: CodingKeys, earlier: CodingKeys) -> Int {
            ViewSizeKind.read(size, from: container, key) ?? ViewSizeKind.read(size, from: container, earlier)
                ?? size.defaultValue
        }
        let looks =
            (try? container.decode(PreviewLooks.self, forKey: .previewLooks))
            ?? (try? container.decode(PreviewLook.self, forKey: .previewLook)).map { PreviewLooks(both: $0) }
        let sidecars =
            (try? container.decode(PreviewSidecars.self, forKey: .previewSidecars))
            ?? (try? container.decode(SidecarMode.self, forKey: .sidecars)).map { PreviewSidecars(both: $0) }
        self.init(
            iconSize: read(.icons, .iconSize, earlier: .iconSizes),
            compactListWidth: read(.compactList, .compactListWidth, earlier: .compactListWidths),
            previewSizes: ViewSizeKind.readPreviews(from: decoder, container, .previewSizes) ?? .defaults,
            previewLooks: looks ?? .defaults, previewSidecars: sidecars ?? .defaults)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(iconSize, forKey: .iconSize)
        try container.encode(compactListWidth, forKey: .compactListWidth)
        try container.encode(previewSizes, forKey: .previewSizes)
        try container.encode(previewLooks, forKey: .previewLooks)
        if previewSidecars != .defaults { try container.encode(previewSidecars, forKey: .previewSidecars) }
    }

    /// A view's size.
    public subscript(size: ViewSizeKind) -> Int {
        get {
            switch size {
            case .icons: iconSize
            case .compactList: compactListWidth
            case .previewGrid: previewSizes.grid
            case .previewRows: previewSizes.rows
            }
        }
        set {
            switch size {
            case .icons: iconSize = newValue
            case .compactList: compactListWidth = newValue
            case .previewGrid: previewSizes.grid = newValue
            case .previewRows: previewSizes.rows = newValue
            }
        }
    }
}

/// One view's own size: the Icons view's icon size, the Compact List's column width, a preview view's size (with its
/// captions, background and sidecar files). A folder's view and a tab view keep each apart. (The List's are its
/// columns' widths.)
public enum ViewSizeKind: String, CaseIterable, Sendable, Hashable {
    case icons, compactList, previewGrid, previewRows

    /// The view it is the size of.
    public var view: ExplorerViewMode {
        switch self {
        case .icons: .icons
        case .compactList: .list
        case .previewGrid: .previewGrid
        case .previewRows: .previewRows
        }
    }

    /// The preview view it is the size of; nil for the others.
    public var previewsLayout: PreviewsLayout? { view.previewsLayout }

    /// The size of `layout`'s preview view.
    public static func previews(_ layout: PreviewsLayout) -> ViewSizeKind {
        layout == .grid ? .previewGrid : .previewRows
    }

    /// As it first is.
    public var defaultValue: Int {
        switch self {
        case .icons: AppPreferenceLimits.iconSizeDefault
        case .compactList: AppPreferenceLimits.compactListWidthDefault
        case .previewGrid: AppPreferenceLimits.previewSizeDefault(.grid)
        case .previewRows: AppPreferenceLimits.previewSizeDefault(.rows)
        }
    }

    /// A size from a file, held to what it can be.
    public func valid(_ size: Double) -> Int {
        switch self {
        case .icons: AppPreferenceLimits.clampIconSize(size)
        case .compactList: AppPreferenceLimits.clampPaneWidth(size, AppPreferenceLimits.compactListWidthRange)
        case .previewGrid, .previewRows: AppPreferenceLimits.clampPreviewSize(size)
        }
    }

    /// The Previews view's sizes under `key`, Grid's and Rows' (`PreviewSizes.sanitize`: one size saved before each
    /// layout had its own is both layouts'), or an earlier build's counts of previews at a time under
    /// `previewCounts`, read as sizes of both layouts. Nil when the file has neither.
    static func readPreviews<Key: CodingKey>(
        from decoder: any Decoder, _ container: KeyedDecodingContainer<Key>, _ key: Key
    ) -> PreviewSizes? {
        if let saved = try? container.decode(JSONNode.self, forKey: key), saved.object != nil {
            return PreviewSizes.sanitize(saved, .defaults)
        }
        guard let named = try? decoder.container(keyedBy: FolderViewFileKey.self),
            let count = SavedSize.number(try? named.decode(JSONNode.self, forKey: FolderViewFileKey("previewCounts")))
        else { return nil }
        return PreviewSizes(
            grid: AppPreferenceLimits.previewSize(fromCount: count, .grid),
            rows: AppPreferenceLimits.previewSize(fromCount: count, .rows))
    }

    /// `size` read from `key` of `container` (`SavedSize`), checked. Nil when the file has no size there.
    static func read<Key: CodingKey>(_ size: ViewSizeKind, from container: KeyedDecodingContainer<Key>, _ key: Key)
        -> Int?
    {
        SavedSize.number(try? container.decode(JSONNode.self, forKey: key)).map(size.valid)
    }
}

/// What a tab view keeps of one preview view: its size, its captions and how it shows sidecar files, all together.
public struct PreviewViewKeeps: Codable, Equatable, Sendable {
    public var size: Int
    public var look: PreviewLook
    public var sidecars: SidecarMode

    public init(size: Int, look: PreviewLook, sidecars: SidecarMode = .files) {
        self.size = size
        self.look = look
        self.sidecars = sidecars
    }

    /// `layout`'s view as `sizes` has it.
    public init(_ sizes: FolderViewSizes, _ layout: PreviewsLayout) {
        self.init(
            size: sizes.previewSizes[layout], look: sizes.previewLooks[layout], sidecars: sizes.previewSidecars[layout])
    }

    private enum CodingKeys: String, CodingKey {
        case size, look, sidecars
        /// The size in a file written before December 2026 (`SavedSize`).
        case sizes
    }

    /// Preview Grid's, each part checked as `init(from:_:)` checks it.
    public init(from decoder: any Decoder) throws {
        try self.init(from: decoder, .grid)
    }

    /// `layout`'s, each part checked; a size the file doesn't have or know is as the view first is.
    init(from decoder: any Decoder, _ layout: PreviewsLayout) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            size: ViewSizeKind.read(.previews(layout), from: container, .size)
                ?? ViewSizeKind.read(.previews(layout), from: container, .sizes)
                ?? AppPreferenceLimits.previewSizeDefault(layout),
            look: (try? container.decode(PreviewLook.self, forKey: .look)) ?? PreviewLooks.defaults[layout],
            sidecars: (try? container.decode(SidecarMode.self, forKey: .sidecars)) ?? .files)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(size, forKey: .size)
        try container.encode(look, forKey: .look)
        if sidecars != .files { try container.encode(sidecars, forKey: .sidecars) }
    }
}

/// The views' sizes a folder's view or a tab view keeps, each only if kept: nil follows the pane. Each preview view's
/// size is kept with its captions, background and sidecar files.
public struct ViewSizesKeeps: Codable, Equatable, Sendable {
    public var iconSize: Int?
    public var compactListWidth: Int?
    public var previewGrid: PreviewViewKeeps?
    public var previewRows: PreviewViewKeeps?

    private enum CodingKeys: String, CodingKey {
        case iconSize, compactListWidth, previewGrid, previewRows
        /// The one Previews view's, in a file written before it was two: both views' sizes, captions and sidecars.
        case previewSizes, previewLook, sidecars
        /// The sizes in a file written before December 2026 (`SavedSize`).
        case iconSizes, compactListWidths
    }

    public init(
        iconSize: Int? = nil, compactListWidth: Int? = nil, previewGrid: PreviewViewKeeps? = nil,
        previewRows: PreviewViewKeeps? = nil
    ) {
        self.iconSize = iconSize
        self.compactListWidth = compactListWidth
        self.previewGrid = previewGrid
        self.previewRows = previewRows
    }

    /// The sizes in `only` as `sizes` has them, each preview view's with its captions, background and sidecars.
    public init(_ sizes: FolderViewSizes, only: Set<ViewSizeKind> = Set(ViewSizeKind.allCases)) {
        self.init()
        if only.contains(.icons) { iconSize = sizes.iconSize }
        if only.contains(.compactList) { compactListWidth = sizes.compactListWidth }
        for layout in PreviewsLayout.allCases where only.contains(.previews(layout)) {
            self[layout] = PreviewViewKeeps(sizes, layout)
        }
    }

    /// A preview view's, kept or not.
    public subscript(layout: PreviewsLayout) -> PreviewViewKeeps? {
        get { layout == .grid ? previewGrid : previewRows }
        set { if layout == .grid { previewGrid = newValue } else { previewRows = newValue } }
    }

    /// Size by size, each checked as a folder's view's are; one the file doesn't have isn't kept. An earlier file's
    /// Previews sizes (or count of previews at a time), captions and sidecars are both preview views'.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            iconSize: ViewSizeKind.read(.icons, from: container, .iconSize)
                ?? ViewSizeKind.read(.icons, from: container, .iconSizes),
            compactListWidth: ViewSizeKind.read(.compactList, from: container, .compactListWidth)
                ?? ViewSizeKind.read(.compactList, from: container, .compactListWidths),
            previewGrid: Self.read(.grid, from: container, .previewGrid),
            previewRows: Self.read(.rows, from: container, .previewRows))
        if previewGrid == nil, previewRows == nil,
            let sizes = ViewSizeKind.readPreviews(from: decoder, container, .previewSizes)
        {
            let look = (try? container.decode(PreviewLook.self, forKey: .previewLook)) ?? PreviewLooks.defaults.grid
            let sidecars = (try? container.decode(SidecarMode.self, forKey: .sidecars)) ?? .files
            for layout in PreviewsLayout.allCases {
                self[layout] = PreviewViewKeeps(size: sizes[layout], look: look, sidecars: sidecars)
            }
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(iconSize, forKey: .iconSize)
        try container.encodeIfPresent(compactListWidth, forKey: .compactListWidth)
        try container.encodeIfPresent(previewGrid, forKey: .previewGrid)
        try container.encodeIfPresent(previewRows, forKey: .previewRows)
    }

    /// `layout`'s view under `key`; nil when the file has none or it can't be read.
    private static func read(
        _ layout: PreviewsLayout, from container: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys
    ) -> PreviewViewKeeps? {
        guard container.contains(key), let decoder = try? container.superDecoder(forKey: key) else { return nil }
        return try? PreviewViewKeeps(from: decoder, layout)
    }

    /// Whether `size` is kept.
    public func keeps(_ size: ViewSizeKind) -> Bool {
        switch size {
        case .icons: iconSize != nil
        case .compactList: compactListWidth != nil
        case .previewGrid: previewGrid != nil
        case .previewRows: previewRows != nil
        }
    }

    /// The sizes kept, in the order the sheet lists them.
    public var kept: [ViewSizeKind] { ViewSizeKind.allCases.filter(keeps) }

    public var isEmpty: Bool { kept.isEmpty }

    /// `sizes` with the ones kept here in place of theirs.
    public func applied(to sizes: FolderViewSizes) -> FolderViewSizes {
        var next = sizes
        if let iconSize { next.iconSize = iconSize }
        if let compactListWidth { next.compactListWidth = compactListWidth }
        for layout in PreviewsLayout.allCases {
            guard let kept = self[layout] else { continue }
            next.previewSizes[layout] = kept.size
            next.previewLooks[layout] = kept.look
            next.previewSidecars[layout] = kept.sidecars
        }
        return next
    }

    /// `preferences` with the ones kept here in place of theirs: what a view shows of them.
    public func applied(to preferences: AppPreferences) -> AppPreferences {
        var next = preferences
        if let iconSize { next.iconSize = iconSize }
        if let compactListWidth { next.compactListWidth = compactListWidth }
        for layout in PreviewsLayout.allCases {
            guard let kept = self[layout] else { continue }
            next.previewPointSizes[layout] = kept.size
            next.previewLooks[layout] = kept.look
            next.previewSidecars[layout] = kept.sidecars
        }
        return next
    }

    /// `other` with the ones kept here in place of its own.
    public func applied(to other: ViewSizesKeeps) -> ViewSizesKeeps {
        var next = other
        for size in kept { next.take(size, from: self) }
        return next
    }

    /// Takes `size` from `other`: kept there, kept here with its value; not kept there, not kept here.
    public mutating func take(_ size: ViewSizeKind, from other: ViewSizesKeeps) {
        switch size {
        case .icons: iconSize = other.iconSize
        case .compactList: compactListWidth = other.compactListWidth
        case .previewGrid: previewGrid = other.previewGrid
        case .previewRows: previewRows = other.previewRows
        }
    }
}

/// What a folder's view keeps: a setting that is nil is not kept, and follows the pane. Each view's size is kept apart
/// (`sizes`), a view's not kept following the pane.
public struct FolderViewKeeps: Codable, Equatable, Sendable {
    /// The view; set with `setView`, which keeps the view the Viewer closes to with it.
    public private(set) var view: ExplorerViewMode?
    /// Where the view is the Viewer, the view it closes to (Esc, Close Viewer): never the Viewer, and nil with any other
    /// view. Kept with the view.
    public private(set) var viewerClosesTo: ExplorerViewMode?
    public var groupBy: GroupByPreference?
    /// Whether the groups are in the reverse of their order; kept with the grouping, and written only when they are.
    public var groupReversed: Bool?
    public var sort: FolderViewSort?
    public var foldersFirst: Bool?
    public var columns: FolderViewColumns?
    /// The Icons view's icon size, the Compact List's column width and each preview view's size with its captions,
    /// background and sidecars, each kept on its own.
    public var sizes: ViewSizesKeeps
    /// The Viewer's background and sidecars, Read or Edit and picture tools, whatever view the folder shows in.
    public var viewer: ViewerKeeps?

    /// The view the Viewer closes to where none is said: List, as a Viewer view with no view before it closes to.
    public static let viewerClosesToFirst = ExplorerViewMode.details

    public init(
        view: ExplorerViewMode? = nil, viewerClosesTo: ExplorerViewMode? = nil, groupBy: GroupByPreference? = nil,
        groupReversed: Bool = false, sort: FolderViewSort? = nil, foldersFirst: Bool? = nil,
        columns: FolderViewColumns? = nil, sizes: ViewSizesKeeps = ViewSizesKeeps(), viewer: ViewerKeeps? = nil
    ) {
        self.view = view
        self.viewerClosesTo = Self.closesTo(view, viewerClosesTo)
        // Folder is search results' own: a folder's view can't keep it.
        self.groupBy = groupBy?.isForFolders == false ? nil : groupBy
        // No groups have no order: a Reverse left on from the last grouping is not a setting of its own.
        self.groupReversed = self.groupBy != nil && self.groupBy != GroupByPreference.none && groupReversed ? true : nil
        self.sort = sort
        self.foldersFirst = foldersFirst
        self.columns = columns
        self.sizes = sizes
        self.viewer = viewer
    }

    /// The view the Viewer closes to, with `view`: one of the other views where `view` is the Viewer (`closesTo`, or
    /// List where it is none or the Viewer itself), and none with any other view.
    private static func closesTo(_ view: ExplorerViewMode?, _ closesTo: ExplorerViewMode?) -> ExplorerViewMode? {
        guard view == .viewer else { return nil }
        guard let closesTo, closesTo != .viewer else { return viewerClosesToFirst }
        return closesTo
    }

    /// `view` kept, or not (nil). Into the Viewer, it closes to `closesTo` where one is given, else to the one it
    /// closed to already, else to List; out of it, to none.
    public mutating func setView(_ view: ExplorerViewMode?, closingTo closesTo: ExplorerViewMode? = nil) {
        let given = closesTo == .viewer ? nil : closesTo
        viewerClosesTo = Self.closesTo(view, given ?? viewerClosesTo)
        self.view = view
    }

    /// The view the Viewer closes to, where the view is the Viewer; with any other view, nothing changes.
    public mutating func setViewerClosesTo(_ closesTo: ExplorerViewMode) {
        guard view == .viewer, closesTo != .viewer else { return }
        viewerClosesTo = closesTo
    }

    private enum CodingKeys: String, CodingKey {
        case view, viewerClosesTo, groupBy, groupReversed, sort, foldersFirst, columns, sizes, viewer
        /// Every view's size in one, kept whole, in a file written before December 2026 (`FolderViewSizes`).
        case size
    }

    /// Each setting is read on its own: one that can't be read (a view or a field the app doesn't know) is not
    /// kept, and the others are.
    /// The one Previews view of an earlier file is Preview Grid or Preview Rows by the layout its size kept
    /// (`previewLook`'s `layout`). An earlier file's sizes, kept whole, are each view's kept.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let layout = (try? container.decode(JSONNode.self, forKey: .size))?.object?["previewLook"]?.object?["layout"]
        let sizes =
            container.contains(.sizes)
            ? (try? container.decode(ViewSizesKeeps.self, forKey: .sizes))
            : (try? container.decode(FolderViewSizes.self, forKey: .size)).map { ViewSizesKeeps($0) }
        self.init(
            view: (try? container.decode(String.self, forKey: .view)).flatMap {
                ExplorerViewMode(saved: $0, layout: layout?.string)
            },
            viewerClosesTo: (try? container.decode(String.self, forKey: .viewerClosesTo)).flatMap {
                ExplorerViewMode(saved: $0)
            },
            groupBy: try? container.decode(GroupByPreference.self, forKey: .groupBy),
            groupReversed: (try? container.decode(Bool.self, forKey: .groupReversed)) ?? false,
            sort: try? container.decode(FolderViewSort.self, forKey: .sort),
            foldersFirst: try? container.decode(Bool.self, forKey: .foldersFirst),
            columns: try? container.decode(FolderViewColumns.self, forKey: .columns),
            sizes: sizes ?? ViewSizesKeeps(),
            viewer: try? container.decode(ViewerKeeps.self, forKey: .viewer))
    }

    /// What is kept, and nothing else: the sizes only where one is.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(view, forKey: .view)
        try container.encodeIfPresent(viewerClosesTo, forKey: .viewerClosesTo)
        try container.encodeIfPresent(groupBy, forKey: .groupBy)
        try container.encodeIfPresent(groupReversed, forKey: .groupReversed)
        try container.encodeIfPresent(sort, forKey: .sort)
        try container.encodeIfPresent(foldersFirst, forKey: .foldersFirst)
        try container.encodeIfPresent(columns, forKey: .columns)
        if !sizes.isEmpty { try container.encode(sizes, forKey: .sizes) }
        try container.encodeIfPresent(viewer, forKey: .viewer)
    }

    public var isEmpty: Bool { kept.isEmpty }

    /// The settings kept, in the order Folder View Options lists them.
    public var kept: [FolderViewSetting] { FolderViewSetting.allCases.filter(keeps) }

    public func keeps(_ setting: FolderViewSetting) -> Bool {
        switch setting {
        case .view: view != nil
        case .groupBy: groupBy != nil
        case .sort: sort != nil
        case .foldersFirst: foldersFirst != nil
        case .columns: columns != nil
        case .icons, .compactList, .previewGrid, .previewRows: setting.size.map(sizes.keeps) == true
        case .viewer: viewer != nil
        }
    }

    /// Takes `setting` from `other`: kept there, kept here with its value; not kept there, not kept here.
    public mutating func take(_ setting: FolderViewSetting, from other: FolderViewKeeps) {
        switch setting {
        case .view:
            view = other.view
            viewerClosesTo = other.viewerClosesTo
        case .groupBy:
            groupBy = other.groupBy
            groupReversed = other.groupReversed
        case .sort: sort = other.sort
        case .foldersFirst: foldersFirst = other.foldersFirst
        case .columns: columns = other.columns
        case .icons, .compactList, .previewGrid, .previewRows:
            if let size = setting.size { sizes.take(size, from: other.sizes) }
        case .viewer: viewer = other.viewer
        }
    }

    public mutating func forget(_ setting: FolderViewSetting) {
        take(setting, from: FolderViewKeeps())
    }

    /// The settings kept here or in `other` that differ: kept in one only, or with another value, as it shows (the
    /// List's columns as `FolderViewColumns.asShown` has them).
    public func differences(from other: FolderViewKeeps) -> [FolderViewSetting] {
        FolderViewSetting.allCases.filter { setting in
            guard keeps(setting) || other.keeps(setting) else { return false }
            var mine = FolderViewKeeps()
            mine.take(setting, from: self)
            mine.columns = mine.columns?.asShown
            var theirs = FolderViewKeeps()
            theirs.take(setting, from: other)
            theirs.columns = theirs.columns?.asShown
            return mine != theirs
        }
    }
}

/// One folder's view: where the folder is, whether its view covers the folders inside, and what it keeps. The path
/// alone says whose it is, so finding a folder's view asks nothing of the disk.
public struct FolderView: Codable, Equatable, Sendable {
    /// The folder's full path, as its listing gives it (links resolved).
    @SavedPath public var path: String
    /// Whether the folders inside with no view of their own use this one.
    public var subfolders: Bool
    public var keeps: FolderViewKeeps

    public init(path: String, subfolders: Bool = false, keeps: FolderViewKeeps = FolderViewKeeps()) {
        self.path = path
        self.subfolders = subfolders
        self.keeps = keeps
    }

    /// Only the path is needed; what else the file has for a view and the app doesn't use (a disk and a file ID,
    /// in a file that kept them) is passed over.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            path: try container.decode(String.self, forKey: .path),
            subfolders: (try? container.decode(Bool.self, forKey: .subfolders)) ?? false,
            keeps: (try? container.decode(FolderViewKeeps.self, forKey: .keeps)) ?? FolderViewKeeps())
    }

    /// A view that keeps nothing and covers nothing does nothing, and is not kept.
    public var isEmpty: Bool { keeps.isEmpty && !subfolders }
}

/// The view a folder uses, and whether it is the folder's own or one from a folder above.
public struct FolderViewUse: Equatable, Sendable {
    public var view: FolderView
    public var own: Bool

    public init(view: FolderView, own: Bool) {
        self.view = view
        self.own = own
    }
}

/// Every folder's view, by path (`folder-views.json`). A path is a folder's by its bytes: two folders whose paths
/// differ only in how an accent is encoded, which a disk can keep apart, have a view each.
public struct FolderViews: Equatable, Sendable {
    public private(set) var byPath: [DiskPath: FolderView]

    public init(_ views: [FolderView] = []) {
        byPath = [:]
        for view in views where !view.isEmpty && !view.path.isEmpty {
            byPath[DiskPath(view.path)] = view
        }
    }

    /// Sorted by path, so a parent comes before the folders inside it. The order is the one text has in Swift, which
    /// the file has always been written in; it takes two paths that differ only in how an accent is encoded for the
    /// same, and those two go by their bytes, so there is one order whatever is kept.
    public var all: [FolderView] {
        byPath.values.sorted { left, right in
            left.path != right.path ? left.path < right.path : DiskPath(left.path) < DiskPath(right.path)
        }
    }

    public var isEmpty: Bool { byPath.isEmpty }

    /// The folder's own view, if it has one.
    public func own(_ path: String) -> FolderView? { byPath[DiskPath(path)] }

    /// The one view a folder uses: its own, or else the nearest folder above whose view covers the folders inside.
    /// Found by the path alone, with no call to the disk.
    public func use(for path: String) -> FolderViewUse? {
        if let own = byPath[DiskPath(path)] {
            return FolderViewUse(view: own, own: true)
        }
        return covering(path).map { FolderViewUse(view: $0, own: false) }
    }

    /// The view of the nearest folder above `path` that covers the folders inside it, whatever view `path` has itself.
    public func covering(_ path: String) -> FolderView? {
        var parent = Self.parent(of: path)
        while let current = parent {
            if let view = byPath[DiskPath(current)], view.subfolders { return view }
            parent = Self.parent(of: current)
        }
        return nil
    }

    /// Puts `view` in place of the folder's; an empty view removes it.
    public mutating func set(_ view: FolderView) {
        if view.isEmpty {
            byPath[DiskPath(view.path)] = nil
        } else {
            byPath[DiskPath(view.path)] = view
        }
    }

    public mutating func remove(_ path: String) {
        byPath[DiskPath(path)] = nil
    }

    /// The views of the folders inside `path`, at any depth, sorted by path.
    public func inside(_ path: String) -> [FolderView] {
        let folder = DiskPath(path)
        return all.filter { DiskPath($0.path).isInside(folder) }
    }

    /// The view kept as `old` is the view of the folder at `path`, which is how its listing spells it: `old` is
    /// another spelling of the same path, the one an earlier launch kept the view under. The view goes to `path`,
    /// once; a view `path` has of its own stays, and the one at `old`, which no folder could be found by again, is
    /// dropped. Whether anything changed. That the two paths are one folder is for the disk to say, before this is
    /// called: to every other function here they are two folders.
    @discardableResult
    public mutating func respell(from old: String, to path: String) -> Bool {
        let (from, to) = (DiskPath(old), DiskPath(path))
        guard from != to, var view = byPath.removeValue(forKey: from) else { return false }
        if byPath[to] == nil {
            view.path = path
            byPath[to] = view
        }
        return true
    }

    /// A folder renamed or moved by the app: its view and every view inside it go with it, to another disk too.
    public mutating func moved(from old: String, to new: String) {
        moved([(from: old, to: new)])
    }

    /// The folders one operation renamed or moved, each from where it was before any of them went: every view goes
    /// with the one move it belongs to, the deepest that holds its folder, so a folder moved out of a folder renamed
    /// in the same operation goes where it went. All of them are taken out before any is put in: a batch rename that
    /// hands names along (1 to 2, 2 to 3) or swaps them puts a view on a path another move starts from, and that move
    /// is not to carry it on, nor is it to replace the view still waiting there. `destination` gives where a move
    /// that carries a view ended as views are found (its links resolved), asked once for each such move and for no
    /// other.
    public mutating func moved(_ moves: [(from: String, to: String)], destination: (String) -> String = { $0 }) {
        let moves = moves.filter { DiskPath($0.from) != DiskPath($0.to) && !$0.from.isEmpty && !$0.to.isEmpty }
        guard !moves.isEmpty, !byPath.isEmpty else { return }
        // A view belongs to a move by its path's bytes, and what is cut off its front is counted in them.
        let sources = moves.map { DiskPath($0.from) }
        let lengths = moves.map(\.from.utf8.count)
        var carried: [(view: FolderView, move: Int)] = []
        for view in all {
            let path = DiskPath(view.path)
            var deepest: Int?
            for index in moves.indices
            where lengths[index] > deepest.map({ lengths[$0] }) ?? 0
                && (path == sources[index] || (lengths[index] > 1 && path.isInside(sources[index])))
            {
                deepest = index
            }
            if let deepest { carried.append((view, deepest)) }
        }
        guard !carried.isEmpty else { return }
        for (view, _) in carried {
            byPath[DiskPath(view.path)] = nil
        }
        var destinations: [Int: String] = [:]
        for (view, index) in carried {
            let to = destinations[index] ?? destination(moves[index].to)
            destinations[index] = to
            var view = view
            let rest = view.path.utf8.index(view.path.utf8.startIndex, offsetBy: lengths[index])
            view.path = to + view.path[rest...]
            byPath[DiskPath(view.path)] = view
        }
    }

    static func parent(of path: String) -> String? {
        guard path.utf8.count > 1, let slash = path.utf8.lastIndex(of: UInt8(ascii: "/")) else { return nil }
        return slash == path.utf8.startIndex ? "/" : String(path[..<slash])
    }

    // MARK: The file

    private struct File: Codable {
        var version: Int
        var views: [Lenient]
    }

    // A view that can't be read is skipped, not the whole file.
    private struct Lenient: Codable {
        var view: FolderView?

        init(_ view: FolderView) { self.view = view }

        init(from decoder: Decoder) throws {
            view = try? FolderView(from: decoder)
        }

        func encode(to encoder: Encoder) throws {
            try view?.encode(to: encoder)
        }
    }

    public static let fileVersion = 1

    /// Sorted keys and sorted views, so a file whose views haven't changed is written the same.
    public func serialize() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let file = File(version: Self.fileVersion, views: all.map(Lenient.init))
        guard let data = try? encoder.encode(file), let text = String(data: data, encoding: .utf8) else {
            return "{\"version\":\(Self.fileVersion),\"views\":[]}\n"
        }
        return text + "\n"
    }

    /// Read leniently: a view that can't be read (it has no path) is left out, and a setting of a view that can't be
    /// read is not kept. Throws when the file as a whole isn't one of the app's.
    public static func read(_ data: Data) throws -> FolderViews {
        let file = try JSONDecoder().decode(File.self, from: data)
        return FolderViews(file.views.compactMap(\.view).filter { $0.path.utf8.first == UInt8(ascii: "/") })
    }

    /// As `read`, a file that can't be read being no views.
    public static func parse(_ data: Data) -> FolderViews {
        (try? read(data)) ?? FolderViews()
    }
}

/// A folder's view as a pane shows it: the view it uses, and what it keeps as it is on screen, which differs from what
/// is saved until Save (Update Folder View) or Revert. What is on screen may keep other settings than what is saved (a
/// Keep box checked or unchecked, not saved yet) and cover the subfolders or not.
public struct FolderViewOnScreen: Equatable, Sendable {
    public var use: FolderViewUse
    /// The settings kept, as on screen.
    public var shown: FolderViewKeeps
    /// Whether this folder's view covers the folders inside, as on screen. In a folder using a view from above, off
    /// until changed: covering the folders inside is the folder above's.
    public var shownSubfolders: Bool
    /// A folder with no view saved, given one on screen and not saved yet.
    public private(set) var isDraft: Bool

    public init(_ use: FolderViewUse) {
        self.use = use
        shown = use.view.keeps
        shownSubfolders = use.own && use.view.subfolders
        isDraft = false
    }

    /// A view for a folder that has none, nothing kept yet: a change on screen makes it, and Save saves it.
    public static func draft(_ view: FolderView) -> FolderViewOnScreen {
        var draft = FolderViewOnScreen(FolderViewUse(view: view, own: true))
        draft.isDraft = true
        return draft
    }

    public var saved: FolderViewKeeps { use.view.keeps }

    /// Whether the folder has a view of its own, saved.
    public var isOwnSaved: Bool { use.own && !isDraft }

    /// The settings whose values on screen, or whether they are kept, aren't what is saved.
    public var unsaved: [FolderViewSetting] { shown.differences(from: saved) }

    /// Whether this folder's view, as saved, covers the folders inside; never one used from above.
    public var savedSubfolders: Bool { use.own && use.view.subfolders }

    public var subfoldersUnsaved: Bool { shownSubfolders != savedSubfolders }

    public var hasUnsavedChanges: Bool { !unsaved.isEmpty || subfoldersUnsaved }

    /// The view saved in its place (Save in another pane): what is changed here and not saved stays as on screen; the
    /// rest shows what is saved.
    public func taking(_ use: FolderViewUse) -> FolderViewOnScreen {
        var next = FolderViewOnScreen(use)
        guard DiskPath(next.use.view.path) == DiskPath(self.use.view.path) else { return next }
        for setting in unsaved {
            next.shown.take(setting, from: shown)
        }
        if subfoldersUnsaved { next.shownSubfolders = shownSubfolders }
        return next
    }
}
