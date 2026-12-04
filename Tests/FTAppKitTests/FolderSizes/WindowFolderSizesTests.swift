import FTFileSystem
import FTFoundation
import Foundation
import Testing

@testable import FTAppKit

@MainActor
final class ManualTimers: TimerScheduling {
    private struct Job {
        let id: Int
        let at: TimeInterval
        let action: @MainActor () -> Void
    }

    private(set) var time: TimeInterval = 0
    private var jobs: [Job] = []
    /// How many are waiting.
    var pending: Int { jobs.count }
    private var next = 0

    func schedule(after delay: TimeInterval, _ action: @escaping @MainActor () -> Void) -> TimerToken {
        next += 1
        let id = next
        jobs.append(Job(id: id, at: time + delay, action: action))
        return TimerToken { [weak self] in
            MainActor.assumeIsolated { self?.jobs.removeAll { $0.id == id } }
        }
    }

    func advance(_ seconds: TimeInterval) {
        let limit = time + seconds
        while let job = jobs.filter({ $0.at <= limit }).min(by: { $0.at < $1.at }) {
            jobs.removeAll { $0.id == job.id }
            time = job.at
            job.action()
        }
        time = limit
    }
}

@MainActor
final class FakeJobs: FolderSizeBackend {
    var known: [String: Int64] = [:]
    var probes: [[String]] = []
    var starts: [FolderSizeStartRequest] = []
    var cancels: [String] = []
    var statuses: [String: FolderSizeJob] = [:]
    var nextStart = FolderSizeStartResponse(jobId: "job-1", status: .running)

    func probeMany(_ paths: [String]) -> [FolderSizeProbe] {
        probes.append(paths)
        return paths.compactMap { path in
            known[path].map { FolderSizeProbe(path: path, sizeBytes: $0, diskBytes: $0, fileCount: 1, folderCount: 0) }
        }
    }

    func start(_ request: FolderSizeStartRequest, owner: Int) -> FolderSizeStartResponse {
        starts.append(request)
        return nextStart
    }

    func getStatus(jobId: String) -> FolderSizeJob {
        statuses[jobId] ?? FolderSizeJob(jobId: jobId, path: "", status: .running)
    }

    func cancel(jobId: String, owner: Int) { cancels.append(jobId) }

    func finish(_ jobId: String, _ path: String, size: Int64) {
        statuses[jobId] = FolderSizeJob(
            jobId: jobId, path: path, status: .ready, sizeBytes: size, diskBytes: size, fileCount: 2, folderCount: 1,
            measuredFolderCount: 1)
    }
}

@MainActor
struct WindowFolderSizesTests {
    let jobs = FakeJobs()
    let timers = ManualTimers()
    let sizes: WindowFolderSizes

    init() {
        sizes = WindowFolderSizes(backend: jobs, owner: 1, homePath: "/Users/demo", scheduler: timers) {
            [timers] in timers.time
        }
    }

    // A size not in the cache reads as idle, and the questions of a redraw go out
    // as one request.
    @Test func foldersAskedAboutGoOutInOneRequest() async {
        #expect(sizes.entry("/a") == .idle)
        #expect(sizes.entry("/b") == .idle)
        #expect(jobs.probes.isEmpty)
        await settle()
        #expect(jobs.probes == [["/a", "/b"]])
    }

    // A folder the jobs did not know is not asked about again for 5 s.
    @Test func anUnknownFolderIsAskedAboutAgainOnlyAfterTheCooldown() async {
        _ = sizes.entry("/a")
        await settle()
        _ = sizes.entry("/a")
        await settle()
        #expect(jobs.probes.count == 1)
        timers.advance(5.1)
        _ = sizes.entry("/a")
        await settle()
        #expect(jobs.probes.count == 2)
    }

    // Answers store sizes and repaint once.
    @Test func answersAreStoredWithOneRepaint() async {
        jobs.known = ["/a": 10, "/b": 20]
        var repaints = 0
        sizes.observe(jobs) { repaints += 1 }
        _ = sizes.entry("/a")
        _ = sizes.entry("/b")
        await settle()
        #expect(sizes.readySize("/a") == 10 && sizes.readySize("/b") == 20)
        #expect(repaints == 1)
    }

