// The viewer's tools for pictures, and what of them the app keeps
import Foundation

/// A tool the viewer has for pictures. The bar shows each one's symbol while a picture is shown, where Show in Toolbar
/// has it ticked; the Picture menu lists them all, dimmed where they don't apply.
public enum PictureTool: String, CaseIterable, Codable, Sendable, Hashable {
    case histogram, exposureWarnings, focusPeaking, focusPoint, scores, info, zoomTool, selectArea, liveText, compare,
        sync, filmstrip

    /// The name in the bar's tooltips and the Picture menu.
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
        case .compare: "Compare"
        case .sync: "Sync Pictures"
        case .filmstrip: "Filmstrip"
        }
    }

    /// The SF Symbol of its button in the bar.
    public var symbol: String {
        switch self {
        case .histogram: "chart.bar.xaxis"
        case .exposureWarnings: "exclamationmark.triangle"
        case .focusPeaking: "scope"
        case .focusPoint: "viewfinder"
        case .scores: "gauge.with.needle"
        case .info: "info.circle"
        case .zoomTool: "plus.magnifyingglass"
        case .selectArea: "rectangle.dashed"
        case .liveText: "text.viewfinder"
        case .compare: "rectangle.split.2x1"
        case .sync: "link"
        case .filmstrip: "film"
        }
    }

    /// Its row of the shortcut table.
    public var command: ShortcutCommandID {
        switch self {
        case .histogram: .viewerHistogram
        case .exposureWarnings: .viewerExposureWarnings
        case .focusPeaking: .viewerFocusPeaking
        case .focusPoint: .viewerFocusPoint
        case .scores: .viewerScores
        case .info: .viewerInfo
        case .zoomTool: .viewerZoomTool
        case .selectArea: .viewerSelectArea
        case .liveText: .viewerLiveText
        case .compare: .viewerCompare
        case .sync: .viewerSyncPictures
        case .filmstrip: .viewerFilmstrip
        }
    }

    /// The pointer tool it turns on and off; nil for a tool that isn't one.
    public var pointer: PointerTool? {
        switch self {
        case .zoomTool: .zoom
        case .selectArea: .selectArea
        case .liveText: .liveText
        default: nil
        }
    }
}

/// What a press on a picture in the Viewer does, one tool at a time (the owner, 2026-12-06): with none, a double-click
/// zooms and a drag moves a zoomed picture; Zoom zooms with a click too; Select Area draws an area to copy at the
/// picture's own pixels; Live Text selects the text found in the picture. A double-click zooms with any of them, but
/// on a word Live Text found.
public enum PointerTool: String, CaseIterable, Codable, Sendable, Hashable {
    case none, zoom, selectArea, liveText

    /// Its name in the Pointer Tool pop-up of Folder View Options and Tab View Options.
    public var label: String {
        switch self {
        case .none: "None"
        case .zoom: "Zoom"
        case .selectArea: "Select Area"
        case .liveText: "Live Text"
        }
    }

    /// The picture tool whose button, item and key turn it on and off; nil for none.
    public var tool: PictureTool? {
        switch self {
        case .none: nil
        case .zoom: .zoomTool
        case .selectArea: .selectArea
        case .liveText: .liveText
        }
    }
}

