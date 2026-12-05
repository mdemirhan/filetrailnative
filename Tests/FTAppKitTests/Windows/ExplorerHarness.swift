// An explorer window of the app on a temporary folder, for the window suites: on screen for the end-to-end tests,
// or made and read but never shown for the windowless ones
import AppKit
import FTFileSystem
import FTFoundation
import FTTestSupport
import Foundation
import Testing

@testable import FTAppKit

/// The app's services for the tests' windows, installed once as the app installs its own when it starts. A tab with no
/// services of its own (one its window opened, rather than the test) uses them.
@MainActor
enum TestServices {
    /// The one icon store of the tests' windows.
    static let icons = FileIconStore(pressure: MemoryPressure())

    static func install() {
        guard ExplorerServices.installed == nil else { return }
        ExplorerServices.installed = ExplorerServices(
            directoryService: DirectoryService(), iconStore: icons, clipboard: SharedClipboard(), preferences: nil)
    }
}

/// A window of the app on a temporary folder, with the app's preference channel over its own state file.
@MainActor
final class ExplorerHarness {
    let folder: TemporaryDirectory
    let store: AppStateStore
    let quit = QuitCoordinator()
    let windows: ExplorerWindows
    let channel: WindowPreferenceChannel
    /// What its windows work with; a test that wants another service in them changes it before it opens one.
    var services: ExplorerServices
    /// Whether its windows go on screen. Off, the tab groups are never shown: no window is ordered front and the app
    /// isn't activated, while the tabs keep their windows, read their folders and lay out.
    let onScreen: Bool
    /// Stands in for the clipboard, which stays the user's.
    let pasteboard = NSPasteboard.withUniqueName()

    /// `kept` is the folder of a harness before this one: the app started again on what that one saved there, its
    /// state file included.
    init(onScreen: Bool = true, startingAgainOn kept: TemporaryDirectory? = nil) throws {
        _ = NSApplication.shared
        TestServices.install()
        // No window of a test makes a viewer ahead at a moment of its own, however it was opened: a test that wants one
        // asks for its window.
        MainWindowController.prebuildsViewersByDefault = false
        self.onScreen = onScreen
        folder = try kept ?? TemporaryDirectory.shallow(prefix: onScreen ? "filetrail-gui" : "filetrail-windowless")
        for name in ["Alpha", "Beta", "Gamma"] {
            try FileManager.default.createDirectory(
                at: folder.appending("\(name)/Inner"), withIntermediateDirectories: true)
        }
        try "x".write(to: folder.appending("note.txt"), atomically: true, encoding: .utf8)
        store = AppStateStore(
            filePath: folder.appending("app-state.json").path, defaultTheme: .light, timer: HeldStateTimer())
        let windows = ExplorerWindows(store: store, quit: quit)
        windows.presentsWindows = onScreen
        // The tree starts at this folder instead of `/`: following the folders above it is most of what opening a window
        // costs. A test of the tree above it, or of Home, sets its own.
        windows.home = folder.path
        self.windows = windows
        // Weakly: the tabs hold the channel through their services, so it mustn't hold the harness's windows.
        channel = WindowPreferenceChannel(
            store: store,
            explorerWindowID: { [weak windows] id in id.flatMap { windows?.tab(windowID: $0)?.group?.recordID } },
            onPreferencesChanged: { [weak windows] _, change in
                for tab in windows?.allTabs ?? [] { tab.preferencesChanged(change) }
            })
        services = ExplorerServices(
            directoryService: DirectoryService(), iconStore: TestServices.icons, clipboard: windows.clipboard,
            preferences: channel)
    }

    /// The app's file operations (`writeOperations`), made once and kept for as long as the harness, as the app keeps
    /// them from launch: what goes through them (a tag) does nothing without them.
    private var keptOperations: AppWriteOperations?

    func keepWriteOperations() throws {
        if keptOperations == nil { keptOperations = try writeOperations() }
    }

    /// For a test of the tree above the folder: windows opened after this start it at the disk, as the app's do.
    func startsTheTreeAtTheDisk() {
        windows.home = FileManager.default.homeDirectoryForCurrentUser.path
    }

    /// A harness whose windows never go on screen.
    static func windowless() throws -> ExplorerHarness {
        try ExplorerHarness(onScreen: false)
    }

    func open(_ path: String? = nil) async throws -> MainWindowController {
        windows.openStartupWindows(folder: path ?? folder.path)
        return try await ready()
    }

    /// The windows the state file kept, opened as a launch with no folder to open brings them back; the tab in front.
    func openWhatWasKept() async throws -> MainWindowController {
        windows.openStartupWindows(folder: nil)
        return try await ready()
    }

