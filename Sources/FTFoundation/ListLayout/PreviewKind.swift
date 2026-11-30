// The kinds of file whose previews the Icons view can be set to show or not
import Foundation

/// A kind of file whose previews the Icons view shows, or not, as Settings → Previews says: a preview is worth its cost
/// for a picture, much less for a page of text that looks like any other. Every kind shows its previews unless turned
/// off, as Finder's icons do. A file's kind is its category (`FileCategory`), those Settings doesn't name going by
/// Everything else. The raw values are kept in the preferences: they are not renamed.
public enum PreviewKind: String, CaseIterable, Codable, Sendable, Hashable {
    case pictures, movies, music, presentations, pdfs, documents, fontsAndModels, spreadsheets, text, sourceCode
    /// Any file of a kind not listed: often an app's own documents, whose app may make their previews.
    case other

    /// The name in Settings.
    public var label: String {
        switch self {
        case .pictures: "Pictures"
        case .movies: "Movies"
        case .pdfs: "PDFs"
        case .presentations: "Presentations"
        case .music: "Music"
        case .fontsAndModels: "Fonts and 3D models"
        case .documents: "Documents"
        case .spreadsheets: "Spreadsheets"
        case .text: "Text"
        case .sourceCode: "Source code"
        case .other: "Everything else"
        }
    }

    /// What it holds and what its preview shows, under its name in Settings.
    public var detail: String {
        switch self {
        case .pictures: "Photos, PNG, HEIC, GIF, WebP, TIFF, RAW and SVG."
        case .movies: "MP4, MOV and other video: a frame."
        case .pdfs: "The first page."
        case .presentations: "Keynote and PowerPoint: the first slide."
        case .music: "The album’s art."
        case .fontsAndModels: "A font’s letters, a model’s shape."
        case .documents: "Word, Pages and RTF: the first page."
        case .spreadsheets: "Excel and Numbers: the first sheet."
        case .text: "Plain text, Markdown, JSON, YAML, CSV, logs and web pages."
        case .sourceCode: "Swift, Python, JavaScript, Rust, Go and every other language."
        case .other: "Files of other kinds, often an app’s own documents."
        }
    }

    /// The kind of a file with the extension `fileExtension` (any case; empty for none): its category, where Settings
    /// names it, and Everything else for the rest (archives, disk images, applications).
    public static func of(fileExtension: String) -> PreviewKind {
        PreviewKind(FileCategory.of(fileExtension: fileExtension, isFolder: false))
    }

    /// The switch in Settings a category's files go by.
    public init(_ category: FileCategory) {
        self = PreviewKind(rawValue: category.rawValue) ?? .other
    }
}
