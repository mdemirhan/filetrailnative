import Foundation

/// The settings a folder's view can keep (View ▸ Folder View), in the order Folder View Options lists them: the view
/// (with the one the Viewer closes to, where it is the Viewer), the three that hold in every view, then each view's
/// own options in the toolbar's order, each a setting of its own: the Icons view's icon size, the List's columns, the
/// Compact List's column width, each preview view's size, captions, background and sidecars, and the Viewer's
/// background, sidecars, Read or Edit, picture tools, pointer tool and RAW files.
public enum FolderViewSetting: String, CaseIterable, Sendable, Hashable {
    case view, groupBy, sort, foldersFirst, icons, columns, compactList
    case previewGridSize, previewGridCaptions, previewGridBackground, previewGridSidecars
    case previewRowsSize, previewRowsCaptions, previewRowsBackground, previewRowsSidecars
    case viewerBackground, viewerSidecars, viewerEditing, pictureTools, pointerTool, rawFiles

    /// What the Folder Views list tags it with.
    public var label: String {
        if let preview = previewPart { return "\(preview.layout.title) \(lineTitle)" }
        switch self {
        case .view: return "View"
        case .groupBy: return "Group By"
        case .sort: return "Sort"
        case .foldersFirst: return "Folders First"
        case .icons: return "Icons"
        case .columns: return "Columns"
        case .compactList: return "Compact List"
        case .viewerBackground: return "Viewer Background"
        case .viewerSidecars: return "Viewer Sidecar Files"
        case .viewerEditing: return "Read or Edit"
        default: return lineTitle
        }
    }

    /// What its line in a view's options is called, under the view's name.
    public var lineTitle: String {
        switch self {
        case .icons: "Icon Size"
        case .columns: "Columns"
        case .compactList: "Column Width"
        case .previewGridSize, .previewRowsSize: "Size"
        case .previewGridCaptions, .previewRowsCaptions: "Captions"
        case .previewGridBackground, .previewRowsBackground, .viewerBackground: "Background"
        case .previewGridSidecars, .previewRowsSidecars, .viewerSidecars: "Sidecar Files"
        case .viewerEditing: "Read or Edit"
        case .pictureTools: "Picture Tools"
        case .pointerTool: "Pointer Tool"
        case .rawFiles: "RAW Files"
        case .view, .groupBy, .sort, .foldersFirst: label
        }
    }

    /// Each view's own options, a setting a line, in the toolbar's order of the views and each view's lines in order.
    public static let eachView: [FolderViewSetting] = ExplorerViewMode.menuOrder.flatMap(options(of:))

    /// The view whose own options it is; nil for the settings of every view.
    public var ownView: ExplorerViewMode? {
        switch self {
        case .view, .groupBy, .sort, .foldersFirst: nil
        case .icons: .icons
        case .columns: .details
        case .compactList: .list
        case .previewGridSize, .previewGridCaptions, .previewGridBackground, .previewGridSidecars: .previewGrid
        case .previewRowsSize, .previewRowsCaptions, .previewRowsBackground, .previewRowsSidecars: .previewRows
        case .viewerBackground, .viewerSidecars, .viewerEditing, .pictureTools, .pointerTool, .rawFiles: .viewer
        }
    }

    /// The view's own options of `mode`, a setting a line, in the order its lines show.
    public static func options(of mode: ExplorerViewMode) -> [FolderViewSetting] {
        switch mode {
        case .icons: return [.icons]
        case .details: return [.columns]
        case .list: return [.compactList]
        case .previewGrid, .previewRows:
            guard let layout = mode.previewsLayout else { return [] }
            return PreviewViewKeeps.Part.allCases.map { preview(layout, $0) }
        case .viewer: return ViewerKeeps.Part.allCases.map(viewer)
        }
    }

