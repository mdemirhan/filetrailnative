// What the status bar's size place asks of the folder sizes, from its controls in a real pane, and where it offers
// nothing
import AppKit
import FTFileSystem
import FTFoundation
import Foundation
import Testing

@testable import FTAppKit

@MainActor
@Suite struct StatusBarAskTests {
    let jobs = FakeJobs()
    let timers = ManualTimers()
    let sizes: WindowFolderSizes

    init() {
        sizes = WindowFolderSizes(backend: jobs, owner: 1, homePath: "/Users/demo", scheduler: timers) {
            [timers] in timers.time
        }
    }

    private func entry(_ path: String, kind: FTFileSystem.EntryKind) -> DirectoryEntry {
        let json: [String: Any] = [
            "path": path, "name": NodePath.basename(path), "fileExtension": "", "kind": kind.rawValue,
            "isHidden": false, "isSymlink": false,
        ]
        let data = (try? JSONSerialization.data(withJSONObject: json)) ?? Data()
        return (try? JSONDecoder().decode(DirectoryEntry.self, from: data))!
    }

    /// A pane on `folder` listing `entries`, its status bar laid out.
    private func pane(_ folder: String, _ entries: [DirectoryEntry]) -> ContentPaneController {
        let content = ContentPaneController(mode: .details, folderSizes: sizes, loaders: .placeholder)
        content.view.frame = NSRect(x: 0, y: 0, width: 900, height: 400)
        content.show(folder: folder, entries: entries, selecting: nil, keepingScroll: false)
        content.view.layoutSubtreeIfNeeded()
        return content
    }

    private func bar(_ content: ContentPaneController) -> PathBarRowView { content.contentShell.pathBarRow }

    /// A folder measured already, as the jobs knew it.
    private func measured(_ path: String, size: Int64) {
        jobs.nextStart = FolderSizeStartResponse(jobId: "known-\(path)", status: .ready)
        jobs.finish("known-\(path)", path, size: size)
        sizes.calculate(path)
        jobs.nextStart = FolderSizeStartResponse(jobId: "job-1", status: .running)
    }

    private var started: [String] { jobs.starts.map(\.path) }

    // With nothing selected, Calculate size measures the folder on screen, and Stop stops that measurement.
    @Test func calculateSizeMeasuresTheFolderOnScreen() {
        let content = pane("/f", [entry("/f/a", kind: .directory), entry("/f/n.txt", kind: .file)])
        #expect(bar(content).statusLine.size == .calculate(failure: nil))
        bar(content).calculateLink.onClick?()
        #expect(started == ["/f"])
        #expect(sizes.cachedEntry("/f") == .calculating(jobID: "job-1"))
        timers.advance(0.1)
        #expect(bar(content).statusLine.size == .calculating(waiting: false))
        bar(content).stopButton.onClick?()
        #expect(jobs.cancels == ["job-1"])
        #expect(sizes.cachedEntry("/f") == .idle)
    }

    // With a selection, only its folders not measured yet are measured, one after another; Stop stops those, and the
    // size known stays.
    @Test func calculateSizeMeasuresOnlyTheSelectedFoldersNotMeasured() {
        let content = pane(
            "/f",
            [
                entry("/f/a", kind: .directory), entry("/f/b", kind: .directory), entry("/f/c", kind: .directory),
                entry("/f/n.txt", kind: .file),
            ])
        measured("/f/a", size: 10)
        let before = jobs.starts.count
        content.select(paths: ["/f/a", "/f/b", "/f/c", "/f/n.txt"])
        #expect(bar(content).statusLine.size == .calculate(failure: nil))
        bar(content).calculateLink.onClick?()
        #expect(Array(started.dropFirst(before)) == ["/f/b"])
        #expect(sizes.cachedEntry("/f/b") == .calculating(jobID: "job-1"))
        #expect(sizes.cachedEntry("/f/c") == .calculating(jobID: "", waiting: true))
        #expect(sizes.readySize("/f/a") == 10)
        bar(content).stopButton.onClick?()
        #expect(jobs.cancels == ["job-1"])
        #expect(sizes.cachedEntry("/f/b") == .idle && sizes.cachedEntry("/f/c") == .idle)
        #expect(sizes.readySize("/f/a") == 10)
        #expect(Array(started.dropFirst(before)) == ["/f/b"])
    }

    // A disk's top folder, a disk selected, or a selection with a disk in it: the bar offers no Calculate size, and
    // nothing asked of it measures the whole disk.
    @Test func nothingMeasuresADisk() {
        let top = pane("/Volumes/Archive", [entry("/Volumes/Archive/a", kind: .directory)])
        #expect(bar(top).statusLine.size == nil)
        top.askStatusSize(.calculate)
        top.askStatusSize(.recalculate)
        let disks = pane(
            "/Volumes", [entry("/Volumes/Archive", kind: .directory), entry("/Volumes/Work", kind: .directory)])
        disks.select(paths: ["/Volumes/Archive"])
        #expect(bar(disks).statusLine.size == nil)
        disks.askStatusSize(.calculate)
        disks.select(paths: ["/Volumes/Archive", "/Volumes/Work"])
        disks.askStatusSize(.recalculate)
        #expect(jobs.starts.isEmpty)
    }
}

extension ExplorerWindowlessTests {
    @MainActor
    @Suite struct StatusBarUnreadFolderTests {
        // A folder that couldn't be read says why, and its status bar offers no size or room left: nothing of it was
        // read.
        @Test func aFolderThatCouldntBeReadOffersNoSize() async throws {
            let harness = try ExplorerHarness.windowless()
            let alpha = harness.folder.appending("Alpha").path
            let tab = try await harness.open(alpha)
            tab.updatePreferences { $0.showAvailableSpace = true }
            let bar = tab.content.contentShell.pathBarRow
            #expect(await waitUntil { bar.statusLine.available != nil })
            #expect(bar.statusLine.size != nil)
            let group = try #require(tab.group)
            group.openTab(path: harness.folder.appending("Beta").path, from: tab)
            let other = try #require(group.tabs.last)
            #expect(await waitUntil { !other.isNavigating && other.shownFolderPath.hasSuffix("/Beta") })
            try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: alpha)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: alpha) }
            harness.services.directoryService.cache.clear()
            group.select(tab)
            #expect(await waitUntil { tab.content.listed.isEmpty && !tab.isNavigating })
            #expect(await waitUntil { if case .failed = tab.content.loadState { true } else { false } })
            #expect(bar.statusLine.size == nil)
            #expect(bar.statusLine.available == nil)
            await harness.close()
        }
    }
}
