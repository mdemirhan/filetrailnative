// Two rows of the sidebar are one when their raw forms are, byte for byte: the same kind of row and the same path, a
// name's two spellings two rows
import Foundation
import Testing

@testable import FTFoundation

struct TreeItemIDTests {
    private static let composed = "/Users/demo/Caf\u{E9}"
    private static let decomposed = "/Users/demo/Cafe\u{301}"

    /// Every kind of row, with paths that begin alike, a name's two spellings, and "N more" rows whose raw forms
    /// put a number before the path ("more:1:2:/a" and "more:12:/a" are two rows).
    private static let ids: [TreeItemID] = {
        var ids: [TreeItemID] = [.favoritesRoot, .locationsRoot]
        for path in ["/", "/a", "/a/b", "", "2:/a", ":/a", composed, decomposed] {
            ids += [
                .favorite(path), .location(path), .filesystem(path), .more(parent: path, first: 0),
                .more(parent: path, first: 1), .more(parent: path, first: 12),
            ]
        }
        return ids
    }()

    @Test func rowsAreOneWhenTheirRawFormsAreTheSameBytesAndHashAlike() {
        for left in Self.ids {
            for right in Self.ids {
                let same = Array(left.rawValue.utf8) == Array(right.rawValue.utf8)
                #expect((left == right) == same, "\(left.rawValue) and \(right.rawValue)")
                if same { #expect(left.hashValue == right.hashValue) }
            }
        }
        #expect(Set(Self.ids).count == Set(Self.ids.map { Array($0.rawValue.utf8) }).count)
        // A row read back from its raw form is the same row.
        for id in Self.ids {
            let read = TreeItemID(rawValue: id.rawValue)
            #expect(read == id)
            #expect(read?.hashValue == id.hashValue)
        }
    }

    /// A path that came through Foundation, held as UTF-16, makes the same row as the same path held as UTF-8.
    @Test func aPathHeldAsUTF16MakesTheSameRow() {
        let bridged = NSString(string: Self.decomposed) as String
        #expect(TreeItemID.filesystem(bridged) == .filesystem(Self.decomposed))
        #expect(TreeItemID.filesystem(bridged).hashValue == TreeItemID.filesystem(Self.decomposed).hashValue)
        #expect(TreeItemID.filesystem(bridged) != .filesystem(Self.composed))
    }
}
