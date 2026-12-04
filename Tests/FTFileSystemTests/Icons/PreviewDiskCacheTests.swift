// The Previews view's pictures kept on disk: a miss writes, a hit reads back without ImageIO, a file changed is made
// again and its entry replaced, a renamed file still hits, a damaged entry is replaced, and the oldest go first, off the
// main thread, down to 80% of a limit that follows the setting
import CoreGraphics
import Darwin
import FTFoundation
import FTTestSupport
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
import os

@testable import FTFileSystem

@Suite struct PreviewDiskCacheTests {
    /// Stands for Quick Look: has no picture.
    private struct NoQuickLook: ThumbnailRendering {
        func renderThumbnail(path: String, size: Int) async -> ThumbnailPicture? { nil }
    }

    /// Counts the pictures ImageIO is asked to read.
    private final class Reads: @unchecked Sendable {
        private let lock = NSLock()
        private var made = 0
        var count: Int { lock.withLock { made } }

        var reader: PicturePreviewRenderer.Reader {
            PicturePreviewRenderer.Reader(
                embedded: { url, side, turn in PicturePreviewRenderer.embedded(url, side: side, turn: turn) },
                decoded: { url, side, turn in
                    self.lock.withLock { self.made += 1 }
                    return PicturePreviewRenderer.decoded(url, side: side, turn: turn)
                })
        }
    }

    /// A JPEG of one color, 600 by 400, with no thumbnail of its own.
    private func writePhoto(_ url: URL, _ color: TestPictures.Color) throws {
        try TestPictures.writeJPEG(width: 600, height: 400, color: color, exif: nil, to: url)
    }

    /// The color at the middle of the picture.
    private func middle(_ picture: ThumbnailPicture?) throws -> TestPictures.Color {
        let image = try #require(picture?.image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        return try #require(TestPictures.middleColor(of: image))
    }

    private func isRed(_ color: TestPictures.Color) -> Bool { color.red > 0.7 && color.blue < 0.3 }
    private func isBlue(_ color: TestPictures.Color) -> Bool { color.blue > 0.7 && color.red < 0.3 }

    private struct Setup {
        let root: TemporaryDirectory
        let cache: PreviewDiskCache
        let reads: Reads
        let renderer: PicturePreviewRenderer
    }

    private func setup(limit: Int = 1 << 30) throws -> Setup {
        let root = try TemporaryDirectory()
        let cache = PreviewDiskCache(directory: DiskPath(root.appending("cache").path), limit: limit)
        let reads = Reads()
        return Setup(
            root: root, cache: cache, reads: reads,
            renderer: PicturePreviewRenderer(quickLook: NoQuickLook(), diskCache: cache, reader: reads.reader))
    }

    // Requests go to the step at or above them; past the largest, nothing is kept.
    @Test func sizesGoToTheirStep() {
        let steps = [1, 256, 257, 512, 640, 768, 1000, 1024, 1280, 1536, 1792, 2048, 2049].map {
            PreviewDiskCache.bucket(for: $0)
        }
        #expect(steps == [256, 256, 512, 512, 768, 768, 1024, 1024, 1536, 1536, 2048, 2048, nil])
    }

    // A miss makes the picture and writes it, in one of the 256 folders, named by the volume, the file ID and the step;
    // the next look reads it back without ImageIO.
    @Test func aMissWritesAndAHitReadsWithoutImageIO() async throws {
        let setup = try setup()
        defer { setup.root.remove() }
        let photo = setup.root.appending("photo.jpg")
        try writePhoto(photo, .red)
        let source = try #require(PreviewDiskCache.source(ofPath: photo.path))
        #expect(setup.cache.read(source, bucket: 512) == nil)
        let made = try #require(await setup.renderer.renderThumbnail(path: photo.path, size: 400))
        #expect(made.image.size == CGSize(width: 512, height: 341))
        setup.cache.waitForWork()
        #expect(setup.reads.count == 1)
        let entry = setup.cache.entryPath(source, bucket: 512)
        #expect(FileManager.default.fileExists(atPath: entry))
        let folder = NodePath.basename(NodePath.dirname(entry))
        #expect(folder.count == 2 && folder.allSatisfy(\.isHexDigit))
        #expect(NodePath.basename(entry) == "\(source.volume)-\(String(source.fileID, radix: 16))-512")
        let kept = try #require(await setup.renderer.renderThumbnail(path: photo.path, size: 400))
        #expect(setup.reads.count == 1)
        let keptColor = try middle(kept)
        #expect(kept.image.size == made.image.size && isRed(keptColor))
        // A size that shares the step shares the entry.
        _ = await setup.renderer.renderThumbnail(path: photo.path, size: 500)
        #expect(setup.reads.count == 1)
    }