    // What the status bar and the Info panel ask (`entryNow`) is looked up at once: a folder whose size is stored
    // reads as its size, never as not measured for a moment; one not stored reads as idle, as it is. The views repaint
    // once, on the next turn, with what it found; asked again, the size comes from the cache.
    @Test func aStoredSizeIsReadAtOnceForTheStatusBar() async {
        jobs.known = ["/a/sub": 10]
        var repaints = 0
        sizes.observe(jobs) { repaints += 1 }
        #expect(sizes.entryNow("/a/sub") == .ready(sizeBytes: 10, diskBytes: 10, fileCount: 1, folderCount: 0))
        #expect(sizes.entryNow("/a/other") == .idle)
        #expect(jobs.probes == [["/a/sub"], ["/a/other"]])
        #expect(repaints == 0)
        await settle()
        #expect(repaints == 1)
        #expect(sizes.entry("/a/sub") == .ready(sizeBytes: 10, diskBytes: 10, fileCount: 1, folderCount: 0))
        _ = sizes.entryNow("/a/sub")
        #expect(jobs.probes.count == 2)
    }

    // A size sort reads the size of every folder listed at each repaint. With more of them than the cache holds,
    // what is stored for the sort doesn't push out what the same sort reads: the folder settles with all of its
    // sizes known, instead of asking about some of them again at every repaint.
    @Test func aSizeSortOfMoreFoldersThanTheCacheHoldsSettles() async {
        let paths = (0..<WindowFolderSizes.maxEntries + 1_000).map { "/big/\($0)" }
        jobs.known = Dictionary(uniqueKeysWithValues: paths.map { ($0, 1) })
        var repaints = 0
        sizes.observe(jobs) { [weak sizes] in
            repaints += 1
            for path in paths { _ = sizes?.readySize(path) }
        }
        for path in paths { _ = sizes.readySize(path) }
        for _ in 0..<5 {
            await settle()
            timers.advance(WindowFolderSizes.repaintInterval)
        }
        let asked = jobs.probes.count
        let repainted = repaints
        for _ in 0..<5 {
            await settle()
            timers.advance(WindowFolderSizes.repaintInterval)
        }
        #expect(jobs.probes.count == asked)
        #expect(repaints == repainted)
        #expect(paths.allSatisfy { sizes.cachedEntry($0) != nil })
    }

    // Calculate goes calculating at once; a size the jobs
    // hold goes straight to ready; the flags go through.
    @Test func aKnownSizeGoesStraightToReady() {
        jobs.nextStart = FolderSizeStartResponse(jobId: "job-9", status: .ready)
        jobs.finish("job-9", "/a", size: 42)
        sizes.calculate("/a", recalculate: true, automatic: true)
        #expect(sizes.cachedEntry("/a") == .ready(sizeBytes: 42, diskBytes: 42, fileCount: 2, folderCount: 1))
        #expect(jobs.starts.first?.recalculate == true && jobs.starts.first?.automatic == true)
    }

    // Otherwise it is polled every 200 ms until ready.
    @Test func aRunningCalculationIsPolledUntilReady() {
        sizes.calculate("/a")
        #expect(sizes.cachedEntry("/a") == .calculating(jobID: "job-1"))
        timers.advance(0.2)
        #expect(sizes.cachedEntry("/a") == .calculating(jobID: "job-1"))
        jobs.finish("job-1", "/a", size: 7)
        timers.advance(0.2)
        #expect(sizes.readySize("/a") == 7)
    }

    // A folder measured already joins that measurement: Calculate or the refresh button clicked again in its first
    // moment, or a recalculation, asks the jobs nothing more and starts no walk again; its answer ends them all.
    @Test func calculatingAFolderBeingMeasuredJoinsIt() {
        sizes.calculate("/a")
        #expect(sizes.isAskedFor("/a"))
        sizes.calculate("/a")
        sizes.recalculate("/a")
        sizes.calculate(["/a"], recalculate: true)
        #expect(jobs.starts.count == 1)
        #expect(sizes.cachedEntry("/a") == .calculating(jobID: "job-1"))
        jobs.finish("job-1", "/a", size: 7)
        timers.advance(0.2)
        #expect(sizes.readySize("/a") == 7)
        // Ended, it is measured anew.
        jobs.nextStart = FolderSizeStartResponse(jobId: "job-2", status: .running)
        sizes.recalculate("/a")
        #expect(jobs.starts.count == 2 && jobs.starts.last?.recalculate == true)
        #expect(sizes.cachedEntry("/a") == .calculating(jobID: "job-2"))
    }

