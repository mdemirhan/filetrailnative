// The Previews view's own options (its sizes, layout and captions) and the background behind pictures
import Foundation

/// How the Previews view lays its pictures out: in square places of one size (Grid), or every picture at the row's
/// height with its width by its own shape, each row filled to the pane's width (Rows).
public enum PreviewsLayout: String, Codable, CaseIterable, Sendable, Hashable {
    case grid, rows

    /// What View ▸ Layout and the status bar call it.
    public var title: String {
        switch self {
        case .grid: "Grid"
        case .rows: "Rows"
        }
    }

    /// The command that chooses it.
    public var command: AppCommand {
        switch self {
        case .grid: .previewLayoutGrid
        case .rows: .previewLayoutRows
        }
    }
}

/// What a picture's caption shows: nothing, its name, or its name and a line of details (the exposure of a picture
/// that has it, else the file's size and a PDF's pages).
public enum PreviewCaption: String, Codable, CaseIterable, Sendable, Hashable {
    case none, name, details

    public var title: String {
        switch self {
        case .none: "None"
        case .name: "Name"
        case .details: "Details"
        }
    }

    /// How many lines it takes.
    public var lineCount: Int {
        switch self {
        case .none: 0
        case .name: 1
        case .details: 2
        }
    }

    public var command: AppCommand {
        switch self {
        case .none: .previewCaptionNone
        case .name: .previewCaptionName
        case .details: .previewCaptionDetails
        }
    }
}

/// Where a caption goes: below the item, or on top of a picture's foot on a dark fade. Below is below in both layouts;
/// what isn't a picture (a folder, a document, an icon) keeps its caption below whatever is chosen.
public enum PreviewCaptionPlace: String, Codable, CaseIterable, Sendable, Hashable {
    case under, over

    public var title: String {
        switch self {
        case .under: "Below"
        case .over: "On Top"
        }
    }

    public var command: AppCommand {
        switch self {
        case .under: .previewCaptionsUnder
        case .over: .previewCaptionsOver
        }
    }
}

/// The Previews view's layout and captions, which a pane keeps with its size, as the rest of a view's options.
public struct PreviewLook: Codable, Equatable, Sendable, Hashable {
    public var layout: PreviewsLayout
    public var caption: PreviewCaption
    public var captionPlace: PreviewCaptionPlace

    public init(layout: PreviewsLayout, caption: PreviewCaption, captionPlace: PreviewCaptionPlace) {
        self.layout = layout
        self.caption = caption
        self.captionPlace = captionPlace
    }

    /// Grid, with the name under each picture.
    public static let defaults = PreviewLook(layout: .grid, caption: .name, captionPlace: .under)

    /// What View ▸ Layout's or Captions' `command` makes of `look` (Switch Layout: the other layout); any other
    /// command leaves it as it is.
    public static func apply(_ command: AppCommand, to look: inout PreviewLook) {
        if command == .togglePreviewLayout { look.layout = look.layout == .grid ? .rows : .grid }
        if let layout = PreviewsLayout.allCases.first(where: { $0.command == command }) { look.layout = layout }
        if let caption = PreviewCaption.allCases.first(where: { $0.command == command }) { look.caption = caption }
        if let place = PreviewCaptionPlace.allCases.first(where: { $0.command == command }) {
            look.captionPlace = place
        }
    }

    /// As a line names it: "Rows, name under", "Grid, no captions".
    public var summary: String { "\(layout.title), \(captionsSummary)" }

    /// The captions as a line names them: "name under", "no captions".
    public var captionsSummary: String {
        caption == .none ? "no captions" : "\(caption.title.lowercased()) \(captionPlace == .under ? "under" : "over")"
    }

    /// Read part by part: one the file doesn't have, or doesn't know, is as it first is.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func read<Choice: RawRepresentable>(_ key: CodingKeys, _ fallback: Choice) -> Choice
        where Choice.RawValue == String {
            (try? container.decode(String.self, forKey: key)).flatMap(Choice.init(rawValue:)) ?? fallback
        }
        self.init(
            layout: read(.layout, Self.defaults.layout), caption: read(.caption, Self.defaults.caption),
            captionPlace: read(.captionPlace, Self.defaults.captionPlace))
    }
}

/// The Previews view's options as its menus list them, group by group: Layout, Captions (what they show, then where),
/// then Sidecar Files where they can be folded. The toolbar's view menu and the status bar's options button both list
/// these, so the two list the same.
public struct PreviewOptionGroup {
    public let heading: String?
    public let choices: [(title: String, command: AppCommand)]

    public static func all(sidecars: Bool) -> [PreviewOptionGroup] {
        var groups = [
            PreviewOptionGroup(heading: "Layout", choices: PreviewsLayout.allCases.map { ($0.title, $0.command) }),
            PreviewOptionGroup(heading: "Captions", choices: PreviewCaption.allCases.map { ($0.title, $0.command) }),
            PreviewOptionGroup(heading: nil, choices: PreviewCaptionPlace.allCases.map { ($0.title, $0.command) }),
        ]
        if sidecars {
            groups.append(
                PreviewOptionGroup(
                    heading: "Sidecar Files", choices: SidecarMode.allCases.map { ($0.title, $0.command) }))
        }
        return groups
    }
}