    // A file changed, in its content or only in its modification time by a nanosecond, is made again, and its entry
    // replaced with the new picture.
    @Test func aChangedFileIsMadeAgainAndReplaced() async throws {
        let setup = try setup()
        defer { setup.root.remove() }
        let photo = setup.root.appending("photo.jpg")
        try writePhoto(photo, .red)
        _ = await setup.renderer.renderThumbnail(path: photo.path, size: 256)
        setup.cache.waitForWork()
        let before = try #require(PreviewDiskCache.source(ofPath: photo.path))

        // Written again in place, another color.
        let blueImage = try #require(TestPictures.image(width: 600, height: 400, color: .blue))
        let blue = try #require(TestPictures.jpeg(blueImage))
        let handle = try FileHandle(forWritingTo: photo)
        try handle.truncate(atOffset: 0)
        try handle.write(contentsOf: blue)
        try handle.close()
        let after = try #require(PreviewDiskCache.source(ofPath: photo.path))
        #expect(after.fileID == before.fileID)
        #expect(setup.cache.read(after, bucket: 256) == nil)
        let changed = try #require(await setup.renderer.renderThumbnail(path: photo.path, size: 256))
        let changedColor = try middle(changed)
        #expect(setup.reads.count == 2 && isBlue(changedColor))
        setup.cache.waitForWork()
        #expect(setup.cache.read(before, bucket: 256) == nil)
        let keptAfter = try middle(setup.cache.read(after, bucket: 256).map(Self.picture))
        #expect(isBlue(keptAfter))

        // The same bytes, its modification time a nanosecond later.
        var times = [
            timespec(tv_sec: 0, tv_nsec: Int(UTIME_OMIT)),
            timespec(tv_sec: Int(after.modifiedSeconds), tv_nsec: Int(after.modifiedNanoseconds + 1)),
        ]
        if after.modifiedNanoseconds == 999_999_999 {
            times[1] = timespec(tv_sec: Int(after.modifiedSeconds), tv_nsec: 0)
        }
        #expect(utimensat(AT_FDCWD, photo.path, &times, 0) == 0)
        let touched = try #require(PreviewDiskCache.source(ofPath: photo.path))
        #expect(!touched.sameVersion(as: after))
        _ = await setup.renderer.renderThumbnail(path: photo.path, size: 256)
        #expect(setup.reads.count == 3)
        setup.cache.waitForWork()
        #expect(setup.cache.read(touched, bucket: 256) != nil)
    }

    private static func picture(_ kept: PreviewDiskCache.Picture) -> ThumbnailPicture {
        ThumbnailPicture(cgImage: kept.image, isOpaque: kept.isOpaque, averageColor: kept.averageColor)
    }

    // Renamed, or moved to another folder of the volume, a file keeps its file ID and so its entry.
    @Test func aRenamedOrMovedFileStillHits() async throws {
        let setup = try setup()
        defer { setup.root.remove() }
        let photo = setup.root.appending("photo.jpg")
        try writePhoto(photo, .red)
        _ = await setup.renderer.renderThumbnail(path: photo.path, size: 256)
        setup.cache.waitForWork()
        let renamed = setup.root.appending("renamed.jpg")
        try FileManager.default.moveItem(at: photo, to: renamed)
        let folder = setup.root.appending("Elsewhere")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let moved = folder.appendingPathComponent("moved.jpg")
        let first = try #require(await setup.renderer.renderThumbnail(path: renamed.path, size: 256))
        try FileManager.default.moveItem(at: renamed, to: moved)
        let second = try #require(await setup.renderer.renderThumbnail(path: moved.path, size: 256))
        #expect(setup.reads.count == 1)
        let colors = (try middle(first), try middle(second))
        #expect(isRed(colors.0) && isRed(colors.1))
        // A copy is another file: made again.
        let copy = setup.root.appending("copy.jpg")
        try FileManager.default.copyItem(at: moved, to: copy)
        _ = await setup.renderer.renderThumbnail(path: copy.path, size: 256)
        #expect(setup.reads.count == 2)
    }

    // An entry cut short, or whose picture is damaged, or of another format, is a miss: the picture is made again and
    // the entry replaced.
    @Test func aDamagedEntryIsReplaced() async throws {
        let setup = try setup()
        defer { setup.root.remove() }
        let photo = setup.root.appending("photo.jpg")
        try writePhoto(photo, .red)
        _ = await setup.renderer.renderThumbnail(path: photo.path, size: 256)
        setup.cache.waitForWork()
        let source = try #require(PreviewDiskCache.source(ofPath: photo.path))
        let entry = setup.cache.entryPath(source, bucket: 256)
        let whole = try Data(contentsOf: URL(fileURLWithPath: entry))
        var damaged = whole
        damaged.replaceSubrange(
            (EntryHeader.size + 2)..<whole.count, with: Data(repeating: 0x55, count: whole.count - EntryHeader.size - 2)
        )
        var otherFormat = whole
        otherFormat[4] = 9
        let ways = [whole.prefix(whole.count / 2), whole.prefix(10), damaged, otherFormat]
        for (index, bytes) in ways.enumerated() {
            try Data(bytes).write(to: URL(fileURLWithPath: entry))
            #expect(setup.cache.read(source, bucket: 256) == nil, "\(index)")
            let made = try #require(await setup.renderer.renderThumbnail(path: photo.path, size: 256))
            let madeColor = try middle(made)
            #expect(isRed(madeColor))
            #expect(setup.reads.count == 2 + index)
            setup.cache.waitForWork()
            #expect(setup.cache.read(source, bucket: 256) != nil, "\(index)")
        }
    }

