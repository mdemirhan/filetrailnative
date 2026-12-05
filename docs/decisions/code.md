# Decisions: how the code is kept

How work lands, how it is tested and released, and how the docs are written.
Part of the owner's decisions: [the index](../decisions.md) lists the other parts.
`CLAUDE.md` gives these as rules to follow;
this file keeps why.

## Landing

- **Nothing is committed to `main` until the owner says so.**
  Work is done and committed in a worktree of its own (`.claude/worktrees/<name>`, on the branch `claude/<name>`), never in the main checkout, and stays on its branch until the owner says to land it.
  It then lands by fast-forward or rebase, never by a merge commit, and there are no pull requests.
  Replaced on 2026-11-15 landing on local `main` as soon as work was done: the owner wants to look at it first.
- **Nothing is pushed unless the owner asks.**
  Landing on `main` is local;
  pushing to GitHub is a step of its own.
- **A commit message is a short subject, then the rest in the body.**
  The subject says what is now true of the app in about 72 characters at most;
  after a blank line the body gives the detail in plain sentences.
  No `Co-Authored-By` trailer.
  Replaced on 2026-11-20 one plain sentence, which grew to a median of 124 characters, so `git log --oneline` could not be read.
- **The commits are as many as the changes.**
  A fix or a feature is one commit, so each can be taken back or found by bisecting.
  Rewording of comments or docs goes in one commit for a module or an area, and bookkeeping (an item of a plan ticked off) goes into the commit that did the work.
  A plan once landed in 401 commits, some 115 of them comments alone: too many to read.

## Testing

- **Hand checks are made by whoever does the work**, as principles.md says, in the built app driven by a scratch scenario ([tools/capture/README.md](../../tools/capture/README.md)).
  The owner checks by hand only when asked, and doesn't ask for before and after pictures of a control change.
- **Goldens are expected results kept by hand.**
  A golden's expected outputs are edited by hand, never regenerated from the code's own output, as a regenerated golden tests nothing.
  Whoever makes a change updates the goldens it moves, without asking the owner (2026-11-20): each new value is checked against what the change should do, and one that doesn't follow from it is a bug to look into.
  A golden is deleted only with the owner's yes.
  Six of them (shortcuts, command availability, preferences, the toolbar, right-click menus, Help) are written as bases and each case's changes to its base (`Tests/FTTestSupport/GoldenChanges.swift`), so what every case shares changes in one place;
  they are edited by hand in the bases and in the cases that differ.
  One exception: a new input field whose value follows from a case's other inputs may be added to every case by script, as `listShowsItems` was.
  A golden file holds its bases and cases only, with no metadata fields, and keeps a value on one line where it fits in 120 columns, the width the code keeps to, else one entry a line.
  At most ten of a golden's cases are generated ones, named "random …" (the owner, 2026-11-23): their outputs can't be worked out by hand, so where a sweep of generated inputs is worth keeping it is a seeded test of the rules the outputs must follow (`SeededGenerator` in `Tests/FTTestSupport`), as for a folder's listing, shortcuts, saved preferences and nested paths.
  Replaced up to 600 generated cases a golden, half of the goldens' 29 MB, which a change that moved them had in practice to take from the code's own output.
- **`scripts/ci.sh --affected` compares with the previous commit, not with `main`**: the last commit's files, uncommitted changes and new files.
  On a long branch every module differs from `main`, so it ran everything every time.
  With no commit before HEAD, or nothing changed, everything runs.
  The format lint follows the same files.
- **A test run that matched no test fails**: `scripts/ci.sh --scope` and the release's tests of real windows (`scripts/lib/test-runs.sh`).
  A release refuses to run with `FILETRAIL_NO_DISK_IMAGES` set.
