// The walk finds what goes with the pictures it matches, as it lists their folders, nothing more read: their sidecars,
// and the pictures those are shared with
import Darwin
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTFileSystem

struct SearchSidecarsWalkTests {
    /// A search to its end, with what it found beside its results (`companions`).
    private func run(
        _ runtime: WalkSearchRuntime, _ top: String, query: String = "", conditions: [SearchCondition] = []
    ) throws -> (items: Set<String>, sidecars: Set<String>, folders: Set<String>) {
        let started = runtime.startSearch(SearchRequest(rootPath: top, query: query, conditions: conditions))
        var items: [SearchResultItem] = []
        var sidecars: [SearchResultItem] = []
        var folders: [String] = []
        var cursor = 0
        var companionCursor = 0
        let deadline = Date().addingTimeInterval(60)
        while Date() < deadline {
            let update = try runtime.getUpdate(jobId: started.jobId, cursor: cursor, companionCursor: companionCursor)
            items += update.items
            sidecars += update.companions
            folders += update.foldersListedWhole
            cursor = update.nextCursor
            companionCursor = update.nextCompanionCursor
            if update.done {
                #expect(update.status == .complete, "\(update.error ?? "")")
                // Each was found beside a result in its folder, and none is a result.
                let found = Set(items.map(\.path))
                for sidecar in sidecars {
                    #expect(sidecar.parentPath == NodePath.dirname(sidecar.path))
                    #expect(found.contains { NodePath.dirname($0) == sidecar.parentPath }, "\(sidecar.path)")
                    #expect(!found.contains(sidecar.path))
                }
                let rel = { (item: SearchResultItem) in String(item.path.dropFirst(top.count + 1)) }
                // Each folder once.
                #expect(Set(folders).count == folders.count)
                let relFolder = { (folder: String) in folder == top ? "." : String(folder.dropFirst(top.count + 1)) }
                return (Set(items.map(rel)), Set(sidecars.map(rel)), Set(folders.map(relFolder)))
            }
            Thread.sleep(forTimeInterval: 0.002)
        }
        throw CocoaError(.fileReadUnknown)
    }

    /// A shoot: RAWs and JPEGs with their sidecars, by both names, in a folder and one inside it, and a sidecar whose
    /// picture isn't there.
    private func makeShoot(_ top: String) throws {
        try makeSearchFolder(top + "/day2")
        try makeSearchFolder(top + "/docs")
        for name in [
            "IMG_0001.CR2", "IMG_0001.xmp", "IMG_0002.CR2", "IMG_0002.CR2.xmp", "IMG_0002.JPG", "IMG_0003.jpg",
            "IMG_0003.AAE", "orphan.xmp", "notes.txt", "day2/DSC_0100.NEF", "day2/DSC_0100.xmp", "day2/DSC_0100.pp3",
            "day2/clip.MP4", "day2/clip.SRT", "docs/notes2.txt",
        ] {
            try makeSearchFile(top + "/" + name, "x")
        }
    }

    // A walk stopped at its limit in the middle of a folder keeps none of that folder's sidecars: one it noted might
    // be shared with a picture it hadn't reached, and would be taken for one picture's alone.
    @Test func aFolderNotListedToItsEndKeepsNoSidecars() throws {
        let runtime = WalkSearchRuntime(threads: 1, limit: 2)
        defer { runtime.close() }
        try withTemporaryDirectory { folder in
            let top = folder.path
            for name in [
                "IMG_0001.CR2", "IMG_0001.xmp", "IMG_0002.CR2", "IMG_0002.xmp", "IMG_0003.CR2", "IMG_0004.CR2",
            ] {
                try makeSearchFile(top + "/" + name, "x")
            }
            let started = runtime.startSearch(SearchRequest(rootPath: top, query: "", conditions: [.kind(["image"])]))
            var companions: [SearchResultItem] = []
            var folders: [String] = []
            var cursor = 0
            var companionCursor = 0
            var last: SearchUpdate?
            let deadline = Date().addingTimeInterval(60)
            while Date() < deadline {
                let update = try runtime.getUpdate(
                    jobId: started.jobId, cursor: cursor, companionCursor: companionCursor)
                companions += update.companions
                folders += update.foldersListedWhole
                cursor = update.nextCursor
                companionCursor = update.nextCompanionCursor
                last = update
                if update.done { break }
                Thread.sleep(forTimeInterval: 0.002)
            }
            #expect(last?.done == true && last?.truncated == true)
            #expect(companions.isEmpty, "\(companions.map(\.name))")
            #expect(folders.isEmpty, "\(folders)")
        }
    }