    // A cache that can't be written (its folder is a file) keeps nothing, and the pictures come all the same.
    @Test func aCacheThatCantBeWrittenKeepsNothing() async throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let blocked = root.appending("cache")
        try Data("a file".utf8).write(to: blocked)
        let cache = PreviewDiskCache(directory: DiskPath(blocked.path), limit: 1 << 30)
        let reads = Reads()
        let renderer = PicturePreviewRenderer(quickLook: NoQuickLook(), diskCache: cache, reader: reads.reader)
        let photo = root.appending("photo.jpg")
        try writePhoto(photo, .red)
        for _ in 0..<2 {
            #expect(await renderer.renderThumbnail(path: photo.path, size: 256) != nil)
            cache.waitForWork()
        }
        #expect(reads.count == 2)
        #expect(cache.trimNow() == PreviewDiskCache.Walk(bytes: 0, removed: 0))
    }

    /// Writes an entry for each of `count` files, the first the least recently used, a day apart; their sources.
    private func fill(_ setup: Setup, count: Int) async throws -> [PreviewDiskCache.Source] {
        var sources: [PreviewDiskCache.Source] = []
        for index in 0..<count {
            let photo = setup.root.appending("photo-\(index).jpg")
            try writePhoto(photo, index % 2 == 0 ? .red : .blue)
            _ = await setup.renderer.renderThumbnail(path: photo.path, size: 256)
            sources.append(try #require(PreviewDiskCache.source(ofPath: photo.path)))
        }
        setup.cache.waitForWork()
        let now = Date().timeIntervalSince1970
        for (index, source) in sources.enumerated() {
            let used = now - Double(count - index) * 24 * 60 * 60
            var times = [timeval(tv_sec: Int(used), tv_usec: 0), timeval(tv_sec: Int(used), tv_usec: 0)]
            #expect(utimes(setup.cache.entryPath(source, bucket: 256), &times) == 0)
        }
        return sources
    }

    // Past its limit, a walk removes the least recently used until 80% of it is left, the newest kept; it runs on the
    // cache's queue, never the main thread, which a walk asked of it directly refuses.
    @Test @MainActor func trimmingKeepsTheNewestWithinTheLimitOffTheMainThread() async throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let threads = OSAllocatedUnfairLock(initialState: [Bool]())
        let cache = PreviewDiskCache(
            directory: DiskPath(root.appending("cache").path), limit: 1 << 30,
            walked: { onMain in threads.withLock { $0.append(onMain) } }, firstWalkAfter: 0)
        let reads = Reads()
        let setup = Setup(
            root: root, cache: cache, reads: reads,
            renderer: PicturePreviewRenderer(quickLook: NoQuickLook(), diskCache: cache, reader: reads.reader))
        let sources = try await fill(setup, count: 10)
        let entries = sources.map { cache.entryPath($0, bucket: 256) }
        var info = stat()
        let each = entries.map { stat($0, &info) == 0 ? Int(info.st_blocks) * 512 : 0 }
        let total = each.reduce(0, +)
        #expect(cache.trimNow() == PreviewDiskCache.Walk(bytes: 0, removed: 0))
        #expect(threads.withLock { $0 } == [true])
        // Room for about six, not yet walked: walked at once here (`firstWalkAfter`), down to 80%, which holds four.
        cache.limit = total * 6 / 10
        cache.waitForWork()
        #expect(threads.withLock { $0 } == [true, false])
        let left = entries.map { FileManager.default.fileExists(atPath: $0) }
        let keptCount = left.filter { $0 }.count
        #expect(left == Array(repeating: false, count: 10 - keptCount) + Array(repeating: true, count: keptCount))
        #expect(each.suffix(keptCount).reduce(0, +) <= cache.limit * 8 / 10)
        #expect(keptCount >= 3)
        // Read back, an entry not read for a day has its date set again, and so is the last to go.
        _ = await setup.renderer.renderThumbnail(
            path: setup.root.appending("photo-\(10 - keptCount).jpg").path, size: 256)
        cache.waitForWork()
        #expect(stat(entries[10 - keptCount], &info) == 0)
        #expect(Date().timeIntervalSince1970 - TimeInterval(info.st_mtimespec.tv_sec) < 60 * 60)
    }

    // The limit follows Settings → General: 1 GB at Standard, 2 GB with More; lowered, the cache is trimmed to it in
    // the background.
    @Test func theLimitFollowsTheSetting() async throws {
        #expect(MemoryForSpeed.standard.previewDiskLimit == 1 << 30)
        #expect(MemoryForSpeed.more.previewDiskLimit == 2 << 30)
        let setup = try setup(limit: MemoryForSpeed.more.previewDiskLimit)
        defer { setup.root.remove() }
        let sources = try await fill(setup, count: 4)
        setup.cache.trimNow()
        setup.cache.limit = MemoryForSpeed.standard.previewDiskLimit
        setup.cache.waitForWork()
        #expect(sources.allSatisfy { FileManager.default.fileExists(atPath: setup.cache.entryPath($0, bucket: 256)) })
        setup.cache.limit = 1
        setup.cache.waitForWork()
        #expect(sources.allSatisfy { !FileManager.default.fileExists(atPath: setup.cache.entryPath($0, bucket: 256)) })
    }

    // A temporary file left by a write that never ended goes once it is an hour old; a newer one stays, as a write
    // may be under way.
    @Test func temporaryFilesLeftBehindGo() async throws {
        let setup = try setup()
        defer { setup.root.remove() }
        let folder = setup.root.appending("cache/0a")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let old = folder.appendingPathComponent(".tmp-old")
        let new = folder.appendingPathComponent(".tmp-new")
        try Data("x".utf8).write(to: old)
        try Data("x".utf8).write(to: new)
        let then = Date().timeIntervalSince1970 - 2 * 60 * 60
        var times = [timeval(tv_sec: Int(then), tv_usec: 0), timeval(tv_sec: Int(then), tv_usec: 0)]
        #expect(utimes(old.path, &times) == 0)
        setup.cache.trimSoon(after: 0)
        setup.cache.waitForWork()
        // The walk was asked after a delay of none: it is on the queue by now.
        setup.cache.waitForWork()
        #expect(!FileManager.default.fileExists(atPath: old.path))
        #expect(FileManager.default.fileExists(atPath: new.path))
    }

    // A picture of an encrypted volume other than the cache's own (an encrypted external disk or disk image) is
    // neither written nor read, so nothing of it stays readable here once that disk is gone; one of the cache's own
    // volume, encrypted or not, and of a volume not encrypted, is kept.
    @Test func picturesOfAnotherEncryptedVolumeAreNotKept() async throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let photo = root.appending("photo.jpg")
        try writePhoto(photo, .red)
        let source = try #require(PreviewDiskCache.source(ofPath: photo.path))
        for (own, encrypted, kept) in [
            ("another volume", true, false), ("another volume", false, true), (nil, true, true),
        ] as [(String?, Bool, Bool)] {
            let folder = root.appending("cache-\(own ?? "own")-\(encrypted)")
            let cache = PreviewDiskCache(
                directory: DiskPath(folder.path), limit: 1 << 30, ownVolume: own, encrypted: { _ in encrypted })
            let reads = Reads()
            let renderer = PicturePreviewRenderer(quickLook: NoQuickLook(), diskCache: cache, reader: reads.reader)
            for _ in 0..<2 {
                #expect(await renderer.renderThumbnail(path: photo.path, size: 256) != nil)
                cache.waitForWork()
            }
            #expect(reads.count == (kept ? 1 : 2), "\(own ?? "own") \(encrypted)")
            #expect(FileManager.default.fileExists(atPath: cache.entryPath(source, bucket: 256)) == kept)
            #expect(cache.keeps(source) == kept)
        }
    }

    // Before the first walk, the setting given at launch (More's 2 GB, or Standard's 1 GB) waits for the walk at
    // launch, a while after it, as Standard's did; known to be over, a lowered limit is walked at once.
    @Test func theLimitSetAtLaunchWaitsForTheFirstWalk() async throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let walks = OSAllocatedUnfairLock(initialState: [TimeInterval]())
        let cache = PreviewDiskCache(
            directory: DiskPath(root.appending("cache").path), limit: 1 << 30,
            walked: { _ in walks.withLock { $0.append(ProcessInfo.processInfo.systemUptime) } }, firstWalkAfter: 0.5)
        let asked = ProcessInfo.processInfo.systemUptime
        cache.limit = MemoryForSpeed.more.previewDiskLimit
        cache.walkSoon()
        await pollUntil { !walks.withLock { $0 }.isEmpty }
        cache.waitForWork()
        // Once, and not before the wait was over (a walk asked at once would have come within a few milliseconds).
        let times = walks.withLock { $0 }
        #expect(times.count == 1)
        #expect((times.first ?? asked) - asked >= 0.45)
    }
}
