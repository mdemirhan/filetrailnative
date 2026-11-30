import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTFileSystem

private func result(_ path: String, kind: FTFileSystem.EntryKind = .file) -> SearchResultItem {
    let name = String(path.split(separator: "/", omittingEmptySubsequences: false).last ?? "")
    let slash = path.lastIndex(of: "/")
    let parent = slash.map { String(path[..<$0]) }.flatMap { $0.isEmpty ? nil : $0 } ?? "/"
    let ext = name.contains(".") ? String(name.split(separator: ".", omittingEmptySubsequences: false).last ?? "") : ""
    return SearchResultItem(
        path: path, name: name, fileExtension: ext, kind: kind, isHidden: name.hasPrefix("."), isSymlink: false,
        parentPath: parent, relativeParentPath: parent)
}

@Suite struct SearchResultsOrderingTests {
    @Test func appendsIncrementalBatchesWithoutReorderingTheExistingList() {
        let current = [result("/Users/demo/project/z-dir/alpha.ts"), result("/Users/demo/project/a-dir/zeta.ts")]
        let next = [result("/Users/demo/project/b-dir/beta.ts"), result("/Users/demo/project/a-dir/gamma.ts")]
        #expect(
            SearchResults.append(current, next).map(\.path) == [
                "/Users/demo/project/z-dir/alpha.ts", "/Users/demo/project/a-dir/zeta.ts",
                "/Users/demo/project/b-dir/beta.ts", "/Users/demo/project/a-dir/gamma.ts",
            ])
        #expect(SearchResults.append(current, []) == current)
    }

    // Ordered by a date or the size, results are put in name order here; the values read for them order them after.
    @Test func anOrderByADateOrTheSizeIsByNameUntilTheValuesCome() {
        let items = [result("/r/b.txt"), result("/r/a.txt"), result("/r/c.txt")]
        for field in [SearchResultsSortByPreference.modified, .created, .lastOpened, .added, .size] {
            #expect(SearchResults.sort(items, by: field, direction: .asc).map(\.name) == ["a.txt", "b.txt", "c.txt"])
        }
    }

    @Test func sortsByPathWhenRequested() {
        let items = [result("/Users/demo/project/z-dir/alpha.ts"), result("/Users/demo/project/a-dir/zeta.ts")]
        #expect(
            SearchResults.sort(items, by: .path, direction: .asc).map(\.path) == [
                "/Users/demo/project/a-dir/zeta.ts", "/Users/demo/project/z-dir/alpha.ts",
            ])
    }

    @Test func sortsByNameInDescendingOrderWhenRequested() {
        let items = [
            result("/Users/demo/project/z-dir/alpha.ts"), result("/Users/demo/project/a-dir/zeta.ts"),
            result("/Users/demo/project/b-dir/beta.ts"),
        ]
        #expect(
            SearchResults.sort(items, by: .name, direction: .desc).map(\.name) == ["zeta.ts", "beta.ts", "alpha.ts"])
    }

    // By category, told from each result's name: A to Z by the category's title, Other last, each by name.
    @Test func ordersByCategoryWithOtherLast() {
        let items = [
            result("/Users/demo/project/b.ts"), result("/Users/demo/project/Makefile"),
            result("/Users/demo/project/a.md"),
            result("/Users/demo/project/zeta", kind: .directory), result("/Users/demo/project/a.ts"),
        ]
        #expect(
            SearchResults.sort(items, by: .category, direction: .asc).map(\.name) == [
                "zeta", "a.ts", "b.ts", "a.md", "Makefile",
            ])
        #expect(
            SearchResults.sort(items, by: .category, direction: .desc).map(\.name) == [
                "Makefile", "a.md", "b.ts", "a.ts", "zeta",
            ])
        // By kind, the system's words are read for every result: until they come, the results go by name.
        #expect(
            SearchResults.sort(items, by: .kind, direction: .asc).map(\.name)
                == SearchResults.sort(items, by: .name, direction: .asc).map(\.name))
    }

    @Test func putsNumbersInNamesInOrderOfValueAsAFolderDoes() {
        let items = [result("/p/file10.txt"), result("/p/File2.txt"), result("/p/file1.txt")]
        #expect(
            SearchResults.sort(items, by: .name, direction: .asc).map(\.name) == [
                "file1.txt", "File2.txt", "file10.txt",
            ])
        #expect(
            SearchResults.sort(items, by: .path, direction: .desc).map(\.name) == [
                "file10.txt", "File2.txt", "file1.txt",
            ])
        let merged = SearchResults.merge(
            [result("/p/file1.txt"), result("/p/file10.txt")], [result("/p/file2.txt")], by: .name, direction: .asc)
        #expect(merged.map(\.name) == ["file1.txt", "file2.txt", "file10.txt"])
    }

    @Test func sortsNamesInTheAlphabetOfTheLanguage() {
        let items = [result("/p/öga"), result("/p/zebra"), result("/p/åsna"), result("/p/apa")]
        let swedish = NameOrder(localeIdentifier: "sv_SE")
        #expect(
            SearchResults.sort(items, by: .name, direction: .asc, order: swedish).map(\.name) == [
                "apa", "zebra", "åsna", "öga",
            ])
        #expect(
            SearchResults.sort(items, by: .name, direction: .asc, order: NameOrder(localeIdentifier: "en_US"))
                .map(\.name) == ["apa", "åsna", "öga", "zebra"])
        let merged = SearchResults.merge(
            [result("/p/apa"), result("/p/zebra")], [result("/p/åsna")], by: .name, direction: .asc, order: swedish)
        #expect(merged.map(\.name) == ["apa", "zebra", "åsna"])
    }

    @Test func ordersItemsTheLanguageHoldsEqualByTheirText() {
        let lower = result("/a/x.ts")
        let upper = result("/a/X.ts")
        // Same name and path ignoring case: byte by byte, "X" comes first, whatever order they arrive in; a descending
        // sort reverses it with the rest.
        for sortBy: SearchResultsSortByPreference in [.name, .path, .kind] {
            #expect(SearchResults.sort([lower, upper], by: sortBy, direction: .asc) == [upper, lower])
            #expect(SearchResults.sort([upper, lower], by: sortBy, direction: .asc) == [upper, lower])
            #expect(SearchResults.sort([upper, lower], by: sortBy, direction: .desc) == [lower, upper])
        }
    }
}

