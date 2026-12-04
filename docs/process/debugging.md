# Debugging notes

What was learned finding two kinds of trouble, kept so it isn't found out again.

## A test run that stalls, slows or fails now and then

Don't run it again to see whether it passes.
Look once and find the cause:

- The logs of a failed run are kept in `build/logs/failed-*`, with how long each test took.
  Many unrelated tests that took the same time waited on one shared thing, not on themselves.
- `scripts/ci.sh` samples a test process whose log stops for 10 s into `build/logs/bundles/<bundle>.stall-N.txt`: where every thread waits.
  By hand, `sample` the `swiftpm-testing-helper`.
- A windowless test whose `waitUntil` gives up samples its process's threads into `bundles/wait-<file>-<line>-<pid>.txt` (`FILETRAIL_WAIT_SAMPLES`, which `scripts/ci.sh` sets), and the run's result names the file: what the work it waited for was doing then.
- A test process that ends with no "Test run with" summary fails the run, and `scripts/ci.sh` names it: if it exited, the calls that ended it are in `bundles/<bundle>.exit.txt` (written as it exits by `tools/silent-alerts`, which every test process loads; `FILETRAIL_EXIT_LOG=<file>` by hand).
  One exited at 0 six seconds in on 2026-11-29, in the middle of the app bundle's tests, with its main thread just past an AppKit `sendAction:`: `NSApp.terminate` with no delegate exits so.
  The cause wasn't found from the logs alone, which is why the exit's calls are now kept.
  It happened again on 2026-11-30, 6.3 s in, and was found: the kept calls were `exit` from `swift_task_asyncMainDrainQueue` under `main`, which is the runtime's `CFRunLoopRun(); exit(0)` returning, the main run loop stopped by an event posted (a menu closing, a button's `performClick`).
  `MainLoopHold`, which keeps the process through such a stop, began only with the first test that asked for it, so a test that posted an event before that one ran ended the process, now and then, by the order the tests started in.
  The hold now begins as the app bundle's test process loads (`Tests/FTTestMainLoop/hold.c`), before any test; `MainLoopHeldForEveryTestTests` posts an event with no trait, and with the hold's start taken out it ends the process so, with no summary.
