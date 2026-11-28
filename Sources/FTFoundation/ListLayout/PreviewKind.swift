// The kinds of file whose previews the Icons view can be set to show or not
import Foundation
import UniformTypeIdentifiers

/// A kind of file whose previews the Icons view shows, or not, as Settings → Previews says: a preview is worth its cost
/// for a picture, much less for a page of text that looks like any other. Every kind shows its previews unless turned
/// off, as Finder's icons do. A file's kind is found from its extension: its type where macOS knows one, and the app's
/// own lists for the code and the text macOS doesn't know (Rust, Go, Kotlin…) or takes for something else (`.ts` is
/// TypeScript far more often than a video stream).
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

    /// The kind of a file with the extension `fileExtension` (any case; empty for none).
    public static func of(fileExtension: String) -> PreviewKind {
        let lowered = fileExtension.lowercased()
        if let listed = listed[lowered] { return listed }
        guard !lowered.isEmpty, let type = UTType(filenameExtension: lowered) else { return .other }
        for (parent, kind) in byType where type.conforms(to: parent) { return kind }
        return .other
    }

    /// The types each kind takes in, the first that fits winning: a presentation or a spreadsheet is also a document,
    /// and code is also text.
    private static let byType: [(UTType, PreviewKind)] = [
        (.image, .pictures), (.movie, .movies), (.pdf, .pdfs), (.presentation, .presentations), (.audio, .music),
        (.spreadsheet, .spreadsheets), (.font, .fontsAndModels), (.threeDContent, .fontsAndModels),
        (.sourceCode, .sourceCode), (.script, .sourceCode), (.text, .text), (.compositeContent, .documents),
    ]

    /// The extensions whose kind the app fixes, whatever this Mac's types say: those macOS has no type for, or one of
    /// another kind, and the commonest of each kind, so they are the same on every Mac.
    private static let listed: [String: PreviewKind] = {
        var kinds: [String: PreviewKind] = [:]
        for code in sourceCodeExtensions { kinds[code] = .sourceCode }
        for text in textExtensions { kinds[text] = .text }
        for document in ["doc", "docx", "dot", "dotx", "odt", "pages", "rtf", "wpd"] { kinds[document] = .documents }
        kinds["odp"] = .presentations
        kinds["ods"] = .spreadsheets
        for model in ["abc", "dae", "fbx", "obj", "ply", "reality", "scn", "stl", "usd", "usda", "usdc", "usdz"] {
            kinds[model] = .fontsAndModels
        }
        return kinds
    }()

    private static let sourceCodeExtensions = [
        "applescript", "asm", "bash", "bats", "c", "cc", "cjs", "clj", "cljs", "cmake", "comp", "cpp", "cr", "cs",
        "css", "cxx", "d", "dart", "el", "elm", "erl", "ex", "exs", "f90", "frag", "fs", "fsx", "gd", "glsl", "go",
        "gql", "gradle", "graphql", "groovy", "h", "hcl", "hh", "hlsl", "hpp", "hs", "hxx", "java", "jl", "js",
        "jsx", "kt", "kts", "less", "lisp", "lua", "m", "metal", "mjs", "ml", "mli", "mm", "nim", "php", "pl", "pm",
        "proto", "ps1", "psql", "purs", "py", "pyi", "r", "rb", "rkt", "rs", "s", "sass", "scala", "scm", "scss",
        "sh", "sol", "sql", "svelte", "swift", "tcl", "tf", "ts", "tsx", "v", "vert", "vim", "vue", "zig",
        "zsh",
    ]

    private static let textExtensions = [
        "adoc", "cfg", "conf", "csv", "diff", "env", "htm", "html", "ics", "ini", "json", "jsonl", "log", "markdown",
        "md", "org", "patch", "properties", "rst", "tex", "toml", "tsv", "txt", "xhtml", "xml", "yaml", "yml",
    ]
}
