// The buttons the viewer's bar can show, and which of them Show in Toolbar has ticked
import Foundation

/// What a viewer shows, for which buttons can go on its bar: Show in Toolbar lists those of the kind shown.
public enum ViewerFileKind: Sendable, Equatable, CaseIterable {
    case picture
    case text
    case pdf
    /// A movie or a sound.
    case media
    /// What Quick Look shows (a document, a font, an app) and what isn't shown (a folder, a file too large).
    case other
}

/// A button, or a pair of them, that the viewer's bar shows where it applies and Show in Toolbar has it ticked. The
/// case order is the bar's order from left to right, and Show in Toolbar's from top to bottom.
public enum ViewerToolbarItem: String, CaseIterable, Codable, Sendable, Hashable {
    // The picture's tools, then how the pane's RAWs are rendered.
    case histogram, exposureWarnings, focusPeaking, focusPoint, scores, info, navigator, rawPreview, useSavedEdits,
        autoAdjust
    // The pointer tools, one at a time.
    case zoomTool, selectArea, liveText
    // Compare's, Sync Pictures and the selection's.
    case compare, makeSelect, swapCompare, sync, extendSelection
    // Text's, never on the bar with Compare's.
    case find, wrapLines, lineNumbers, textSize, openInEditor
    // The zoom and the turn.
    case faces, focusZoom, zoom, rotate
    // What every file in the Viewer has, last, as Show in Toolbar lists it.
    case filmstrip, nextAfterTagKey

    /// Its name in Show in Toolbar.
    public var label: String {
        switch self {
        case .histogram: "Histogram"
        case .exposureWarnings: "Exposure Warnings"
        case .focusPeaking: "Focus Peaking"
        case .focusPoint: "Focus Point"
        case .scores: "Scores"
        case .info: "Info over Picture"
        case .zoomTool: "Zoom Tool"
        case .selectArea: "Select Area"
        case .liveText: "Live Text"
        case .navigator: "Navigator"
        case .rawPreview: "Embedded JPEG"
        case .useSavedEdits: "Use Saved Edits"
        case .autoAdjust: "Auto-Adjust"
        case .find: "Find"
        case .wrapLines: "Wrap Lines"
        case .lineNumbers: "Line Numbers"
        case .textSize: "Text Size"
        case .openInEditor: "Edit in Text Editor"
        case .compare: "Compare"
        case .makeSelect: "Make Select"
        case .swapCompare: "Swap Select and Candidate"
        case .sync: "Sync Pictures"
        case .extendSelection: "Extend Selection"
        case .filmstrip: "Filmstrip"
        case .nextAfterTagKey: "Show Next File After a Tag Key"
        case .faces: "Zoom to Faces and Subjects"
        case .focusZoom: "Zoom to Focus Point"
        case .zoom: "Zoom"
        case .rotate: "Rotate"
        }
    }

    /// The kinds of file whose bar it can be on, and whose Show in Toolbar lists it.
    public var kinds: Set<ViewerFileKind> {
        switch self {
        case .histogram, .exposureWarnings, .focusPeaking, .focusPoint, .scores, .info, .zoomTool, .selectArea,
            .liveText, .navigator, .rawPreview, .useSavedEdits, .autoAdjust, .compare, .makeSelect, .swapCompare, .sync,
            .extendSelection, .faces, .focusZoom, .rotate:
            [.picture]
        case .wrapLines, .lineNumbers, .textSize: [.text]
        // And a document Quick Look shows with text to find in it.
        case .find: [.text, .pdf, .other]
        // RTF and the documents a text editor edits are shown by Quick Look.
        case .openInEditor: [.text, .other]
        // Quick Look's documents that zoom (a Word document, a spreadsheet) as well.
        case .zoom: [.picture, .pdf, .other]
        case .filmstrip, .nextAfterTagKey: Set(ViewerFileKind.allCases)
        }
    }

    /// The buttons of a new install, and of a bar never changed in Show in Toolbar: the picture's tools, the focus
    /// point among them (the owner, 2026-12-05; Scores and Zoom to Focus Point are left to Show
    /// in Toolbar, the bar being full), the three pointer tools, so they read as one group (the owner, 2026-12-06),
    /// Compare, Sync Pictures and the filmstrip, the faces, the zoom and the turn.
    public static let defaults: Set<ViewerToolbarItem> = [
        .histogram, .exposureWarnings, .focusPeaking, .focusPoint, .info, .zoomTool, .selectArea, .liveText,
        .compare, .sync, .filmstrip, .faces, .zoom, .rotate,
    ]
}

