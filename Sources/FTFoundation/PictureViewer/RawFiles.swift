// What the viewer shows of a camera's RAW file, and how a RAW rendered is adjusted
import Foundation

/// What the viewer shows of a camera's RAW file: its embedded JPEG at once and then the RAW rendered from its data,
/// only the JPEG, or only the RAW rendered.
public enum RawFilesShow: String, CaseIterable, Codable, Sendable {
    case embeddedThenRaw, embeddedOnly, rawOnly

    /// The name in the Picture menu and in the RAW Files pull-down of Folder View Options and Tab View Options.
    public var label: String {
        switch self {
        case .embeddedThenRaw: "Embedded JPEG, Then RAW"
        case .embeddedOnly: "Embedded JPEG Only"
        case .rawOnly: "RAW Only"
        }
    }

    /// The short name the RAW Files pull-down's title gives it, beside the switches on: "JPEG, Then RAW".
    public var shortLabel: String {
        switch self {
        case .embeddedThenRaw: "JPEG, Then RAW"
        case .embeddedOnly: "JPEG Only"
        case .rawOnly: "RAW Only"
        }
    }

    /// Whether the embedded JPEG is shown first.
    public var showsEmbedded: Bool { self != .rawOnly }
    /// Whether the RAW is rendered once the file is chosen.
    public var rendersRaw: Bool { self != .embeddedOnly }
}

/// What a RAW rendered is adjusted with: the edits Lightroom or Capture One saved for it (Use Saved Edits), and
/// otherwise Core Image's own adjustment worked out from the picture (Auto-Adjust). Saved edits win: a picture with
/// them is never auto-adjusted on top of them.
public struct RawAdjustments: Hashable, Sendable {
    public var savedEdits: Bool
    public var autoAdjust: Bool

    /// The RAW rendered as Core Image renders it, nothing applied.
    public static let none = RawAdjustments()

    public init(savedEdits: Bool = false, autoAdjust: Bool = false) {
        self.savedEdits = savedEdits
        self.autoAdjust = autoAdjust
    }

    /// Nothing is applied.
    public var isNone: Bool { !savedEdits && !autoAdjust }

    /// Every way a RAW can be asked for, nothing applied first.
    public static let every = [false, true].flatMap { edits in
        [false, true].map { RawAdjustments(savedEdits: edits, autoAdjust: $0) }
    }
}

/// How a pane's viewer shows RAW files: what it shows of them, and what a RAW rendered is adjusted with. Each pane has
/// its own (`PaneViewSizes.rawFiles`), kept with the pane, its tab, at quit, and by tab views and folder views that
/// keep the Viewer's options; the app's, kept with the viewer's settings, is the one chosen last in any pane.
public struct RawFilesOptions: Codable, Equatable, Sendable {
    public var show: RawFilesShow
    /// Use Saved Edits: a RAW rendered with the edits Lightroom or Capture One saved for it, where it has them.
    public var savedEdits: Bool
    /// Auto-Adjust: a RAW with no saved edits applied rendered with Core Image's adjustment of it.
    public var autoAdjust: Bool

    /// Embedded JPEG, Then RAW, nothing applied: today's look, until someone turns one on (the owner, 2026-12-06).
    public init(show: RawFilesShow = .embeddedThenRaw, savedEdits: Bool = false, autoAdjust: Bool = false) {
        self.show = show
        self.savedEdits = savedEdits
        self.autoAdjust = autoAdjust
    }

    /// What a RAW rendered in the pane is adjusted with. Kept whatever it shows: Embedded JPEG Only renders no RAW, and
    /// one J renders there is adjusted as the switches say, which stay ticked, dimmed, in the menu.
    public var adjustments: RawAdjustments { RawAdjustments(savedEdits: savedEdits, autoAdjust: autoAdjust) }

    private enum CodingKeys: String, CodingKey { case show, savedEdits, autoAdjust }

    /// Read back part by part, one not understood as it is at first; an earlier version's choice alone (a string,
    /// written before the switches existed) is what it shows.
    public init(from decoder: any Decoder) throws {
        if let single = try? decoder.singleValueContainer(), let earlier = try? single.decode(String.self) {
            self.init(show: RawFilesShow(rawValue: earlier) ?? .embeddedThenRaw)
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = RawFilesOptions()
        self.init(
            show: (try? container.decode(RawFilesShow.self, forKey: .show)) ?? defaults.show,
            savedEdits: (try? container.decode(Bool.self, forKey: .savedEdits)) ?? defaults.savedEdits,
            autoAdjust: (try? container.decode(Bool.self, forKey: .autoAdjust)) ?? defaults.autoAdjust)
    }

    /// A saved value read back: what it shows and each switch on its own, anything not understood as `defaults` has
    /// it; an earlier version's choice alone (a string) is what it shows, the switches as `defaults` has them.
    public static func sanitize(_ value: JSONNode?, defaults: RawFilesOptions = RawFilesOptions()) -> RawFilesOptions {
        var options = defaults
        if let earlier = value?.string {
            if let show = RawFilesShow(rawValue: earlier) { options.show = show }
            return options
        }
        let record = value?.object ?? [:]
        if let show = record["show"]?.string.flatMap(RawFilesShow.init(rawValue:)) { options.show = show }
        if let on = record["savedEdits"]?.bool { options.savedEdits = on }
        if let on = record["autoAdjust"]?.bool { options.autoAdjust = on }
        return options
    }

    /// `app` with each part changed between `before` and these set as these are: what a pane's change writes to the
    /// app's, so a switch another pane turned meanwhile stays as it was turned there.
    public func changes(from before: RawFilesOptions, appliedTo app: RawFilesOptions) -> RawFilesOptions {
        var next = app
        if before.show != show { next.show = show }
        if before.savedEdits != savedEdits { next.savedEdits = savedEdits }
        if before.autoAdjust != autoAdjust { next.autoAdjust = autoAdjust }
        return next
    }

    /// The switches on, as the RAW Files pull-down's title adds them to what it shows: "Edits, Auto", "Edits",
    /// "Auto"; nil for none.
    private var switchesTitle: String? {
        let on = [(savedEdits, "Edits"), (autoAdjust, "Auto")].filter(\.0).map(\.1)
        return on.isEmpty ? nil : on.joined(separator: ", ")
    }

    /// The RAW Files pull-down's title: what it shows, by its short name, then the switches on, "JPEG, Then RAW ·
    /// Edits, Auto" (the owner, 2026-12-06: short words, so it fits whole). Embedded JPEG Only names no switch, as none
    /// applies to what it shows.
    public var title: String {
        guard show != .embeddedOnly, let switches = switchesTitle else { return show.shortLabel }
        return "\(show.shortLabel) · \(switches)"
    }

    /// As the list of tab views says it: "embedded JPEG, then RAW, saved edits, auto-adjust".
    public var summary: String {
        var parts: [String] =
            switch show {
            case .embeddedThenRaw: ["embedded JPEG, then RAW"]
            case .embeddedOnly: ["embedded JPEG only"]
            case .rawOnly: ["RAW only"]
            }
        if savedEdits { parts.append("saved edits") }
        if autoAdjust { parts.append("auto-adjust") }
        return parts.joined(separator: ", ")
    }
}
