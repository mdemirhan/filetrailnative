# tools/capture

What the debug app's `--automation` mode (`Sources/FTAppKit/Automation/`) needs:

- `elements.json`: logical element names mapped to accessibility identifiers (`swift`), and whether an element's text is its
  accessibility label (`labelled`). Tests read them too.
- `readme/`: the scenes behind the README's screenshots, taken by `scripts/readme-screenshots.sh`.
- `help/`: the scenes behind the pictures of the guide on the web, taken by `scripts/readme-screenshots.sh --guide` into
  `build/help-shots` (`site/README.md`). A scene there may take several pictures, and its `setup` list asks for what the
  project needs beyond the fixture, as the script's header says.

A scenario is a JSON file with `name`, `root` and `steps`; `Sources/FTAppKit/Automation/Scenario.swift` lists every step.
The script freezes the clock with `FILETRAIL_NOW`.

## Checking a change by hand

A change that needs trying in the app (how it behaves, looks or feels) is tried by whoever made it, in a debug build driven
by a scratch scenario:

- `scripts/build-app.sh debug --out build/check-app` (a release build takes over a minute and is for `scripts/release.sh`
  and `scripts/ci.sh --full`). Quit a running copy first.
- Write a throwaway scenario on a scratch folder and run the app's binary with `--automation <scenario> --out <folder>
  --elements tools/capture/elements.json --user-data-dir <folder>`, with `CFFIXED_USER_HOME` set to a scratch home, as
  `scripts/readme-screenshots.sh` does. `report.json` in the out folder says how each step went.
- The app's path flags (`--user-data-dir`, `--automation`, `--out`, `--elements`, `--snapshot`) take a relative path from
  the folder the app was started in. `open` starts it in `/`, so given through `open` (`open "build/check-app/File
  Trail.app" --args …`) each path is a full one, such as `--user-data-dir "$PWD/build/try-data"`: a relative one stops
  the app at launch, saying which.
- `menu` steps fail when a title is missing or dimmed, so they check titles; `choose` picks a pop-up button's item by its
  title (`{"step": "choose", "element": "tab view view", "item": "Viewer"}`), as its menu would, and fails on a
  dimmed pop-up; `key` steps with modifiers go through the menu
  bar's keys; `snapshot` and `windowShot` give pictures to look at. System Events has no accessibility permission here:
  don't ask for it.
- The folder tree has steps of its own. `treeState` lists its rows as drawn, with a line saying whether it waits to
  tidy, where it is scrolled and where the selected row is; `clickTreeRow` clicks a row (`"path"` from Home, or
  `"Library@beforeMore"`/`"@afterMore"` for the row by a long folder's "N more", or `"@random:<n>"` for a row in view
  picked by `n`) and says how far the row clicked, or for a "N more" the row above it, and the rows above moved as
  drawn, watched every frame, and the rows gone; `wheelTree` (`{"step": "wheelTree", "by": 40}`) turns the wheel over
  it and says how far the rows moved; `pointerOffTree` takes the pointer off it and says how far the selected row
  moved as the tree tidied, at worst and frame by frame as drawn.
- No before and after pictures for the owner, and no waiting for a look to be approved: look, say in the report what was
  checked and anything that seems off, and commit.
- While trying, build and run; the full `scripts/ci.sh` is for once the behavior is right, before committing.

## Timing the main thread

`scripts/stalls.sh` launches into large folders, goes in, back in, Back, Forward and filters them, and lists the main
thread's blocks against a run made before (its header says how). Its runs set `FILETRAIL_STALLS_LOG`, which makes the
app write each block of 8 ms or more and a few moments (a step begun, a list drawn whole, the previews all in) to that
file, and leave the front to whatever app has it. Two steps are for it: `{"step": "maximize"}` zooms the window as the
green button does, and `{"step": "type", "text": "image", "queued": true}` puts the keys at the end of the app's queue at
once, as keys typed faster than the app draws wait there.

## How the Viewer view comes up

The `viewerOpening` step (`{"step": "viewerOpening", "name": "jpeg-first", "ms": 2000}`) opens the selection in the
Viewer view as Space does, notes at every frame the display draws what the pane holds (the view before, or the viewer's
body, backgrounds, picture and where it is drawn, bar, status bar and filmstrip), then leaves it. `<name>.txt` in the
out folder lists the looks one after another, frames in a row that held the same being one look, and when each came;
its first lines say how long the press took, when the first frame after it came and the longest gap between frames. A
one-shot opening is the view before, then one look. Nothing runs it by default; run it in an optimized build, as below,
with the Mac quiet.

## The picture in the Viewer

The `picture` step acts on the picture the active pane's Viewer shows alone, at shares of it as drawn from its top left
(`"at": [0.2, 0.1]`): `{"step": "picture", "action": "click", "at": [x, y], "count": 2}` clicks there,
`"action": "drag"` with `"to": [x, y]` drags, and `"action": "menu"` finds the menu a right-click there would show,
without showing it. Its message says what the press hit, Live Text's text selected after it and where the keyboard is;
for a menu, each item with its action, and what was taken out of it as reaching the network (`PictureTextMenu`). A
click that opens a Live Text menu (on a date, an address, a number or a link) lists it and closes it at once, as its
tracking loop would hold the run. The events are made in the app, so VisionKit sees them where the pointer isn't.

## Timing a scroll, once

The `scroll` step (`{"step": "scroll", "distance": 4000, "ms": 1500}`) moves the folder's view a step each frame at
120 Hz and reports, in `report.json`, how long the main thread took per frame, stopping at the end of the folder. A
frame has about 8.3 ms. It moves the clip view itself, so it times the main thread's part even where a trackpad would
scroll on AppKit's own thread. Nothing runs it by default: it's for checking a change by hand. `scripts/frame-times.sh`
measures with the same code, in `FrameTimeGUITests`, in the debug build the tests run in. Automation is in debug builds only, so for numbers close to a
release build, build optimized with `DEBUG` defined, into a folder of its own:

```bash
swift build -c release -Xswiftc -DDEBUG --scratch-path build/timing --product FileTrail
```

Then put that binary in a debug app (`scripts/build-app.sh debug --out build/timing-app`, copy
`build/timing/release/FileTrail` over `Contents/MacOS/FileTrail`, `codesign --force --sign - "build/timing-app/File Trail.app"`)
and run a scenario that opens a large folder, waits for its previews and scrolls:

```bash
"build/timing-app/File Trail.app/Contents/MacOS/FileTrail" --automation scroll.json --out build/timing-out --user-data-dir build/timing-data
```