    /// The tab in front once its first folder is read, with this harness's services.
    private func ready() async throws -> MainWindowController {
        let tab = try #require(windows.front as? MainWindowController)
        // The window's services are this harness's: other suites' windows keep the app's.
        tab.servicesOverride = services
        tab.preferencesChanged(PreferencesChange(keys: [], senderID: nil))
        if onScreen {
            #expect(await waitUntil { tab.window?.isVisible == true && tab.workspace.isReady })
        } else {
            // Ready as it would be shown: its first folder read (the tab reads it in a task that hasn't run yet).
            var read = false
            let ready = tab.onReady
            tab.onReady = {
                ready?()
                read = true
            }
            #expect(await waitUntil { read && tab.workspace.isReady })
            #expect(tab.window?.isVisible == false)
        }
        // The tree's first read too: it reads the folder itself, and a test that counts reads starts after it.
        let model = tab.sidebarController.model
        #expect(
            await waitUntil {
                let root = model.nodes[model.rootPath]
                return root?.loaded == true || root?.error != nil
            }, "the tree's first read ended")
        leaveTheMacAlone(tab)
        layout(tab)
        return tab
    }

    /// What the tab does past its own windows goes nowhere: a test that wants to see it gives its own spy.
    private func leaveTheMacAlone(_ tab: MainWindowController) {
        let opener = SystemOpener(
            openPath: { _ in "" }, openWithApplication: { _, _ in }, reveal: { _ in }, openURL: { _ in })
        tab.opener = opener
        tab.openFile = { _ in }
        tab.contextMenus.opener = opener
        tab.contextMenus.setDefaultApplication = { _, _ in .success }
        tab.contextMenus.pasteboard = pasteboard
        tab.systemClipboard.pasteboard = pasteboard
        tab.infoController?.actions.opener = opener
        tab.infoController?.actions.setDefaultApplication = { _, _ in .success }
        tab.infoController?.actions.pasteboard = pasteboard
        // A press on the magnifier would put a window that stays off screen on it.
        if !onScreen { tab.explorerToolbar.bringForward = { _ in } }
    }

    func layout(_ tab: MainWindowController) {
        // The window's frame view: the content, and the title bar with the toolbar's row.
        tab.window?.layoutIfNeeded()
        tab.window?.contentView?.layoutSubtreeIfNeeded()
        tab.workspace.layout()
    }

    func close() async {
        AppMenuPresenter.shared.close()
        for tab in windows.allTabs { tab.window?.close() }
        await settle()
        pasteboard.releaseGlobally()
        folder.remove()
    }
}

/// Waits by the clock, as a busy Mac can spend seconds on one read: the time only matters to a test that is failing, and
/// that one says where it gave up.
///
/// The clock counts the wait's own turns, each at most a few steps: in a full run a thousand tests share the main actor,
/// a step of 25 ms can come back a second late, and the work waited for waits its turn on the same main actor, so a wait
/// by the wall clock gave up with the work's answer queued right behind it (`PreviewFactsReadingTests`, 2026-11-30). A
/// wait still gives up after four times `timeout` by the wall clock, so a hang ends.
@MainActor
func waitUntil(
    timeout: Duration = .seconds(30), sourceLocation: SourceLocation = #_sourceLocation, _ condition: () -> Bool
) async -> Bool {
    let step = Duration.milliseconds(25)
    let start = ContinuousClock.now
    let hardDeadline = start + timeout * 4
    var counted = Duration.zero
    var last = start
    while counted < timeout, ContinuousClock.now < hardDeadline {
        if condition() { return true }
        try? await Task.sleep(for: step)
        let now = ContinuousClock.now
        counted += min(now - last, step * 4)
        last = now
    }
    if condition() { return true }
    FileHandle.standardError.write(
        Data("waitUntil gave up after \(timeout) at \(sourceLocation.fileID):\(sourceLocation.line)\n".utf8))
    sampleThreads(name: "\(sourceLocation.fileID):\(sourceLocation.line)")
    return false
}

/// With FILETRAIL_WAIT_SAMPLES naming a folder (`scripts/ci.sh` sets it), a wait that gave up samples the process's
/// threads there: what the work waited for was doing at the moment, which the log alone doesn't say.
private func sampleThreads(name: String) {
    guard let folder = ProcessInfo.processInfo.environment["FILETRAIL_WAIT_SAMPLES"], !folder.isEmpty else { return }
    let safe = name.map { $0.isLetter || $0.isNumber ? $0 : "-" }
    let file = "\(folder)/wait-\(String(safe))-\(ProcessInfo.processInfo.processIdentifier).txt"
    let sample = Process()
    sample.executableURL = URL(fileURLWithPath: "/usr/bin/sample")
    sample.arguments = [String(ProcessInfo.processInfo.processIdentifier), "1", "-file", file]
    sample.standardOutput = FileHandle.nullDevice
    sample.standardError = FileHandle.nullDevice
    guard (try? sample.run()) != nil else { return }
    sample.waitUntilExit()
    FileHandle.standardError.write(Data("waitUntil: the process's threads are in \(file)\n".utf8))
}

/// The explorer window's end-to-end suites: one at a time, as they share the app's menu and the screen. They put
/// windows on screen: only with FILETRAIL_GUI_TESTS=1.
@MainActor
@Suite(.serialized, .holdsMainLoop, .enabled(if: ProcessInfo.processInfo.environment["FILETRAIL_GUI_TESTS"] == "1"))
struct ExplorerWindowGUITests {}

/// The explorer window's windowless suites: real tabs and views on windows that are never shown, one test at a time in
/// a process. Almost all of their time is the main thread's work, so what speeds them up is more processes
/// (`scripts/ci.sh`), not tests side by side.
@MainActor
@Suite(.serialized, .windowless)
struct ExplorerWindowlessTests {}

/// A windowless test: the main loop held, and a menu presenter of its own, as a process run by `swift test` has other
/// suites beside it.
struct WindowlessScope: TestTrait, SuiteTrait, TestScoping {
    var isRecursive: Bool { true }

    func scopeProvider(for test: Test, testCase: Test.Case?) -> Self? {
        test.isSuite || testCase == nil ? nil : self
    }

    func provideScope(
        for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void
    ) async throws {
        await MainLoopHold.begin()
        let presenter = await MainActor.run { AppMenuPresenter() }
        try await AppMenuPresenter.withOwn(presenter) { try await function() }
    }
}

extension Trait where Self == WindowlessScope {
    static var windowless: Self { WindowlessScope() }
}
