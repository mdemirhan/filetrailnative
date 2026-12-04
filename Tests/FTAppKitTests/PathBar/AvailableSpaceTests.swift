// How the room left on a disk is read for the status bars, and read again
import Foundation
import Testing

@testable import FTAppKit

@MainActor
struct AvailableSpaceTests {
    /// The reads asked for, each answered with `bytes`; a read waits while `held`.
    final class Reads: @unchecked Sendable {
        private let lock = NSLock()
        private var asked: [String] = []
        private let gate = DispatchSemaphore(value: 0)
        private var held = false
        var bytes: Int64 = 42

        var paths: [String] { lock.withLock { asked } }

        func hold() { lock.withLock { held = true } }

        func release() {
            let waiting = lock.withLock {
                let was = held
                held = false
                return was
            }
            if waiting { gate.signal() }
        }

        func read(_ path: String) -> Int64? {
            let wait = lock.withLock {
                asked.append(path)
                return held
            }
            if wait { gate.wait() }
            return lock.withLock { bytes }
        }
    }

    /// Disks mounted at /, /a, /b and /a/inner.
    private func space(_ reads: Reads) -> AvailableSpace {
        // The app coming to the front, which a test process does while its tests run, would read again.
        let space = AvailableSpace(readsOnActivation: false)
        space.read = { reads.read($0) }
        space.mountPoints = { ["/", "/a", "/b", "/a/inner"] }
        return space
    }

    // A path's disk is the deepest mount it is in, part by part.
    @Test func aPathsDiskIsTheDeepestMountItIsIn() {
        let space = space(Reads())
        #expect(space.disk(of: "/a") == "/a")
        #expect(space.disk(of: "/a/x/y") == "/a")
        #expect(space.disk(of: "/a/inner/z") == "/a/inner")
        #expect(space.disk(of: "/ab/c") == "/")
        #expect(space.disk(of: "/Users/me") == "/")
    }

    // Folders on one disk share what was read of it: a status bar going into a folder there says the room at once,
    // never nothing, while the disk is read again, and says the new room when the read answers. A folder on another
    // disk has its own.
    @Test func foldersOnOneDiskShareItsRoom() async {
        let reads = Reads()
        let space = space(reads)
        let owner = NSObject()
        var told = 0
        space.watch(owner, path: "/a/one") { told += 1 }
        _ = space.bytes(for: "/a/one")
        #expect(await waitUntil { told == 1 })
        reads.hold()
        reads.bytes = 40
        space.watch(owner, path: "/a/one/two") { told += 1 }
        #expect(space.bytes(for: "/a/one/two") == 42)
        space.watch(owner, path: "/a") { told += 1 }
        #expect(space.bytes(for: "/a") == 42)
        reads.release()
        #expect(await waitUntil { told == 2 && space.bytes(for: "/a") == 40 })
        // Asked again while the read was under way, the disk is read once more after it.
        #expect(await waitUntil { reads.paths == ["/a", "/a", "/a"] }, "\(reads.paths)")
        // Another disk, or a disk mounted inside this one, is read for itself.
        space.watch(owner, path: "/a/inner/x") { told += 1 }
        #expect(space.bytes(for: "/a/inner/x") == nil)
        #expect(await waitUntil { space.bytes(for: "/a/inner/x") == 40 })
        #expect(reads.paths.last == "/a/inner", "\(reads.paths)")
    }

    // Asked once, read once, off the main thread; the status bar showing it is told when the answer comes.
    @Test func aPathIsReadOnceAndItsWatcherTold() async {
        let reads = Reads()
        let space = space(reads)
        let owner = NSObject()
        var told = 0
        space.watch(owner, path: "/a") { told += 1 }
        #expect(space.bytes(for: "/a") == nil)
        #expect(await waitUntil { told == 1 })
        #expect(space.bytes(for: "/a") == 42)
        #expect(reads.paths == ["/a"], "\(reads.paths)")
        // The app's own reader reads again when the app comes to the front; a test's doesn't, as a test process comes
        // to the front while its tests run. (No activation is posted here: every part of the app in the test process
        // would hear it.)
        #expect(!space.readsOnActivation)
        #expect(AvailableSpace().readsOnActivation)
    }