/// A heading of Show in Toolbar, with its items in the bar's order.
public struct ViewerToolbarSection: Sendable, Equatable {
    public var title: String
    public var items: [ViewerToolbarItem]

    /// Every section, in Show in Toolbar's order: what belongs to the kind of file first, what every file has last.
    public static let all: [ViewerToolbarSection] = [
        ViewerToolbarSection(
            title: "Picture Tools",
            items: [
                .histogram, .exposureWarnings, .focusPeaking, .focusPoint, .scores, .info, .navigator, .rawPreview,
                .useSavedEdits, .autoAdjust,
            ]),
        ViewerToolbarSection(title: "Pointer Tools", items: [.zoomTool, .selectArea, .liveText]),
        ViewerToolbarSection(
            title: "Compare, Sync and Selection", items: [.compare, .makeSelect, .swapCompare, .sync, .extendSelection]),
        ViewerToolbarSection(title: "Text", items: [.find, .wrapLines, .lineNumbers, .textSize, .openInEditor]),
        ViewerToolbarSection(title: "Zoom and Turn", items: [.faces, .focusZoom, .zoom, .rotate]),
        ViewerToolbarSection(title: "Every File", items: [.filmstrip, .nextAfterTagKey]),
    ]

    /// The sections Show in Toolbar lists for a kind of file, each with only the items that kind can show; a PDF's
    /// Find comes under Text, its zoom under Zoom and Turn. A section left with no items isn't listed.
    public static func sections(for kind: ViewerFileKind) -> [ViewerToolbarSection] {
        all.compactMap { section in
            let items = section.items.filter { $0.kinds.contains(kind) }
            return items.isEmpty ? nil : ViewerToolbarSection(title: section.title, items: items)
        }
    }
}

/// Which buttons Show in Toolbar has ticked, as the app keeps them (`TextViewerSettings.toolbarItems`): nil for a bar
/// never changed, which follows `ViewerToolbarItem.defaults` as later versions add to it; otherwise the items ticked,
/// in the case order.
public enum ViewerToolbar {
    /// The items ticked, from what is kept.
    public static func shown(_ kept: [ViewerToolbarItem]?) -> Set<ViewerToolbarItem> {
        kept.map(Set.init) ?? ViewerToolbarItem.defaults
    }

    /// What is kept once `item` is ticked or unticked: nil again when the ticks come back to the default's, so the bar
    /// follows the default from then on as if never changed.
    public static func setting(
        _ item: ViewerToolbarItem, shown on: Bool, in kept: [ViewerToolbarItem]?
    ) -> [ViewerToolbarItem]? {
        var next = shown(kept)
        if on { next.insert(item) } else { next.remove(item) }
        return next == ViewerToolbarItem.defaults ? nil : ordered(next)
    }

    /// What is kept once `item` is ticked if it wasn't, or unticked if it was.
    public static func toggling(_ item: ViewerToolbarItem, in kept: [ViewerToolbarItem]?) -> [ViewerToolbarItem]? {
        setting(item, shown: !shown(kept).contains(item), in: kept)
    }

    /// A saved value read back: a list of the items' names in any order, unknown and repeated names left out (a button
    /// a later version took away, Copy Text in Picture's); nil for none or anything that isn't a list, which is the
    /// default, and for the default's ticks, as `setting` keeps them, so a bar that had only a button since taken away
    /// added follows the default again. An empty list is kept: every button unticked.
    public static func sanitize(_ value: JSONNode?) -> [ViewerToolbarItem]? {
        guard let names = value?.array else { return nil }
        let items = Set(names.compactMap { $0.string.flatMap(ViewerToolbarItem.init(rawValue:)) })
        return items == ViewerToolbarItem.defaults ? nil : ordered(items)
    }

    private static func ordered(_ items: Set<ViewerToolbarItem>) -> [ViewerToolbarItem] {
        ViewerToolbarItem.allCases.filter(items.contains)
    }
}