    /// A part of a preview view's options.
    public static func preview(_ layout: PreviewsLayout, _ part: PreviewViewKeeps.Part) -> FolderViewSetting {
        switch (layout, part) {
        case (.grid, .size): .previewGridSize
        case (.grid, .captions): .previewGridCaptions
        case (.grid, .background): .previewGridBackground
        case (.grid, .sidecars): .previewGridSidecars
        case (.rows, .size): .previewRowsSize
        case (.rows, .captions): .previewRowsCaptions
        case (.rows, .background): .previewRowsBackground
        case (.rows, .sidecars): .previewRowsSidecars
        }
    }

    /// The preview view and the part of its options it is; nil for the others.
    public var previewPart: (layout: PreviewsLayout, part: PreviewViewKeeps.Part)? {
        switch self {
        case .previewGridSize: (.grid, .size)
        case .previewGridCaptions: (.grid, .captions)
        case .previewGridBackground: (.grid, .background)
        case .previewGridSidecars: (.grid, .sidecars)
        case .previewRowsSize: (.rows, .size)
        case .previewRowsCaptions: (.rows, .captions)
        case .previewRowsBackground: (.rows, .background)
        case .previewRowsSidecars: (.rows, .sidecars)
        default: nil
        }
    }

    /// A part of the Viewer's options.
    public static func viewer(_ part: ViewerKeeps.Part) -> FolderViewSetting {
        switch part {
        case .background: .viewerBackground
        case .sidecars: .viewerSidecars
        case .editing: .viewerEditing
        case .pictureTools: .pictureTools
        case .pointerTool: .pointerTool
        case .rawFiles: .rawFiles
        }
    }

    /// The part of the Viewer's options it is; nil for the others.
    public var viewerPart: ViewerKeeps.Part? {
        switch self {
        case .viewerBackground: .background
        case .viewerSidecars: .sidecars
        case .viewerEditing: .editing
        case .pictureTools: .pictureTools
        case .pointerTool: .pointerTool
        case .rawFiles: .rawFiles
        default: nil
        }
    }

    /// The size it keeps; nil for a setting that keeps none (the List's are its columns' widths).
    public var size: ViewSizeKind? {
        switch self {
        case .icons: .icons
        case .compactList: .compactList
        case .previewGridSize: .previewGrid
        case .previewRowsSize: .previewRows
        default: nil
        }
    }

    /// The setting that keeps `size`: a preview view's size alone.
    public init(_ size: ViewSizeKind) {
        switch size {
        case .icons: self = .icons
        case .compactList: self = .compactList
        case .previewGrid: self = .previewGridSize
        case .previewRows: self = .previewRowsSize
        }
    }
}

/// The Viewer's own, which a folder's view and a tab view keep, each part on its own (nil: the pane's own stays): the
/// background behind its pictures and how its strip shows sidecar files, a passing look's as well; Read or Edit; the
/// picture tools; the pointer tool; and how RAW files show. A tab view keeps the last four on rows of its own
/// (`PaneKeeps.viewerEditing`, `PaneKeeps.pictureTools`, `PaneKeeps.pointerTool`, `PaneKeeps.rawFiles`), and leaves
/// them out here.
public struct ViewerKeeps: Codable, Equatable, Sendable {
    /// Its parts, in the order its lines show.
    public enum Part: String, CaseIterable, Sendable {
        case background, sidecars, editing, pictureTools, pointerTool, rawFiles
    }

    public var background: PictureBackground?
    public var sidecars: SidecarMode?
    /// Whether a text opens to be edited.
    public var editing: Bool?
    /// The picture tools shown, the pointer tool apart: theirs is always none here.
    public var pictureTools: PictureToolsShown? {
        didSet { if let tools = pictureTools, tools.pointer != .none { pictureTools = tools.with(pointer: .none) } }
    }
    /// The pointer tool.
    public var pointerTool: PointerTool?
    /// How RAW files show.
    public var rawFiles: RawFilesOptions?