    // A read that hasn't ended isn't started again: asked again meanwhile, the path is read once more after it, so a
    // disk that stops answering holds one read, not one each time it is asked.
    @Test func aPathBeingReadIsReadOnceMoreAfterIt() async {
        let reads = Reads()
        let space = space(reads)
        let owner = NSObject()
        reads.hold()
        space.watch(owner, path: "/a") {}
        _ = space.bytes(for: "/a")
        #expect(await waitUntil { reads.paths.count == 1 }, "\(reads.paths)")
        space.readAllAgain()
        space.readAllAgain()
        #expect(reads.paths.count == 1, "\(reads.paths)")
        reads.release()
        #expect(await waitUntil { reads.paths.count == 2 }, "\(reads.paths)")
        try? await Task.sleep(for: .milliseconds(100))
        #expect(reads.paths == ["/a", "/a"], "\(reads.paths)")
    }

    // A folder a status bar shows, read again, reads the room of every path shown again (two panes on one disk agree),
    // at most every `readAgainGap`; a folder no status bar shows, not at all. A new value tells the watcher; the same
    // value doesn't.
    @Test func aFolderReadAgainReadsEveryRoomShownAfterTheGap() async {
        let reads = Reads()
        let space = space(reads)
        space.readAgainGap = 0.3
        let left = NSObject()
        let right = NSObject()
        var told = 0
        space.watch(left, path: "/a") { told += 1 }
        space.watch(right, path: "/b") {}
        _ = space.bytes(for: "/a")
        _ = space.bytes(for: "/b")
        #expect(await waitUntil { told == 1 && reads.paths.count == 2 })
        space.folderReadAgain("/elsewhere")
        reads.bytes = 7
        // The first reads at once; those within the gap (asked in the same turn, so no load on the Mac can let the
        // gap pass between them) read once more after it, however often asked.
        space.folderReadAgain("/a")
        space.folderReadAgain("/a")
        space.folderReadAgain("/b")
        #expect(await waitUntil { reads.paths.count == 6 }, "\(reads.paths)")
        #expect(Set(reads.paths[2..<4]) == ["/a", "/b"] && Set(reads.paths[4..<6]) == ["/a", "/b"])
        #expect(await waitUntil { told == 2 && space.bytes(for: "/a") == 7 && space.bytes(for: "/b") == 7 })
        // Nothing more is asked: nothing more is read, and the same value again tells no one.
        try? await Task.sleep(for: .milliseconds(400))
        #expect(reads.paths.count == 6 && told == 2, "\(reads.paths)")
    }

    // A status bar that comes back to a path (another folder opened, then this one) reads it again, as what was read
    // then may be old; a path no status bar shows is let go of, and one that shows nothing any more isn't told.
    @Test func comingBackToAPathReadsItAgain() async {
        let reads = Reads()
        let space = space(reads)
        let owner = NSObject()
        let other = NSObject()
        var told = 0
        space.watch(owner, path: "/a") { told += 1 }
        space.watch(other, path: "/a") {}
        _ = space.bytes(for: "/a")
        #expect(await waitUntil { told == 1 })
        space.watch(owner, path: "/b") { told += 1 }
        // Another status bar still shows /a: coming back reads it again (a new value, so its answer says so).
        reads.bytes = 5
        space.watch(owner, path: "/a") { told += 1 }
        #expect(await waitUntil { reads.paths == ["/a", "/a"] && told == 2 }, "\(reads.paths)")
        // Shown by none, /a is let go of: the next status bar to show it reads it afresh.
        space.unwatch(other)
        space.watch(owner, path: "/b") { told += 1 }
        space.watch(owner, path: "/a") { told += 1 }
        #expect(space.bytes(for: "/a") == nil)
        #expect(await waitUntil { reads.paths == ["/a", "/a", "/a"] && told == 3 }, "\(reads.paths)")
        space.unwatch(owner)
        reads.bytes = 9
        space.readAllAgain()
        try? await Task.sleep(for: .milliseconds(100))
        #expect(reads.paths.count == 3 && told == 3, "\(reads.paths)")
    }
}
