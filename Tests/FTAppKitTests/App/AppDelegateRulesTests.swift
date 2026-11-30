import Foundation
import Testing

@testable import FTAppKit

@MainActor
struct DrivenRunTests {
    // One list says what marks a run driven by a script: both what it starts from and whether it hands over to a File
    // Trail already open read it, so a snapshot no longer hands over and quits.
    @Test func everyDrivenRunFlagMarksADrivenRun() {
        for flag in ["--automation", "--snapshot"] {
            #expect(AppDelegate.isDrivenRun(["FileTrail", flag]), "\(flag)")
        }
        #expect(!AppDelegate.isDrivenRun(["FileTrail", "/Users/demo/notes.txt"]))
        #expect(!AppDelegate.isDrivenRun(["FileTrail", "--user-data-dir", "/tmp/x"]))
    }
}

struct TerminateRepliesTests {
    // ⌘Q while the question asked on closing the last window is open: the question comes forward and the quit is
    // answered at once, or AppKit would wait for an answer that never comes.
    @Test func answersAQuitThatOnlyBroughtAQuestionForward() {
        var replies = TerminateReplies()
        let wasOwed = replies.asked()
        #expect(!wasOwed)
        #expect(replies.answer(.questionBroughtForward, wasOwed: wasOwed) == false)
        #expect(!replies.owed)
    }

    // A second ⌘Q while the first waits on its question leaves the answer to the first, which gives it when the person
    // keeps working.
    @Test func leavesTheAnswerToTheQuitThatWaits() {
        var replies = TerminateReplies()
        let first = replies.asked()
        let second = replies.asked()
        #expect(!first && second)
        #expect(replies.answer(.questionBroughtForward, wasOwed: second) == nil)
        #expect(replies.owed)
        #expect(replies.answer(.keptWorking, wasOwed: first) == false)
        #expect(!replies.owed)
    }

    // A quit that goes ahead is answered by the exit.
    @Test func answersNothingWhenTheAppExits() {
        var replies = TerminateReplies()
        let wasOwed = replies.asked()
        #expect(replies.answer(.exited, wasOwed: wasOwed) == nil)
        #expect(replies.answer(.alreadyShuttingDown, wasOwed: true) == nil)
    }
}

/// The paths the launch flags name, and the folder `--user-data-dir` names.
@MainActor
struct LaunchPathsTests {
    // A full path is made and used; a relative one is taken from the folder the app started in, but not from /, where
    // `open` starts every app; a folder that can't be written, or a file, is none.
    @Test func aDataFolderIsUsedOnlyWhereItCanBeWritten() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("ft-userdata-\(UUID().uuidString)")
            .path
        defer { try? FileManager.default.removeItem(atPath: base) }
        #expect(AppDelegate.userDataFolder(base + "/a/b", currentDirectory: "/") == base + "/a/b")
        #expect(FileManager.default.fileExists(atPath: base + "/a/b"))
        #expect(AppDelegate.userDataFolder("rel", currentDirectory: base) == base + "/rel")
        #expect(AppDelegate.userDataFolder("rel/../other", currentDirectory: base) == base + "/other")
        #expect(AppDelegate.userDataFolder("build/try-data", currentDirectory: "/") == nil)
        #expect(AppDelegate.userDataFolder("/System/no-such-folder", currentDirectory: "/") == nil)
        #expect(FileManager.default.createFile(atPath: base + "/file", contents: Data()))
        #expect(AppDelegate.userDataFolder(base + "/file", currentDirectory: "/") == nil)
    }

    // Started by `open`, in /: a relative path for any flag stops the app, naming the flag, and so does a scripted run
    // with no --out, whose report would go in /. Full paths and ~ pass, and so does a relative path from a terminal.
    @Test func aRelativePathFromSlashStopsTheLaunch() {
        func problem(_ arguments: [String], from directory: String = "/") -> AppDelegate.LaunchPathProblem? {
            AppDelegate.launchPathProblem(arguments, currentDirectory: directory)
        }
        for flag in AppDelegate.pathFlags {
            let found = problem([flag, "build/x", "--out", "/o"])
            #expect(found?.title == "File Trail can\u{2019}t use \u{201C}build/x\u{201D} for \(flag)")
            #expect(found?.detail.contains("\"$PWD/build/x\"") == true)
            #expect(problem([flag, "build/x", "--out", "/o"], from: "/Users/demo/src") == nil)
            #expect(problem([flag, "/tmp/x", "--out", "/o"]) == nil)
            #expect(problem([flag, "~/x", "--out", "/o"]) == nil)
        }
        #expect(problem(["--automation", "/s.json"])?.title.contains("--automation") == true)
        #expect(problem(["--automation", "/s.json"], from: "/Users/demo/src") == nil)
        #expect(problem(["--snapshot", "/x.png"]) == nil)
        #expect(problem([]) == nil)
    }

    // Nobody watches a scripted run or a test, and neither may wait on a window: they only write why they stop.
    @Test func onlyALaunchByHandShowsWhyItStops() {
        #expect(AppDelegate.showsLaunchAlert(driven: false, testProcess: false))
        #expect(!AppDelegate.showsLaunchAlert(driven: true, testProcess: false))
        #expect(!AppDelegate.showsLaunchAlert(driven: false, testProcess: true))
        #expect(!AppDelegate.showsLaunchAlert(driven: false))
    }
}