@Suite struct SearchResultsHelperTests {
    private func match(
        _ query: String, _ mode: SearchPatternModePreference, _ scope: SearchMatchScopePreference, in text: String
    )
        -> String??
    {
        guard let pattern = SearchResults.highlightPattern(query: query, patternMode: mode, matchScope: scope) else {
            return .none
        }
        let range = pattern.firstMatch(in: text)
        return .some(range.map { String(text[Range($0, in: text)!]) })
    }

    @Test func marksTheMatchedPartOfNamesForPlainTextAndRegexNameSearches() {
        #expect(match("app", .regex, .name, in: "MyApp.tsx") == .some("App"))
        #expect(match("App", .regex, .name, in: "MyApp.tsx") == .some("App"))
        #expect(match("App", .regex, .name, in: "myapp.tsx") == .some(nil))
        #expect(match("*.ts", .glob, .name, in: "a.ts") == nil)
        #expect(match("src/app", .regex, .path, in: "a") == nil)
        #expect(match("(", .regex, .name, in: "a") == nil)
        // Plain text is found as typed, case aside.
        #expect(match("(1).pdf", .text, .name, in: "report (1).pdf") == .some("(1).pdf"))
        #expect(match("c++", .text, .name, in: "My C++ notes") == .some("C++"))
        #expect(match("C++", .text, .name, in: "my c++ notes") == .some("c++"))
        #expect(match("a.c", .text, .name, in: "abc") == .some(nil))
    }