    // `kind:image` finds no sidecar, yet each picture found has its sidecars beside it, in every folder; a sidecar
    // whose picture isn't there stays out, and a movie's flight log goes with the movie only where it is found.
    @Test func aSearchForPicturesFindsTheirSidecars() throws {
        let runtime = WalkSearchRuntime()
        defer { runtime.close() }
        try withTemporaryDirectory { folder in
            let top = folder.path
            try makeShoot(top)
            let (items, sidecars, folders) = try run(runtime, top, conditions: [.kind(["image"])])
            #expect(items == ["IMG_0001.CR2", "IMG_0002.CR2", "IMG_0002.JPG", "IMG_0003.jpg", "day2/DSC_0100.NEF"])
            // Both folders were listed to their end, each holding a result and a sidecar.
            #expect(folders == [".", "day2"])
            #expect(
                sidecars == [
                    "IMG_0001.xmp", "IMG_0002.CR2.xmp", "IMG_0003.AAE", "day2/DSC_0100.xmp", "day2/DSC_0100.pp3",
                ])
            let movies = try run(runtime, top, conditions: [.kind(["movie"])])
            #expect(movies.items == ["day2/clip.MP4"] && movies.sidecars == ["day2/clip.SRT"])
        }
    }

    // A name search: a sidecar that matched is a result, not one of the sidecars found; one whose picture matched
    // and that didn't is.
    @Test func aSidecarThatMatchedIsAResult() throws {
        let runtime = WalkSearchRuntime()
        defer { runtime.close() }
        try withTemporaryDirectory { folder in
            let top = folder.path
            try makeShoot(top)
            let named = try run(runtime, top, query: "IMG_0002")
            #expect(named.items == ["IMG_0002.CR2", "IMG_0002.CR2.xmp", "IMG_0002.JPG"])
            #expect(named.sidecars.isEmpty)
            let one = try run(runtime, top, query: "IMG_0001.CR2")
            #expect(one.items == ["IMG_0001.CR2"] && one.sidecars == ["IMG_0001.xmp"])
            // A search for the sidecars themselves: they are the results, their pictures not found.
            let xmp = try run(runtime, top, conditions: [.fileExtension(["xmp"])])
            #expect(xmp.items == ["IMG_0001.xmp", "IMG_0002.CR2.xmp", "orphan.xmp", "day2/DSC_0100.xmp"])
            #expect(xmp.sidecars.isEmpty)
            // A folder of results and no sidecar isn't one whose sidecars are paired.
            let notes = try run(runtime, top, query: "notes")
            #expect(notes.items == ["notes.txt", "docs/notes2.txt"] && notes.folders == ["."])
        }
    }

    // A folder of many files, its sidecars listed before and after their pictures as the disk has them: every one is
    // found, once, whatever order the folder lists them in, by the walk's threads together.
    @Test func everySidecarIsFoundOnceInWhateverOrder() throws {
        let runtime = WalkSearchRuntime()
        defer { runtime.close() }
        try withTemporaryDirectory { folder in
            let top = folder.path
            for sub in 0..<6 {
                try makeSearchFolder(top + "/s\(sub)")
                for index in 0..<120 {
                    let base = "\(top)/s\(sub)/P\(index)"
                    // Sidecars made first in half the folders, last in the rest.
                    if sub.isMultiple(of: 2) { try makeSearchFile(base + ".xmp") }
                    try makeSearchFile(base + ".ARW")
                    if !sub.isMultiple(of: 2) { try makeSearchFile(base + ".xmp") }
                }
            }
            let (items, sidecars, _) = try run(runtime, top, conditions: [.fileExtension(["arw"])])
            #expect(items.count == 720 && sidecars.count == 720)
            #expect(sidecars == Set(items.map { $0.replacingOccurrences(of: ".ARW", with: ".xmp") }))
        }
    }

    // A JPEG found alone brings the sidecar it shares with its RAW, and the RAW: the results then know the sidecar
    // isn't the JPEG's alone. A sidecar of the JPEG's own brings nothing more.
    @Test func aSharedSidecarBringsThePictureItIsSharedWith() throws {
        let runtime = WalkSearchRuntime()
        defer { runtime.close() }
        try withTemporaryDirectory { folder in
            let top = folder.path
            for name in [
                "IMG_0005.ARW", "IMG_0005.JPG", "IMG_0005.xmp", "IMG_0006.ARW", "IMG_0006.JPG", "IMG_0006.JPG.xmp",
            ] {
                try makeSearchFile(top + "/" + name, "x")
            }
            let (items, companions, _) = try run(runtime, top, conditions: [.fileExtension(["jpg"])])
            #expect(items == ["IMG_0005.JPG", "IMG_0006.JPG"])
            #expect(companions == ["IMG_0005.xmp", "IMG_0005.ARW", "IMG_0006.JPG.xmp"])
        }
    }

    // Each result and each sidecar found beside it has its time and size as its folder's listing gives them, so what
    // is read of it is stamped as a folder's item is, and read again once it changed.
    @Test func resultsAndCompanionsAreStamped() throws {
        let runtime = WalkSearchRuntime()
        defer { runtime.close() }
        try withTemporaryDirectory { folder in
            let top = folder.path
            try makeSearchFile(top + "/IMG_0007.JPG", "picture")
            try makeSearchFile(top + "/IMG_0007.xmp", "a sidecar's text")
            let started = runtime.startSearch(SearchRequest(rootPath: top, query: "", conditions: [.kind(["image"])]))
            var items: [SearchResultItem] = []
            var companions: [SearchResultItem] = []
            var update: SearchUpdate?
            let deadline = Date().addingTimeInterval(60)
            while Date() < deadline, update?.done != true {
                let next = try runtime.getUpdate(
                    jobId: started.jobId, cursor: items.count, companionCursor: update?.nextCompanionCursor ?? 0)
                items += next.items
                companions += next.companions
                update = next
                if !next.done { Thread.sleep(forTimeInterval: 0.002) }
            }
            for item in items + companions {
                var info = stat()
                #expect(lstat(item.path, &info) == 0)
                let ms = Int64(info.st_mtimespec.tv_sec) * 1000 + Int64(info.st_mtimespec.tv_nsec) / 1_000_000
                #expect(item.modifiedMs == ms, "\(item.name)")
                #expect(item.sizeBytes == Int64(info.st_size), "\(item.name)")
            }
            #expect(items.map(\.name) == ["IMG_0007.JPG"] && companions.map(\.name) == ["IMG_0007.xmp"])
        }
    }

    // A dot-named result, found with hidden items, is stamped as any other, though nothing the search asks reads it.
    @Test func aDotNamedResultIsStamped() throws {
        let runtime = WalkSearchRuntime()
        defer { runtime.close() }
        try withTemporaryDirectory { folder in
            let top = folder.path
            try makeSearchFile(top + "/.IMG_0009.JPG", "picture")
            let started = runtime.startSearch(SearchRequest(rootPath: top, query: "IMG", includeHidden: true))
            var items: [SearchResultItem] = []
            var done = false
            let deadline = Date().addingTimeInterval(60)
            while Date() < deadline, !done {
                let next = try runtime.getUpdate(jobId: started.jobId, cursor: items.count, companionCursor: 0)
                items += next.items
                done = next.done
                if !done { Thread.sleep(forTimeInterval: 0.002) }
            }
            #expect(items.map(\.name) == [".IMG_0009.JPG"])
            #expect(items.first?.modifiedMs != nil && items.first?.sizeBytes == 7)
        }
    }

    // A link to a picture is a picture beside its sidecars, as a folder's listing pairs it, though links aren't
    // searched for: a sidecar a RAW found shares with it brings it, and the link itself is no result. Neither has a
    // time and size, which would be the link's own.
    @Test func aLinkedPictureIsNotedBesideItsSidecars() throws {
        let runtime = WalkSearchRuntime()
        defer { runtime.close() }
        try withTemporaryDirectory { folder in
            let top = folder.path
            try makeSearchFolder(top + "/elsewhere")
            for name in ["IMG_0010.ARW", "IMG_0010.xmp", "elsewhere/picture.dat", "elsewhere/edits.dat"] {
                try makeSearchFile(top + "/" + name, "x")
            }
            #expect(symlink(top + "/elsewhere/picture.dat", top + "/IMG_0010.JPG") == 0)
            #expect(symlink(top + "/elsewhere/edits.dat", top + "/IMG_0011.xmp") == 0)
            try makeSearchFile(top + "/IMG_0011.ARW", "x")
            let started = runtime.startSearch(
                SearchRequest(rootPath: top, query: "IMG", conditions: [.fileExtension(["arw", "jpg"])]))
            var items: [SearchResultItem] = []
            var companions: [SearchResultItem] = []
            var update: SearchUpdate?
            let deadline = Date().addingTimeInterval(60)
            while Date() < deadline, update?.done != true {
                let next = try runtime.getUpdate(
                    jobId: started.jobId, cursor: items.count, companionCursor: update?.nextCompanionCursor ?? 0)
                items += next.items
                companions += next.companions
                update = next
                if !next.done { Thread.sleep(forTimeInterval: 0.002) }
            }
            #expect(Set(items.map(\.name)) == ["IMG_0010.ARW", "IMG_0011.ARW"])
            #expect(Set(companions.map(\.name)) == ["IMG_0010.xmp", "IMG_0010.JPG", "IMG_0011.xmp"])
            for link in companions where link.name != "IMG_0010.xmp" {
                #expect(link.modifiedMs == nil && link.sizeBytes == nil, "\(link.name)")
                #expect(link.isSymlink && link.kind == .symlinkFile, "\(link.name)")
            }
            #expect(companions.first { $0.name == "IMG_0010.xmp" }?.modifiedMs != nil)
        }
    }

    // A name's extension, lowercased, from its bytes; and whether it is a picture's or a movie's, as a thread asks it.
    @Test func aPicturesExtensionIsKnownFromItsBytes() {
        func key(_ path: String, _ nameOffset: Int) -> String? {
            Array(path.utf8).withUnsafeBufferPointer {
                WalkSearchRuntime.Walk.extensionKey($0, nameOffset: nameOffset)
            }
        }
        #expect(key("/a/IMG.ARW", 3) == "arw" && key("/a/x.HeIc", 3) == "heic" && key("/a/c.MP4", 3) == "mp4")
        #expect(key("/a/jpg", 3) == nil && key("/a/.jpg", 3) == nil && key("/a/x.verylongext", 3) == nil)
        let notes = WalkSearchRuntime.Walk.FolderNotes()
        #expect(notes.isPictureOrMovie("arw") && notes.isPictureOrMovie("jpeg") && notes.isPictureOrMovie("mov"))
        #expect(!notes.isPictureOrMovie("xmp") && !notes.isPictureOrMovie("txt"))
        #expect(notes.isPictureOrMovie("arw"))
    }

    // The extensions the walk notes, from a name's bytes: a sidecar's, in any case, and nothing else.
    @Test func aSidecarsExtensionIsKnownFromItsBytes() {
        func has(_ path: String, _ nameOffset: Int) -> Bool {
            Array(path.utf8).withUnsafeBufferPointer {
                WalkSearchRuntime.Walk.hasSidecarExtension($0, nameOffset: nameOffset)
            }
        }
        #expect(has("/a/IMG.xmp", 3) && has("/a/IMG.XMP", 3) && has("/a/x.Pp3", 3) && has("/a/c.srt", 3))
        #expect(!has("/a/IMG.jpg", 3) && !has("/a/xmp", 3) && !has("/a/.xmp", 3) && !has("/a/IMG.xmpp", 3))
        #expect(!has("/a.xmp/IMG", 8))
    }
}
