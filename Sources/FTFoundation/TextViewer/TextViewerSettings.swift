import Foundation

/// The viewer's own look, one for the whole app: its appearance apart from the app's, a theme for each, the font size,
/// and whether lines wrap and are numbered; and for pictures, the tools shown and how RAW files show, each as chosen
/// last in any pane (each pane has its own, `PaneViewSizes`).
public struct TextViewerSettings: Codable, Equatable, Sendable {
    public var appearance: String
    public var lightTheme: String
    public var darkTheme: String
    public var fontSize: Double
    public var wrapLines: Bool
    public var lineNumbers: Bool
    /// A file opens to Edit rather than Read: the one chosen last.
    public var opensForEditing: Bool
    /// The picture tools shown, as last turned on or off.
    public var pictureTools: PictureToolsShown
    /// How a camera's RAW file shows: its embedded JPEG, the RAW rendered, or the one then the other, and what a RAW
    /// rendered is adjusted with.
    public var rawFiles: RawFilesOptions
    /// The buttons Show in Toolbar has ticked, for every viewer's bar: nil for a bar never changed, which follows
    /// today's default (`ViewerToolbar`).
    public var toolbarItems: [ViewerToolbarItem]?

    public static let fontSizes: ClosedRange<Double> = 9...32
    public static let defaults = TextViewerSettings()

    public init(
        appearance: TextViewerAppearance = .matchApp, lightTheme: String = TextViewerTheme.defaultLightID,
        darkTheme: String = TextViewerTheme.defaultDarkID, fontSize: Double = 13, wrapLines: Bool = true,
        lineNumbers: Bool = true, opensForEditing: Bool = false, pictureTools: PictureToolsShown = PictureToolsShown(),
        rawFiles: RawFilesOptions = RawFilesOptions(), toolbarItems: [ViewerToolbarItem]? = nil
    ) {
        self.appearance = appearance.rawValue
        self.lightTheme = lightTheme
        self.darkTheme = darkTheme
        self.fontSize = fontSize
        self.wrapLines = wrapLines
        self.lineNumbers = lineNumbers
        self.opensForEditing = opensForEditing
        self.pictureTools = pictureTools
        self.rawFiles = rawFiles
        self.toolbarItems = toolbarItems
    }

    public var viewerAppearance: TextViewerAppearance {
        get { TextViewerAppearance(rawValue: appearance) ?? .matchApp }
        set { appearance = newValue.rawValue }
    }

    /// The theme the text area takes, with the app in `appAppearance`.
    public func theme(appAppearance: ThemeAppearance) -> TextViewerTheme {
        let shown: ThemeAppearance =
            switch viewerAppearance {
            case .matchApp: appAppearance
            case .light: .light
            case .dark: .dark
            }
        return TextViewerTheme.named(shown == .light ? lightTheme : darkTheme, appearance: shown)
    }

    /// A saved value read back: anything not understood takes its default.
    public static func sanitize(_ value: JSONNode?) -> TextViewerSettings {
        let record = value?.object ?? [:]
        let d = defaults
        let appearance = record["appearance"]?.string.flatMap(TextViewerAppearance.init(rawValue:)) ?? .matchApp
        let light = record["lightTheme"]?.string.flatMap { id in TextViewerTheme.light.first { $0.id == id }?.id }
        let dark = record["darkTheme"]?.string.flatMap { id in TextViewerTheme.dark.first { $0.id == id }?.id }
        let size = record["fontSize"]?.number.flatMap { fontSizes.contains($0) ? $0.rounded() : nil }
        return TextViewerSettings(
            appearance: appearance, lightTheme: light ?? d.lightTheme, darkTheme: dark ?? d.darkTheme,
            fontSize: size ?? d.fontSize, wrapLines: record["wrapLines"]?.bool ?? d.wrapLines,
            lineNumbers: record["lineNumbers"]?.bool ?? d.lineNumbers,
            opensForEditing: record["opensForEditing"]?.bool ?? d.opensForEditing,
            pictureTools: PictureToolsShown.sanitize(record["pictureTools"]),
            rawFiles: RawFilesOptions.sanitize(record["rawFiles"], defaults: d.rawFiles),
            toolbarItems: ViewerToolbar.sanitize(record["toolbarItems"]))
    }
}

/// A pane's Viewer view, kept with the pane in a saved tab and a workspace.
public struct ViewerPreference: Codable, Equatable, Sendable {
    /// How the Viewer view shows its file, saved as "mode".
    public enum Mode: String, Codable, Sendable {
        /// The file the pane's own selection leads with.
        case inPlace
        /// What the other pane selects (Follow).
        case following
    }

    public var mode: Mode
    /// The Viewer view shows what the other pane selects (Follow).
    public var follows: Bool { mode == .following }
    /// The file shown, which the pane selects again when the window comes back; nil for none, nothing selected.
    @NullEncoded public var path: String?
    /// Markdown shown as its preview rather than its source.
    public var preview: Bool
    /// The file was being edited, not only read.
    public var editing: Bool
    /// The view the pane was in before the Viewer view, which Esc and the ✕ go back to; nil for none (a folder that
    /// opens in the Viewer view by its own view).
    public var before: ExplorerViewMode?

    public init(
        follows: Bool = false, path: String?, preview: Bool = true, editing: Bool = false,
        before: ExplorerViewMode? = nil
    ) {
        self.mode = follows ? .following : .inPlace
        self.path = path
        self.preview = preview
        self.editing = editing
        self.before = before == .viewer ? nil : before
    }

    /// The same Viewer view on its own selection: a pane alone has no other pane to follow.
    public var unlinked: ViewerPreference {
        ViewerPreference(path: path, preview: preview, editing: editing, before: before)
    }

    /// A saved record read back, or nil for none or one not understood. A file an earlier version showed beside the
    /// other pane's list ("pinned") comes back as a Viewer view on its own. One with no file was saying nothing is
    /// selected, and comes back saying so.
    public static func sanitize(_ value: JSONNode?) -> ViewerPreference? {
        guard let record = value?.object, let mode = record["mode"]?.string,
            ["inPlace", "following", "pinned"].contains(mode)
        else { return nil }
        let path: String?
        switch record["path"] {
        case nil, .null?: path = nil
        case .string(let text)? where text.hasPrefix("/"): path = text
        default: return nil
        }
        return ViewerPreference(
            follows: mode == "following", path: path, preview: record["preview"]?.bool ?? true,
            editing: record["editing"]?.bool ?? false,
            before: record["before"]?.string.flatMap(ExplorerViewMode.init(rawValue:)))
    }
}