- **The accent tests run in full only in a release** (2026-11-22).
  Each run of the accent parity scenario goes through the app for five to seven seconds, and all of them, with the measure of what the system calls an accented name, took the test step of `scripts/ci.sh` from 64 to 100 seconds.
  Any other run compares the plain folder with "café" stored each way and "한글" stored decomposed at the top and "café" decomposed inside a folder of its name, all on APFS (`AccentKind.checked`);
  the disk images, the other kinds and the system's spellings wait for `FILETRAIL_RELEASE_TESTS=1`.
  What the system says changes with macOS, not with the app.
- **One test run at a time on a Mac, by a lock every checkout shares** (2026-11-22).
  `scripts/ci.sh`, the release's tests of real windows and `scripts/with-test-lock.sh` take one lock, a file in the repository's git folder, which every worktree shares, and a run that waits says whose run it waits for.
  Before, each session put its runs behind a lock in its own scratch folder, which kept out only its own: two sessions' full runs overlapped, every test process stalled at once, and the run failed on waits that ran out.
- **The stop and crash recordings run through the write engine**, not only against themselves.
  A recording that ever can't is deleted with the tests that only describe it.
  The shape tests of the recordings stay, each saying what it guards.
- **Speed is measured on demand, in the worst cases** (the owner, 2026-11-25; widened 2026-11-27), not by a release or CI.
  `scripts/frame-times.sh` runs `FrameTimeGUITests` (the List, the Icons view and the Compact List, each at its default size and at its largest, on the fixture folder `large/files-3000`, each number the median of three scrolls) and shows the numbers against an earlier run's file or the last release measured on the same Mac model in `docs/frame-timings.json`, which keeps the releases from 0.20.1 to 1.7.0.
  It is to measure the smallest sizes too (32 pt icons, 160 pt columns), in a window as large as the screen: a screen of the smallest items is where scrolling stutters, and the largest sizes put few items on screen.
  `scripts/stalls.sh`, on demand as well, times the main thread's blocks of 8 ms or more while large folders are launched into, opened, gone back into and filtered in each view at its smallest size in a maximized window, which scrolling's frame times never see: they were the worst stalls found (200 to 800 ms, `docs/plans/performance.md`).
  It also times the frames of a flick, 20,000 points in 0.5 s, as fast as a trackpad's flick is at its start (the owner, 2026-11-28, after flicks through large folders stuttered where the measured scroll didn't).
  Its runs never take the front, so the keyboard stays with the app in use, and go behind the test lock.
  The frame times compare with an earlier run's file or the last release measured on the same Mac model, the stalls with a run made just before on the same Mac; nothing passes or fails on either.
  Anything else wanting speed is guarded by tests that bound CPU time (`CPUTime.measureThread`): no benchmark in CI, no budgets, no `--bench` modes.
  The fixture tree `large` holds the two folders the folder-size golden measures and the folder the frame times scroll.
  Replaced the frame times gating every release against the last one on the same Mac model: 1.8.0 was stopped for scrolling 40 to 70% slower, and 1.7.0 measured just as slow on the same Mac that day, and a few hours later the same commit was 18 to 42% faster, so the gate measured how busy the Mac was, not the code.
  Widened on 2026-11-27 from the default and largest sizes, and from scrolling alone: those missed both the packed screens that stutter and the stalls of opening and filtering a folder.

## Reading in the background

- **Every read of the Info panel goes through one `LatestRead`** (the owner, 2026-11-26: one way, not one per read).
  The item's properties, its tags, its details, an app's signing, its disk's space and the apps it opens with are each asked through one: asking again replaces what waits and tells a read already running that its answer is no longer wanted (`ReadCancel`, checked between its steps);
  only the answer to the latest ask is shown, so at most one read of each kind waits or runs for the item on screen.
  When it starts is the ask's: the quick reads of another item at once, as the panel waits for them ("It changes once, whole, and in place" in views.md);
  a folder read again, the tags of several items and an app's signing after `InfoMetrics.fetchDelay`, so a change or a selection grown item by item reads only where it stops.
  Replaced three timers of their own and a tags read that started at every selection on the way.

## Releases

- **`scripts/release.sh` runs the tests that drive real windows.**
  A release is run at the keyboard, and these are the only tests of real windows.
