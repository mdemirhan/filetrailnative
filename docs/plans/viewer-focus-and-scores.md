# The Viewer's focus point, scores and subjects

Four tools for culling in the Viewer, each working on the pictures on screen and nothing else:
the camera's **focus point** shown (A) and zoomed to (⇧A),
**Scores** (Q): sharpness, faces with their eyes closed, each face's quality and the picture's,
and **⇧Z going to the subject** where a picture has no face.
It follows [photo-culling.md](photo-culling.md), which built ⇧Z (item 9) and Focus Peaking (item 11).
Built on the branch `claude/imageio-features-file-trail-bac47d` (2026-12-05); "What changed while building" below says where it differs from this plan.
The mock is the canvas "File Trail Culling Tools" (https://claude.ai/artifact/7KfT3s1F6y8kmgiFJ5ySZH); its filmstrip badges and its Preview Grid board are dropped (below).

## Why

- Whether the camera focused where it was meant to is the first question of a portrait or a bird, and today it is answered by zooming and panning.
- In a group shot or a burst, one person with closed eyes, or the one soft frame, is found by looking at each face at 100%.
- ⇧Z beeps on a picture with no face, which is most landscapes, products and animals.

## Decided (the owner, 2026-12-05)

- **The Viewer only, and only the pictures on screen**: the one shown, or up to eleven shown together (twelve places, the last "and N more…" when more are selected), or Compare's two.
  Nothing is worked out for a picture that isn't on screen: not the filmstrip's, not the folder's, not ahead of a step.
  "Spending several seconds is not acceptable, let alone minutes."
- **Nothing in the filmstrip**: no badge for closed eyes or blur, as that means scoring pictures not shown, which is background work the app doesn't do.
- **No scores in the folder views**: no badges, no Sort By Sharpness, no filter on scores. Those need every picture of a folder read whole.
- **Each costs something only while it is on**: A reads the header the Viewer reads already; ⇧A works out its number when pressed; Q's work runs only while Q is on; the subject is looked for only when ⇧Z finds no face.

## What was learned before planning

### What it costs (measured on this Mac, an M4 Max, 2026-12-05)

Eleven real files of each kind, most with faces (up to ten in a picture).
"Today" is what the Viewer spends already to show them; "new" is everything Q would add: faces and their landmarks, each face's quality, the picture's quality (Vision's aesthetics score), the subject (attention saliency) and sharpness, all from the picture as drawn.

| Files | One picture: today | One picture: new | ⇧A's sharpness at the file's pixels | Eleven shown: today | Eleven shown: new, all at once |
|---|---|---|---|---|---|
| 12 MP JPEG | 64 ms | 23 ms | 14 ms | 210 ms | 100 ms |
| 24 MP JPEG | 48 ms | 29 ms | 18 ms | 219 ms | 127 ms |
| 50 MP JPEG | 102 ms | 20 ms | 37 ms | 422 ms | 121 ms |
| 12 MP RAW (D700 DNG) | 79 ms | 20 ms | 43 ms | 136 ms | 91 ms |
| 24 MP RAW (A9 ARW) | 164 ms | 26 ms | 53 ms | 158 ms | 86 ms |
| 50 MP RAW (A1 ARW) | 468 ms | 26 ms | 87 ms | 168 ms | 93 ms |

- The new work hardly depends on the file: it runs on the picture drawn (2560 px for one, 720 px for each of eleven).
- Each part: landmarks 9 to 15 ms, face quality 2 to 4, aesthetics about 6, saliency about 6, sharpness 8 to 20 (20 for a RAW's rendered picture, which is drawn to grey from more bits). CPU time was 13 to 25 ms of each picture's, the rest on the Neural Engine.
- The first use in a run loads the models: about 250 ms once, most of it saliency's (185 ms).
- One face-quality request took 465 ms once, on a 24 MP JPEG with many faces, and 2 to 5 ms every other time; to be looked into while building.
- A base M1 or M2 will be slower, not measured.
- The program and its output are kept with this plan's record when it is done; ⇧A's number here decoded a 768-pixel square at the file's own pixels, which the built feature takes from the part the Viewer renders already (below).

### Where the focus point is (checked on this Mac's files, 2026-12-05)

ImageIO gives no focus point for any file here: no `SubjectArea`, no `SubjectLocation`, and no maker dictionary for Sony at all; its Canon and Nikon dictionaries have no AF fields.
The cameras write it in their maker notes, which the app would read itself from the header's bytes (a few KB, no pixels):

- **Sony** (A1, A9, A7 III, checked): `FocusLocation`, tag 0x2027: the image's width and height and the point focused on. A point, not a box: the box is drawn at a fixed share of the picture around it. Newer bodies' maker notes start with their IFD; older ones with "SONY DSC" and 12 bytes.
- **Canon** (5D Mark IV, checked): `AFInfo2`, tag 0x0026: every AF area's size and place (63 on that body) and which were in focus. Real boxes, often more than one.
- **Nikon, Fuji**: Nikon's `AFInfo2` (0x00B7) and Fuji's `FocusPixel` (0x1031) are known to hold it; to be checked on files (the D800 and D810 NEFs here are originals; no Fuji original is here: the GFX files are exports).
- **iPhone and others writing EXIF's `SubjectArea`**: through ImageIO. The iPhone files here are exports with it stripped; to be checked on an original.
- **Exports** (from Lightroom, Capture One, Photos) usually keep no maker note: those pictures have no focus point, and A says so.
- The camera's point is in the sensor's orientation: it is turned with the EXIF orientation, a sidecar's turn and R/⇧R, as faces are.

## 1. Focus Point (A) and Zoom to Focus Point (⇧A)

- **A shows the focus point**: yellow corner brackets around each area in focus, as a camera draws them, at any zoom. A picture tool, kept as the others are, off at first.
- **A picture with none** draws nothing, and the status bar's left part says "No focus point recorded" while A is on.
- **⇧A zooms to the focus point** as ⇧Z zooms to a face: at the zoom the picture has when zoomed in, else at the zoom last chosen in the pane (100% at first), at the focus point's middle, the brackets still drawn; the navigator shows where. Pressing it again with several areas goes to the next, round; Z or ⌘0 fits. No focus point: a beep.
- ~~**"Sharp here"**~~: left out (the owner, 2026-12-05; "What changed while building").
- **In Compare and over several, with Sync Pictures on**, every picture goes to its own focus point; one without follows the guide on the same part of itself, as with faces. With Sync off, the lead alone.
- **Info over Picture** has a line for it: "Focus: AF-C · Zone" where the maker note says the mode and area, else "Focus point from the camera".

## 2. Scores (Q)

- **Q turns Scores on**: a picture tool, kept as the others, off at first. While on, the pictures on screen are scored, each once, kept with the file while it is shown, worked out again only if it changes on disk.
- **One picture shown**: a HUD panel like the histogram's, under it when both are on: Sharpness (a bar and 0 to 100, with Sharp, Soft or Blurry), Quality (Vision's aesthetics score), Faces (how many) and Eyes Closed ("1 of 3", orange). Each face gets a thin box with its quality; a face with an eye closed is orange, with "Eyes closed".
- **Several shown**: the panel would cover a small place, as the histogram would, so each place gets one line at its foot instead, "Sharp 82 · 1 closed", and the face boxes. (A question below.)
- **Compare**: each caption gets a second line with the picture's scores, and "Sharper" beside the sharper of the two where they differ by enough to mean it. S still decides.
- **⇧Z with Scores on** stops at each face with its box and quality, as now.
- **What the numbers are**:
  - **Sharpness**: from the picture drawn, the variance of its Laplacian, over the faces' eyes where there are faces, else around the focus point where there is one, else the middle, weighted; scaled to 0 to 100 by the picture drawn's size so a picture shown alone and among eleven read alike. The scale and the words' bounds are tuned on real bursts while building (Tests below).
  - **Eyes closed**: from the eye outlines Vision gives with the landmarks ⇧Z asks for already (an eye whose height is under a share of its width). Vision has no "eyes closed" of its own on the Mac. The share is tuned on real portraits: the rough cut-off used to measure counted too many.
  - **Face quality**: `VNDetectFaceCaptureQualityRequest`, 0 to 1, for the faces found.
  - **Quality**: `VNCalculateImageAestheticsScoresRequest`'s overall score, shown 0 to 100.
- **How it runs**: off the main thread, the pictures on screen at most four at once, the latest set asked for replacing one waiting (as `LatestWork` does), so stepping fast through a folder scores the picture stopped on, not every one passed. A picture's scores show as they come; until then the panel says "Scoring…". The first use in a run waits the model's load.
- **No other picture**: none ahead of a step, none of the filmstrip's.

## 3. ⇧Z goes to the subject where there is no face

- **Zoom to Next Face or Subject (⇧Z) and Previous (⌥⇧Z)**: faces first, as today; a picture with none goes to the subjects Vision's attention saliency finds, the largest first, round, at the same zoom a face is shown at, with a dashed outline while zoomed and "No faces · Subject 1 of 2" in the HUD for a moment.
- Found when ⇧Z is first pressed for a picture with no face, kept with the file as its faces are. Nothing found: a beep, as today.
- **In Compare and over several**: the same count as faces (`PictureFaces.face(at:among:)`), each picture going round its own faces, or its subjects where it has none.
- The commands are renamed, their keys kept, and the bar's faces button does the same.

## 4. Where they are

- **Picture menu**: Focus Point (A) and Zoom to Focus Point (⇧A) after Info over Picture, under a heading "Focus"; Scores (Q) after them; ⇧Z and ⌥⇧Z renamed where they are in ⋯.
- **The bar**: Focus Point's button (`viewfinder`) and Scores' (`gauge.with.needle`) in the picture tools' group, in Show in Toolbar; Zoom to Focus Point in Show in Toolbar beside the faces' button. Left out for room with the picture tools, before them Focus Peaking. (Which are ticked at first is a question below.)
- **Tab View Options and Folder View Options**: a line each for Focus Point and Scores with the other picture tools, and in the folder view's pull-down.
- **Commands**: three rows in `ShortcutCommands.all`, and everything `docs/process/commands.md` asks: menus, palette, Help lines, the goldens (`shortcut-resolution.json`, `command-availability.json`, `help-content.json`), `ShortcutsTests` and `ApplicationMenuLayoutTests`; the two face rows renamed.
- **The keys that differ from Finder's** (`docs/decisions/windows-and-panes.md`): A, ⇧A and Q join the Viewer's letters.

## Code

- `FTFoundation/PictureViewer/FocusPoint.swift`: the focus areas of a file from its header's bytes and its properties: EXIF `SubjectArea`, Sony 0x2027, Canon 0x0026, Nikon and Fuji where checked; turned with the orientation. Pure, read with the header (`PictureReader.header`), no pixels.
- `FTFoundation/PictureViewer/PictureScores.swift`: the scores of a picture, the eyes' openness from landmark points, the sharpness scale and words. Pure.
- `FTAppKit/TextViewer/Pictures/PictureScorer.swift`: the Vision requests in one handler, with sharpness; `FaceFinder` becomes its faces' part, so ⇧Z and Q share one run when both are wanted.
- `PictureTools.swift`: `.focusPoint` and `.scores` in `PictureTool` and `PictureToolsShown`, read back from settings saved before them as off.
- Overlays in `PictureOverlays` and `PlaceOverlay` (brackets, face boxes, the panel, the line over several); Compare's captions; the zoom to a focus point beside the zoom to a face in `PictureSlot` and `ViewerPictures`.
- The new-work program kept outside the app; no benchmark in CI (`docs/decisions/code.md`).

## Tests

- Maker notes from bytes made in the test (no camera file in the repository, none of a real person): Sony's point in both layouts, Canon's areas and in-focus mask, `SubjectArea` as a point, a circle and a box, each orientation and turn.
- The eyes' openness and the sharpness scale from given points and small made pictures (a sharp edge and the same blurred).
- `PictureToolsShown` read from settings saved before the two tools.
- ⇧A's and ⇧Z's walks from given areas and subjects, alone, in Compare and over several, Sync on and off, as the faces' tests do.
- The command tables, goldens and menus as `docs/process/commands.md` lists.
- Vision itself by hand, in the built app with a scratch `--automation` scenario (`tools/capture/README.md`), on the owner's portraits, bursts and RAWs from Sony, Canon and Nikon, without showing windows or sending real events in tests.
- The cost measured again on the built app, one picture and eleven, against the table above.

## Order of work

1. The focus point read: Sony, Canon and `SubjectArea`, with their tests; Nikon and Fuji checked on originals.
2. A and ⇧A, with Compare and several, the commands and their tables.
3. Scores: the scorer, the panel, the line over several, the face boxes, Compare's captions; the eyes' share and the sharpness scale tuned.
4. ⇧Z's subjects.
5. Help, `docs/features.md`, the guide's Photos page, the decisions in `docs/decisions/views.md`.

Each step ends with its scoped `scripts/ci.sh` run and a hand check in the built app; the full run at the end.

## Answered (the owner, 2026-12-05: "all four recommendations are fine")

1. **The keys**: A for Focus Point, ⇧A for Zoom to Focus Point, Q for Scores. A is free in the Viewer and is what "AF point" starts with; Q, for quality, is free; P was considered and left, next to Focus Peaking's ⌃P.
2. **The pane's**: Focus Point and Scores are kept with each pane, tab views and folder views, as the other picture tools are ("The tools are each pane's").
3. **Several shown**: one line of scores at each place's foot, not Scores off as the histogram is, since comparing a burst side by side is what the scores are for.
4. **The bar at first**: Focus Point's button ticked in the default bar; Scores' and Zoom to Focus Point's in Show in Toolbar, unticked, as the bar is full and Q, ⇧A and the Picture menu have them.

## What changed while building

- **Closed eyes come from Core Image's face detector** (`CIDetectorEyeBlink`), matched to Vision's faces by where they are, not from the shape of Vision's eye outlines: on the owner's portraits a smile's squint measured as a closed eye does, and small faces' outlines were noise. Core Image's calls were checked by eye on the same photos: the faces it marked closed had them closed, shut in a laugh, or looking down at the lids; about 14 ms a picture.
- **Sharpness is measured across the eyes of the largest face**, not its whole box: a face's smooth skin has few edges, sharp or not, and scored sharp portraits as soft.
- **Scores work on a copy 1536 pixels long** (a RAW's embedded JPEG, else the picture drawn made smaller, or decoded at that size where it is drawn smaller among several), so a picture scores about the same alone and among eleven (a PNG or a TIFF among several is scored as drawn there, smaller). Measured on the owner's photos: sharp shots 60 to 98, the same blurred by one pixel at that size 15 to 65, by two and a half under 16.
- **Nikon and Fuji show no focus point**: the D800 and D810 record a numbered AF point (AFInfo2 0100), whose place needs a table of each body's points that couldn't be checked; no Fuji original was at hand. Sony (A1, A9, A7 III), Canon (5D Mark IV JPEGs; its CR2s hold the same maker's notes in a TIFF, read the same way, but no CR2 was at hand to check) and iPhones' SubjectArea were checked against where Vision finds the faces in the owner's portraits.
- **The Info over Picture line for the focus mode was left out**: each maker writes its AF modes differently, and the brackets and the status bar's "No focus point recorded" say what matters.
- **⇧Z's subjects say so in the status bar** ("Subject 1 of 2 · no faces") while the walk is on them, rather than in a HUD that comes and goes.
- **Compare's scores are a panel on each half**, as the histogram is, with "Sharper" on its title line, not a second line on each caption.
- **⇧Z and Q each run Vision for their faces** (`FaceFinder` on the picture drawn, `PictureScorer` on the 1536-pixel copy): the plan's sharing of one run was left, as the two look at different copies and run at different times; a picture both walked and scored has its faces found twice, about 10 ms.
- **"Sharp here" (⇧A's number zoomed in) is left out** (the owner, 2026-12-05: "Leave it out"): Scores' sharpness is measured where the camera focused already, and a figure from the part at the file's own pixels needs a scale of its own (the Laplacian's variance falls as a picture is enlarged), tuned anew.
- **A camera the reader doesn't know says so**: "Focus point not read for this camera" (Nikon, Fuji, Canon's CR3, Sony's and Canon's HEIF), apart from "No focus point recorded" for a camera it knows (review, 2026-12-05).
- **With the guide on faces, a picture with none follows the guide's place**, as before subjects; the others walk their subjects only where the guide walks its own (review, 2026-12-05).
- **Canon's compacts show no focus point** ("not read for this camera"): their AF areas are said to count height the other way, unchecked; EOS bodies' were checked (review, 2026-12-05).
- **What was found stays with the picture**: through a read again that changes nothing of the file (a sidecar's stars), and across Compare's Make Select and Swap, which move a file from one side to the other (review, 2026-12-05).
- **The Picture menu has no "Focus" heading**: Focus Point, Zoom to Focus Point and Scores are a group of their own between separators, as the menu's other groups are.

## Set aside for now

- Badges in the filmstrip, scores in Preview Grid and Rows, Sort By Sharpness, a filter on scores: they need pictures not on screen scored (decided above).
- A setting for the sharpness bounds or the eyes' share: tuned once, as Focus Peaking's threshold was.
- Live Text, Copy Subject, Live Photos folded, a map in the Info panel: proposed with these, not asked for now.
