// Search results' sidecars paired by folder: only in folders the walk listed whole, with everything it found there,
// each folder and path by its bytes
import FTFileSystem
import FTFoundation
import Foundation
import Testing

@testable import FTAppKit

@MainActor
@Suite struct ResultsSidecarPairingTests {
    private func item(_ path: String) -> SearchResultItem {
        SearchResults.item(
            rootPath: "/top", path: path, name: NodePath.basename(path), parentPath: NodePath.dirname(path),
            isFolder: false, isHidden: false)
    }

    private func pair(
        shown: [String], found: [String]? = nil, companions: [String], listed: [String],
        written: [String] = []
    ) -> ListingSidecars {
        var folders = ResultsSidecarFolders()
        for folder in listed { folders.listed(folder) }
        for path in written { folders.put(path) }
        var cache = ResultsPairing()
        return ListingSidecars.ofResults(
            shown.map { SearchResults.entry(item($0)) }, found: (found ?? shown).map(item),
            companions: companions.map(item), folders: folders, caseSensitive: false, cache: &cache)
    }

    // Two folders whose names differ only in how an accent is encoded, as a disk that keeps both has them, are two:
    // the RAW beside the JPEG in one shares its sidecar there, while the JPEG of the other has its own alone.
    @Test func twoSpellingsOfAFolderArePairedApart() {
        let composed = "/top/Caf\u{E9}"
        let decomposed = "/top/Cafe\u{301}"
        #expect(DiskPath(composed) != DiskPath(decomposed))
        let sidecars = pair(
            shown: [composed + "/IMG.JPG", decomposed + "/IMG.JPG"],
            companions: [composed + "/IMG.xmp", composed + "/IMG.ARW", decomposed + "/IMG.xmp"],
            listed: [composed, decomposed])
        #expect(
            sidecars.carried(with: [decomposed + "/IMG.JPG"], onlyWhenAllGo: true).map(\.path) == [
                decomposed + "/IMG.xmp"
            ])
        #expect(sidecars.carried(with: [composed + "/IMG.JPG"], onlyWhenAllGo: true).isEmpty)
        #expect(
            sidecars.carried(with: [composed + "/IMG.JPG"], onlyWhenAllGo: false).map(\.path) == [
                composed + "/IMG.xmp"
            ])
        // Only the one the walk listed whole pairs.
        let one = pair(
            shown: [composed + "/IMG.JPG", decomposed + "/IMG.JPG"],
            companions: [composed + "/IMG.xmp", decomposed + "/IMG.xmp"], listed: [composed])
        #expect(one.carried(with: [decomposed + "/IMG.JPG"], onlyWhenAllGo: false).isEmpty)
        #expect(one.carried(with: [composed + "/IMG.JPG"], onlyWhenAllGo: false).count == 1)
    }

    // The results the typed text narrowed away are still beside those shown: the sidecar a RAW and its JPEG share is
    // shared, though only the RAW shows, and it isn't an item of its own.
    @Test func resultsNarrowedAwayStillShareTheSidecar() {
        let found = ["/top/a/IMG.ARW", "/top/a/IMG.JPG", "/top/a/IMG.xmp"]
        let sidecars = pair(shown: ["/top/a/IMG.ARW"], found: found, companions: [], listed: ["/top/a"])
        #expect(sidecars.byPicture[DiskPath("/top/a/IMG.ARW")]?.map(\.name) == ["IMG.xmp"])
        #expect(sidecars.picturesOf[DiskPath("/top/a/IMG.xmp")]?.count == 2)
        #expect(sidecars.carried(with: ["/top/a/IMG.ARW"], onlyWhenAllGo: true).isEmpty)
        #expect(sidecars.folded.map(\.name) == ["IMG.ARW"])
    }

    // A name a write put into the folder leaves unpaired the sidecars it could belong to, and only those.
    @Test func aNameWrittenUnpairsTheSidecarsItCouldBelongTo() {
        let sidecars = pair(
            shown: ["/top/a/Trip.JPG", "/top/a/IMG.JPG"], companions: ["/top/a/Trip.xmp", "/top/a/IMG.xmp"],
            listed: ["/top/a"], written: ["/top/a/Trip.JPG"])
        #expect(sidecars.byPicture[DiskPath("/top/a/Trip.JPG")] == nil)
        #expect(sidecars.byPicture[DiskPath("/top/a/IMG.JPG")]?.map(\.name) == ["IMG.xmp"])
    }

    // A poll that brought something to one folder pairs that folder anew and says so: only its pictures, as they were
    // and as they are, can have changed, and a poll that changed nothing says none. A folder let go of says its
    // pictures too.
    @Test func aPollSaysThePicturesOfTheFoldersItPairedAnew() {
        var folders = ResultsSidecarFolders()
        for folder in ["/top/a", "/top/b"] { folders.listed(folder) }
        var cache = ResultsPairing()
        func poll(_ shown: [String], _ companions: [String], _ folders: ResultsSidecarFolders) -> ListingSidecars {
            ListingSidecars.ofResults(
                shown.map { SearchResults.entry(item($0)) }, found: shown.map(item), companions: companions.map(item),
                folders: folders, caseSensitive: false, cache: &cache)
        }
        let shown = ["/top/a/IMG.JPG", "/top/b/DSC.JPG"]
        _ = poll(shown, ["/top/a/IMG.xmp", "/top/b/DSC.xmp"], folders)
        #expect(cache.repaired == [DiskPath("/top/a/IMG.JPG"), DiskPath("/top/b/DSC.JPG")])
        _ = poll(shown, ["/top/a/IMG.xmp", "/top/b/DSC.xmp"], folders)
        #expect(cache.repaired.isEmpty)
        // The RAW found beside b's JPEG: b alone is paired anew.
        let now = poll(shown, ["/top/a/IMG.xmp", "/top/b/DSC.xmp", "/top/b/DSC.ARW"], folders)
        #expect(cache.repaired == [DiskPath("/top/b/DSC.JPG")])
        #expect(now.picturesOf[DiskPath("/top/b/DSC.xmp")]?.count == 2)
        // b written to: unpaired, its picture said.
        folders.put("/top/b/DSC.JPG")
        _ = poll(shown, ["/top/a/IMG.xmp", "/top/b/DSC.xmp", "/top/b/DSC.ARW"], folders)
        #expect(cache.repaired.contains(DiskPath("/top/b/DSC.JPG")))
        #expect(!cache.repaired.contains(DiskPath("/top/a/IMG.JPG")))
    }
}
