// The app's own categories of item, and the app's own words for a kind beside the system's
import FTFoundation
import Foundation
import Testing
import UniformTypeIdentifiers

@Suite struct FileCategoryTests {
    @Test(arguments: [
        ("jpg", FileCategory.pictures), ("JPG", .pictures), ("heic", .pictures), ("svg", .pictures), ("dng", .pictures),
        ("psd", .pictures), ("mov", .movies), ("mp4", .movies), ("mkv", .movies), ("mp3", .music), ("m4a", .music),
        ("flac", .music), ("pdf", .pdfs), ("key", .presentations), ("pptx", .presentations), ("odp", .presentations),
        ("docx", .documents), ("doc", .documents), ("pages", .documents), ("rtf", .documents), ("rtfd", .documents),
        ("odt", .documents), ("xlsx", .spreadsheets), ("numbers", .spreadsheets), ("ods", .spreadsheets),
        ("ttf", .fontsAndModels), ("usdz", .fontsAndModels), ("txt", .text), ("md", .text), ("json", .text),
        ("csv", .text), ("html", .text), ("yml", .text), ("swift", .sourceCode), ("py", .sourceCode),
        ("rs", .sourceCode), ("go", .sourceCode), ("ts", .sourceCode), ("tsx", .sourceCode), ("zip", .archives),
        ("7z", .archives), ("tgz", .archives), ("zst", .archives), ("dmg", .diskImages), ("iso", .diskImages),
        ("img", .diskImages), ("toast", .diskImages), ("sparsebundle", .diskImages), ("app", .applications),
        ("", .other), ("qqqzz", .other),
    ])
    func aFileIsOfTheCategoryItsExtensionSays(_ fileExtension: String, _ category: FileCategory) {
        #expect(FileCategory.of(fileExtension: fileExtension, isFolder: false) == category)
    }

    // A folder is a folder whatever its name; a package goes by its extension, as Finder shows it as a file.
    @Test func aFolderIsAFolderWhateverItsName() {
        #expect(FileCategory.of(fileExtension: "pdf", isFolder: true) == .folders)
        #expect(FileCategory.of(fileExtension: "", isFolder: true) == .folders)
    }

    // The answer is kept for each extension, the same every time it is asked, from any thread.
    @Test func anExtensionsCategoryIsTheSameEveryTime() async {
        let asked = await withTaskGroup(of: FileCategory.self) { group in
            for _ in 0..<32 { group.addTask { FileCategory.of(fileExtension: "swift", isFolder: false) } }
            return await group.reduce(into: Set<FileCategory>()) { $0.insert($1) }
        }
        #expect(asked == [.sourceCode])
    }

    // A type read from a file's content gives the category its extension would, the app's own lists first.
    @Test func aTypeReadFromTheFileGoesByTheSameRules() {
        #expect(FileCategory.of(type: .png, fileExtension: "") == .pictures)
        #expect(FileCategory.of(type: .mpeg2TransportStream, fileExtension: "ts") == .sourceCode)
        #expect(FileCategory.of(type: .plainText, fileExtension: "") == .text)
        #expect(FileCategory.of(type: .zip, fileExtension: "zip") == .archives)
        #expect(FileCategory.of(type: .data, fileExtension: "") == .other)
    }

    // The column, the groups, the filter bar and the search name each one the same, and each name is its own.
    @Test func eachCategoryHasOneTitleAndOneSearchWord() {
        #expect(Set(FileCategory.allCases.map(\.title)).count == FileCategory.allCases.count)
        #expect(Set(FileCategory.allCases.map(\.searchWord)).count == FileCategory.allCases.count)
        for category in FileCategory.allCases {
            #expect(!category.title.isEmpty)
            #expect(FileCategory.named(category.searchWord) == category, "\(category)")
            #expect(FileCategory.named(category.searchWord.uppercased()) == category, "\(category)")
            #expect(FileCategory.named(category.rawValue) == category, "\(category)")
        }
        #expect(FileCategory.allCases.last == .other)
    }