/// What is behind the pictures in the Previews view and the viewer: the window's own background, or a fixed grey or
/// black to judge a picture against. One setting for the app.
public enum PictureBackground: String, Codable, CaseIterable, Sendable {
    case window, neutralGrey, black

    public var title: String {
        switch self {
        case .window: "Window"
        case .neutralGrey: "Neutral Grey"
        case .black: "Black"
        }
    }

    public var command: AppCommand {
        switch self {
        case .window: .pictureBackgroundWindow
        case .neutralGrey: .pictureBackgroundNeutralGrey
        case .black: .pictureBackgroundBlack
        }
    }

    /// The color, from black to white in sRGB; nil for the window's own. Neutral grey is 18% grey, a photographer's
    /// grey card, which reflects 18% of the light: 118 of 255 in sRGB, the same in light and dark.
    public var white: Double? {
        switch self {
        case .window: nil
        case .neutralGrey: 118.0 / 255
        case .black: 0
        }
    }

    /// Whether what is written over it (captions, group titles) is light.
    public var wantsLightText: Bool { self != .window }
}

/// The Previews view's sizes, each layout's its own at each density: Grid's is a place's side, Rows' a row's height. The
/// same number shows pictures at very different sizes in the two, so switching layout brings back the one set last in
/// it, and nothing is converted between them.
public struct PreviewSizes: Codable, Equatable, Sendable {
    public var grid: DensitySizes
    public var rows: DensitySizes

    public init(grid: DensitySizes, rows: DensitySizes) {
        self.grid = grid
        self.rows = rows
    }

    /// The same sizes in both layouts: what one size saved before each layout had its own starts both at.
    public init(both sizes: DensitySizes) {
        self.init(grid: sizes, rows: sizes)
    }

    /// 160 in each layout, at each density.
    public static let defaults = PreviewSizes(both: .previewSizeDefaults)

    public subscript(layout: PreviewsLayout) -> DensitySizes {
        get {
            switch layout {
            case .grid: grid
            case .rows: rows
            }
        }
        set {
            switch layout {
            case .grid: grid = newValue
            case .rows: rows = newValue
            }
        }
    }

    /// Read as `sanitize` reads them, `defaults` for what the file doesn't say.
    public init(from decoder: any Decoder) throws {
        self = Self.sanitize(try JSONNode(from: decoder), .defaults)
    }

    /// The sizes as a file has them, each held to the sizes there are. A layout's size at a density that the file
    /// doesn't have, or has as something other than a number, is the other layout's there; then the one size of a file
    /// saved before each layout had its own (`{"standard": 240, "finder": 160}`), which both layouts start at; then
    /// `fallback`'s. Nil and what is no record at all give `fallback`.
    public static func sanitize(_ value: JSONNode?, _ fallback: PreviewSizes) -> PreviewSizes {
        guard let record = value?.object else { return fallback }
        var sizes = fallback
        for layout in PreviewsLayout.allCases {
            let other: PreviewsLayout = layout == .grid ? .rows : .grid
            for density in Density.allCases {
                let saved =
                    record[layout.rawValue]?.object?[density.rawValue]?.number
                    ?? record[other.rawValue]?.object?[density.rawValue]?.number
                    ?? record[density.rawValue]?.number
                if let saved { sizes[layout][density] = AppPreferenceLimits.clampPreviewSize(saved) }
            }
        }
        return sizes
    }
}

extension AppPreferenceLimits {
    /// The Previews view's size: the height of a row in Rows, the side of a place in Grid.
    public static let previewSizeRange = 64...512
    /// Make Bigger, Make Smaller and the slider go in steps of this many points.
    public static let previewSizeStep = 8
    public static let previewSizeDefault = 160

    /// A Previews size within its range, at a whole step.
    public static func clampPreviewSize(_ value: Double) -> Int {
        let step = Double(previewSizeStep)
        let stepped = (value / step).rounded() * step
        return clampRounded(stepped, Double(previewSizeRange.lowerBound), Double(previewSizeRange.upperBound))
    }

    /// The size an earlier build's count of previews at a time is read as: nine as the default size, four larger,
    /// two and one as large as it goes. Any other number is no count, and gives the default.
    public static func previewSize(fromCount count: Double) -> Int {
        switch Int(exactly: count.rounded()) {
        case 4: 256
        case 2, 1: 512
        default: previewSizeDefault
        }
    }
}

extension DensitySizes {
    /// The Previews view's size before it is changed.
    public static let previewSizeDefaults = DensitySizes(
        standard: AppPreferenceLimits.previewSizeDefault, finder: AppPreferenceLimits.previewSizeDefault)

    /// An earlier build's counts of previews at a time, read as sizes.
    public static func previewSizes(fromCounts counts: DensitySizes) -> DensitySizes {
        DensitySizes(
            standard: AppPreferenceLimits.previewSize(fromCount: Double(counts.standard)),
            finder: AppPreferenceLimits.previewSize(fromCount: Double(counts.finder)))
    }
}