    /// The pointer tool is `pointerTool`, never the one `pictureTools` has.
    public init(
        background: PictureBackground? = nil, sidecars: SidecarMode? = nil, editing: Bool? = nil,
        pictureTools: PictureToolsShown? = nil, pointerTool: PointerTool? = nil, rawFiles: RawFilesOptions? = nil
    ) {
        self.background = background
        self.sidecars = sidecars
        self.editing = editing
        self.pictureTools = pictureTools?.with(pointer: .none)
        self.pointerTool = pointerTool
        self.rawFiles = rawFiles
    }

    /// The picture tools and the pointer tool, kept apart, as one pane has them together.
    public init(tools: PictureToolsShown) {
        self.init(pictureTools: tools, pointerTool: tools.pointer)
    }

    private enum CodingKeys: String, CodingKey {
        case background, sidecars, editing, pictureTools, pointerTool, rawFiles
    }

    /// Each read on its own: one the file doesn't have, or the app doesn't know, isn't kept. A file written before
    /// each part was kept apart always has the background and the sidecars, so keeps them as it did; and one written
    /// before the pointer tool was kept apart has it with the picture tools, so keeps it with them.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let tools = try? container.decode(JSONNode.self, forKey: .pictureTools)
        self.init(
            background: try? container.decode(PictureBackground.self, forKey: .background),
            sidecars: try? container.decode(SidecarMode.self, forKey: .sidecars),
            editing: try? container.decode(Bool.self, forKey: .editing),
            // Tool by tool, as a tab view reads them: one the app gains later is as it first is, the others kept.
            pictureTools: tools.flatMap { $0.object == nil ? nil : PictureToolsShown.sanitize($0) },
            pointerTool: Self.pointerTool(container, tools: tools),
            // Part by part, as the pane's own is read: one the app gains later is as it first is, the others kept.
            rawFiles: (try? container.decode(JSONNode.self, forKey: .rawFiles)).flatMap {
                $0.object == nil ? nil : RawFilesOptions.sanitize($0)
            })
    }

    /// The pointer tool saved on its own, one not understood being none; else the one saved with the picture tools
    /// (`tools`) before it was kept apart; else none kept. Shared with a tab view's pane, which keeps it as this does.
    static func pointerTool<Key: CodingKey>(
        _ container: KeyedDecodingContainer<Key>, key: Key, tools: JSONNode?
    ) -> PointerTool? {
        if let saved = try? container.decode(String.self, forKey: key) {
            return PointerTool(rawValue: saved) ?? PointerTool.none
        }
        return PictureToolsShown.savedPointer(tools)
    }

    private static func pointerTool(_ container: KeyedDecodingContainer<CodingKeys>, tools: JSONNode?) -> PointerTool? {
        pointerTool(container, key: .pointerTool, tools: tools)
    }

    /// Written part by part, the picture tools without the pointer tool, which is written on its own where kept.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(background, forKey: .background)
        try container.encodeIfPresent(sidecars, forKey: .sidecars)
        try container.encodeIfPresent(editing, forKey: .editing)
        try container.encodeIfPresent(pictureTools.map(PictureToolsShown.ToolsAlone.init), forKey: .pictureTools)
        try container.encodeIfPresent(pointerTool, forKey: .pointerTool)
        try container.encodeIfPresent(rawFiles, forKey: .rawFiles)
    }

    /// Each part as the Viewer first is: on the window's background, sidecars folded, a text read, the picture tools,
    /// the pointer tool and RAW files as they first are.
    public static let first = ViewerKeeps(
        background: .window, sidecars: .fold, editing: false, pictureTools: PictureToolsShown(),
        pointerTool: PictureToolsShown().pointer, rawFiles: RawFilesOptions())

    /// The picture tools kept, with the pointer tool kept, over `tools`: what a pane shows with them.
    public func tools(over tools: PictureToolsShown) -> PictureToolsShown {
        (pictureTools ?? tools).with(pointer: pointerTool ?? tools.pointer)
    }

    /// The look alone, as a tab view keeps it here.
    public var look: ViewerKeeps { ViewerKeeps(background: background, sidecars: sidecars) }

    /// Keeps no part.
    public var isEmpty: Bool {
        background == nil && sidecars == nil && editing == nil && pictureTools == nil && pointerTool == nil
            && rawFiles == nil
    }

    public func keeps(_ part: Part) -> Bool {
        switch part {
        case .background: background != nil
        case .sidecars: sidecars != nil
        case .editing: editing != nil
        case .pictureTools: pictureTools != nil
        case .pointerTool: pointerTool != nil
        case .rawFiles: rawFiles != nil
        }
    }

    /// Takes `part` from `other`: kept there, kept here with its value; not kept there (or no `other`), not kept here.
    public mutating func take(_ part: Part, from other: ViewerKeeps?) {
        switch part {
        case .background: background = other?.background
        case .sidecars: sidecars = other?.sidecars
        case .editing: editing = other?.editing
        case .pictureTools: pictureTools = other?.pictureTools
        case .pointerTool: pointerTool = other?.pointerTool
        case .rawFiles: rawFiles = other?.rawFiles
        }
    }

    /// `other` with the parts kept here in place of its own.
    public func applied(to other: ViewerKeeps) -> ViewerKeeps {
        var next = other
        for part in Part.allCases where keeps(part) { next.take(part, from: self) }
        return next
    }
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