/// Which of the tools that stay on are shown, and the pointer tool: the filmstrip and the navigator at first, the
/// histogram, the exposure warnings, focus peaking, the focus point, the scores and the info over the picture not, and
/// no pointer tool. Each pane has its own (`PaneViewSizes.pictureTools`), and the app's, kept with the viewer's
/// settings, are those chosen last in any pane. Compare isn't kept: it is begun for a picture, and ends with it.
public struct PictureToolsShown: Codable, Equatable, Sendable {
    public var histogram = false
    public var exposureWarnings = false
    public var focusPeaking = false
    /// The focus point the camera recorded, drawn over the picture (A); off at first.
    public var focusPoint = false
    /// Scores: sharpness, faces and their eyes, and the picture's quality, of the pictures on screen (Q); off at first.
    public var scores = false
    public var info = false
    /// What a press on the picture does: one pointer tool, or none at first, so a Mac that never turns Live Text on
    /// never analyzes a picture.
    public var pointer = PointerTool.none
    public var filmstrip = true
    /// The overview of the whole picture over a corner of it while it is zoomed past the pane, with the part shown
    /// marked: the Picture menu's Navigator, with a button in the bar where Show in Toolbar has it ticked.
    public var navigator = true
    /// Sync Pictures (the owner, 2026-12-05): the pictures shown together, Compare's two or several selected, zoom and
    /// move as one; off, each on its own, ⌥ doing the other way for a gesture. On at first.
    public var sync = true

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case histogram, exposureWarnings, focusPeaking, focusPoint, scores, info, pointer, filmstrip, navigator, sync
    }

    /// What settings saved before the pointer tools said: Live Text on or off (2026-12-06).
    private enum EarlierKeys: String, CodingKey { case liveText }

    /// Read back with each tool as saved, and one saved before it existed (Sync Pictures, Focus Point and Scores,
    /// 2026-12-05; the pointer tool, 2026-12-06) as it is at first, or for the pointer tool as Live Text was saved:
    /// settings saved by an earlier version load whole, and one that had Live Text on has it on still.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let earlier = try decoder.container(keyedBy: EarlierKeys.self)
        let defaults = PictureToolsShown()
        histogram = try container.decodeIfPresent(Bool.self, forKey: .histogram) ?? defaults.histogram
        exposureWarnings =
            try container.decodeIfPresent(Bool.self, forKey: .exposureWarnings) ?? defaults.exposureWarnings
        focusPeaking = try container.decodeIfPresent(Bool.self, forKey: .focusPeaking) ?? defaults.focusPeaking
        focusPoint = try container.decodeIfPresent(Bool.self, forKey: .focusPoint) ?? defaults.focusPoint
        scores = try container.decodeIfPresent(Bool.self, forKey: .scores) ?? defaults.scores
        info = try container.decodeIfPresent(Bool.self, forKey: .info) ?? defaults.info
        // A tool a later version adds is no tool here, as one not understood is.
        let saved = (try? container.decodeIfPresent(String.self, forKey: .pointer)) ?? nil
        let liveText = (try? earlier.decodeIfPresent(Bool.self, forKey: .liveText)) ?? nil
        pointer = Self.pointer(saved: saved, liveText: liveText, defaults: defaults.pointer)
        filmstrip = try container.decodeIfPresent(Bool.self, forKey: .filmstrip) ?? defaults.filmstrip
        navigator = try container.decodeIfPresent(Bool.self, forKey: .navigator) ?? defaults.navigator
        sync = try container.decodeIfPresent(Bool.self, forKey: .sync) ?? defaults.sync
    }

    /// The pointer tool a saved value says: its own where it has one, a tool not understood being none; else Live Text
    /// where an earlier version saved it on, none where it saved it off; else `defaults`.
    private static func pointer(saved: String?, liveText: Bool?, defaults: PointerTool) -> PointerTool {
        if let saved { return PointerTool(rawValue: saved) ?? .none }
        if let liveText { return liveText ? .liveText : .none }
        return defaults
    }

    /// Each tool a pane shows or not, with its name, in the order of the bar, Navigator last: as the Picture Tools
    /// pull-down of Tab View Options and Folder View Options lists them. The pointer tool has a line of its own.
    public static var rows: [(title: String, tool: WritableKeyPath<PictureToolsShown, Bool>)] {
        [
            ("Filmstrip", \.filmstrip), ("Histogram", \.histogram), ("Exposure Warnings", \.exposureWarnings),
            ("Focus Peaking", \.focusPeaking), ("Focus Point", \.focusPoint), ("Scores", \.scores),
            ("Info over Picture", \.info), ("Navigator", \.navigator), ("Sync Pictures", \.sync),
        ]
    }

    /// Whether `tool` is on; a pointer tool is on while it is the pointer tool. Turning one on turns the pointer tool
    /// on before it off, and turning the one on off leaves none.
    public subscript(tool: PictureTool) -> Bool {
        get {
            switch tool {
            case .histogram: histogram
            case .exposureWarnings: exposureWarnings
            case .focusPeaking: focusPeaking
            case .focusPoint: focusPoint
            case .scores: scores
            case .info: info
            case .zoomTool, .selectArea, .liveText: pointer == tool.pointer
            case .filmstrip: filmstrip
            case .sync: sync
            case .compare: false
            }
        }
        set {
            switch tool {
            case .histogram: histogram = newValue
            case .exposureWarnings: exposureWarnings = newValue
            case .focusPeaking: focusPeaking = newValue
            case .focusPoint: focusPoint = newValue
            case .scores: scores = newValue
            case .info: info = newValue
            case .zoomTool, .selectArea, .liveText:
                guard let own = tool.pointer else { return }
                if newValue {
                    pointer = own
                } else if pointer == own {
                    pointer = .none
                }
            case .filmstrip: filmstrip = newValue
            case .sync: sync = newValue
            case .compare: break
            }
        }
    }

    /// `app` with each tool turned on or off between `before` and these set as these are, and the pointer tool where it
    /// changed: what a pane's change writes to the app's, so a tool another pane turned on meanwhile stays on there.
    public func changes(from before: PictureToolsShown, appliedTo app: PictureToolsShown) -> PictureToolsShown {
        var next = app
        for tool: WritableKeyPath<PictureToolsShown, Bool> in [
            \.histogram, \.exposureWarnings, \.focusPeaking, \.focusPoint, \.scores, \.info, \.filmstrip, \.navigator,
            \.sync,
        ] where before[keyPath: tool] != self[keyPath: tool] {
            next[keyPath: tool] = self[keyPath: tool]
        }
        if before.pointer != pointer { next.pointer = pointer }
        return next
    }

    /// The tools on and the pointer tool, as the list of tab views says them: "filmstrip, navigator, zoom tool", or
    /// "none".
    public var summary: String {
        let on = [
            (filmstrip, "filmstrip"), (histogram, "histogram"), (exposureWarnings, "exposure warnings"),
            (focusPeaking, "focus peaking"), (focusPoint, "focus point"), (scores, "scores"), (info, "info"),
            (navigator, "navigator"), (sync, "sync"),
        ].filter(\.0).map(\.1)
        let all = on + (pointer.tool.map { [$0.label.lowercased()] } ?? [])
        return all.isEmpty ? "none" : all.joined(separator: ", ")
    }

    /// These tools, with `pointer` as the pointer tool.
    public func with(pointer: PointerTool) -> PictureToolsShown {
        var next = self
        next.pointer = pointer
        return next
    }

    /// The pointer tool a saved value names, on its own or as Live Text was saved before the pointer tools; nil where
    /// it names none: how a folder's view or a tab view saved while the picture tools kept the pointer tool with them
    /// is read as keeping it.
    public static func savedPointer(_ value: JSONNode?) -> PointerTool? {
        guard let record = value?.object, record["pointer"] != nil || record["liveText"] != nil else { return nil }
        return pointer(saved: record["pointer"]?.string, liveText: record["liveText"]?.bool, defaults: .none)
    }

    /// The tools alone, the pointer tool left out: as a folder's view and a tab view write them, keeping the pointer
    /// tool on a line of its own (`ViewerKeeps.pointerTool`, `PaneKeeps.pointerTool`).
    struct ToolsAlone: Encodable {
        let shown: PictureToolsShown

        func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(shown.histogram, forKey: .histogram)
            try container.encode(shown.exposureWarnings, forKey: .exposureWarnings)
            try container.encode(shown.focusPeaking, forKey: .focusPeaking)
            try container.encode(shown.focusPoint, forKey: .focusPoint)
            try container.encode(shown.scores, forKey: .scores)
            try container.encode(shown.info, forKey: .info)
            try container.encode(shown.filmstrip, forKey: .filmstrip)
            try container.encode(shown.navigator, forKey: .navigator)
            try container.encode(shown.sync, forKey: .sync)
        }
    }

    /// A saved value read back: anything not understood is as `defaults` has it, a pointer tool not understood none;
    /// one saved before the pointer tools is Live Text where Live Text was saved on.
    public static func sanitize(_ value: JSONNode?, defaults: PictureToolsShown = PictureToolsShown())
        -> PictureToolsShown
    {
        let record = value?.object ?? [:]
        var shown = defaults
        for tool in PictureTool.allCases where tool != .compare && tool.pointer == nil {
            if let on = record[tool.rawValue]?.bool { shown[tool] = on }
        }
        if let on = record["navigator"]?.bool { shown.navigator = on }
        shown.pointer = pointer(
            saved: record["pointer"]?.string, liveText: record["liveText"]?.bool, defaults: defaults.pointer)
        return shown
    }
}
