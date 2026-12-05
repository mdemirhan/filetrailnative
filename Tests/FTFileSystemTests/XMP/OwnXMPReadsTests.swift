import FTFoundation
import FTTestSupport
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
import os

@testable import FTFileSystem

struct OwnXMPReadsTests {
    /// The reads made, and how many ran at once at most.
    final class Counter: Sendable {
        private let state = OSAllocatedUnfairLock(initialState: (reads: [String](), running: 0, most: 0))

        func begin(_ path: String) {
            state.withLock {
                $0.reads.append(path)
                $0.running += 1
                $0.most = max($0.most, $0.running)
            }
        }

        func end() { state.withLock { $0.running -= 1 } }
        var reads: [String] { state.withLock { $0.reads } }
        var most: Int { state.withLock { $0.most } }
    }

    /// Reads of the files themselves, by ImageIO, counted.
    private func counted(_ counter: Counter, limit: Int = 10_000) -> OwnXMPReads {
        OwnXMPReads(limit: limit) { path in
            counter.begin(path)
            defer { counter.end() }
            return OwnXMPReads.header(path)
        }
    }

    /// Reads that take `time` and find what `found` says, counted: no file is read.
    private func standIn(
        _ counter: Counter, limit: Int = 10_000, time: TimeInterval = 0,
        found: @escaping @Sendable (String) -> OwnXMPReads.Read = { _ in .fields(OwnXMPReadsTests.fields(rating: 3)) }
    ) -> OwnXMPReads {
        OwnXMPReads(limit: limit) { path in
            counter.begin(path)
            defer { counter.end() }
            if time > 0 { Thread.sleep(forTimeInterval: time) }
            return found(path)
        }
    }

    private static func fields(rating: Int) -> XMPFields? {
        let packet = """
            <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
            <rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/" xmp:Rating="\(rating)"/>
            </rdf:RDF></x:xmpmeta>
            """
        return XMPReader.fields(xmp: Data(packet.utf8))
    }

    /// A picture at `url` whose own XMP has `xmp` (paths such as "xmp:Rating" to their values); none for an empty one.
    private func picture(_ url: URL, xmp: [String: String] = [:]) throws {
        let metadata = CGImageMetadataCreateMutable()
        for (path, value) in xmp {
            #expect(CGImageMetadataSetValueWithPath(metadata, nil, path as CFString, value as CFString))
        }
        let context = try #require(
            CGContext(
                data: nil, width: 8, height: 6, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let image = try #require(context.makeImage())
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImageAndMetadata(destination, image, xmp.isEmpty ? nil : metadata, nil)
        #expect(CGImageDestinationFinalize(destination))
    }

    private func sidecar(_ url: URL, _ attributes: String) throws {
        let packet = """
            <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
            <rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/"
             xmlns:tiff="http://ns.adobe.com/tiff/1.0/" \(attributes)/>
            </rdf:RDF></x:xmpmeta>
            """
        try Data(packet.utf8).write(to: url)
    }

    /// Runs `work` on another thread; the group is left once it is done.
    private func inBackground(_ group: DispatchGroup, _ work: @escaping @Sendable () -> Void) {
        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            work()
            group.leave()
        }
    }

    // A picture is read once while its file is unchanged, and what it says comes from what was kept after.
    @Test func aPictureIsReadOnceWhileUnchanged() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let path = root.appending("IMG_0200.DNG").path
        try picture(URL(fileURLWithPath: path), xmp: ["xmp:Rating": "4"])
        let counter = Counter()
        let reads = counted(counter)
        for _ in 0..<3 { #expect(reads.fields(ofPicture: path)?.rating == .stars(4)) }
        #expect(counter.reads == [path])
    }

