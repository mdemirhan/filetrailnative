// The app's own broad categories of item (Pictures, Source Code, Folders…), beside the system's Kind
import Foundation
import UniformTypeIdentifiers
import os

/// The broad category of an item, the app's own: a few groups every file falls in, where Kind is what the system calls
/// it ("JPEG image", "Swift Source"). The Category column, its order and its groups, the filter bar's Category,
/// `category:` in a search and Settings → Previews all go by it. A file's category is found from its extension: its
/// type where macOS knows one, and the app's own lists for the code and the text macOS doesn't know (Rust, Go, Kotlin…)
/// or takes for something else (`.ts` is TypeScript far more often than a video stream), so it is the same on every
/// Mac. A folder that isn't a package is a folder; a package by its extension, as Finder shows it as a file.
///
/// The raw values are kept in saved filters ("kind:pictures"): they are not renamed.
public enum FileCategory: String, CaseIterable, Codable, Sendable, Hashable {
    case pictures, movies, music, presentations, pdfs, documents, fontsAndModels, spreadsheets, text, sourceCode
    case archives, diskImages, applications, folders
    /// Any item of a category not listed: often an app's own documents.
    case other

    /// What the column, the groups, the filter bar and the search name it.
    public var title: String {
        switch self {
        case .pictures: "Pictures"
        case .movies: "Movies"
        case .music: "Music"
        case .presentations: "Presentations"
        case .pdfs: "PDFs"
        case .documents: "Documents"
        case .fontsAndModels: "Fonts and 3D Models"
        case .spreadsheets: "Spreadsheets"
        case .text: "Text"
        case .sourceCode: "Source Code"
        case .archives: "Archives"
        case .diskImages: "Disk Images"
        case .applications: "Applications"
        case .folders: "Folders"
        case .other: "Other"
        }
    }

    /// The word `category:` takes for it, and suggests.
    public var searchWord: String {
        switch self {
        case .pictures: "picture"
        case .movies: "movie"
        case .music: "music"
        case .presentations: "presentation"
        case .pdfs: "pdf"
        case .documents: "document"
        case .fontsAndModels: "font"
        case .spreadsheets: "spreadsheet"
        case .text: "text"
        case .sourceCode: "code"
        case .archives: "archive"
        case .diskImages: "diskimage"
        case .applications: "application"
        case .folders: "folder"
        case .other: "other"
        }
    }

    /// The other words `category:` reads as it: plurals, and what people call it otherwise.
    static let searchAliases: [String: FileCategory] = {
        var words: [String: FileCategory] = [
            "image": .pictures, "images": .pictures, "photo": .pictures, "photos": .pictures, "video": .movies,
            "videos": .movies, "audio": .music, "sound": .music, "doc": .documents, "docs": .documents,
            "model": .fontsAndModels, "models": .fontsAndModels, "fonts": .fontsAndModels, "sheet": .spreadsheets,
            "sheets": .spreadsheets, "slides": .presentations, "zip": .archives, "source": .sourceCode,
            "sourcecode": .sourceCode, "disk": .diskImages, "dmg": .diskImages, "diskimages": .diskImages,
            "app": .applications, "apps": .applications,
        ]
        for category in FileCategory.allCases {
            words[category.rawValue.lowercased()] = category
            words[category.searchWord + "s"] = words[category.searchWord + "s"] ?? category
        }
        return words
    }()

    /// The category a word of `category:` names, case aside; nil for none.
    public static func named(_ word: String) -> FileCategory? {
        let word = word.lowercased()
        return allCases.first { $0.searchWord == word } ?? searchAliases[word]
    }

    /// The groups' order: A to Z by title, Other last, Folders first where folders come first.
    public var groupKey: EntryGroupKey {
        EntryGroupKey(
            group: EntryGroup(id: "category-\(rawValue)", title: title), rank: .text(title), isLast: self == .other,
            isFolders: self == .folders)
    }

    /// How two categories are ordered, as their groups are: A to Z by title in the language's order (`compareWords`),
    /// Other last. Negative when `left` comes first.
    public static func compare(
        _ left: FileCategory, _ right: FileCategory, compareWords: (String, String) -> Int
    ) -> Int {
        if left == right { return 0 }
        if left == .other || right == .other { return left == .other ? 1 : -1 }
        return compareWords(left.title, right.title)
    }

    /// The category of an item: a folder that isn't a package (or a link to one), else by its extension (any case;
    /// empty for none). Each extension is worked out once, then kept for every caller, its capitals aside; one longer
    /// than 16 letters, which no common type has, is worked out each time and not kept.
    public static func of(fileExtension: String, isFolder: Bool) -> FileCategory {
        if isFolder { return .folders }
        guard fileExtension.utf8.count <= keptExtensionLength else { return of(fileExtension: fileExtension) }
        let key = fileExtension.lowercased()
        if let known = known.withLock({ $0[key] }) { return known }
        let category = of(fileExtension: key)
        known.withLock { $0[key] = category }
        return category
    }

    /// The longest extension whose category is kept.
    private static let keptExtensionLength = 16

    /// The category of a file of a type read from the file itself (its content type), where there is one: as the
    /// extension's, the app's own lists first.
    public static func of(type: UTType, fileExtension: String) -> FileCategory {
        if let listed = listed[fileExtension.lowercased()] { return listed }
        return of(type: type)
    }

    private static func of(fileExtension: String) -> FileCategory {
        let lowered = fileExtension.lowercased()
        if let listed = listed[lowered] { return listed }
        guard !lowered.isEmpty, let type = UTType(filenameExtension: lowered) else { return .other }
        return of(type: type)
    }

    private static func of(type: UTType) -> FileCategory {
        for (parent, category) in byType where type.conforms(to: parent) { return category }
        return .other
    }

    private static let known = OSAllocatedUnfairLock(initialState: [String: FileCategory]())

    /// The types each category takes in, the first that fits winning: a disk image is also an archive, a presentation
    /// or a spreadsheet is also a document, and code is also text.
    private static let byType: [(UTType, FileCategory)] = [
        (.application, .applications), (.applicationBundle, .applications), (.diskImage, .diskImages),
        (.archive, .archives), (.image, .pictures), (.movie, .movies), (.pdf, .pdfs), (.presentation, .presentations),
        (.audio, .music), (.spreadsheet, .spreadsheets), (.font, .fontsAndModels), (.threeDContent, .fontsAndModels),
        (.sourceCode, .sourceCode), (.script, .sourceCode), (.text, .text), (.compositeContent, .documents),
    ]

    /// The extensions whose category the app fixes, whatever this Mac's types say: those macOS has no type for, or one
    /// of another category, and the commonest of each, so they are the same on every Mac.
    private static let listed: [String: FileCategory] = {
        var categories: [String: FileCategory] = [:]
        for code in sourceCodeExtensions { categories[code] = .sourceCode }
        for text in textExtensions { categories[text] = .text }
        for document in ["doc", "docx", "dot", "dotx", "odt", "pages", "rtf", "rtfd", "wpd"] {
            categories[document] = .documents
        }
        categories["odp"] = .presentations
        categories["ods"] = .spreadsheets
        for model in ["abc", "dae", "fbx", "obj", "ply", "reality", "scn", "stl", "usd", "usda", "usdc", "usdz"] {
            categories[model] = .fontsAndModels
        }
        categories["app"] = .applications
        categories["zst"] = .archives
        // What DiskImageMounter opens, some of which this Mac's types don't call disk images (`.img`, `.toast`).
        for diskImage in DiskImageTypes.extensions { categories[diskImage] = .diskImages }
        return categories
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
