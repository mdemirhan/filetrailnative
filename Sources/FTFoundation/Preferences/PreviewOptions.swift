// The preview views' own options (their sizes and captions) and the background behind pictures
import Foundation

/// The two preview views, as their options are kept: Preview Grid, its items in square places of one size, and
/// Preview Rows, every picture at the row's height with its width by its own shape, each row filled to the pane's width.
public enum PreviewsLayout: String, Codable, CaseIterable, Sendable, Hashable {
    case grid, rows

    /// The view it is.
    public var view: ExplorerViewMode {
        switch self {
        case .grid: .previewGrid
        case .rows: .previewRows
        }
    }

    /// The view's name.
    public var title: String { view.menuName }

    /// The other preview view's.
    public var other: PreviewsLayout { self == .grid ? .rows : .grid }
}

/// A value for each preview view, Preview Grid's and Preview Rows', as each keeps its own options. Read from a file
/// that kept one value for both (before the views were two), that one is both views'.
public struct PerPreviewView<Value: Codable & Equatable & Sendable>: Codable, Equatable, Sendable {
    public var grid: Value
    public var rows: Value

    public init(grid: Value, rows: Value) {
        self.grid = grid
        self.rows = rows
    }

    /// The same value for both.
    public init(both value: Value) { self.init(grid: value, rows: value) }

    public subscript(layout: PreviewsLayout) -> Value {
        get { layout == .grid ? grid : rows }
        set { if layout == .grid { grid = newValue } else { rows = newValue } }
    }

    private enum CodingKeys: String, CodingKey { case grid, rows }

    /// Each view's on its own, one the file doesn't have or can't be read as the other's; one value of the earlier
    /// form both views'.
    public init(from decoder: any Decoder) throws {
        if let keyed = try? decoder.container(keyedBy: CodingKeys.self),
            keyed.contains(.grid) || keyed.contains(.rows)
        {
            let grid = try? keyed.decode(Value.self, forKey: .grid)
            let rows = try? keyed.decode(Value.self, forKey: .rows)
            guard let either = grid ?? rows else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "no value"))
            }
            self.init(grid: grid ?? either, rows: rows ?? either)
            return
        }
        self.init(both: try decoder.singleValueContainer().decode(Value.self))
    }
}

/// Each preview view's captions.
public typealias PreviewLooks = PerPreviewView<PreviewLook>
/// How each preview view shows sidecar files.
public typealias PreviewSidecars = PerPreviewView<SidecarMode>

extension PerPreviewView where Value == PreviewLook {
    /// Preview Grid with the name under each picture, as Finder lines names up; Preview Rows with none, as Photos'
    /// rows are one surface of pictures.
    public static var defaults: PreviewLooks {
        PreviewLooks(grid: PreviewLook(caption: .name, captionPlace: .under), rows: PreviewLook(caption: .none))
    }
}

extension PerPreviewView where Value == SidecarMode {
    /// Both as files.
    public static var defaults: PreviewSidecars { PreviewSidecars(both: .files) }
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

/// A preview view's captions, which a pane keeps with its size, as the rest of a view's options: what they show, and
/// where.
public struct PreviewLook: Codable, Equatable, Sendable, Hashable {
    public var caption: PreviewCaption
    public var captionPlace: PreviewCaptionPlace
    /// What is behind the view's pictures, and behind the viewer's while the pane is in this view (or, in the other
    /// views, Preview Grid's).
    public var background: PictureBackground

    public init(
        caption: PreviewCaption, captionPlace: PreviewCaptionPlace = .under, background: PictureBackground = .window
    ) {
        self.caption = caption
        self.captionPlace = captionPlace
        self.background = background
    }

    /// What a Captions or Background `command` makes of `look`; any other command leaves it as it is.
    public static func apply(_ command: AppCommand, to look: inout PreviewLook) {
        if let caption = PreviewCaption.allCases.first(where: { $0.command == command }) { look.caption = caption }
        if let place = PreviewCaptionPlace.allCases.first(where: { $0.command == command }) {
            look.captionPlace = place
        }
        if let background = PictureBackground.allCases.first(where: { $0.command == command }) {
            look.background = background
        }
    }

    /// The captions as a line names them: "name under", "no captions".
    public var captionsSummary: String {
        caption == .none ? "no captions" : "\(caption.title.lowercased()) \(captionPlace == .under ? "under" : "over")"
    }

    private enum CodingKeys: String, CodingKey { case caption, captionPlace, background }