    @Test func saysWhichFolderAResultIsInFromWhereTheSearchStarted() {
        #expect(SearchResults.folderText(path: "/Users/demo/app/src/main.ts", rootPath: "/Users/demo/app") == "src")
        #expect(
            SearchResults.folderText(path: "/Users/demo/app/src/lib/a.ts", rootPath: "/Users/demo/app/") == "src › lib")
        // Right in the folder searched: that folder's name.
        #expect(SearchResults.folderText(path: "/Users/demo/app/README.md", rootPath: "/Users/demo/app") == "app")
        #expect(SearchResults.folderText(path: "/etc/hosts", rootPath: "/") == "etc")
        #expect(SearchResults.folderText(path: "/notes.txt", rootPath: "/") == "Macintosh HD")
        // A renamed startup disk is named as it is called.
        #expect(SearchResults.folderText(path: "/notes.txt", rootPath: "/", startupDiskName: "Data") == "Data")
        #expect(SearchResults.folderText(path: "/etc/hosts", rootPath: "/", startupDiskName: "Data") == "etc")
    }

    @Test func buildsItemsFromFdOutput() {
        let hidden = SearchResults.item(rootPath: "/Users/demo", outputPath: "/Users/demo/.config/.env.Local")
        #expect(hidden.name == ".env.Local")
        #expect(hidden.fileExtension == "local")
        #expect(hidden.isHidden)
        #expect(hidden.relativeParentPath == ".config")
        #expect(SearchResults.extensionOf(".env") == "")
        #expect(SearchResults.extensionOf("a.") == "")
        #expect(SearchResults.extensionOf("..a") == "a")
        #expect(SearchResults.extensionOf("x.TAR.GZ") == "gz")
        let root = SearchResults.item(rootPath: "/", outputPath: "/")
        #expect(root.path == "/")
        #expect(root.kind == .file)
        #expect(SearchResults.relative(from: "/a/b", to: "/a") == "..")
        #expect(SearchResults.relative(from: "/", to: "/x/y") == "x/y")
        // From the name's bytes as from its UTF-16 units, ASCII or not.
        for name in [
            "", ".", "..", "...", ".env", "a.", "..a", "a.b.c", "Report.PDF", "noext", "x.Ünï", "café.TXT", "a.ΣΑΣ",
            "e\u{0301}.JPG", "x.İ", "emoji.🙂", "dots...", "trailing. ", "MiXeD.TaR.gZ",
        ] {
            #expect(SearchResults.extensionOf(name) == SearchResults.extensionOfAny(name), "\(name)")
        }
    }

    // Each item a search passes may ask for its extension (`kind:`, `ext:`): told from the name's bytes, it costs far
    // less than going through the name's UTF-16 units, which cost more than the walk's read of the item.
    @Test func anExtensionIsToldWithoutCopyingTheName() {
        let names = (0..<20_000).map { "Some File Name \($0).\(["PDF", "txt", "Swift", "jpeg"][$0 % 4])" }
        var fast = Double.infinity
        var any = Double.infinity
        for _ in 0..<3 {
            fast = min(
                fast, CPUTime.measureThread { for name in names { _ = SearchResults.extensionOf(name) } }.seconds)
            any = min(
                any, CPUTime.measureThread { for name in names { _ = SearchResults.extensionOfAny(name) } }.seconds)
        }
        #expect(fast * 3 < any, "bytes \(fast), units \(any)")
    }
}

// The order, the folder column and the highlight, against the golden. The order is that of US English, which the
// golden was recorded in.
private struct SortInput: Codable {
    struct Entry: Codable {
        var id: Int
        var path: String
        var name: String
        var `extension`: String
        var kind: FTFileSystem.EntryKind
    }
    struct Folder: Codable {
        var path: String
        var rootPath: String
    }
    struct Highlight: Codable {
        var query: String
        var patternMode: SearchPatternModePreference
        var matchScope: SearchMatchScopePreference
        var texts: [String]
    }
    var items: [Entry]?
    var sortBy: SearchResultsSortByPreference?
    var direction: SortDirectionPreference?
    var folder: Folder?
    var highlight: Highlight?
}

private enum SortOutput: Codable, Equatable {
    case ids([Int])
    case text(String)
    case matches([String?])
    case none

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .none
        } else if let ids = try? container.decode([Int].self) {
            self = .ids(ids)
        } else if let text = try? container.decode(String.self) {
            self = .text(text)
        } else {
            self = .matches(try container.decode([String?].self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .ids(let ids): try container.encode(ids)
        case .text(let text): try container.encode(text)
        case .matches(let matches): try container.encode(matches)
        case .none: try container.encodeNil()
        }
    }
}

@Suite struct SearchSortGoldenTests {
    @Test func matchesTheGoldenFileForOrderFolderColumnAndHighlight() throws {
        let cases: [GoldenCase<SortInput, SortOutput>] = try Golden.load(suite: "search-sort")
        #expect(cases.count > 100)
        Golden.expectMatches(cases) { input in
            if let entries = input.items, let sortBy = input.sortBy, let direction = input.direction {
                let items = entries.map {
                    SearchResultItem(
                        path: $0.path, name: $0.name, fileExtension: $0.extension, kind: $0.kind, isHidden: false,
                        parentPath: "", relativeParentPath: "")
                }
                let order = SearchResults.sortedIndexes(
                    items, by: sortBy, direction: direction, order: NameOrder(localeIdentifier: "en_US"))
                return .ids(order.map { entries[$0].id })
            }
            if let folder = input.folder {
                return .text(SearchResults.folderText(path: folder.path, rootPath: folder.rootPath))
            }
            if let highlight = input.highlight,
                let pattern = SearchResults.highlightPattern(
                    query: highlight.query, patternMode: highlight.patternMode, matchScope: highlight.matchScope)
            {
                return .matches(
                    highlight.texts.map { text in
                        pattern.firstMatch(in: text).map {
                            String(text[Range($0, in: text)!])
                        }
                    })
            }
            return .none
        }
    }
}