- **A release goes one minor version up** unless the owner asks for a patch or a major one in words, even when all it holds is fixes.
- **Release notes are written for the people who use the app** (2026-11-17).
  One point for each thing someone would notice, named as they would see it, with what it does for them in a sentence or two: "See what's running", "Folder sizes you can count on".
  Small changes of one kind go into one point, and the rest are left out.
  How it works stays out: not the order things run in, counts or limits, nor a name the app uses in its code.
  Headings by area only where there are enough points to need them.
  Never a list of the commits or of known issues.
  Replaced notes area by area, which ran to twenty points of how sizes wait and rows stay put: unreadable.
  - **Plain sentences, as you would tell someone who uses the app**: what they can now do, or what used to go wrong and no longer does.
    No strings of keys joined by slashes and semicolons.
  - **A command is named where people find it** (Edit ▸ Add to Copied Items).
    A key goes beside it only where people will press it often, one a point at most.
  - **The use, not the mechanics**: an example of what it is for ("your photos always as large icons"), not its buttons and steps.
  - **Something new is something people can do, not the new way of things**: "any folder can now remember a view of its own;
    your usual view stays the default", not "views are kept per folder".
  - **Fixes get the care the new features get**, under a heading of their own when there are many: what went wrong for people, where they would have met it (a USB stick, a zip from Windows), and that it no longer happens.
    Only faults of what an earlier release had.
  - **A change people will trip over** (a key given to another command) is said in the point it belongs to, with where the old thing is now.
- **Each release's notes are a file on main** (2026-12-05): `docs/releases/X.Y.Z.md`, the one text both the GitHub release and the guide's What's New page are made from.
  `scripts/release.sh notes X.Y.Z` puts the file as GitHub's main has it on the release, and `publish` refuses a draft whose text isn't that file, so the two can't differ.
  A correction is made to the file, never on GitHub's page, then put on again and the guide published again.
  The tag's message is "File Trail X.Y.Z" alone.
  The notes aren't needed to start a release: the run, which takes the longest, starts at once, and the notes are written and read over meanwhile (`docs/process/releases.md`).
  What's New lists only releases with a tag, so notes committed early don't show before their release.
  Replaced each release keeping its notes in its tag's message, written before the release started and given with `--notes <file>`, outside the checkout: the tag was the only copy the repository kept, it can't be corrected once pushed, and it made the notes hold up the hour of checks.
  The tags up to 2.3.1 keep their notes, and `docs/releases` was filled from what people saw: each GitHub release's text, which for 1.0.0 to 1.4.0 was rewritten after its tag, and the tag's for the releases before 1.0.0, whose GitHub releases were deleted.
  A tag pushed to GitHub is never rewritten.
- **What's New groups the releases by their first number, each under a short overview** (2026-12-05): `docs/releases/series/N.md`, a few lines on what that series brought, shown only there, so the many small releases read as three stories rather than thirty-six lists.
  Each release keeps its own notes as they went out; none is merged into another.
  A release that changes what its series' overview says updates it, and the first of a new series writes one: the site build fails without it.
- **A release is made by an agent as `docs/process/releases.md` says** (2026-12-05), started by `/release` or the owner's "release".
  The owner's ask is the go to push main and start the run; the agent asks at the start, in one message, the version, whether the owner reads the notes first (they do unless they say the agent approves them), whether the screenshots are taken again (and takes them if so), and whether to publish when ready.
  The help is brought up to date by the agent without asking: the features list, the guide's pages and the Quick Reference for each change the release makes, the Quick Reference before the run starts, since it is in the app the run builds.
- **A release tags the commit it checked**, the one already on GitHub as `main`, and pushes the tag alone.
  The commit needs no branch: the run goes on in a checkout of main's commit of its own, so main takes the notes meanwhile.
  A release that stops before the push takes the tag back.
  A release stays a draft until the owner says to publish it;
  one run by an agent is published only with the owner's explicit yes.
  Replaced on 2026-11-25 each release adding its frame times to `docs/frame-timings.json` in a commit of its own, which was the one tagged and pushed with `main`.