/// What a preview view's captions show and where, kept together.
public struct PreviewCaptions: Codable, Equatable, Sendable {
    public var caption: PreviewCaption
    public var place: PreviewCaptionPlace

    public init(caption: PreviewCaption, place: PreviewCaptionPlace = .under) {
        self.caption = caption
        self.place = place
    }

    /// `look`'s.
    public init(_ look: PreviewLook) {
        self.init(caption: look.caption, place: look.captionPlace)
    }
}

/// What a folder's view or a tab view keeps of one preview view, each part on its own (nil follows the pane): its
/// size, its captions (what they show and where), the background behind its pictures, and how it shows sidecar files.
public struct PreviewViewKeeps: Codable, Equatable, Sendable {
    /// Its parts, in the order its lines show.
    public enum Part: String, CaseIterable, Sendable {
        case size, captions, background, sidecars
    }

    public var size: Int?
    public var captions: PreviewCaptions?
    public var background: PictureBackground?
    public var sidecars: SidecarMode?

    public init(
        size: Int? = nil, captions: PreviewCaptions? = nil, background: PictureBackground? = nil,
        sidecars: SidecarMode? = nil
    ) {
        self.size = size
        self.captions = captions
        self.background = background
        self.sidecars = sidecars
    }

    /// Every part kept.
    public init(size: Int, look: PreviewLook, sidecars: SidecarMode = .files) {
        self.init(size: size, captions: PreviewCaptions(look), background: look.background, sidecars: sidecars)
    }

    /// `layout`'s view as `sizes` has it, every part kept.
    public init(_ sizes: FolderViewSizes, _ layout: PreviewsLayout) {
        self.init(
            size: sizes.previewSizes[layout], look: sizes.previewLooks[layout], sidecars: sizes.previewSidecars[layout])
    }

    /// Keeps no part.
    public var isEmpty: Bool { size == nil && captions == nil && background == nil && sidecars == nil }

    public func keeps(_ part: Part) -> Bool {
        switch part {
        case .size: size != nil
        case .captions: captions != nil
        case .background: background != nil
        case .sidecars: sidecars != nil
        }
    }

    /// Takes `part` from `other`: kept there, kept here with its value; not kept there (or no `other`), not kept here.
    public mutating func take(_ part: Part, from other: PreviewViewKeeps?) {
        switch part {
        case .size: size = other?.size
        case .captions: captions = other?.captions
        case .background: background = other?.background
        case .sidecars: sidecars = other?.sidecars
        }
    }

    /// `base` with the captions and background kept here in place of its own.
    public func look(over base: PreviewLook) -> PreviewLook {
        var look = base
        if let captions {
            look.caption = captions.caption
            look.captionPlace = captions.place
        }
        if let background { look.background = background }
        return look
    }