    // A folder the app measures by itself, asked for while it is measured, is told to the jobs once, which join the
    // two: it is asked for from then on, and asked for again, nothing more goes.
    @Test func askingForAFolderMeasuredByItselfTellsTheJobsOnce() {
        sizes.calculate("/a", automatic: true)
        #expect(!sizes.isAskedFor("/a"))
        sizes.calculate("/a", automatic: true)
        #expect(jobs.starts.count == 1)
        sizes.recalculate("/a")
        #expect(jobs.starts.count == 2)
        let joined = jobs.starts[1]
        #expect(!joined.automatic && !joined.recalculate)
        #expect(sizes.isAskedFor("/a") && sizes.cachedEntry("/a") == .calculating(jobID: "job-1"))
        sizes.calculate("/a")
        #expect(jobs.starts.count == 2)
    }

    // A message that the measurement ended is looked at at once, and one that came early when the
    // wait begins.
    @Test func aSettledMeasurementIsLookedAtAtOnce() {
        sizes.calculate("/a")
        jobs.finish("job-1", "/a", size: 3)
        sizes.settled(jobId: "job-1")
        #expect(sizes.readySize("/a") == 3)
        sizes.settled(jobId: "job-2")
        jobs.nextStart = FolderSizeStartResponse(jobId: "job-2", status: .running)
        jobs.finish("job-2", "/b", size: 4)
        sizes.calculate("/b")
        #expect(sizes.readySize("/b") == 4)
    }

    // Stop cancels the job and returns the entry to idle.
    @Test func stopCancelsAndReturnsToIdle() {
        sizes.calculate("/a")
        sizes.cancel("/a")
        #expect(jobs.cancels == ["job-1"])
        #expect(sizes.cachedEntry("/a") == .idle)
    }

    // A job error shows its message.
    @Test func aJobErrorShowsItsMessage() {
        sizes.calculate("/a")
        jobs.statuses["job-1"] = FolderSizeJob(jobId: "job-1", path: "/a", status: .error)
        timers.advance(0.2)
        #expect(sizes.cachedEntry("/a") == .error(message: "Unknown error"))
    }

    // A finished walk asks again about the folders inside it.
    @Test func aFinishedWalkAsksAboutTheFoldersInside() async {
        _ = sizes.entry("/a/inner")
        await settle()
        jobs.known["/a/inner"] = 5
        sizes.calculate("/a")
        jobs.finish("job-1", "/a", size: 9)
        timers.advance(0.2)
        await settle()
        #expect(sizes.readySize("/a/inner") == 5)
    }

    // The window's two panes share its sizes: a second pane opened and closed leaves the first one told of each
    // repaint, which keeps its status, its list and the Info panel showing a calculation under way.
    @Test func eachPaneIsToldOfRepaintsWhenASecondPaneComesAndGoes() {
        let first = ContentPaneController(mode: .details, folderSizes: sizes, loaders: .placeholder)
        var firstHeard = 0
        first.onDetailsChanged = { firstHeard += 1 }
        var second: ContentPaneController? = ContentPaneController(
            mode: .details, folderSizes: sizes, loaders: .placeholder)
        var secondHeard = 0
        second?.onDetailsChanged = { secondHeard += 1 }
        sizes.calculate("/a")
        #expect(firstHeard == 1 && secondHeard == 1)
        second = nil
        timers.advance(WindowFolderSizes.repaintInterval)
        sizes.calculate("/b")
        #expect(firstHeard == 2 && secondHeard == 1)
        _ = second
    }