## The state file and the log

- **A newer version's settings survive a save by an older one** (the owner, 2026-11-22).
  A preference or a top-level part of `app-state.json` this version doesn't know is written back as it was read, after the ones it writes, never in place of one (`AppState.unknown`, `unknownPreferences`).
  An older build opened after a newer one had dropped the newer one's tab views.
  A preference the app retired (`PreferenceKey.retired`: `workspaces`, `fileActivationAction`, `previewSizes`, and `previewCounts` and `searchPreviewCounts`, read once as the Previews view's sizes) still goes at the next write.
  A name once retired is never used again for something new, as a version that retired it would drop the new setting: the Previews view's sizes are `previewPointSizes`, since 2.1.1 retired `previewSizes`.
  Inside a setting this version knows, a field it doesn't know is not kept: that setting is read and written whole.
  Builds from before this keep nothing they don't know.
- **The log's start line names the build** (2026-11-22): its full version (`FTVersion`, "1.5.2+dev.12": macOS's own number shows only the release before), the commit it was built from and where the app ran from, beside the data folder.
  A setting lost or changed can then be traced to the build that wrote the file.

## Names and tools

- **Names with the earlier app's vocabulary were renamed only where plainly left over** (`RendererCommand` is `AppCommand`, `CSSTextMetrics.swift` is `TextLineMetrics.swift`).
  `JSString`, `JSText` and `NodePath` keep their names: they name rules the app keeps, and renaming them is large.
  Other such names (`sortedJS`, `jsTrimmed`, `nodeText`, `libuvWords`, `PageWindow` and the like) are left.
  Comments describe the app on its own terms, as `CLAUDE.md` says.
- **The Finder Trash workaround stays as a diff** ([records/finder-trash-workaround.diff](../records/finder-trash-workaround.diff)), with the commit it applies to named in known-issues.md: the record at no cost.
- **Tools nobody runs are deleted.**
  `scripts/hands-on-setup.sh`, the `FILETRAIL_TIMING` switch and `tools/acknowledgements` went.
  The app ships no one else's code, so it has no Acknowledgements window (2026-11-24).
  `--snapshot` stays: it draws a window into a PNG without screen-recording permission.

## The docs

- **The README shares the guide's home page** (the owner, 2026-12-04: the guide's home page reads better than the README did, and a README that only pointed to the guide was a worry).
  `README.md` has the home page's "Start here", "What File Trail can do" and "Coming from Finder?", the same words, pictures and order, with every link going to the guide on the web; GitHub shows a README without styles or scripts, so its cards and tiles are tables.
  Its top and bottom are its own, for people deciding whether to try the app (the owner, the same day: "Get to know File Trail" was not the README's start): an introduction of what File Trail is, "Why switch to File Trail", the FAQ, and a footer with the license, the issues, privacy and building from source.
  They say what the app does for people, not how it does it ("search that's instant and always finds what's there", not that it walks the disk).
  The shared sections change together, and `site/build.ts` fails when a guide, capability or heading of them is missing from the README, or a README link goes to a page or section the guide doesn't have.
  Replaced the long product page of the README, whose tour of features is the guide's now.

- **Each sentence of a document is a line of its own** (the owner, 2026-11-26).
  In the Markdown in `docs/`, a paragraph or a list item puts each sentence on a line, and each clause after a semicolon outside parentheses;
  a list item's later lines are indented to its text.
  A line break inside a paragraph renders as a space, so the page reads the same, and a change to a sentence is a change to one line in git.
  Headings, tables and code keep their lines, as a table's row has to be one.
  Replaced on 2026-11-26 a line for each paragraph or list item, where changing a word showed a whole entry as changed, some of them thousands of characters long.
  Dropped: wrapping at a fixed width, as a change to one word moves the line breaks of the rest of the paragraph.