    /// Read part by part: one the file doesn't have, or doesn't know, is as Preview Grid's first is. An earlier
    /// file's `layout` is passed over: it names a view now (`ExplorerViewMode.init(saved:layout:)`).
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func read<Choice: RawRepresentable>(_ key: CodingKeys, _ fallback: Choice) -> Choice
        where Choice.RawValue == String {
            (try? container.decode(String.self, forKey: key)).flatMap(Choice.init(rawValue:)) ?? fallback
        }
        let first = PreviewLooks.defaults.grid
        self.init(
            caption: read(.caption, first.caption), captionPlace: read(.captionPlace, first.captionPlace),
            background: read(.background, first.background))
    }
}

extension PreviewLooks {
    /// Both views' looks with `background` behind their pictures.
    public func withBackground(_ background: PictureBackground) -> PreviewLooks {
        var looks = self
        looks.grid.background = background
        looks.rows.background = background
        return looks
    }

    /// These looks with each view's background as `other` has it.
    public func withBackgrounds(of other: PreviewLooks) -> PreviewLooks {
        var looks = self
        looks.grid.background = other.grid.background
        looks.rows.background = other.rows.background
        return looks
    }
}

/// A preview view's options as its menus list them, group by group: Captions (what they show, then where), Background,
/// then Sidecar Files, each the view's own. The toolbar's view menu and the status bar's options button both list
/// these, so the two list the same.
public struct PreviewOptionGroup {
    public let heading: String?
    public let choices: [(title: String, command: AppCommand)]

    public static var all: [PreviewOptionGroup] {
        [
            PreviewOptionGroup(heading: "Captions", choices: PreviewCaption.allCases.map { ($0.title, $0.command) }),
            PreviewOptionGroup(heading: nil, choices: PreviewCaptionPlace.allCases.map { ($0.title, $0.command) }),
            PreviewOptionGroup(
                heading: "Background", choices: PictureBackground.allCases.map { ($0.title, $0.command) }),
            PreviewOptionGroup(heading: "Sidecar Files", choices: SidecarMode.allCases.map { ($0.title, $0.command) }),
        ]
    }
}

/// What is behind the pictures in a preview view and the viewer: the window's own background, or a fixed grey or black
/// to judge a picture against. Each preview view's own, kept with its captions (`PreviewLook`).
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

    /// Whether what is written over it (captions, group titles, the pane's messages, the viewer's card) is light.
    public var wantsLightText: Bool { self != .window }

    /// How opaque light text written over it at `alpha` is. Over black, as asked: dimmer for what matters less. Over 18%
    /// grey, always opaque: the grey is midway between black and white, white on it is about 4.6 to 1 and no color does
    /// better, so anything dimmed falls below what reads well, and what matters less is told by its size and weight.
    public func lightTextAlpha(_ alpha: Double) -> Double { self == .neutralGrey ? 1 : alpha }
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

    /// 192 in Grid and 160 in Rows, at each density.
    public static let defaults = PreviewSizes(grid: .previewSizeDefaults(.grid), rows: .previewSizeDefaults(.rows))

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
    /// What Default Size goes back to: a place's side of 192 in Grid, where a square place leaves room around a
    /// picture that isn't square, and a row's height of 160 in Rows, whose pictures fill their rows.
    public static func previewSizeDefault(_ layout: PreviewsLayout) -> Int {
        switch layout {
        case .grid: 192
        case .rows: 160
        }
    }

    /// A Previews size within its range, at a whole step.
    public static func clampPreviewSize(_ value: Double) -> Int {
        let step = Double(previewSizeStep)
        let stepped = (value / step).rounded() * step
        return clampRounded(stepped, Double(previewSizeRange.lowerBound), Double(previewSizeRange.upperBound))
    }

    /// The size in `layout` an earlier build's count of previews at a time is read as: nine as the default size, four
    /// larger, two and one as large as it goes. Any other number is no count, and gives the default.
    public static func previewSize(fromCount count: Double, _ layout: PreviewsLayout) -> Int {
        switch Int(exactly: count.rounded()) {
        case 4: 256
        case 2, 1: 512
        default: previewSizeDefault(layout)
        }
    }
}

extension DensitySizes {
    /// A preview view's size before it is changed.
    public static func previewSizeDefaults(_ layout: PreviewsLayout) -> DensitySizes {
        let size = AppPreferenceLimits.previewSizeDefault(layout)
        return DensitySizes(standard: size, finder: size)
    }
}