    // A picture with no XMP of its own is kept as having none: most RAWs are so, and aren't opened again.
    @Test func aPictureWithNoXMPIsKeptAsHavingNone() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let path = root.appending("IMG_0201.ARW").path
        try picture(URL(fileURLWithPath: path))
        let counter = Counter()
        let reads = counted(counter)
        #expect(reads.fields(ofPicture: path) == nil)
        #expect(reads.fields(ofPicture: path) == nil)
        #expect(counter.reads.count == 1 && reads.isKept(path))
    }

    // A picture written again is read again, and so is one whose time alone changed; another picture moved into its
    // place is read too, a new file under the same name.
    @Test func aChangedPictureIsReadAgain() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let url = root.appending("IMG_0202.DNG")
        try picture(url, xmp: ["xmp:Rating": "4"])
        let counter = Counter()
        let reads = counted(counter)
        #expect(reads.fields(ofPicture: url.path)?.rating == .stars(4))
        try picture(url, xmp: ["xmp:Rating": "2"])
        #expect(reads.fields(ofPicture: url.path)?.rating == .stars(2))
        #expect(counter.reads.count == 2)
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 1_000_000)], ofItemAtPath: url.path)
        #expect(reads.fields(ofPicture: url.path)?.rating == .stars(2))
        #expect(counter.reads.count == 3)
        let other = root.appending("other.DNG")
        try picture(other, xmp: ["xmp:Rating": "5"])
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 1_000_000)], ofItemAtPath: other.path)
        // The same size and time: only the file under the name changes.
        let sizes = try [url, other].map { try FileManager.default.attributesOfItem(atPath: $0.path)[.size] as? Int }
        #expect(sizes[0] != nil && sizes[0] == sizes[1])
        #expect(rename(other.path, url.path) == 0)
        #expect(reads.fields(ofPicture: url.path)?.rating == .stars(5))
        #expect(counter.reads.count == 4)
    }

    // A file that isn't there is read as nothing, and nothing is kept for it.
    @Test func aMissingPictureIsntRead() {
        let counter = Counter()
        let reads = counted(counter)
        let path = "/nonexistent-\(UUID().uuidString)/IMG_0203.ARW"
        #expect(reads.fields(ofPicture: path) == nil)
        #expect(counter.reads.isEmpty && !reads.isKept(path))
    }

    // A picture that can't be read now (no permission to read it) isn't kept: it is read again when next asked, and
    // says what it has once it can be read. A file with no picture ImageIO knows (a RAW newer than macOS's RAW support
    // says the same) is kept as having no XMP, so it isn't opened again on every ask.
    @Test func aPictureThatCantBeReadNowIsntKept() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let locked = root.appending("IMG_0206.DNG")
        try picture(locked, xmp: ["xmp:Rating": "4"])
        let notAPicture = root.appending("IMG_0207.DNG")
        try Data("not a picture".utf8).write(to: notAPicture)
        #expect(chmod(locked.path, 0o000) == 0)
        defer { chmod(locked.path, 0o644) }
        let counter = Counter()
        let reads = counted(counter)
        #expect(reads.fields(ofPicture: locked.path) == nil && !reads.isKept(locked.path))
        #expect(reads.fields(ofPicture: notAPicture.path) == nil && reads.isKept(notAPicture.path))
        #expect(reads.fields(ofPicture: notAPicture.path) == nil)
        #expect(chmod(locked.path, 0o644) == 0)
        #expect(reads.fields(ofPicture: locked.path)?.rating == .stars(4))
        #expect(counter.reads == [locked.path, notAPicture.path, locked.path])
    }

    // Two spellings of one name are two pictures to what is kept, as on a disk that keeps both: each is read once.
    @Test func eachSpellingOfANameIsKeptApart() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        // Spelled as written here: a URL made from a path spells its accents apart.
        let composed = root.path + "/Caf\u{E9}.DNG"
        let decomposed = root.path + "/Cafe\u{301}.DNG"
        try picture(DiskPath(composed).url(isDirectory: false), xmp: ["xmp:Rating": "3"])
        let counter = Counter()
        let reads = counted(counter)
        for path in [composed, decomposed, composed, decomposed] {
            #expect(reads.fields(ofPicture: path)?.rating == .stars(3))
        }
        // Swift's strings compare the two spellings equal: their bytes don't.
        #expect(counter.reads.map { Array($0.utf8) } == [Array(composed.utf8), Array(decomposed.utf8)])
    }

    // A picture that couldn't be opened isn't kept: it is read again when next asked, and kept once it could be.
    @Test func anUnreadablePictureIsntKept() {
        let counter = Counter()
        let reads = standIn(counter) { _ in counter.reads.count == 1 ? .unreadable : .fields(Self.fields(rating: 5)) }
        let stamp = OwnXMPReads.Stamp(device: 1, inode: 7)
        #expect(reads.fields("/disk/IMG_0204.ARW", stamp: stamp) == nil)
        #expect(!reads.isKept("/disk/IMG_0204.ARW"))
        #expect(reads.fields("/disk/IMG_0204.ARW", stamp: stamp)?.rating == .stars(5))
        #expect(reads.fields("/disk/IMG_0204.ARW", stamp: stamp)?.rating == .stars(5))
        #expect(counter.reads.count == 2)
    }

    // Many asking for one picture at once, as the Icons view's version check and drawing do, read it once: those that
    // waited take what the first read.
    @Test func manyAskingAtOnceReadAPictureOnce() {
        let counter = Counter()
        let reads = standIn(counter, time: 0.05)
        let stamp = OwnXMPReads.Stamp(device: 1, inode: 8)
        let found = OSAllocatedUnfairLock(initialState: [XMPRating?]())
        DispatchQueue.concurrentPerform(iterations: 16) { _ in
            let rating = reads.fields("/disk/IMG_0205.ARW", stamp: stamp)?.rating
            found.withLock { $0.append(rating) }
        }
        #expect(counter.reads.count == 1)
        #expect(found.withLock { $0 } == Array(repeating: .stars(3), count: 16))
    }

    // The pictures of one disk are read one at a time, however many ask at once: the reads that crashed macOS's RAW
    // decoder ran side by side.
    @Test func picturesOfOneDiskAreReadOneAtATime() {
        let counter = Counter()
        let reads = standIn(counter, time: 0.005)
        DispatchQueue.concurrentPerform(iterations: 24) { index in
            _ = reads.fields("/disk/IMG_\(index).ARW", stamp: OwnXMPReads.Stamp(device: 1, inode: UInt64(index)))
        }
        #expect(counter.reads.count == 24)
        #expect(counter.most == 1)
    }

    // A disk that stopped answering holds back only its own pictures: another disk's are read meanwhile, side by side
    // with the read held, and the held disk's next picture waits until that read comes back.
    @Test func aDiskThatStoppedAnsweringHoldsBackOnlyItsOwn() {
        let counter = Counter()
        let started = DispatchSemaphore(value: 0)
        let answer = DispatchSemaphore(value: 0)
        let reads = standIn(counter) { path in
            if path == "/held/IMG_1.ARW" {
                started.signal()
                _ = answer.wait(timeout: .now() + 20)
            }
            return .fields(Self.fields(rating: 1))
        }
        let held = DispatchGroup()
        inBackground(held) { _ = reads.fields("/held/IMG_1.ARW", stamp: OwnXMPReads.Stamp(device: 1, inode: 1)) }
        #expect(started.wait(timeout: .now() + 10) == .success)

        let other = DispatchGroup()
        inBackground(other) { _ = reads.fields("/other/IMG_2.ARW", stamp: OwnXMPReads.Stamp(device: 2, inode: 2)) }
        #expect(other.wait(timeout: .now() + 10) == .success, "another disk's picture waited for the held disk")
        #expect(counter.most == 2)

        let behind = DispatchGroup()
        let asking = DispatchSemaphore(value: 0)
        inBackground(behind) {
            asking.signal()
            _ = reads.fields("/held/IMG_3.ARW", stamp: OwnXMPReads.Stamp(device: 1, inode: 3))
        }
        #expect(asking.wait(timeout: .now() + 10) == .success)
        #expect(behind.wait(timeout: .now() + 0.3) == .timedOut, "the held disk's next picture was read beside it")
        #expect(!counter.reads.contains("/held/IMG_3.ARW"))

        answer.signal()
        #expect(held.wait(timeout: .now() + 10) == .success)
        #expect(behind.wait(timeout: .now() + 10) == .success)
        #expect(counter.reads.last == "/held/IMG_3.ARW")
    }

    // Pictures other than RAWs don't go through macOS's RAW decoder, and aren't held back behind a RAW of their disk:
    // the viewer's and Info's JPEG is read while the Icons view's RAW read waits.
    @Test func otherPicturesArentHeldBackBehindARAW() {
        let counter = Counter()
        let started = DispatchSemaphore(value: 0)
        let answer = DispatchSemaphore(value: 0)
        let reads = standIn(counter) { path in
            if path.hasSuffix(".ARW") {
                started.signal()
                _ = answer.wait(timeout: .now() + 20)
            }
            return .fields(Self.fields(rating: 2))
        }
        let held = DispatchGroup()
        inBackground(held) { _ = reads.fields("/disk/IMG_1.ARW", stamp: OwnXMPReads.Stamp(device: 1, inode: 1)) }
        #expect(started.wait(timeout: .now() + 10) == .success)
        for name in ["IMG_2.jpg", "IMG_3.HEIC", "IMG_4.png"] {
            let other = DispatchGroup()
            inBackground(other) { _ = reads.fields("/disk/\(name)", stamp: OwnXMPReads.Stamp(device: 1, inode: 2)) }
            #expect(other.wait(timeout: .now() + 10) == .success, "\(name) waited for a RAW of its disk")
        }
        answer.signal()
        #expect(held.wait(timeout: .now() + 10) == .success)
        #expect(counter.reads.count == 4)
    }

    // A picture whose file changed while its ask waited for the disk is read again, though another read it under its
    // stamp before: the answer is the file's as it is now, kept under the new stamp.
    @Test func aPictureChangedWhileItsAskWaitedIsReadAgain() {
        let counter = Counter()
        let started = DispatchSemaphore(value: 0)
        let answer = DispatchSemaphore(value: 0)
        let reads = standIn(counter) { _ in
            if counter.reads.count == 1 {
                started.signal()
                _ = answer.wait(timeout: .now() + 20)
                return .fields(Self.fields(rating: 1))
            }
            return .fields(Self.fields(rating: 5))
        }
        let path = "/disk/IMG_0208.ARW"
        let (before, after) = (OwnXMPReads.Stamp(device: 1, inode: 9), OwnXMPReads.Stamp(device: 1, inode: 9, size: 10))
        let first = DispatchGroup()
        inBackground(first) { #expect(reads.fields(path, stamp: before)?.rating == .stars(1)) }
        #expect(started.wait(timeout: .now() + 10) == .success)
        let second = DispatchGroup()
        let asking = DispatchSemaphore(value: 0)
        inBackground(second) {
            asking.signal()
            #expect(reads.fields(path, stamp: after)?.rating == .stars(5))
        }
        #expect(asking.wait(timeout: .now() + 10) == .success)
        answer.signal()
        #expect(first.wait(timeout: .now() + 10) == .success)
        #expect(second.wait(timeout: .now() + 10) == .success)
        #expect(counter.reads == [path, path])
        #expect(reads.fields(path, stamp: after)?.rating == .stars(5))
        #expect(counter.reads.count == 2)
    }

    // With room for one, the picture just read is kept, and the one before it let go.
    @Test func withRoomForOneThePictureJustReadIsKept() {
        let counter = Counter()
        let reads = standIn(counter, limit: 1)
        _ = reads.fields("/disk/IMG_1.ARW", stamp: OwnXMPReads.Stamp(device: 1, inode: 1))
        _ = reads.fields("/disk/IMG_2.ARW", stamp: OwnXMPReads.Stamp(device: 1, inode: 2))
        #expect(!reads.isKept("/disk/IMG_1.ARW") && reads.isKept("/disk/IMG_2.ARW"))
        _ = reads.fields("/disk/IMG_2.ARW", stamp: OwnXMPReads.Stamp(device: 1, inode: 2))
        #expect(counter.reads.count == 2)
    }

    // A picture read again after its file changed keeps its one place among those kept: past the limit, as many go as
    // if it had been read once.
    @Test func aPictureReadAgainKeepsItsOnePlace() {
        let counter = Counter()
        let reads = standIn(counter, limit: 4)
        for size in 0..<3 {
            _ = reads.fields("/disk/IMG_0.ARW", stamp: OwnXMPReads.Stamp(device: 1, inode: 0, size: Int64(size)))
        }
        let paths = (0..<5).map { "/disk/IMG_\($0).ARW" }
        for (index, path) in paths.enumerated().dropFirst() {
            _ = reads.fields(path, stamp: OwnXMPReads.Stamp(device: 1, inode: UInt64(index)))
        }
        // Five past four: down to three, the two first kept going.
        #expect(paths.map(reads.isKept) == [false, false, true, true, true])
        #expect(counter.reads.count == 7)
    }

    // Past the limit the oldest quarter of the pictures kept is let go, and one let go is read again when asked.
    @Test func theOldestQuarterIsLetGoPastTheLimit() {
        let counter = Counter()
        let reads = standIn(counter, limit: 8)
        let paths = (0..<9).map { "/disk/IMG_\($0).ARW" }
        for (index, path) in paths.enumerated() {
            _ = reads.fields(path, stamp: OwnXMPReads.Stamp(device: 1, inode: UInt64(index)))
        }
        // Nine past eight: down to six, the three first kept going.
        #expect(paths.map(reads.isKept) == [false, false, false, true, true, true, true, true, true])
        _ = reads.fields(paths[0], stamp: OwnXMPReads.Stamp(device: 1, inode: 0))
        _ = reads.fields(paths[8], stamp: OwnXMPReads.Stamp(device: 1, inode: 8))
        #expect(counter.reads.count == 10 && counter.reads.last == paths[0])
    }

    // The turn of a RAW a sidecar turns reads the RAW's own XMP once, however often it is asked (the Icons view asks
    // three times for each picture it draws, and again each time it checks one drawn), and Info's summary of it takes
    // what was read; a RAW whose sidecar doesn't turn it, and one with no sidecar, isn't opened at all.
    @Test func aRAWsTurnReadsItsOwnXMPOnce() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let turned = root.appending("IMG_0210.DNG")
        try picture(turned, xmp: ["xmp:MetadataDate": "2025-01-01T10:00:00Z", "xmp:Rating": "2"])
        try sidecar(root.appending("IMG_0210.xmp"), #"tiff:Orientation="6" xmp:MetadataDate="2026-01-01T10:00:00Z""#)
        let rated = root.appending("IMG_0211.DNG")
        try picture(rated, xmp: ["xmp:Rating": "2"])
        try sidecar(root.appending("IMG_0211.xmp"), #"xmp:Rating="4""#)
        let alone = root.appending("IMG_0212.DNG")
        try picture(alone, xmp: ["xmp:Rating": "2"])

        let counter = Counter()
        let reads = counted(counter)
        for _ in 0..<3 { #expect(XMPLookup.turn(ofPicture: turned.path, ownReads: reads) == 6) }
        #expect(XMPLookup.summary(ofPicture: turned.path, ownReads: reads)?.orientation == 6)
        #expect(counter.reads == [turned.path])

        #expect(XMPLookup.turn(ofPicture: rated.path, ownReads: reads) == nil)
        #expect(XMPLookup.turn(ofPicture: alone.path, ownReads: reads) == nil)
        #expect(counter.reads == [turned.path])
    }

    // The turn follows the RAW's own XMP as it changes: turned since in itself, newer than its sidecar, the sidecar's
    // turn gives way, and back.
    @Test func aRAWsTurnFollowsItsOwnXMPAsItChanges() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let dng = root.appending("IMG_0213.DNG")
        try sidecar(root.appending("IMG_0213.xmp"), #"tiff:Orientation="8" xmp:MetadataDate="2026-01-01T10:00:00Z""#)
        try picture(dng, xmp: ["xmp:MetadataDate": "2025-01-01T10:00:00Z"])
        let counter = Counter()
        let reads = counted(counter)
        #expect(XMPLookup.turn(ofPicture: dng.path, ownReads: reads) == 8)
        try picture(dng, xmp: ["xmp:MetadataDate": "2026-12-01T10:00:00Z"])
        #expect(XMPLookup.turn(ofPicture: dng.path, ownReads: reads) == nil)
        #expect(XMPLookup.turn(ofPicture: dng.path, ownReads: reads) == nil)
        try picture(dng, xmp: ["xmp:MetadataDate": "2025-06-01T10:00:00Z"])
        #expect(XMPLookup.turn(ofPicture: dng.path, ownReads: reads) == 8)
        #expect(counter.reads.count == 3)
    }

    // Many RAWs asked for at once from many threads, as a folder of them in the Icons view does: each is read once,
    // one at a time, and every answer is its own.
    @Test func manyRAWsAskedAtOnceAreEachReadOnce() throws {
        let root = try TemporaryDirectory()
        defer { root.remove() }
        let count = 24
        for index in 0..<count {
            try picture(
                root.appending("IMG_\(index).DNG"),
                xmp: ["xmp:MetadataDate": "2025-01-01T10:00:00Z", "xmp:Rating": "\(index % 5 + 1)"])
            try sidecar(
                root.appending("IMG_\(index).xmp"),
                #"tiff:Orientation="\#(index % 2 == 0 ? 6 : 8)" xmp:MetadataDate="2026-01-01T10:00:00Z""#)
        }
        let counter = Counter()
        let reads = counted(counter)
        let turns = OSAllocatedUnfairLock(initialState: [Int: Set<UInt8?>]())
        DispatchQueue.concurrentPerform(iterations: count * 4) { step in
            let index = step % count
            let turn = XMPLookup.turn(ofPicture: root.appending("IMG_\(index).DNG").path, ownReads: reads)
            turns.withLock { _ = $0[index, default: []].insert(turn) }
        }
        #expect(counter.reads.count == count && Set(counter.reads).count == count)
        #expect(counter.most == 1)
        let found = turns.withLock { $0 }
        #expect((0..<count).allSatisfy { index in found[index] == [index % 2 == 0 ? 6 : 8] })
        #expect(
            (0..<count).allSatisfy { index in
                reads.fields(ofPicture: root.appending("IMG_\(index).DNG").path)?.rating == .stars(index % 5 + 1)
            })
        #expect(counter.reads.count == count)
    }
}
