import FTTestSupport
import Foundation
import Testing

@testable import FTFoundation

struct HelpContentTests {
    // A double-click on a folder in the tree opens it and shows its subfolders, or hides them if they are showing.
    @Test func theFolderTreeRowSaysADoubleClickHidesSubfoldersAlreadyShowing() throws {
        let topic = try #require(HelpContent.topics.first { $0.id == .navigation })
        let row = try #require(topic.sections.flatMap(\.rows).first { $0.label == "Folder tree" })
        let said = "a double-click opens the folder and shows them, or hides them if they are showing."
        #expect(row.description.contains(said))
    }

    @Test func givesEveryTopicATitleAnIntroductionAndUniquelyNamedSectionsAndRows() {
        #expect(
            HelpContent.topics.map(\.id) == [
                .navigation, .search, .files, .tabs, .views, .photos, .reading, .renaming, .sizes, .shortcuts,
            ])
        for topic in HelpContent.topics {
            #expect(!topic.title.isEmpty)
            #expect(!topic.intro.isEmpty)
            let sectionTitles = topic.sections.map(\.title)
            #expect(Set(sectionTitles).count == sectionTitles.count)
            for section in topic.sections {
                let labels = section.rows.map(\.label)
                #expect(Set(labels).count == labels.count)
                // Backticks come in pairs, or the rest of a sentence would turn into code.
                for text in [section.note ?? ""] + section.rows.map(\.description) {
                    #expect(text.components(separatedBy: "`").count % 2 == 1, "\(text)")
                }
            }
        }
        // The guide's ten guides, in its order, the shortcut list in place of Keys and settings.
        #expect(
            HelpContent.topics.map(\.title) == [
                "Getting around", "Finding files", "Copying and moving", "Tabs and panes", "Views", "Photos",
                "Reading files", "Rename and convert", "Sizes and info", "Keyboard shortcuts",
            ])
        // Every section but the shortcut list's has its place in the guide.
        for topic in HelpContent.topics where topic.id != .shortcuts {
            for section in topic.sections { #expect(section.guide != nil, "\(topic.title): \(section.title)") }
        }
    }

    @Test func listsShortcutsForEachTopicWithoutRepeatingOneWithinATopic() {
        let shown = HelpContent.listShortcuts()
        for group in HelpContent.shortcutGroups {
            let rows = shown.filter { $0.group == group }.map { "\($0.shortcut) \($0.description)" }
            #expect(!rows.isEmpty)
            #expect(Set(rows).count == rows.count)
        }
        // A command without a key has no row, and a second key is mentioned after the first.
        #expect(!shown.map(\.description).contains("Show the selected items in a Finder window"))
        #expect(
            shown.first { $0.shortcut == "Cmd+[" }?.description
                == "Go back to the folder you were in before (Cmd+Left also works)")
        #expect(
            shown.first { $0.description.hasPrefix("Rename") }
                == HelpShownShortcut(
                    group: .renaming, shortcut: "Return",
                    description: "Rename the selected item, or several at once in the Rename sheet (F2 also works)"))
    }

    @Test func followsTheKeysChosenInSettingsInTheListAndInTheSentences() {
        let overrides: JSONNode = .object([
            "newTab": .array([]), "goBack": .array([.string("Cmd+Option+Left")]),
            "showInFinder": .array([.string("Cmd+Shift+J")]),
            "copyPath": .array([.string("Cmd+="), .string("Cmd+Plus")]),
        ])
        let display = ShortcutDisplay(shortcuts: ShortcutCommands.resolve(overrides))
        let shown = HelpContent.listShortcuts(display)

        #expect(!shown.map(\.description).contains("Open a new tab on the folder you are in"))
        #expect(shown.first { $0.description.hasPrefix("Go back") }?.shortcut == "Cmd+Option+Left")
        #expect(
            shown.first { $0.description.hasPrefix("Show the selected items in a Finder") }?.shortcut == "Cmd+Shift+J")
        #expect(
            shown.first { $0.shortcut == "Cmd+=" }?.description
                == "Copy the selected items’ paths as text (Cmd++ also works)")
        // A sentence names the key, or the menu item when the command has no key.
        #expect(
            HelpContent.fillShortcutMentions("{goBack} goes back; {newTab} opens a tab.", display)
                == "⌥⌘← goes back; File > New Tab opens a tab.")
        // Braces that name no command are left as they are (search patterns use them).
        #expect(
            HelpContent.fillShortcutMentions("*.{jpg,png} and \\d{2} and {nothing}")
                == "*.{jpg,png} and \\d{2} and {nothing}")
        #expect(
            HelpContent.search("cmd+shift+j", display).first?.shortcuts.first?.description
                == "Show the selected items in a Finder window")
    }

    @Test func namesOnlyCommandsThatExistInItsSentences() {
        let texts = HelpContent.topics.flatMap { topic in
            [topic.intro]
                + topic.sections.flatMap { [$0.note ?? ""] + $0.rows.map(\.description) }
        }
        let mentions = texts.flatMap { text -> [String] in
            var found: [String] = []
            var rest = Substring(text)
            while let open = rest.firstIndex(of: "{"), let close = rest[open...].firstIndex(of: "}") {
                let name = String(rest[rest.index(after: open)..<close])
                if !name.isEmpty, name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) { found.append(name) }
                rest = rest[rest.index(after: close)...]
            }
            return found
        }
        #expect(mentions.count > 8)
        for mention in mentions { #expect(ShortcutCommandID(rawValue: mention) != nil, "{\(mention)}") }
        // No sentence spells a changeable key out. ⌘⌫ in Go To, ⌃⌘F and ⌘-click are always the same.
        for text in texts {
            let changeable = text.replacingOccurrences(of: "⌘⌫", with: "").replacingOccurrences(of: "⌃⌘F", with: "")
                .replacingOccurrences(of: "⌘-click", with: "").replacingOccurrences(of: "⌘-double-click", with: "")
            #expect(!changeable.contains { "⌘⌥⌃⇧".contains($0) }, "\(text)")
        }
    }

    @Test func coversTheSearchPatternsPeopleGetWrong() {
        let search = HelpContent.topic(.search)
        let patterns = search.sections.flatMap { $0.rows.filter(\.code).map(\.label) }
        for pattern in ["*.pdf", "report*", "*draft*", "*.{jpg,png,gif}", "**/src/**/*.ts"] {
            #expect(patterns.contains(pattern), "\(pattern)")
        }
        let notes = search.sections.map { $0.note ?? "" }.joined(separator: " ")
        #expect(notes.contains("must match the whole name"))
        #expect(notes.contains("Start a glob with `**/`"))
    }

    @Test func searchesRowsAndShortcutsByTheirWordsAndByTheShortcutAsWritten() {
        #expect(HelpContent.search("   ").isEmpty)
        let trash = HelpContent.search("TRASH")
        // Copying and moving's rows and shortcuts, Photos' rejects and the viewer's commands in Reading files.
        #expect(trash.map(\.topic.id) == [.files, .photos, .reading])
        #expect(
            trash.first?.shortcuts.map(\.shortcut) == ["Cmd+Backspace", "Cmd+Option+Backspace", "Cmd+Shift+Backspace"])
        #expect(
            HelpContent.search("cmd+k").first?.shortcuts.first?.description
                == "Go to a folder by name or path, or pick one of those you use most (Cmd+Shift+G also works)")
        // A section title brings its rows along ("glob" is in "Glob patterns").
        #expect((HelpContent.search("glob patterns").first?.rows.count ?? 0) >= 6)
    }

    // The empty result text is the view's; a query nothing matches finds nothing
    @Test func findsNothingForAQueryNothingMatches() {
        #expect(HelpContent.search("nothing matches this").isEmpty)
    }

    // The app has no zoom of its own window or text: Help speaks of zoom only for a file a pane shows, a picture, a PDF
    // or a document
    @Test func speaksOfZoomOnlyForAFileShown() {
        let texts =
            HelpContent.topics.flatMap { topic in
                [topic.intro] + topic.sections.flatMap { $0.rows.map(\.description) + $0.rows.map(\.label) }
            } + HelpContent.shortcutItems.map(\.description)
        let zooms = texts.filter { $0.lowercased().contains("zoom") }
        #expect(!zooms.isEmpty)
        for text in zooms {
            #expect(["file", "picture", "pdf", "document"].contains { text.lowercased().contains($0) }, "\(text)")
        }
    }

    @Test func splitsASentenceIntoPlainTextAndCode() {
        let parts = HelpContent.inlineParts("Press `Tab` to complete; {goBack} goes back")
        #expect(parts.map(\.text) == ["Press ", "Tab", " to complete; ⌘[ goes back"])
        #expect(parts.map(\.isCode) == [false, true, false])
    }

    // A command's key is found by the command's name, though its line says what it does in other words.
    @Test func aShortcutIsFoundByItsCommandsName() {
        func found(_ query: String) -> [String] {
            HelpContent.search(query).flatMap(\.shortcuts).map(\.description)
        }
        #expect(found("quick look").contains { $0.hasPrefix("Preview the selected item") })
        #expect(found("Duplicate").contains("Make a copy of each selected item beside it"))
        #expect(found("zzqxv").isEmpty)
    }

    // MARK: Golden

    struct Input: Codable, Sendable {
        let overrides: JSONNode
        let returnKeyAction: String
        let queries: [String]
        let texts: [String]
    }

    struct Shortcut: Codable, Equatable, Sendable {
        let group: String
        let shortcut: String
        let description: String
    }

    struct Hit: Codable, Equatable, Sendable {
        let topic: String
        let rows: [[String]]
        let shortcuts: [Shortcut]
    }

    struct Output: Codable, Equatable, Sendable {
        let shortcuts: [Shortcut]
        let mentions: [String]
        let searches: [[Hit]]
    }

    static func run(_ input: Input) -> Output {
        let display = ShortcutDisplay(
            shortcuts: ShortcutCommands.resolve(input.overrides),
            returnKeyAction: ReturnKeyAction(rawValue: input.returnKeyAction) ?? .rename)
        func shortcut(_ item: HelpShownShortcut) -> Shortcut {
            Shortcut(group: item.group.rawValue, shortcut: item.shortcut, description: item.description)
        }
        return Output(
            shortcuts: HelpContent.listShortcuts(display).map(shortcut),
            mentions: input.texts.map { HelpContent.fillShortcutMentions($0, display) },
            searches: input.queries.map { query in
                HelpContent.search(query, display).map { result in
                    Hit(
                        topic: result.topic.id.rawValue, rows: result.rows.map { [$0.section, $0.row.label] },
                        shortcuts: result.shortcuts.map(shortcut))
                }
            })
    }

    // Every command a key can be given in Settings has a row in Help's list, so a key someone sets shows there.
    @Test func theShortcutListHasEveryCommandAKeyCanBeGiven() {
        let listed = Set(
            HelpContent.shortcutItems.compactMap { item -> ShortcutCommandID? in
                if case .command(let id) = item.source { id } else { nil }
            })
        let missing = ShortcutCommands.all.map(\.id).filter { !listed.contains($0) }
        #expect(missing.isEmpty, "\(missing)")
    }

    @Test func listsMentionsAndSearchesAsTheGoldenFileSays() throws {
        let cases: [GoldenCase<Input, Output>] = try GoldenChanges.load(suite: "help-content")
        #expect(cases.count == 16)
        Golden.expectMatches(cases) { Self.run($0) }
    }
}
