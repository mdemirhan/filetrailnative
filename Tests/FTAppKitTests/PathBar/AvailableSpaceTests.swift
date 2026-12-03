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

    private func space(_ reads: Reads) -> AvailableSpace {
        let space = AvailableSpace()
        space.read = { reads.read($0) }
        return space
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
        #expect(reads.paths == ["/a"])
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
        #expect(await waitUntil { reads.paths.count == 1 })
        space.readAllAgain()
        space.readAllAgain()
        #expect(reads.paths.count == 1)
        reads.release()
        #expect(await waitUntil { reads.paths.count == 2 })
        try? await Task.sleep(for: .milliseconds(100))
        #expect(reads.paths == ["/a", "/a"])
    }

    // A folder read again reads its disk's room again, at most every `readAgainGap`; a folder no status bar shows,
    // not at all. A new value tells the watcher; the same value doesn't.
    @Test func aFolderReadAgainReadsItsRoomAfterTheGap() async {
        let reads = Reads()
        let space = space(reads)
        space.readAgainGap = 0.3
        let owner = NSObject()
        var told = 0
        space.watch(owner, path: "/a") { told += 1 }
        _ = space.bytes(for: "/a")
        #expect(await waitUntil { told == 1 })
        space.folderReadAgain("/elsewhere")
        reads.bytes = 7
        space.folderReadAgain("/a")
        space.folderReadAgain("/a")
        #expect(reads.paths == ["/a"])
        #expect(await waitUntil { told == 2 })
        #expect(reads.paths == ["/a", "/a"] && space.bytes(for: "/a") == 7)
        space.readAllAgain()
        #expect(await waitUntil { reads.paths.count == 3 })
        try? await Task.sleep(for: .milliseconds(100))
        #expect(told == 2)
    }

    // A status bar that comes back to a path (another folder opened, then this one) reads it again, as what was read
    // then may be old; one that shows nothing any more isn't told.
    @Test func comingBackToAPathReadsItAgain() async {
        let reads = Reads()
        let space = space(reads)
        let owner = NSObject()
        var told = 0
        space.watch(owner, path: "/a") { told += 1 }
        _ = space.bytes(for: "/a")
        #expect(await waitUntil { told == 1 })
        space.watch(owner, path: "/b") { told += 1 }
        space.watch(owner, path: "/a") { told += 1 }
        #expect(await waitUntil { reads.paths == ["/a", "/a"] })
        space.watch(owner, path: nil) {}
        reads.bytes = 9
        space.readAllAgain()
        try? await Task.sleep(for: .milliseconds(100))
        #expect(reads.paths == ["/a", "/a"] && told == 1)
    }
}
