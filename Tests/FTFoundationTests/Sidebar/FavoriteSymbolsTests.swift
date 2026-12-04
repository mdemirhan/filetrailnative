import Foundation
import Testing

@testable import FTFoundation

struct FavoriteSymbolsTests {
    // Change Icon… finds a symbol by the start of any word of its name, its symbol's name or its other words, whatever
    // the case and the accents; nothing typed finds them all, in their groups' order.
    @Test func aSymbolIsFoundByTheStartOfAnyOfItsWords() {
        func names(_ text: String) -> [String] { FavoriteSymbols.matching(text).map(\.icon.symbolName) }
        #expect(FavoriteSymbols.matching("") == FavoriteSymbols.all)
        #expect(FavoriteSymbols.matching("   ") == FavoriteSymbols.all)
        #expect(names("pic").contains("photo"))
        #expect(names("PHÓTO").contains("photo"))
        #expect(names("git") == ["arrow.triangle.branch", "arrow.triangle.merge"])
        #expect(names("down").contains("arrow.down.circle"))
        #expect(names("cloud sync").contains("icloud"))
        #expect(!names("cloud sync").contains("cloud"))
        #expect(names("zzz").isEmpty)
        // A word inside another is no match: "older" finds no folder.
        #expect(!names("older").contains("folder"))
    }

    // The text typed is split into words as a symbol's are, on spaces, dots and dashes: a word of several ("first
    // aid", "thumbs up", "apple watch") is found by any of them or all; a title or a symbol's name typed as spelled
    // ("Wi-Fi", "Plug-ins", "doc.text", "arrow.down.circle") finds it; text with no word in it finds nothing.
    @Test func wordsAreSplitAlikeInWhatIsTypedAndInTheSymbols() {
        func names(_ text: String) -> [String] { FavoriteSymbols.matching(text).map(\.icon.symbolName) }
        #expect(names("first aid").contains("cross.case"))
        #expect(names("aid").contains("cross.case"))
        #expect(names("thumbs").contains("hand.thumbsup"))
        #expect(names("thumbs up").contains("hand.thumbsup"))
        #expect(names("apple watch").contains("applewatch"))
        #expect(names("Wi-Fi").contains("wifi"))
        #expect(names("Plug-ins").contains("puzzlepiece"))
        #expect(names("doc.text").contains("doc.text"))
        #expect(names("arrow.down.circle").contains("arrow.down.circle"))
        #expect(names("-").isEmpty)
        #expect(names(" . ").isEmpty)
    }

    // Each symbol once, each with a name; a favorite's icon of before is among them, and so is every place's.
    @Test func everySymbolIsThereOnceWithAName() {
        let names = FavoriteSymbols.all.map(\.icon.symbolName)
        #expect(Set(names).count == names.count)
        #expect(FavoriteSymbols.all.allSatisfy { !$0.title.isEmpty })
        let before: [FavoriteIconID] = [
            .home, .applications, .desktop, .documents, .downloads, .trash, .folder, .star, .drive, .code, .terminal,
            .globe, .music, .photos, .videos, .archive, .cloud, .server, .projects, .books, .camera, .toolbox, .network,
        ]
        for icon in before { #expect(FavoriteSymbols.symbol(named: icon.symbolName) != nil, "\(icon.symbolName)") }
        #expect(FavoriteSymbols.symbol(named: "internaldrive") != nil)
        #expect(FavoriteIconID.downloads.title == "Downloads")
        #expect(FavoriteIconID("no.such.symbol").title == "no.such.symbol")
    }

    // A favorite is written with its symbol, and the nearest icon a release from before knows (a folder for the
    // others), so that release keeps the favorite. Read, the symbol wins; a file from before gives its icon's symbol;
    // one neither names is a folder, and the favorite stays.
    @Test func aFavoriteKeepsItsSymbolAndTheNearestIconOfBefore() throws {
        func written(_ favorite: FavoritePreference) throws -> JSONNode {
            try JSONNode.parse(JSONEncoder().encode(favorite))
        }
        func read(_ json: String) throws -> FavoritePreference {
            try JSONDecoder().decode(FavoritePreference.self, from: Data(json.utf8))
        }
        let leaf = FavoritePreference(path: "/a", icon: FavoriteIconID("leaf"))
        #expect(
            try written(leaf)
                == JSONNode.object(["path": .string("/a"), "icon": .string("folder"), "symbol": .string("leaf")]))
        let downloads = FavoritePreference(path: "/a", icon: .downloads)
        #expect(
            try written(downloads)
                == JSONNode.object([
                    "path": .string("/a"), "icon": .string("downloads"), "symbol": .string("arrow.down.circle"),
                ]))
        #expect(try read(#"{"path": "/a", "icon": "folder", "symbol": "leaf"}"#) == leaf)
        #expect(try read(#"{"path": "/a", "icon": "music"}"#).icon == .music)
        #expect(try read(#"{"path": "/a", "icon": "music", "symbol": "no.such"}"#).icon == .music)
        #expect(try read(#"{"path": "/a", "icon": "lute"}"#).icon == .folder)
        let sanitized = PreferencesSanitizer.sanitize(
            try JSONNode.parse(
                Data(
                    #"{"favorites": [{"path": "/a", "icon": "lute"}, {"path": "/b", "symbol": "dog"}, {"icon": "home"}]}"#
                        .utf8)),
            defaults: .defaults())
        #expect(
            sanitized.favorites == [
                FavoritePreference(path: "/a", icon: .folder),
                FavoritePreference(path: "/b", icon: FavoriteIconID("dog")),
            ])
    }

    // Change Icon… changes that favorite alone; nothing changes for one that isn't a favorite, or has that icon.
    @Test func changingAnIconChangesThatFavoriteAlone() {
        let favorites = Favorites.defaults(homePath: "/Users/demo")
        let next = Favorites.changingIcon(of: "/Users/demo/Desktop", to: FavoriteIconID("leaf"), in: favorites)
        #expect(next?.map(\.icon) == [.applications, FavoriteIconID("leaf"), .documents, .downloads])
        #expect(next?.map(\.path) == favorites.map(\.path))
        #expect(Favorites.changingIcon(of: "/Users/demo/Desktop", to: .desktop, in: favorites) == nil)
        #expect(Favorites.changingIcon(of: "/elsewhere", to: .star, in: favorites) == nil)
    }
}
