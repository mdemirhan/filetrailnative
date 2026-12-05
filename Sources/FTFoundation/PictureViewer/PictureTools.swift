// The viewer's tools for pictures, and what of them the app keeps
import Foundation

/// A tool the viewer has for pictures. The bar shows each one's symbol while a picture is shown, where Show in Toolbar
/// has it ticked; the Picture menu lists them all, dimmed where they don't apply.
public enum PictureTool: String, CaseIterable, Codable, Sendable, Hashable {
    case histogram, exposureWarnings, focusPeaking, focusPoint, scores, info, liveText, compare, sync, filmstrip

    /// The name in the bar's tooltips and the Picture menu.
    public var label: String {
        switch self {
        case .histogram: "Histogram"
        case .exposureWarnings: "Exposure Warnings"
        case .focusPeaking: "Focus Peaking"
        case .focusPoint: "Focus Point"
        case .scores: "Scores"
        case .info: "Info over Picture"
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
        case .liveText: .viewerLiveText
        case .compare: .viewerCompare
        case .sync: .viewerSyncPictures
        case .filmstrip: .viewerFilmstrip
        }
    }
}

/// Which of the tools that stay on are shown: the filmstrip and the navigator at first, the histogram, the exposure
/// warnings, focus peaking, the focus point, the scores, the info over the picture and Live Text not. Each pane has
/// its own (`PaneViewSizes.pictureTools`), and the app's, kept with the viewer's settings, are those chosen last in any
/// pane. Compare isn't kept: it is begun for a picture, and ends with it.
public struct PictureToolsShown: Codable, Equatable, Sendable {
    public var histogram = false
    public var exposureWarnings = false
    public var focusPeaking = false
    /// The focus point the camera recorded, drawn over the picture (A); off at first.
    public var focusPoint = false
    /// Scores: sharpness, faces and their eyes, and the picture's quality, of the pictures on screen (Q); off at first.
    public var scores = false
    public var info = false
    /// Live Text: the text in the picture shown alone found on the Mac, to select and copy, its dates, addresses,
    /// numbers and links to click (T); off at first, so a Mac that never turns it on never analyzes a picture.
    public var liveText = false
    public var filmstrip = true
    /// The overview of the whole picture over a corner of it while it is zoomed past the pane, with the part shown
    /// marked: the Picture menu's Navigator, with a button in the bar where Show in Toolbar has it ticked.
    public var navigator = true
    /// Sync Pictures (the owner, 2026-12-05): the pictures shown together, Compare's two or several selected, zoom and
    /// move as one; off, each on its own, ⌥ doing the other way for a gesture. On at first.
    public var sync = true

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case histogram, exposureWarnings, focusPeaking, focusPoint, scores, info, liveText, filmstrip, navigator, sync
    }

    /// Read back with each tool as saved, and one saved before it existed (Sync Pictures, Focus Point and Scores,
    /// 2026-12-05; Live Text, 2026-12-06) as it is at first:
    /// settings saved by an earlier version load whole.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = PictureToolsShown()
        histogram = try container.decodeIfPresent(Bool.self, forKey: .histogram) ?? defaults.histogram
        exposureWarnings =
            try container.decodeIfPresent(Bool.self, forKey: .exposureWarnings) ?? defaults.exposureWarnings
        focusPeaking = try container.decodeIfPresent(Bool.self, forKey: .focusPeaking) ?? defaults.focusPeaking
        focusPoint = try container.decodeIfPresent(Bool.self, forKey: .focusPoint) ?? defaults.focusPoint
        scores = try container.decodeIfPresent(Bool.self, forKey: .scores) ?? defaults.scores
        info = try container.decodeIfPresent(Bool.self, forKey: .info) ?? defaults.info
        liveText = try container.decodeIfPresent(Bool.self, forKey: .liveText) ?? defaults.liveText
        filmstrip = try container.decodeIfPresent(Bool.self, forKey: .filmstrip) ?? defaults.filmstrip
        navigator = try container.decodeIfPresent(Bool.self, forKey: .navigator) ?? defaults.navigator
        sync = try container.decodeIfPresent(Bool.self, forKey: .sync) ?? defaults.sync
    }

    /// Each tool a pane shows or not, with its name, in the order of the bar, Navigator last: as Tab View Options and
    /// Folder View Options list them.
    public static var rows: [(title: String, tool: WritableKeyPath<PictureToolsShown, Bool>)] {
        [
            ("Filmstrip", \.filmstrip), ("Histogram", \.histogram), ("Exposure Warnings", \.exposureWarnings),
            ("Focus Peaking", \.focusPeaking), ("Focus Point", \.focusPoint), ("Scores", \.scores),
            ("Info over Picture", \.info), ("Live Text", \.liveText), ("Navigator", \.navigator),
            ("Sync Pictures", \.sync),
        ]
    }

    public subscript(tool: PictureTool) -> Bool {
        get {
            switch tool {
            case .histogram: histogram
            case .exposureWarnings: exposureWarnings
            case .focusPeaking: focusPeaking
            case .focusPoint: focusPoint
            case .scores: scores
            case .info: info
            case .liveText: liveText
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
            case .liveText: liveText = newValue
            case .filmstrip: filmstrip = newValue
            case .sync: sync = newValue
            case .compare: break
            }
        }
    }

    /// `app` with each tool turned on or off between `before` and these set as these are: what a pane's change writes
    /// to the app's, so a tool another pane turned on meanwhile stays on there.
    public func changes(from before: PictureToolsShown, appliedTo app: PictureToolsShown) -> PictureToolsShown {
        var next = app
        for tool: WritableKeyPath<PictureToolsShown, Bool> in [
            \.histogram, \.exposureWarnings, \.focusPeaking, \.focusPoint, \.scores, \.info, \.liveText, \.filmstrip,
            \.navigator, \.sync,
        ] where before[keyPath: tool] != self[keyPath: tool] {
            next[keyPath: tool] = self[keyPath: tool]
        }
        return next
    }

    /// The tools on, as the list of tab views says them: "filmstrip, navigator", or "none".
    public var summary: String {
        let on = [
            (filmstrip, "filmstrip"), (histogram, "histogram"), (exposureWarnings, "exposure warnings"),
            (focusPeaking, "focus peaking"), (focusPoint, "focus point"), (scores, "scores"), (info, "info"),
            (liveText, "live text"),
            (navigator, "navigator"), (sync, "sync"),
        ].filter(\.0).map(\.1)
        return on.isEmpty ? "none" : on.joined(separator: ", ")
    }

    /// A saved value read back: anything not understood is as `defaults` has it.
    public static func sanitize(_ value: JSONNode?, defaults: PictureToolsShown = PictureToolsShown())
        -> PictureToolsShown
    {
        let record = value?.object ?? [:]
        var shown = defaults
        for tool in PictureTool.allCases where tool != .compare {
            if let on = record[tool.rawValue]?.bool { shown[tool] = on }
        }
        if let on = record["navigator"]?.bool { shown.navigator = on }
        return shown
    }
}

/// What the viewer shows of a camera's RAW file: its embedded JPEG at once and then the RAW rendered from its data,
/// only the JPEG, or only the RAW rendered.
public enum RawFilesShow: String, CaseIterable, Codable, Sendable {
    case embeddedThenRaw, embeddedOnly, rawOnly

    /// The name in Settings and the Picture menu.
    public var label: String {
        switch self {
        case .embeddedThenRaw: "Embedded JPEG, Then RAW"
        case .embeddedOnly: "Embedded JPEG Only"
        case .rawOnly: "RAW Only"
        }
    }

    /// Whether the embedded JPEG is shown first.
    public var showsEmbedded: Bool { self != .rawOnly }
    /// Whether the RAW is rendered once the file is chosen.
    public var rendersRaw: Bool { self != .embeddedOnly }
}