    /// `other` with the parts kept here in place of its own.
    public func applied(to other: PreviewViewKeeps?) -> PreviewViewKeeps {
        var next = other ?? PreviewViewKeeps()
        for part in Part.allCases where keeps(part) { next.take(part, from: self) }
        return next
    }

    private enum CodingKeys: String, CodingKey {
        case size, caption, captionPlace, background, sidecars
        /// The captions and background in one, in a file written before each part was kept apart: that file kept
        /// every part.
        case look
        /// The size in a file written before December 2026 (`SavedSize`).
        case sizes
    }

    /// Preview Grid's, each part checked as `init(from:_:)` checks it.
    public init(from decoder: any Decoder) throws {
        try self.init(from: decoder, .grid)
    }

    /// `layout`'s, each part checked; one the file doesn't have or know isn't kept. A file written before each part
    /// was kept apart (one with `look`) kept every part: a size or captions it doesn't have are as the view first is,
    /// and sidecars it doesn't have are shown as files, as it wrote them only when folded.
    init(from decoder: any Decoder, _ layout: PreviewsLayout) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let size =
            ViewSizeKind.read(.previews(layout), from: container, .size)
            ?? ViewSizeKind.read(.previews(layout), from: container, .sizes)
        let sidecars = try? container.decode(SidecarMode.self, forKey: .sidecars)
        if container.contains(.look) {
            let look = (try? container.decode(PreviewLook.self, forKey: .look)) ?? PreviewLooks.defaults[layout]
            self.init(
                size: size ?? AppPreferenceLimits.previewSizeDefault(layout), look: look, sidecars: sidecars ?? .files)
            return
        }
        func read<Choice: RawRepresentable>(_ key: CodingKeys) -> Choice? where Choice.RawValue == String {
            (try? container.decode(String.self, forKey: key)).flatMap(Choice.init(rawValue:))
        }
        let caption: PreviewCaption? = read(.caption)
        let place: PreviewCaptionPlace? = read(.captionPlace)
        let first = PreviewLooks.defaults[layout]
        self.init(
            size: size,
            // What they show decides: a place alone, or with a caption not understood, keeps no captions.
            captions: caption.map { PreviewCaptions(caption: $0, place: place ?? first.captionPlace) },
            background: read(.background), sidecars: sidecars)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(size, forKey: .size)
        try container.encodeIfPresent(captions?.caption, forKey: .caption)
        try container.encodeIfPresent(captions?.place, forKey: .captionPlace)
        try container.encodeIfPresent(background, forKey: .background)
        try container.encodeIfPresent(sidecars, forKey: .sidecars)
    }
}

/// The views' sizes and options a folder's view or a tab view keeps, each only if kept: nil follows the pane. Each
/// preview view's size, captions, background and sidecar files are kept each on its own.
public struct ViewSizesKeeps: Codable, Equatable, Sendable {
    public var iconSize: Int?
    public var compactListWidth: Int?
    /// Each preview view's parts kept; nil where it keeps none.
    public private(set) var previewGrid: PreviewViewKeeps?
    public private(set) var previewRows: PreviewViewKeeps?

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
        self[.grid] = previewGrid
        self[.rows] = previewRows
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