- A wait in a full run that gives up with the work it waited for done but for its last step on the main actor is the main actor kept busy, not the work.
  `PreviewFactsReadingTests.aListIsReadInOrderAndToldInBatches` and `LatestReadTests.askingAgainReplacesWhatWaits` gave up so (2026-11-30): the reading had told 577 of 601 files, its next batch read and handed back (`BlockingWork`'s lanes empty), waiting only for the main actor, whose thread the stall sample showed busy with other tests' layouts the whole run (the app bundle's plain process runs about a thousand tests at once, most on the main actor).
  A reading of 600 files needs some 25 turns there, each behind everything queued; the wait's own steps of 25 ms came back a second late, and once the wall clock's 30 s were gone it looked once more and gave up, the batch's answer queued right behind it.
  `QuitBackgroundWorkTests.quittingWhileAFolderIsMeasuredEndsAtOnce` ran past its one-minute `timeLimit` so the same day (70 s), its stall samples showing the main thread on other tests' Settings layouts throughout: a time limit that only stops a hang is three minutes now.
  `waitUntil` now counts its own turns (a late one as a few steps) and gives up only after four times its time by the wall clock; the reading's wait says where it stood (`PreviewFactsReading.state`, `BlockingWork.counts`) if it ever stops short again.
- A full run of more than about a minute, with nothing else running, means something is wrong.
- Only one test run goes on at a time on one Mac;
  several at once stall each other.
  `scripts/ci.sh` and a release wait for each other by one lock every checkout shares (`scripts/lib/test-lock.sh`), and `scripts/with-test-lock.sh` puts a `swift test` behind it (see `CLAUDE.md`).
  Every process of a failed run stalled at the same moment points here first: a run of something else beside it.
  A build beside a run counts too, though it takes no lock: with two other checkouts compiling (2026-11-29), WebKit's network process took 17 s to start in the app bundle's tests, so every web view test waited out its 30 s, and the tests waiting on low-priority reads (facts of pictures, the sidebar's icons) with them; the system log (`log show --predicate 'processID == <pid>'`) shows WebKit's process launches.

Eight causes found so far, worth a look first:

- **The keys or the mouse button of whoever is at the Mac.**
  Code that reads the live input state (`NSEvent.modifierFlags`, `NSEvent.pressedMouseButtons`) sees what someone typing or clicking elsewhere holds while the tests run.
  A held Option opened the Info panel's Open With as Always Open With (2026-11-21);
  a held mouse button made the Previews pane take a scroll for a drag's and its listings select nothing, which failed three Previews tests now and then, one of them in a release's run (2026-11-21): the stall samples showed an idle app and the test polling, nothing stuck.
  Such a read goes through a seam a test can replace (`InfoController.optionHeld`, `PreviewsViewController.mouseButtonHeld`, which `WindowlessScope` sets to up), and a failure that comes only while someone uses the Mac points here.
  An event a test makes reads it too: a `CGEvent` made without a source carries the keys held as it is made.
  With Shift held, a line-based wheel notch comes sideways (`scrollingDeltaY` 0), which failed `aWheelNotchMovesTheCompactListFortySideways` once in a run (2026-11-26): 20,000 notches made in the test's own harness all came as one line, and the same notch made with Shift came as 0 with the list unmoved, the failure's numbers.
  Tests make their events from a source of their own (`systemKeyEvent`, `systemWheelEvent`).
  Where the pointer is counts too: the folder tree read it (`mouseLocationOutsideOfEventStream`) to know whether to tidy, and a test's window, never shown but placed at the bottom left of the screen, had the pointer of whoever rested it there over its tree, which then never tidied and drew nothing settling (`theRowsAreDrawnSettlingIntoPlace`, 2026-12-04).
  A window not on screen has no pointer over it (`SidebarListView.isPointerInside`, as the viewer's pictures already had it); the test puts its window under the pointer, wherever it is, and fails without that.
- **Swift's shared threads held by work that blocks.**
  Tests that held a stand-in disk on those threads stalled a whole bundle for 60 s.
  Work that can block goes through `BlockingWork.run`.
- **A CPU-time check run on an efficiency core.**
  CPU time isn't wall time, but it isn't the same on every core: on an efficiency core, where a busy Mac puts a thread of lower service, the same work counts two to three times the CPU time.
  `WriteEffectsTests.answersForManyPathsAgainstManyChangesQuickly` once measured 0.85 s against its 0.8 s bound for work of about 0.2 s (2026-11-30, load about 9).
  `CPUTime.measureThread` now runs its work at the highest quality of service, which keeps it on a performance core.
- **The main actor of the app bundle's tests kept busy.**
  Guards that ran seconds of CPU on the main actor made every wait on the clock there (20 s then) a coin toss.
  Speed guards of code with no views belong in `FTFoundationTests`;
  a wait on the main actor only stops a hang (60 s), it doesn't check speed.
  To see who holds it, sample the bundle's main thread and add up the samples by test.
- **A resource fork written through `file/..namedfork/rsrc` isn't in the file yet.** macOS writes it into a stand-in file and copies it into the file at the open file's last close, and a process spawned by another thread (`ditto`, `hdiutil`) holds the open file for a moment, until its exec drops the close-on-exec descriptors.
  When the child's close was the last, `getxattr` found no fork for a while after the write had returned: a check of the fork saw a source without one (`ResourceForkCheckTests`, 2026-11-17).
  Eight threads spawning `/bin/sleep` in a loop brought it back 11 times in 5,000 writes, and never without them;
  a `dup` held open shows it every time.
  Tests write a fork with `setxattr` (`NativeTestFiles.write`), which has put it in the file when it returns.
  The copy that once reported success with no fork on a full disk (`docs/decisions/file-operations.md`) was probably this too: its source's fork was written the same way, beside tests that mount disk images, and measured only after the copy.
- **A macOS update that changes when AppKit tells the app something.**
  From macOS 27.2.1 (installed here on 2026-11-23), a drag tells its source it has ended through the main dispatch queue, where before it told it within the turn of the run loop that took the button-up.
  The drag test, which ends a real drag with a button-up it posts and spins the main run loop of its own while it waits, did so from inside the main queue's work, which a nested run doesn't serve: the drag ended at once but was told only when the test gave up 5 s later, and a test beside it waiting on the main thread timed out with it (`FileDragTests`, `DirectoryServiceStallTests`, 2026-11-24).
  The test now waits between its own runs, so the main queue can tell it.
  With the screen locked (the owner away, the display off), the same test fails every time: the drag never ends in its 5 s, as a real drag needs the screen (`FileDragTests`, 2026-12-02, after the display went off at 02:35 and the test failed a minute later in a full run that had passed an hour before). `ioreg -n Root -d1 -a | grep -A1 CGSSessionScreenIsLocked` says whether it is locked; such a run is run again once it isn't.
  In a run with the screen locked again, a test opening the Settings window from Help stalled too (`PageWindowsTests.customizeOpensSettingsOnTheShortcutsTab`, 2026-12-02, an automation scenario driving the debug app at the same time); it had passed in the full runs before the lock.
  Two unrelated tests failing every time from one day to the next, with nothing changed in their code, points at the system: `softwareupdate --history` says when it changed.
- **A system daemon that quits between two requests of one job, and launchd's throttle on starting it again.**
  Quick Look makes a Word document's page in quicklookd when asked, and the viewer's web view asks quicklookd for the page as it loads, a moment later.
  In a full run quicklookd now and then quit cleanly (`exit(0)`) 0.3 to 0.5 s after it started, before the page's ask: its launchd job (`/System/Library/LaunchAgents/com.apple.quicklook.plist`) allows a pressured exit and has a `ThrottleInterval` of 1, so the ask waited a second for a new quicklookd, which had no page to give.
  The page loaded empty and stayed so, and `aWordDocumentsTextCanBeSelected` failed with `page ""` (`TextViewerWindowTests`, three times on 2026-11-25, one of them the 1.8.0 release's check).
  The stall samples showed WebKit's process throttle at work, which looked like the web process kept from drawing;
  it wasn't: the web process answered every script, and its page held nothing.
  What showed it was the unified log, which keeps a test process's WebKit lines and the web process's own for a few days: `/usr/bin/log show --start … --end … --predicate 'processID == <pid>'` around the failure had the page's main resource finish with `length=0`, and launchd's lines (`--predicate 'process == "launchd"'`, grepped for `com.apple.quicklook`) had quicklookd's exit, `service spawn deferred by 1 seconds due to throttle`, and the new one.
  Those three came together before each of the three failures and at no other time that day;
  otherwise quicklookd lived seconds.
  Stopping quicklookd as the web view appears, before its ask (`pkill -9 -x quicklookd` from a scratch test polling for the web view every millisecond), empties the page every time;
  stopping it later, once the page has its answer, does nothing.
  Why quicklookd quit so early in a full run wasn't found: the log has no sign of memory pressure at those moments, and a single test beside every core kept busy never brought it on.
  A page that comes empty is now asked of Quick Look again (`QuickLookHost.checkEmptyPage`), as the app on a busy Mac can meet it too;
  `aWordDocumentsPageThatComesEmptyIsAskedForAgain` empties the page itself to stand in for it, as stopping the user's quicklookd in a run would stop it for every other test process too.
- **A late notice from a framework, taken for the one awaited.**
  Quick Look says it has shown a file by a change of its view's `displayedDisplayBundle`, and on a busy Mac the change for one file can come after the next was asked for, naming the file before.
  The viewer took it for the next file's, let go of its "the keyboard goes into Quick Look" mark, and the next file's own load then replaced the view with the keyboard in it: the window kept the keyboard (`theKeyboardGoesFromOneQuickLookPreviewToTheNext`, 2026-11-29, older than the change it showed up beside).
  The test alone, 15 times with every core kept busy by `yes`, failed about one time in five, and so did a checkout without the change: that told older from new.
  Printing each load and where the keyboard was showed the two loads for one file, the first naming the file before.
  The mark is now let go only once the keyboard is moved, or is outside Quick Look's view (`TextViewerController.quickLookLoaded`); 25 runs under the same load, none failed.
- **A file the viewer shows, renamed while it lost what it knows the file by.**
  In the 2.3.1 release's check, `aFileInPlaceFollowsItsRenameAndMove` saw the viewer say "no longer there" for a file another app renamed (2026-12-03, `ViewerPlaceTests`).
  The unified log of the test process had the file's bookmark made as it was read and the folder's watch begun, then nothing asked of the bookmark after the rename: the viewer held no identity for the file by then.
  Two ways lead there, and the log doesn't tell which it was: a bookmark that couldn't be made as the file was read (`try?`), and a read again after a change whose file was renamed just before the read, which put a file with no identity in place of the one shown.
  25 runs of the test with every core kept busy and the disk written all the while passed, and 160,000 bookmarks made and resolved beside six disk images mounting and unmounting never failed: neither came again on its own.
  Both are closed: a read again that finds nothing where it read keeps the file shown and asks the disk where it is (`ViewerFile.wasThere`), and a file read with no identity, first or again, takes one at a look made at once while it is still there.
  `aFileRenamedAsItIsReadAgainIsFollowed` renames the file inside the read (`TextViewerController.readFile`), and `aFileReadWithoutItsIdentityTakesItAndFollowsARename` reads it with none; each fails without its fix.

## A Desktop, Documents or Downloads permission question

A debug build signed with the Developer ID (as `scripts/readme-screenshots.sh` signs it) has File Trail's own permissions: macOS takes it for the same app.
So a question that was answered once doesn't come again until the answers are reset.

- `tccutil reset SystemPolicyDesktopFolder com.filetrail.native` (and `SystemPolicyDocumentsFolder`, `SystemPolicyDownloadsFolder`).
  This resets every copy of the app on the Mac, the installed one too: say so before doing it.
- Start the app with `open -n`, so that macOS takes File Trail for the one asking, not the shell.
- While the question waits, `sample <pid>`: the thread waiting in the kernel is the read that asked.
- The question's words can't be read without screen recording;
  ask the owner what it says.

What it was, the one time: reading the Finder tags (`getxattr`) of `~/Desktop` to show the home folder.
Reading a protected folder's own extended attributes counts as going into it, not only reading what is in it.