    // The window keeps what a ready size leaves out, from a probe and from its own measurement.
    @Test func keepsWhatAReadySizeLeavesOut() async {
        jobs.statuses["job-1"] = FolderSizeJob(
            jobId: "job-1", path: "/a", status: .ready, sizeBytes: 7, diskBytes: 8, fileCount: 1, folderCount: 0,
            partial: .readError)
        sizes.calculate("/a")
        #expect(sizes.partial("/a") == nil)
        timers.advance(WindowFolderSizes.pollInterval)
        #expect(sizes.readySize("/a") == 7)
        #expect(sizes.partial("/a") == .readError)
        jobs.known = ["/b": 3]
        _ = sizes.entry("/b")
        await settle()
        #expect(sizes.partial("/b")?.isComplete == true)
    }

    // A size another window's walk stored shows here too: what the window shows is asked about again, at most every
    // half second however often sizes are stored, and a size that changed is taken.
    @Test func showsASizeAnotherWindowMeasured() async {
        _ = sizes.entry("/elsewhere")
        jobs.known = ["/known": 3]
        _ = sizes.entry("/known")
        await settle()
        #expect(sizes.readySize("/elsewhere") == nil && jobs.probes.count == 1)

        jobs.known = ["/elsewhere": 5, "/known": 4]
        sizes.sizesStored()
        sizes.sizesStored()
        await settle()
        #expect(jobs.probes.count == 1)
        timers.advance(WindowFolderSizes.storedInterval)
        await settle()
        #expect(jobs.probes.count == 2)
        #expect(sizes.readySize("/elsewhere") == 5 && sizes.readySize("/known") == 4)
    }

    // A size waiting behind another measurement says so until its walk starts.
    @Test func aSizeWaitingBehindAnotherSaysSoUntilItsWalkStarts() {
        jobs.nextStart = FolderSizeStartResponse(jobId: "job-1", status: .queued)
        jobs.statuses["job-1"] = FolderSizeJob(jobId: "job-1", path: "/a", status: .queued)
        sizes.calculate("/a")
        #expect(sizes.cachedEntry("/a") == .calculating(jobID: "job-1", waiting: true))
        timers.advance(WindowFolderSizes.pollInterval)
        #expect(sizes.cachedEntry("/a") == .calculating(jobID: "job-1", waiting: true))
        jobs.statuses["job-1"] = FolderSizeJob(jobId: "job-1", path: "/a", status: .running)
        timers.advance(WindowFolderSizes.pollInterval)
        #expect(sizes.cachedEntry("/a") == .calculating(jobID: "job-1"))
    }

    // Repaints come at most every 100 ms; the first at once.
    @Test func repaintsAreMergedWithinAHundredMilliseconds() {
        var repaints = 0
        sizes.observe(jobs) { repaints += 1 }
        sizes.calculate("/a")
        #expect(repaints == 1)
        sizes.calculate("/b")
        sizes.calculate("/c")
        #expect(repaints == 1)
        timers.advance(0.11)
        #expect(repaints == 2)
    }

    // isCalculating is true while any entry in this window is.
    @Test func isCalculatingWhileAnyEntryIs() {
        #expect(!sizes.isCalculating)
        sizes.calculate("/a")
        #expect(sizes.isCalculating)
        sizes.cancel("/a")
        #expect(!sizes.isCalculating)
    }

    // Letting go of the cache stops the polling.
    @Test func stoppingEndsThePolling() {
        sizes.calculate("/a")
        sizes.stopAll()
        jobs.finish("job-1", "/a", size: 1)
        timers.advance(1)
        #expect(sizes.cachedEntry("/a") == .calculating(jobID: "job-1"))
    }

    // A write forgets what it touched: a folder holding the change is asked about again, one inside it is forgotten.
    @Test func aWriteMakesTheFoldersHoldingItAskedAboutAgain() async {
        jobs.known = ["/a": 10, "/a/b": 5]
        _ = sizes.entry("/a")
        _ = sizes.entry("/a/b")
        await settle()
        jobs.known = ["/a": 4]
        sizes.forgetChangedSizes(["/a/b"], intoTrash: false)
        await settle()
        #expect(sizes.cachedEntry("/a/b") == nil)
        #expect(sizes.readySize("/a") == 4)
    }
}