    /// A preview view's parts kept; nil where it keeps none. One set keeping none is nil.
    public subscript(layout: PreviewsLayout) -> PreviewViewKeeps? {
        get { layout == .grid ? previewGrid : previewRows }
        set {
            let kept = newValue?.isEmpty == true ? nil : newValue
            if layout == .grid { previewGrid = kept } else { previewRows = kept }
        }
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

    /// `layout`'s view under `key`; nil when the file has none, it can't be read, or it keeps nothing.
    private static func read(
        _ layout: PreviewsLayout, from container: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys
    ) -> PreviewViewKeeps? {
        guard container.contains(key), let decoder = try? container.superDecoder(forKey: key) else { return nil }
        return try? PreviewViewKeeps(from: decoder, layout)
    }

    /// Whether anything of `size`'s view is kept: the size of the Icons view or the Compact List, any part of a
    /// preview view's.
    public func keeps(_ size: ViewSizeKind) -> Bool {
        switch size {
        case .icons: iconSize != nil
        case .compactList: compactListWidth != nil
        case .previewGrid: previewGrid != nil
        case .previewRows: previewRows != nil
        }
    }

    /// The views something is kept of, in the order the sheet lists them.
    public var kept: [ViewSizeKind] { ViewSizeKind.allCases.filter(keeps) }

    public var isEmpty: Bool { kept.isEmpty }

    /// `sizes` with the ones kept here in place of theirs.
    public func applied(to sizes: FolderViewSizes) -> FolderViewSizes {
        var next = sizes
        if let iconSize { next.iconSize = iconSize }
        if let compactListWidth { next.compactListWidth = compactListWidth }
        for layout in PreviewsLayout.allCases {
            guard let kept = self[layout] else { continue }
            if let size = kept.size { next.previewSizes[layout] = size }
            next.previewLooks[layout] = kept.look(over: next.previewLooks[layout])
            if let sidecars = kept.sidecars { next.previewSidecars[layout] = sidecars }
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
            if let size = kept.size { next.previewPointSizes[layout] = size }
            next.previewLooks[layout] = kept.look(over: next.previewLooks[layout])
            if let sidecars = kept.sidecars { next.previewSidecars[layout] = sidecars }
        }
        return next
    }

    /// `other` with the ones kept here in place of its own, part by part.
    public func applied(to other: ViewSizesKeeps) -> ViewSizesKeeps {
        var next = other
        if let iconSize { next.iconSize = iconSize }
        if let compactListWidth { next.compactListWidth = compactListWidth }
        for layout in PreviewsLayout.allCases {
            guard let kept = self[layout] else { continue }
            next[layout] = kept.applied(to: other[layout])
        }
        return next
    }

    /// Takes all of `size`'s view from `other`: kept there, kept here with its value; not kept there, not kept here.
    public mutating func take(_ size: ViewSizeKind, from other: ViewSizesKeeps) {
        switch size {
        case .icons: iconSize = other.iconSize
        case .compactList: compactListWidth = other.compactListWidth
        case .previewGrid: previewGrid = other.previewGrid
        case .previewRows: previewRows = other.previewRows
        }
    }

    /// Takes `part` of `layout`'s view from `other`, as `take(_:from:)` takes a size.
    public mutating func take(_ part: PreviewViewKeeps.Part, of layout: PreviewsLayout, from other: ViewSizesKeeps) {
        var preview = self[layout] ?? PreviewViewKeeps()
        preview.take(part, from: other[layout])
        self[layout] = preview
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
    /// The Icons view's icon size, the Compact List's column width and each preview view's size, captions,
    /// background and sidecars, each kept on its own.
    public var sizes: ViewSizesKeeps
    /// The Viewer's background and sidecars, Read or Edit and picture tools, whatever view the folder shows in, each
    /// kept on its own; nil where it keeps none. One set keeping none is nil.
    public var viewer: ViewerKeeps? {
        didSet { if viewer?.isEmpty == true { viewer = nil } }
    }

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
        self.viewer = viewer?.isEmpty == true ? nil : viewer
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
        case .icons: sizes.iconSize != nil
        case .compactList: sizes.compactListWidth != nil
        default:
            if let preview = setting.previewPart {
                sizes[preview.layout]?.keeps(preview.part) == true
            } else if let part = setting.viewerPart {
                viewer?.keeps(part) == true
            } else {
                false
            }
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
        case .icons: sizes.iconSize = other.sizes.iconSize
        case .compactList: sizes.compactListWidth = other.sizes.compactListWidth
        default:
            if let preview = setting.previewPart {
                sizes.take(preview.part, of: preview.layout, from: other.sizes)
            } else if let part = setting.viewerPart {
                var next = viewer ?? ViewerKeeps()
                next.take(part, from: other.viewer)
                viewer = next
            }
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