    // What people call a category otherwise reads as it; a word that is none reads as nothing.
    @Test(arguments: [
        ("image", FileCategory.pictures), ("Photos", .pictures), ("video", .movies), ("audio", .music),
        ("sound", .music), ("docs", .documents), ("slides", .presentations), ("sheet", .spreadsheets),
        ("source", .sourceCode), ("zip", .archives), ("dmg", .diskImages), ("apps", .applications),
        ("folders", .folders), ("pdfs", .pdfs), ("models", .fontsAndModels),
    ])
    func otherWordsForACategory(_ word: String, _ category: FileCategory) {
        #expect(FileCategory.named(word) == category)
    }

    @Test func aWordThatIsNoCategoryIsNothing() {
        #expect(FileCategory.named("jpeg image") == nil)
        #expect(FileCategory.named("") == nil)
        #expect(FileCategory.named("qqq") == nil)
    }

    // Categories order A to Z by title, Other last, whichever side it is on.
    @Test func categoriesOrderAToZWithOtherLast() {
        let words = { (left: String, right: String) -> Int in
            left == right ? 0 : (left < right ? -1 : 1)
        }
        let sorted = FileCategory.allCases.sorted { FileCategory.compare($0, $1, compareWords: words) < 0 }
        #expect(sorted.first == .applications)
        #expect(sorted.last == .other)
        #expect(sorted.dropLast().map(\.title) == sorted.dropLast().map(\.title).sorted())
        #expect(FileCategory.compare(.other, .pictures, compareWords: words) > 0)
        #expect(FileCategory.compare(.pictures, .other, compareWords: words) < 0)
        #expect(FileCategory.compare(.text, .text, compareWords: words) == 0)
    }

    // A category's group: its title, the same id each time, Folders the folders' group, Other last.
    @Test func eachCategoryIsAGroup() {
        for category in FileCategory.allCases {
            let key = category.groupKey
            #expect(key.group.title == category.title)
            #expect(key.group.id == "category-\(category.rawValue)")
            #expect(key.isFolders == (category == .folders))
            #expect(key.isLast == (category == .other))
        }
    }

    // Settings → Previews goes by the categories: those it names have a switch of their own, the rest go by
    // Everything else.
    @Test func previewKindsFollowTheCategories() {
        for category in FileCategory.allCases {
            let kind = PreviewKind(category)
            if let named = PreviewKind(rawValue: category.rawValue) {
                #expect(kind == named)
            } else {
                #expect(kind == .other, "\(category)")
            }
        }
        #expect(PreviewKind.of(fileExtension: "zip") == .other)
        #expect(PreviewKind.of(fileExtension: "app") == .other)
        #expect(PreviewKind.of(fileExtension: "ts") == .sourceCode)
    }

    // The Info panel's sections follow the categories: presentations and spreadsheets are documents, code is text.
    @Test(arguments: [
        ("png", InfoContentKind.image), ("mov", .movie), ("mp3", .sound), ("pdf", .pdf), ("docx", .document),
        ("key", .document), ("xlsx", .document), ("txt", .text), ("swift", .text), ("ts", .text),
        ("dmg", .diskImage), ("sparseimage", .diskImage), ("zip", .other), ("ttf", .other), ("", .other),
    ])
    func infoSectionsFollowTheCategories(_ fileExtension: String, _ content: InfoContentKind) {
        #expect(InfoContentKind.of(extension: fileExtension) == content)
    }

    @Test func infoSectionsOfATypeReadFromTheFile() {
        #expect(InfoContentKind.of(UTType.png) == .image)
        #expect(InfoContentKind.of(nil, fileExtension: "pdf") == .pdf)
        #expect(InfoContentKind.of(UTType.mpeg2TransportStream, fileExtension: "ts") == .text)
    }
}

