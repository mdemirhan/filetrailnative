// The kinds of file whose previews the Icons view can be set to show or not
import FTFoundation
import Testing

@Suite struct PreviewKindTests {
    @Test(arguments: [
        ("jpg", PreviewKind.pictures), ("HEIC", .pictures), ("svg", .pictures), ("png", .pictures),
        ("mov", .movies), ("mp4", .movies), ("pdf", .pdfs), ("key", .presentations), ("pptx", .presentations),
        ("mp3", .music), ("m4a", .music), ("ttf", .fontsAndModels), ("otf", .fontsAndModels),
        ("usdz", .fontsAndModels), ("obj", .fontsAndModels), ("docx", .documents), ("pages", .documents),
        ("rtf", .documents), ("doc", .documents), ("xlsx", .spreadsheets), ("numbers", .spreadsheets),
        ("txt", .text), ("md", .text), ("json", .text), ("csv", .text), ("yml", .text), ("html", .text),
        ("log", .text), ("swift", .sourceCode), ("py", .sourceCode), ("js", .sourceCode), ("c", .sourceCode),
        ("sh", .sourceCode), ("rs", .sourceCode), ("go", .sourceCode), ("kt", .sourceCode), ("scss", .sourceCode),
        ("ts", .sourceCode), ("odp", .presentations), ("ods", .spreadsheets), ("zip", .other), ("dmg", .other),
        ("", .other),
        ("no-such-kind", .other),
    ])
    func aFileIsOfTheKindItsExtensionSays(_ fileExtension: String, _ kind: PreviewKind) {
        #expect(PreviewKind.of(fileExtension: fileExtension) == kind)
    }

    // Each kind has its name and what it holds for Settings, and the kinds are saved by name.
    @Test func eachKindIsNamedAndDescribed() {
        #expect(Set(PreviewKind.allCases.map(\.label)).count == PreviewKind.allCases.count)
        for kind in PreviewKind.allCases {
            #expect(!kind.label.isEmpty && kind.detail.hasSuffix("."), "\(kind)")
            #expect(PreviewKind(rawValue: kind.rawValue) == kind)
        }
        #expect(PreviewKind.allCases.last == .other)
    }
}
