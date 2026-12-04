// The facts of pictures kept on disk between launches: read back as written, checked against each file's version,
// pending ones read before they are written, iCloud-only files and other encrypted volumes passed over, a damaged or
// another folder's file a miss, and the oldest folders trimmed first
import FTFoundation
import FTTestSupport
import Foundation
import Testing
import os

@testable import FTFileSystem

@Suite struct PreviewFactsDiskStoreTests {
    private func store(
        _ directory: TemporaryDirectory, limit: Int = 100, encrypted: (@Sendable (String) -> Bool)? = { _ in false },
        ownVolume: String? = "own", now: @escaping @Sendable () -> TimeInterval = { Date().timeIntervalSince1970 }
    ) -> PreviewFactsDiskStore {
        PreviewFactsDiskStore(
            directory: DiskPath(directory.url.appending(path: "facts").path), limit: limit, now: now,
            ownVolume: ownVolume, encrypted: encrypted)
    }

    private let stamp = PreviewFactsDiskStore.Stamp(modifiedMs: 1_700_000_000_000, sizeBytes: 4096)
    private let facts = PreviewFacts(
        width: 6000, height: 4000, exposure: "1/250 s · f/8 · ISO 100", pages: nil, dateTakenMs: 1_600_000_000_000)

    // What a folder's files were found to have is read back as it was written, by a store made anew as a later launch
    // makes it: facts, and none for a file that has none. A file in iCloud only isn't kept, nor facts for now, read
    // while a sidecar was.
    @Test func aFoldersFactsAreReadBackInALaterLaunch() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let folder = "/Users/me/Pictures/Trip"
        let first = store(directory)
        first.record(folder: folder, name: "a.jpg", .init(stamp: stamp, found: .facts(facts)))
        first.record(folder: folder, name: "b.txt", .init(stamp: stamp, found: .none))
        first.record(folder: folder, name: "c.heic", .init(stamp: stamp, found: .inCloudOnly))
        first.record(folder: folder, name: "d.arw", .init(stamp: stamp, found: .forNow(facts)))
        first.flush()
        let later = store(directory)
        let kept = later.load(folder: folder)
        #expect(kept["a.jpg"] == .init(stamp: stamp, found: .facts(facts)))
        #expect(kept["b.txt"] == .init(stamp: stamp, found: .none))
        #expect(kept["c.heic"] == nil && kept["d.arw"] == nil && kept.count == 2)
        #expect(later.load(folder: "/Users/me/Pictures/Other").isEmpty)
        // A second write keeps what the first wrote and replaces a file's entry.
        let newer = PreviewFactsDiskStore.Stamp(modifiedMs: 1_800_000_000_000, sizeBytes: 10)
        later.record(folder: folder, name: "a.jpg", .init(stamp: newer, found: .none))
        later.flush()
        let again = store(directory).load(folder: folder)
        #expect(again["a.jpg"]?.stamp == newer && again["b.txt"] != nil)
    }

    // A picture's rating and the turn its sidecar gives it are kept, with its sidecars' stamp: read back as written, and
    // a file kept by the format before them is a miss, read again once.
    @Test func theRatingTheTurnAndTheSidecarsStampAreKept() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let folder = "/Users/me/Pictures/Shoot"
        let withSidecar = PreviewFactsDiskStore.Stamp(modifiedMs: 1_700_000_000_000, sizeBytes: 4096, sidecars: 0xABCD)
        var turned = facts
        (turned.width, turned.height) = (4000, 6000)
        turned.rating = .stars(4)
        turned.sidecarTurn = 6
        var rejected = facts
        rejected.rating = .rejected
        let first = store(directory)
        first.record(folder: folder, name: "IMG_1.ARW", .init(stamp: withSidecar, found: .facts(turned)))
        first.record(folder: folder, name: "IMG_2.ARW", .init(stamp: stamp, found: .facts(rejected)))
        first.flush()
        let kept = store(directory).load(folder: folder)
        #expect(kept["IMG_1.ARW"] == .init(stamp: withSidecar, found: .facts(turned)))
        #expect(kept["IMG_2.ARW"] == .init(stamp: stamp, found: .facts(rejected)))
        #expect(kept["IMG_1.ARW"]?.stamp != PreviewFactsDiskStore.Stamp(modifiedMs: 1_700_000_000_000, sizeBytes: 4096))

        // The format before: a miss.
        let file = try #require(
            FileManager.default.enumerator(atPath: directory.url.appending(path: "facts").path)?
                .compactMap { $0 as? String }.first { $0.hasSuffix(".facts") })
        let url = directory.url.appending(path: "facts").appending(path: file)
        var plist = try #require(
            PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any])
        plist["version"] = 1
        try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0).write(to: url)
        #expect(store(directory).load(folder: folder).isEmpty)
    }

    // Facts recorded and not yet written are read too: a folder left and entered again within the moment the write
    // waits finds them.
    @Test func factsWaitingToBeWrittenAreReadToo() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let store = store(directory)
        store.record(folder: "/p", name: "a.jpg", .init(stamp: stamp, found: .facts(facts)))
        #expect(store.load(folder: "/p")["a.jpg"]?.found == .facts(facts))
    }

    // A folder on an encrypted volume other than the store's own keeps nothing on disk, as its pictures aren't kept
    // either; the store's own volume, encrypted or not, and unencrypted ones are kept.
    @Test func anotherEncryptedVolumesFoldersKeepNothing() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let store = store(directory, encrypted: { $0.hasPrefix("/Volumes/Secret") })
        store.record(folder: "/Volumes/Secret/Photos", name: "a.jpg", .init(stamp: stamp, found: .facts(facts)))
        store.record(folder: "/Volumes/Plain/Photos", name: "a.jpg", .init(stamp: stamp, found: .facts(facts)))
        store.flush()
        #expect(store.load(folder: "/Volumes/Secret/Photos").isEmpty)
        #expect(!FileManager.default.fileExists(atPath: store.fileURL(folder: "/Volumes/Secret/Photos").path))
        #expect(store.load(folder: "/Volumes/Plain/Photos").count == 1)
    }

    // A damaged file, one of another format, or another folder's of the same name is a miss, and is replaced by the
    // next write.
    @Test func aDamagedOrAnotherFoldersFileIsAMiss() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let store = store(directory)
        let folder = "/p/Trip"
        let url = store.fileURL(folder: folder)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not a plist".utf8).write(to: url)
        #expect(store.load(folder: folder).isEmpty)
        // Another folder's facts under this folder's name (a hash both share).
        store.record(folder: "/p/Other", name: "a.jpg", .init(stamp: stamp, found: .facts(facts)))
        store.flush()
        try FileManager.default.removeItem(at: url)
        try FileManager.default.copyItem(at: store.fileURL(folder: "/p/Other"), to: url)
        #expect(store.load(folder: folder).isEmpty)
        store.record(folder: folder, name: "b.jpg", .init(stamp: stamp, found: .none))
        store.flush()
        #expect(store.load(folder: folder).keys.sorted() == ["b.jpg"])
    }

    // Past its limit of folders, the least recently written or read go first, down to 80% of it.
    @Test func theOldestFoldersGoFirstPastTheLimit() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let store = store(directory, limit: 10)
        for number in 0..<14 {
            store.record(folder: "/p/\(number)", name: "a.jpg", .init(stamp: stamp, found: .facts(facts)))
            store.flush()
            // Each a minute older than the next.
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSinceNow: Double(number - 20) * 60)],
                ofItemAtPath: store.fileURL(folder: "/p/\(number)").path)
        }
        store.trimNow()
        let left = (0..<14).filter { FileManager.default.fileExists(atPath: store.fileURL(folder: "/p/\($0)").path) }
        #expect(left == Array(6..<14))
    }

    // A folder read sets its file's date, once it is a day old, so a folder seen often isn't the first to go.
    @Test func aFolderReadIsTheLastToGo() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let store = store(directory)
        store.record(folder: "/p", name: "a.jpg", .init(stamp: stamp, found: .facts(facts)))
        store.flush()
        let url = store.fileURL(folder: "/p")
        let old = Date(timeIntervalSinceNow: -3 * 24 * 60 * 60)
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: url.path)
        _ = store.load(folder: "/p")
        let date = try #require(url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
        #expect(date.timeIntervalSinceNow > -60)
    }

    // Whether a folder is kept is asked each time it is written: the same path on a volume encrypted since keeps
    // nothing more.
    @Test func aFolderWhoseVolumeIsEncryptedSinceKeepsNothingMore() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let encrypted = OSAllocatedUnfairLock(initialState: false)
        let store = PreviewFactsDiskStore(
            directory: DiskPath(directory.url.appending(path: "facts").path), ownVolume: "own",
            encrypted: { _ in encrypted.withLock { $0 } })
        store.record(folder: "/Volumes/Disk/Photos", name: "a.jpg", .init(stamp: stamp, found: .facts(facts)))
        store.flush()
        #expect(store.load(folder: "/Volumes/Disk/Photos").count == 1)
        encrypted.withLock { $0 = true }
        store.record(folder: "/Volumes/Disk/Photos", name: "b.jpg", .init(stamp: stamp, found: .facts(facts)))
        store.flush()
        #expect(store.load(folder: "/Volumes/Disk/Photos").isEmpty)
    }

    // A folder's facts are written once they stop coming for a moment, not while they keep coming: a large folder read
    // over a share isn't written again and again.
    @Test func factsAreWrittenOnceTheyStopComing() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let store = PreviewFactsDiskStore(
            directory: DiskPath(directory.url.appending(path: "facts").path), ownVolume: "own",
            encrypted: { _ in false }, writeAfter: 2, writeWithin: 30)
        let file = store.fileURL(folder: "/p")
        for number in 0..<8 {
            store.record(folder: "/p", name: "\(number).jpg", .init(stamp: stamp, found: .facts(facts)))
            try await Task.sleep(for: .milliseconds(20))
        }
        // Still coming a moment ago: not written yet.
        #expect(!FileManager.default.fileExists(atPath: file.path))
        let deadline = Date(timeIntervalSinceNow: 30)
        while !FileManager.default.fileExists(atPath: file.path), Date() < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(FileManager.default.fileExists(atPath: file.path))
        #expect(store.load(folder: "/p").count == 8)
    }
}