@Suite struct KindNamesTests {
    // What the app names itself, whatever the system says: folders, links, aliases and the packages it knows.
    @Test(arguments: [
        (EntryKind.directory, "", "Folder"), (.directory, "app", "Folder"), (.symlinkFile, "txt", "Symbolic Link"),
        (.symlinkDirectory, "", "Symbolic Link"), (.alias, "pdf", "Alias"), (.aliasDirectory, "", "Alias"),
        (.bundle, "app", "Application"), (.bundle, "APP", "Application"), (.bundle, "framework", "Framework"),
        (.bundle, "xcodeproj", "Xcode Project"), (.bundle, "playground", "Playground"), (.other, "", "Item"),
    ])
    func fixedNames(_ kind: EntryKind, _ fileExtension: String, _ name: String) {
        #expect(KindNames.fixed(kind, fileExtension: fileExtension) == name)
        #expect(KindNames.fallback(kind, fileExtension: fileExtension) == name)
    }

    // A file or another package is the system's to name; until it does, or where it gives nothing, these stand in.
    @Test func filesAndOtherPackagesAreTheSystemsToName() {
        #expect(KindNames.fixed(.file, fileExtension: "md") == nil)
        #expect(KindNames.fixed(.bundle, fileExtension: "key") == nil)
        #expect(KindNames.fallback(.file, fileExtension: "md") == "MD File")
        #expect(KindNames.fallback(.file, fileExtension: "") == "File")
        #expect(KindNames.fallback(.bundle, fileExtension: "key") == "Bundle")
        #expect(InfoPreview.fallbackKindLabel(kind: .alias, fileExtension: "") == "Alias")
    }
}

@Suite struct SearchKindLabelsTests {
    // `kind:` matches a kind from the start of one of its words, case and accents aside.
    @Test(arguments: [
        ("JPEG image", "image", true), ("JPEG image", "jpeg", true), ("JPEG image", "JPEG IM", true),
        ("JPEG image", "mage", false), ("JPEG image", "peg", false), ("Plain Text Document", "plain text", true),
        ("Plain Text Document", "text doc", true), ("Plain Text Document", "document", true),
        ("Plain Text Document", "plaintext", false), ("Café Menu", "cafe", true), ("Swift Source", "swift", true),
        ("Swift Source", "", false), ("MPEG-4 movie", "4", true), ("MPEG-4 movie", "movie", true),
        ("Folder", "folder", true), ("Folder", "older", false),
    ])
    func matchesFromTheStartOfAWord(_ label: String, _ typed: String, _ matches: Bool) {
        #expect(SearchKindLabels.matches(label, typed) == matches)
    }

    @Test func anyOfSeveralWords() {
        #expect(SearchKindLabels.matches("PNG image", any: ["pdf", "png"]))
        #expect(!SearchKindLabels.matches("PNG image", any: ["pdf", "movie"]))
        #expect(!SearchKindLabels.matches("PNG image", any: []))
    }
}

@Suite struct ColumnWidthTableTests {
    // Every column of the list has its saved width, Category too: a column missing from the table was drawn with none.
    @Test func everyColumnHasItsSavedWidth() {
        var saved = DetailColumnWidths.defaults
        saved.category = 133
        let widths = DetailsColumns.widths(saved)
        for key in DetailColumnKey.allCases {
            let column = DetailColumn(rawValue: key.rawValue)
            #expect(column.flatMap { widths[$0] } == Double(saved[key]), "\(key)")
        }
        #expect(widths[.category] == 133 && widths[.folder] == 0)
        var search = SearchColumnWidths.defaults
        search.category = 134
        let searchWidths = DetailsColumns.widths(search)
        for key in SearchColumnKey.allCases {
            #expect(DetailColumn(rawValue: key.rawValue).flatMap { searchWidths[$0] } == Double(search[key]), "\(key)")
        }
        #expect(searchWidths[.category] == 134)
        #expect(DetailsColumns.title(.category) == "Category")
    }
}
