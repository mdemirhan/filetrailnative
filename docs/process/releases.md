# Releases

How an agent makes a release, from the owner's "release" to the published release and the guide's What's New.
The decisions behind it are in [decisions/code.md](../decisions/code.md) ("Releases"); what the script does is in [development.md](../development.md) and at the top of `scripts/release.sh`.

The slow part (every test, the tests of real windows, the signed and notarized build) needs only the code, and the notes are needed only for the release's text on GitHub.
So the run starts at once, and the notes and the guide are written and read over while it goes on.
The owner is asked twice: at the start, and before publishing.

## 1. At the start: one message to the owner

A release asked for (`/release`, or "make a release") is the owner's go to push main and start the run.
Before starting, ask these in one message, each with its default, and take "go" for the defaults:

- **The version**: minor, unless the owner said patch or major.
- **Read the notes first, or approve them yourself?** The owner reads them unless they say at the start that the agent approves them.
- **Take the screenshots again?** Say which pictures the commits since the last release could have changed (a screen whose look changed, a feature with a picture in the guide or the README), or that none look changed.
- **Publish when ready?** Publishing needs the owner's yes; it can be given now ("release and publish") or asked for at the end.

## 2. Start the run

1. Make a worktree for the notes (`.claude/worktrees/release-X.Y.Z`, branch `claude/release-X.Y.Z`) from main. If that branch is already there, it holds a draft of the notes written ahead of the release: rebase it onto main and start from that draft, completing it from the commits.
2. Push main if GitHub's is behind it (`git push origin main` in the main checkout). If GitHub's main has commits this one doesn't, stop and ask.
3. **The help inside the app comes first.** The run builds the app from main's commit, so what the app itself carries must be on main before it starts: the Quick Reference (`Sources/FTFoundation/Help/HelpTopics.swift`) has a line for every change since the last release that has keys or a command (`docs/process/commands.md`). What's missing is added in the notes worktree, checked (`scripts/ci.sh --scope HelpContentTests`), landed on main and pushed now, without asking. The guide and `docs/features.md` aren't in the app, and wait for step 3.
4. If the screenshots are to be taken again, take them now, before the run: they and the tests of real windows both take the screen, and the run's tests would compete with them for the Mac. From the notes worktree: `scripts/readme-screenshots.sh` for the README's (committed to `docs/screenshots`) and `scripts/readme-screenshots.sh --guide` for the guide's (kept in that worktree's `build/help-shots`). macOS may ask for Screen Recording: tell the owner it is waiting for them to answer Allow.
5. Check out main's commit on its own for the run, so main can take the notes while it goes on: `git worktree add --detach .claude/worktrees/release-run origin/main`.
6. In it, `scripts/release.sh <minor|patch|major> --dry-run`, then the same with `--yes`, in the background, its output to a log. It is the longest step of all.
7. Watch it. A failure or a stall is looked into as [debugging.md](debugging.md) says, never run again to see if it passes. A fix goes through the notes worktree, lands on main, and the run starts again from step 5 with the new commit; tell the owner, since the release is then that commit.

## 3. Meanwhile: the notes and the guide

What is released is the commit the run checks, so the notes are of that commit's changes, not of anything landed on main since.

1. **Read what changed**: `git log vLAST..<the run's commit>`, the diff of `docs/features.md` and of `docs/decisions/` in that range. Group by what someone using the app would notice; leave out what they wouldn't (tests, refactors, the build).
2. **Write `docs/releases/X.Y.Z.md`** as [decisions/code.md](../decisions/code.md) ("Release notes are written for the people who use the app") says. If the release changes what its series' overview says (`docs/releases/series/N.md`, shown above the series on What's New), update it too; the first release of a new series writes one. A point with a guide page links to it by its full address (`https://mdemirhan.github.io/filetrailnative/views.html#…`), so the link works on GitHub's release page too; the site build checks it. Each point is checked against the app, as the guide's pages are.
3. **Bring the guide up to date, without asking**: every change someone would notice has its line in `docs/features.md` and a line on its guide page where there is one (`site/README.md`), and the README's shared sections still match the home page (the Quick Reference was done before the run). The agent checks this itself and fixes what is missing: it is not the owner's to say. `bun site/build.ts` passes. A new feature that needs a picture gets its `<shot>` on the page and its scene in the screenshot run (`site/README.md`); pictures found missing here are taken once the run has ended, never while it runs, since both take the screen.
4. **Show the owner, in one message**: the notes, the guide changes, and the address of a preview (`scripts/help-site.sh preview`: What's New shows the new notes as "Not released yet", as they will read on the site). Skip this when the owner said at the start that the agent approves the notes.
5. **When approved**: commit, land on main (fast-forward), push main. The approval is the owner's go for this landing and push.

## 4. The notes on the draft

When the run has made the draft and the notes are on main on GitHub: `scripts/release.sh notes X.Y.Z`.
It reads the notes from GitHub's main, never from a checkout, so what the release shows is what main has.
Then check the draft without opening the app (that would take the screen): its version, its text, the disk image and the ZIP attached, and that the app in the downloaded ZIP (`gh release download vX.Y.Z`) is X.Y.Z (`CFBundleShortVersionString`) and passes Gatekeeper (`spctl --assess --type execute`).

## 5. Publish

With the owner's yes (given at the start, or asked for now):

1. `scripts/release.sh publish X.Y.Z --yes`. It refuses a draft whose text isn't the notes on main.
2. `scripts/help-site.sh publish` from the notes worktree, so What's New has the release (only tagged releases are on it) and the guide has any pictures taken again. Check the live What's New shows it.

## 6. Wrap up

Tell the owner what went out, with the release's and What's New's addresses, and remove the two worktrees this release made (`release-run` and `release-X.Y.Z`, and the branch).

## What the agent never does

- Pick a version other than minor without being told, or publish without the owner's yes.
- Edit a release's text on GitHub's page. A correction is made to `docs/releases/X.Y.Z.md`, landed and pushed, then `scripts/release.sh notes X.Y.Z` and `scripts/help-site.sh publish`.
- Change an earlier release's notes, or a tag already on GitHub.
- Run a failed release again without finding out why it failed.
