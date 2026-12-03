# Culling photos: tags, XMP read and shown, Survey and the viewer's tools

What the picture viewer, Compare and the Previews views still lack for culling a shoot, ranked: Finder tags as the mark, with keys from the start; ratings read from XMP and shown on the pictures, labels and keywords in the Info panel, a sidecar's turn applied, nothing written; sidecars folded in search results; Survey; and the viewer's tools for judging a picture.
It follows [previews-and-viewer.md](previews-and-viewer.md), which built the viewer's tools, Compare and the Previews view, and takes up what that plan left for later (Survey, XMP sidecars).
Nothing here is built yet, except where "Done" says so.

## How culling works here

A file browser has most of what culling needs already: a mark (Finder tags and their keys), a way to narrow (the filter bar), a way to step (the viewer) and a way to throw away (⌘⌫, which goes on to the next picture). Lightroom has Pick and Reject flags because its catalog doesn't delete as it goes; the Mac's Trash holds what is thrown away, with Undo and Put Back. So this plan adds **no culling mode, no flags, no folders of picks or rejects, and nothing written into a picture or a sidecar**: tag keys that work from the start (3), and the ratings other apps wrote, shown on the pictures, their labels in the Info panel (8).

| Step | Done by | New |
|---|---|---|
| Reject | ⌘⌫: to the Trash, on to the next picture | No |
| Keep, and grade | Tag keys: ⌥1 Red … ⌥5 Blue, on to the next picture with "Show Next File After a Tag Key" | Keys from the start (3) |
| What is left to look at | The filter bar's Tags ▸ No Tags | No |
| The next pass | Tags ▸ Red | No |
| A shoot rated in Lightroom, Capture One or Bridge | Its stars shown on the pictures in Preview Grid and Rows and in the viewer, and the filter bar's Rating ▸ ★★★ or More | Ratings read (8) |
| Finishing | Select All in the filtered view, then F5/F6 to the other pane, Convert Images | No |

A shoot culled so:

1. The shoot in Preview Grid, the filter bar on **No Tags**: the status bar's count is what is left.
2. Space opens the viewer, "Show Next File After a Tag Key" on. **⌥1** keeps a picture, **⌘⌫** throws it away; either goes on, and the picture leaves the set.
3. The set empty, the first pass is done. **Red** for the second: ⌥2 to ⌥5 for the grades or states one wants, Compare and Survey for near-duplicates, ⌘⌫ for the weaker.
4. The keepers' tag, Select All, and copy them to the picks in the other pane, or export them.

What it leaves out, said in Help:

- **On a network share, ⌘⌫ deletes**, as a share has no Trash, and the app asks first: there, a tag for "maybe" or a move to a folder sets pictures aside.
- **"Seen, and neither kept nor thrown away" isn't a state**: every picture gets a decision, which is what makes No Tags the pictures left.
- **Tags stay on the Mac**: Lightroom, Capture One and Bridge don't read them, and a disk that isn't the Mac's (FAT, exFAT) or a cloud service may lose them. Ratings made in those apps show here and narrow by the filter bar, labels show in the Info panel; ratings made here would need writing, which waits ("Set aside for now").

## Decided (the owner, 2026-12-03)

- **The stars sit at the picture's bottom left in the format's dark box, "★4" where it is narrow** (look A of the ratings mock).
- **Ratings and labels are read and shown, never written** ("we should only read and show them for now"), **the stars on the pictures in Preview Grid and Rows and in the viewer, Compare and Survey; the stars and the label in the Info panel; the label nowhere else** (the owner, 2026-12-03: "Info panel only"); **filtered by rating in the filter bar, but not sorted, grouped or searched by**, no List column, no keys or menus (the owner, 2026-12-03).
- **Keywords, title, caption and the rest are in the Info panel only.**
- **A sidecar's turn (`tiff:Orientation`) is read and applied** wherever the picture is drawn; nothing turns a picture on disk: Save Rotation is dropped (8).
- **Nothing is written into a picture or a sidecar** by this plan.
- **Finder tags are the mark for culling**, and **the tag keys start with keys**: ⌥1 to ⌥5 on Finder's Red, Orange, Yellow, Green and Blue, ⌥0 for Remove All Tags (3); this replaces "Every tag key is empty at first".
- **Labels are apart from Finder tags**: a Red label is not the Red tag, and is never drawn on a picture. Their names map to colors by the app's own list (Lightroom's and Bridge's names, in Lightroom's languages), with no setting.
- **A rejection another app wrote** (`xmp:Rating` −1: Bridge, darktable, digiKam) **is read and shown** as Rejected.
- **Search results in Preview Grid and Rows show ratings on their pictures as a folder does, and fold sidecars when their own choice says so** (11).
- **Lightroom Classic's `.acr` is a sidecar** (Done, 2026-12-03, not yet built or tested): `SidecarIndex.extensions` has `acr`, so Lightroom 15's file of heavy edits folds into its picture and goes with it, as its `.xmp` does.
- Swap is ⇧S (1); Survey is ⇧⌘Y, takes the pane's Previews captions and zooms linked, with Z toggling and a navigator on each picture (9); more than 6 selected shows the first 6 and says so; Zoom to Next Face is ⇧Z (10); Focus Peaking is ⌃P, as P is left for a Pick (12).
- **Convert Images can save to another folder**, by a checkbox off at first (7); this replaces "A choice of where the files go … was turned down for now". Presets stay out.
- **Set aside for now**: ratings written to sidecars; a RAW and its JPEG as one item; Group by burst; movies stepped a frame at a time with the mute kept.
- **Dropped**: Copy and Move to Other Pane from the viewer, going on; Convert Images' presets; Preview Grid's selection around what is drawn (stays as decided); Save Rotation; labels edited; sorting, grouping and searching by rating, and anything by label.

## What was learned before planning

### Which apps read and write what (checked 2026-12-03)

| App | JPEG, TIFF, PNG, HEIC | DNG | Proprietary RAW |
|---|---|---|---|
| Lightroom Classic 15 | Writes into the file; **ignores a sidecar** | Writes into the file; **reads a sidecar of the same name when it is newer than the DNG** | `.xmp` sidecar, and since 15.0 an `.acr` beside it for masks and AI edits |
| Bridge, Camera Raw | As Lightroom | As Lightroom | `.xmp` sidecar |
| Capture One | **Sidecar only**; reads embedded XMP and sidecars for every format | Sidecar | Sidecar |
| darktable | Sidecar for every file, named `IMG.jpg.xmp` | `IMG.dng.xmp` | `IMG.ARW.xmp` |
| Photo Mechanic | Into the file by default | Unclear | Sidecar |
| digiKam | Configurable | Configurable | Configurable |
| Apple Photos | Reads embedded titles, keywords, location; **has no ratings** (only Favorites); reading sidecars on import is unreliable | | |

- Adobe ignores a sidecar for a file of another extension when the sidecar says whose it is: `photoshop:SidecarForExtension="ARW"` (Thomas Knoll, Adobe, in the forum).
- Lightroom's Pick and Reject flags and its virtual copies live in its catalog only and never reach an XMP.
- So a rating, a label or a turn can be in a sidecar (RAWs everywhere; any format from Capture One and darktable) or inside the picture (JPEG, TIFF, PNG, HEIC, DNG from Lightroom, Bridge and Photo Mechanic): both are read (8).
- Sources: Adobe's "Save metadata to external sidecar files" (2025-10-27) and "Metadata basics and actions" (2025-06-17); Adobe's, Capture One's and Apple's forums; darktable's manual; Photo Mechanic's preferences.

### What ImageIO does (measured on this Mac, 2026-12-03)

- A sidecar is read with `CGImageMetadataCreateFromXMPData`, and a picture's own XMP with its header (`CGImageSourceCopyMetadataAtIndex`): no library needed.
- For when writing comes back: `CGImageMetadataCreateXMPData` wrote a sidecar of Lightroom's develop settings, hierarchical keywords, a title, darktable's labels and history and a namespace ImageIO doesn't know back with all 20 fields after a change of its rating; only the indentation and the order of the namespaces differed.

## The ranked list

| Rank | Feature | Size | Needs |
|---|---|---|---|
| 1 | Compare: Make Select and Swap | S | |
| 2 | Undo and Redo show again the file a viewer's key changed | S | |
| 3 | Tag keys ⌥1–⌥5 and ⌥0 at first | S | |
| 4 | A filter in All Metadata… | S | |
| 5 | The viewer's bars dark over grey and black | S | |
| 6 | Hold to zoom | S | |
| 7 | Convert Images: save to another folder | S | |
| 8 | XMP read: ratings on the pictures and in the filter bar, labels and keywords in Info, the turn applied | L | |
| 9 | Survey: 2 to 6 pictures side by side | L | |
| 10 | Zoom to faces and eyes | M | |
| 11 | Sidecars folded in search results | M | |
| 12 | Focus peaking | M | |
| 13 | What the other sidecars say | M | 8 |
| 14 | Compare: moving one picture on its own | S | |

Ranked by what each gives culling against what it costs: 1 to 7 are a batch of about a week; 8 is the largest piece.
Every new command follows [process/commands.md](../process/commands.md): the shortcut table, the menus, the palette, Help and Settings → Shortcuts.
Each line of features.md and the decisions in `decisions/views.md`, `decisions/names-and-search.md` and `decisions/file-operations.md` are written as each is built.

---

## 1. Compare: Make Select and Swap

**Why**: in a burst of six where the fourth beats the select, Compare must be ended, the fourth shown and Compare begun again. Lightroom's Compare has Make Select and Swap for this.

- **Make Select (S)**: the candidate becomes the select, on the left, and the candidate moves to the picture after it; at the last picture, the one before it. The old select leaves Compare, as in Lightroom. With no other picture left, Compare ends on the new select.
- **Swap (⇧S)**: the select and the candidate change sides; stepping goes on from the new candidate.
- Zoom, place and rotation stay as they were, linked, so the same part of the new pair shows.
- The list selects the candidate, as now, so the tag keys and ⌘⌫ act on it.
- In the ⋯ menu under Compare, in the right-click menu of the candidate (Make Select) and of either picture (Swap), and in the palette, dimmed outside Compare.
- After the filter bar, as Compare's steps are; a file gone from the list is passed over.
- **Tests**: the Compare state alone: Make Select in the middle, at the end, with one picture left, with the filter bar choosing, after a ⌘⌫; Swap twice is where it began.

## 2. Undo and Redo show again the file a viewer's key changed

**Why**: with "Show Next File After a Tag Key" on, a tag key moves the viewer on; Undo takes the tag off but leaves the viewer on the next file, so what was undone is out of sight, and undoing a wrong key means stepping back by hand. Lightroom shows the photo again.

- **Undo of a change made by a key in a viewer shows that file again in the viewer**: a tag key, Remove All Tags, and ⌘⌫'s Move to Trash, whose Undo brings the file back (shown again, if it isn't already). Several Undos in a row go back file by file.
- **Redo shows the file and makes the change again, and doesn't move on**: going on is for a decision made, and a Redo isn't one.
- **Only that viewer, and only where the file can be shown**. The undo step keeps the pane, the viewer and the file:
  - the viewer closed, showing another folder, or turned into a list since: the change is undone and nothing is shown; Undo never opens a viewer or goes to a folder;
  - the file not among the viewer's files after the Undo (the filter bar hides it, it was moved or renamed since): nothing moves; a file the Undo brings back into the filter's set (tagged while the bar showed No Tags, then undone) is shown;
  - the file shown already: nothing moves; this is the last file of the list, where a key doesn't move on, as Next File stops at the last file;
  - **Compare**: the file becomes the candidate again, the select staying, unless it is the select or the candidate already; a file that was the select and isn't in Compare any more (Make Select since) becomes the candidate;
  - **Survey**: the file becomes the active picture if it is still in Survey; one taken out is not brought back;
  - a viewer beside the list, following it: that viewer shows what the other pane's list selects, and the key moved it on by selecting the next item there; Undo selects the file again, the one case where it touches a selection, as the selection is how that viewer moves.
- **Nothing else changes**: selecting and deselecting are never undone, as in Finder, and a change made in the list (a tag key or a menu on items selected) is undone as now, the selection left as it is.
- **Tests**: as a model of the undo step's record and the viewer's state: a key then Undo, Undo twice, Redo, the last file, the viewer closed, another folder, the filter hiding and bringing back, Compare, Survey, ⌘⌫ then Undo.

## 3. Tag keys ⌥1–⌥5 and ⌥0 at first

**Why**: the tag keys start with no tag and no key, so culling with them first means a visit to Settings → Shortcuts → Tags, which few find (the owner, 2026-12-03, replacing "Every tag key is empty at first").

- **Tag Key 1 to 5 start as Finder's first five colors, with ⌥1 to ⌥5**: Red, Orange, Yellow, Green, Blue, in Finder's order of its colors.
- **Remove All Tags starts with ⌥0.**
- **Only what was never set**: a slot whose tag or key someone chose, or took away, keeps that; a key another command has by someone's choice stays that command's, and the slot has none.
- The keys work over the list, the Previews views and the file a viewer shows, as a slot's key does now; the viewer's own rows (Tag Key 1 in Viewer…) stay without keys at first.
- ⌥ and a digit types nothing in the list; in text being edited and in fields it types as ever (on a German keyboard ⌥5 to ⌥9 are `[ ] | { }`), as now for every tag key.
- ⌥0 takes off every tag, also one put on in Finder for something else ("Work"); it is one Undo, as Remove All Tags is now.
- Help, Tags… and the filter bar's Tags show the keys, as they do for keys set by hand.
- **Tests**: the table's defaults; a preferences file with slots set, cleared, or without the slots, read as the rules above say; a key someone gave another command.

## 4. A filter in All Metadata…

**Why**: a RAW has 80 to 150 fields; finding the lens or the shutter count means scrolling.

- A search field at the top of the popover, as in Tags… and the filter bar's popovers, with the keyboard in it when the popover opens.
- It matches a field's name in words, its ImageIO name and its value, without regard to case or accents, each word typed anywhere in them.
- A group with nothing matching hides; the groups keep their order; "No Fields Match" where nothing does.
- Esc empties it, a second Esc closes the popover. ⌘A and ⌘C act on the fields shown; a group's Copy on what it shows.
- Empty each time it opens.
- **Tests**: the matching on the model of rows (name, ImageIO name, value, accents, several words); the popover by hand in a `--automation` scenario.

## 5. The viewer's bars dark over grey and black

**Why**: in the light theme with Black behind pictures, a white bar above and the status bar below frame the picture in glare, while the card for a file with no preview already takes the dark look over grey and black.

- While a file shows in place with Neutral Grey or Black behind it, the viewer's bar, the filmstrip, the find bar and the pane's status bar take the dark look (`darkAqua`); over Window, the theme's.
- The pane's status bar takes the dark look only while it tells of the file shown, so a list beside it keeps its look.
- Full screen as above, whatever the background.
- **Tests**: the look chosen for each background and theme as a function; the bars by hand in light and dark, in a pane, two panes and full screen.

## 6. Hold to zoom

**Why**: "is it sharp?" is asked of every picture; Z then Z again is two presses and loses the place.

- **Z held** (past the key's repeat delay) shows 100% at the pointer, or at the middle where the pointer is off the picture, until Z is let go; then the zoom and place before. A Z pressed and let go at once toggles as now.
- **The mouse held** on a picture shown fitted does the same at the point pressed (Lightroom's loupe), moving with the pointer while held; a click zooms as now, a drag of a zoomed picture moves it as now.
- In Compare both pictures, linked; a RAW renders the part at 100% as Z does, the embedded preview enlarged until it comes.
- The window losing the keyboard, or a step to another file, lets go.
- **Tests**: press, hold and release as a model (a short press toggles, a long press springs back, a lost key-up lets go); by hand with a RAW and in Compare.

## 7. Convert Images: save to another folder

**Why**: 40 RAWs converted to JPEG land beside the RAWs, and must be filtered and moved again (the owner, 2026-12-03, replacing "A choice of where the files go (the other pane, any folder) was turned down for now").

- A line under the sheet's choices, before its buttons: **a checkbox "Save to another folder", off at first**, with the folder chosen beside it as a path (its icon and name, the whole path in its tooltip) and a **Choose…** button, both dimmed while the box is off.
- **Off**, the line under it says "Saves beside the originals", as now.
- **Checked with no folder chosen yet**, the folder panel opens at once, at the other pane's folder where there is one, else the first original's; Cancel there leaves the box off.
- **The folder is remembered, the box isn't**: each time the sheet opens the box is off, and checking it brings back the last folder, so files never go somewhere chosen weeks ago without its being seen. (The sheet remembers its other choices, as now.)
- **Nothing is replaced, as now**: a name taken in the folder is numbered; originals from several folders (search results) go into the one folder, two of the same name numbered.
- **Refused before it starts**, Convert dimmed and the line saying why: a folder that is gone or on a disk not connected, one that can't be written, one in the Trash.
- A folder that is an original's own is the same as the box off.
- Undo moves the new files to the Trash, wherever they are, as now; the operation's progress and failures as now.
- The App Store's sandbox keeps the folder as a security-scoped bookmark ([app-store.md](app-store.md)).
- **Tests**: where each file goes, numbered names in the folder chosen and across originals of several folders; the refusals; the box off on each opening and the folder remembered; Undo.

## 8. XMP read: ratings on the pictures and in the filter bar, labels and keywords in Info, the turn applied

**Why**: photographers bring stars, labels, keywords and turns made in Lightroom, Capture One and Bridge, and the app shows none of it: a RAW turned upright in Lightroom still shows on its side. Read only, and shown only: nothing here writes, sorts, groups, filters or searches by them (the owner, 2026-12-03).

### Read

- **From sidecars**: `IMG_0138.xmp` (Adobe's name, and Capture One's) and `IMG_0138.ARW.xmp` (darktable's), found by `SidecarIndex` as now.
- **From inside the picture**: a JPEG's, TIFF's, PNG's, HEIC's, DNG's or PSD's own XMP, read with its header by ImageIO, off the main thread, as Date Taken is read.
- **`photoshop:SidecarForExtension`**: a sidecar that names an extension belongs to the picture of that extension alone, for reading, folding and the writes that carry sidecars; one without it is shared as now. `SidecarIndex` reads names only, so the index is corrected once a sidecar's contents are read.
- **Which wins**, field by field: of a sidecar and the picture's own, the newer `xmp:MetadataDate`; with no dates, the sidecar for a RAW and the picture's own for any other, as the app that wrote it meant. Of two sidecars of one picture, the one whose `SidecarForExtension` names it, then the newer. The Info panel says where each came from, and when the two disagree.
- **The fields**:
  - the rating: `xmp:Rating` 0–5 (Lightroom, Capture One, Bridge, darktable, digiKam, Photo Mechanic), −1 as Rejected (Bridge, darktable; digiKam's `PickLabel` 1 too), `MicrosoftPhoto:Rating` 1/25/50/75/99 as 1–5 where there is no `xmp:Rating`;
  - the label: `xmp:Label`, a name mapped to a color by the app's own list (Lightroom's Red, Yellow, Green, Blue, Purple and Bridge's Select, Second, Approved, Review, To Do, in Lightroom's languages), darktable's `colorlabels` (several: all in Info), digiKam's `ColorLabel`; a name no list knows is grey, with its name;
  - the turn: `tiff:Orientation` in a sidecar (below);
  - for the Info panel only: the label (above), keywords (`dc:subject`, `lr:hierarchicalSubject`), title, caption, creator, copyright, and Edited (Camera Raw's settings, an `.acr`, another editor's sidecar: 13).
- Never a file or a sidecar kept only in iCloud, which reading would download.

### Shown

- **Preview Grid and Preview Rows**, in folders and in search results, the only views that show them on the pictures:
  - the **stars** for a rating above 0, a **✕** for Rejected;
  - not the label, which is in the Info panel only, so a picture's colors are only its tags';
  - **at the picture's bottom left, in the format's dark box** (the owner, 2026-12-03, look A of [ratings.html](../mocks/ratings.html), "File Trail Ratings"), opposite the sidecar's XMP badge: only the stars it has, white; **"★4"** where the picture is drawn less than about 100 points wide (a portrait at 96, everything at 64), so it never meets the XMP badge; a red ✕ in the same box for Rejected; nothing for an unrated picture; with captions On Top, lifted above the caption, as the XMP badge is.
- **The Info panel**: a section after Image, "Rating & Keywords": Rating, Label (its color and its name), Keywords, Title, Caption, Creator, Copyright, Edited ("Lightroom Classic"), and where they came from ("Sidecar IMG_0138.xmp", "In the file"); All Metadata… shows the XMP's fields by namespace.
- **The viewer, Compare and Survey: the stars and the ✕** (the owner, 2026-12-03), not the label:
  - the viewer: in its bar beside the file's tags, as the bar shows the tags of the file shown, left out with them when the bar is narrow; and in Info over the picture (I);
  - Compare: in each half's caption at its top left, the select's and the candidate's, so the two are told apart by them too;
  - Survey: as in Preview Grid, its captions being the pane's Previews captions (9).
- **Nowhere else**: not in the List, the Icons view, the Compact List or the filmstrip; no column, no sort, no group, no search condition; the filter bar's Rating menu is the one way to narrow by it (below).

### The turn a sidecar says, applied

- Lightroom and Bridge write a RAW's turn, made in their Library or Develop, as `tiff:Orientation` in its sidecar; the RAW itself keeps the camera's. **A sidecar's `tiff:Orientation` takes the place of the picture's own**, as it does in those apps; for a JPEG, a TIFF, a PNG or a HEIC, which those apps turn inside the file, the file's own EXIF orientation stays what is used, as now, and ImageIO applies it as now.
- **Applied wherever the picture is drawn**: Preview Grid and Rows, the Icons view's and the Info panel's previews, the viewer, Compare, Survey, the filmstrip, the navigator, the histogram and the exposure warnings (of the picture as shown). Quick Look's previews don't know it, so a RAW whose sidecar turns it is made by ImageIO, as the Previews views already make pictures.
- **R and ⇧R** turn for viewing on top of it, as now; nothing is written.
- **The Info panel's Dimensions** are the picture as shown, turned, with "Turned by sidecar" beside Orientation where it is.
- **The previews kept on disk** are keyed by the sidecar's modification date too, so a turn made in Lightroom shows when the folder's watcher says the sidecar changed.
- Lightroom's crop, and any other develop setting, is not applied: the picture shows as the camera made it, turned.
- A picture with no sidecar costs nothing more, as its having none is known from the folder's names.

### Filtered by rating

- **The filter bar's Rating menu** (the owner, 2026-12-03: "add the filter, no sort or group"), as its Tags menu is: Any, Unrated, ★ or More … ★★★★★, Rejected.
- **Offered only in a folder with pictures**, which the folder's names tell, as the Kind menu lists the kinds present; over search results with pictures likewise.
- Chosen, it applies in every folder the pane goes to and over its search results, as the bar's other choices do; its chip says what it keeps ("★★★ or More").
- In the List, the Icons view and the Compact List, which draw no stars, the rows it hides go with no mark on those left; the chip says why.
- **The folder's ratings are read whole only while a rating is chosen**, at the facts' priority, as an order or a group by Date Taken reads every item; until they are, the list stays as it was and the status bar says "Reading ratings…", and then the filter applies in one change, never a row at a time. A folder read before has them in its facts on disk, so the filter applies at once.
- A rating another app changes while the filter is chosen shows or hides that one item, as a tag changed in Finder does; the viewer showing an item the filter comes to hide goes on to the next, as for a tag key.
- No sort, no group, no List column, no search condition.

### No slowness, no flicker, no preview made again

What reading XMP must never do: hold the main thread, slow a scroll, draw a picture and then turn it, make a picture's preview again for a rating, or move anything on screen for a field that changed nothing.

- **Nothing read for a picture with no sidecar and no XMP of its own.** A sidecar is known from the folder's names, already listed; a picture's own XMP comes from the header read for its shape and Date Taken, from the same opened file (`CGImageSourceCopyMetadataAtIndex`), its cost measured first and left out of that read if it isn't small.
- **Off the main thread, with the facts.** A sidecar is read and parsed by the facts' readers, in the same job as its picture's header, at the same priority and with the same rules for a slow disk (another reader after 0.3 s, up to four). The main thread is given only the values, a few bytes a file.
- **Only what is drawn is read for a folder**: the rating and the turn, a byte each, kept with the other facts in memory and on disk (`PreviewFactsDiskStore`), checked against the picture's and the sidecar's size and modification dates. The label, keywords, title and the rest are read for the one file the Info panel shows, when it shows it.
- **The turn is part of the shape.** A RAW whose sidecar turns it is a tall picture, not a wide one, so the turn is read with its shape, before its row is laid out and before its preview is made: Rows lay it out once, at its turned shape, under "Rows fill in from the top, and a row shown never moves", and the preview is made turned. Nothing is drawn on its side and then turned.
- **The previews kept on disk are keyed by the turn, not by the sidecar's date.** Lightroom writes a sidecar every few seconds while a picture is edited; a sidecar that changed with the same turn leaves the preview alone. Only a new turn makes that one picture's preview again, as a picture turned and saved in place is made again now.
- **The stars are a layer of their own on the picture's place**, as the tag dots and the format's box are: a rating that comes or changes sets that layer alone. The picture's layer, its place, its row and its caption are never touched for a rating, so it never flickers or moves; the stars fade in over a tenth of a second (none with Reduce Motion), where they come after the picture.
- **Told a frame's worth at a time**, as the facts are: what came during a frame is given to the view at once, and only the places on screen whose value changed are touched.
- **The viewer**: the rating comes with the file's header, read ahead for the files on either side as their pictures are, so a step shows the stars with the picture; the stars sit at the end of the bar's tags, where their coming moves nothing else in the bar.
- **A sidecar changed on disk** (Lightroom writing): the folder's watcher's events for it are taken together over half a second, the sidecar read again off the main thread, and nothing on screen is touched unless the rating or the turn is not what it was.
- **The Rating filter**: as above, read whole only while chosen, applied in one change.
- **Measured before it is called done**, against the same runs without it:
  - `scripts/frame-times.sh` scrolling a folder of 5,000 RAWs with sidecars at 64 pt and at 160 pt, in Grid and Rows, cold and with the facts on disk: no more frames late than the same folder without sidecars;
  - `scripts/stalls.sh` opening, going back into and filtering that folder, and the same with the Rating filter on;
  - the same while a script rewrites a sidecar every 2 seconds, as Lightroom does: no preview made again, no stall;
  - a folder on a network share.
  The numbers go in `docs/records/`; `docs/state/battery.md` says what is read in the background.
- **Guarded by tests**: a CPU-time test (`CPUTime.measureThread`) of the main thread while 5,000 facts with ratings and turns come in; a test that a changed sidecar with the same turn makes no preview again; a test that a rating that comes touches the stars' layer of its place alone.

### Help

- A topic, "Culling a shoot", with the passes in "How culling works here" and what they leave out; a line on ratings and labels: shown from the apps that wrote them, set in those apps; and on turns: a RAW turned in Lightroom or Bridge shows turned.

### Tests

- XMP files kept by hand under `Tests/` from each app (Lightroom, Bridge, Capture One, darktable, digiKam, Photo Mechanic, Windows), with goldens of what each reads as: rating, label, keywords, turn.
- `SidecarForExtension` in `SidecarIndex`: a RAW and a JPEG of one name with a sidecar that names ARW, JPG or nothing.
- Which wins: sidecar and file differing, with and without dates; two sidecars; a DNG.
- The turn: each of the eight orientations from a sidecar over a RAW's own, the preview, the viewer's picture and Dimensions turned; a JPEG's sidecar not turning it; R on top; the disk cache made again when the sidecar changes.
- Nothing written: a folder read leaves every picture's and sidecar's bytes and modification date as they were.

## 9. Survey: 2 to 6 pictures side by side

**Why**: a burst is judged faster all at once than two at a time; the viewer has been waiting for it ("Survey … comes later").
The mock page: [survey.html](../mocks/survey.html), "File Trail Survey", with its layouts in each pane's shape, the captions, the active picture, the zoom and the keys; look A chosen (the owner, 2026-12-03).

- **⇧⌘Y, View ▸ Survey**, with 2 to 6 pictures selected in any view, shows them in the pane together (the owner, 2026-12-03: a plain key "will not work … only viewer would allow it, but survey can be opened from other views"; ⇧⌘Y chosen over ⌥⌘Y). Beside Quick Look's ⌘Y, as Survey is a look at several at once; nothing in the app or Finder has it. macOS's Stickies offers "Make Sticky" on ⇧⌘Y as a service for selected text, on at first on a new Mac: the app's own item has the key while a view has the keyboard, and in a text field with text selected the service may still take it, where Survey doesn't apply. In the palette, and a row of the shortcut table under View.
  With more than 6, the first 6 in the list's order, and the bar says how many were left out ("Showing 6 of 9"); with one picture or none, dimmed. Not from the viewer, which shows one file.
- **The layout**: every way of putting them in rows is tried, each picture fitted in its place, and the way whose smallest picture is largest is taken: a wide burst is 3 × 2 in a wide pane, 2 × 3 in one of two panes. **Taking one out lays the rest out again, larger, each picture sliding to its new place in about 0.2 s** (none with Reduce Motion), so the eye follows it (the owner, 2026-12-03, as Preview Rows slides a row when a shape comes).
- **The captions are the pane's Previews captions** (the owner, 2026-12-03: "the view itself already has an option: Below or On Top. Should this not respect that?"): what they show (None, Name, Details) and where (Below, On Top), as the background behind pictures is borrowed: those of the preview view the pane is in, or Preview Grid's from the other views. The stars as in Preview Grid (8): at the picture's bottom left, above an On Top caption.
- **The active picture** has the accent's ring, as Preview Rows marks a selection, and nothing else is dimmed; ← → ↑ ↓ move it, a click chooses it.
- The tag keys and ⌘⌫ act on the active picture; Move to Trash takes it out of Survey too, and Undo brings it back into it.
- **⌫ (without ⌘) takes the active picture out of Survey**, nothing done to the file; a ✕ on the active picture alone, at its top right, does the same (the owner, 2026-12-03: "only active one … top right", the captions and the stars being at the foot); the active picture's tag dots sit to its left.
- **Zoom, linked, as in Compare** (the owner, 2026-12-03: "why hold? why not toggle?"):
  - **Z toggles** every picture between fit and 100% together, at the point under the pointer in the picture it is over; with the pointer over none, at the place last zoomed to in this Survey, else the middle (the owner, 2026-12-03); each showing the same part of itself by the share of its width and height, as Compare lines two up; a drag in any picture moves them all; ⌥-drag one alone, as in Compare (14).
  - **Hold Z** (6) is the same 100% for as long as it is held, back to fit when let go, for a look without leaving the overview.
  - **The navigator**, the viewer's small picture with the part shown framed, is on each zoomed picture at its top left, under an On Top caption's place, as Compare has one on each half; a drag in it moves them all. Each pane's Navigator choice in the ⋯ menu, as now.
  - A RAW zoomed in is rendered at 100% for the part shown, as in the viewer.
- **Return** shows the active picture alone, Return again comes back to Survey (the owner, 2026-12-03: "toggle"); **C** with two pictures left goes to Compare with the active as the select.
- One picture left: it shows alone. Esc ends Survey with those still shown selected in the list.
- The bar says "Survey · 6 pictures" in place of the name; the picture tools (histogram, warnings, info) are off in Survey; the status bar tells of the active picture.
- Pictures are made at their place's size, a RAW from its embedded preview only until zoomed, so 6 RAWs show at once.
- **Tests**: the layout as geometry (counts, pane shapes, picture shapes); the state (taking out, the active one moving on, down to one, Undo of a Move to Trash); the captions taken from the pane's preview view; linked zoom and the navigator's frame from given shapes; by hand with 6 RAWs.

## 10. Zoom to faces and eyes

**Why**: portraits and groups are culled on the eyes; finding them at 100% is panning. It also lines up a subject that moved between frames in Compare.

- **⇧Z** zooms to the next face: 100% (or the zoom chosen) on its eyes, faces taken left to right, the largest first where several are the same width; after the last, back to fit.
- Faces and their eyes found by the Vision framework on the Mac, nothing sent anywhere, from the picture shown (a RAW's embedded preview), off the main thread, when ⇧Z is first pressed for the file, kept with it.
- **In Compare**: both pictures go to the face of the same rank, each centered on its own, so a subject that moved lines up; ⇧Z again goes on in both. A step of the candidate keeps the face's rank.
- With no face, it beeps. The navigator shows where.
- **Tests**: the order of faces and the placing in Compare from given face rectangles; Vision itself by hand on a few portraits (none of a real person in the repository's test data).

## 11. Sidecars folded in search results

**Why**: View ▸ Sidecar Files is dimmed over search results today, so a search for a shoot's pictures shows every XMP beside them, and a write from the results leaves the sidecars behind.
This replaces "Search results show sidecars as files, and View ▸ Sidecar Files is dimmed over them" (the owner, 2026-12-03: "revert that decision and fold them if the feature is enabled").

- **Search results have their own choice**, Show as Files or Fold into Pictures, one for each preview view, kept with the results' other options (`searchPreviewLooks` and the results' sizes in the pane's view sizes): the pane's results' own, and the app's for results as set last, which results with none start from. **Show as Files at first.** A folder's choice and the results' never change each other.
- View ▸ Sidecar Files, the status bar's options and the toolbar's view menu act on the results' choice over results; Folder View Options doesn't show over results, as now.
- **Only the Previews views fold**, as in a folder: the Icons view, the List and the Compact List show the sidecars of results as items.
- **The walk finds them, with nothing more read.** The walk lists each folder with `readdir` and gives every name to the matcher; it keeps the names with a sidecar's extension of the folder it is listing, and once the folder is listed, the sidecars whose picture matched go with that picture's result. A folder's other names are let go. So the sidecars are known whether or not the search matched them (`kind:image` finds no XMP), and a picture found folds the same in every search.
  `search.c` gains a call at the end of each folder's listing; the matcher's work for each name grows by a look at its extension.
- **A sidecar that matched the search** shows folded in its picture if the picture is a result too, and as an item if not (a search for `ext:xmp`).
- **Writes from folded results carry the sidecars**, as from a folded folder: `WindowWriteActions.withSidecars` takes the results' choice for results in the active pane. Replaces "search results in the active pane carry none".
- The results' sidecars are kept with them, so Show Last Search Results folds as before.
- The badge, the status bar's "6 with sidecars" and the filter bar's counts as in a folder.
- **Tests**: a walk of a folder of RAWs, JPEGs and sidecars with `kind:image`, a name search and `ext:xmp`, sidecars listed before and after their pictures; a sidecar whose picture is outside the results; the results' choice kept apart from the pane's folder choice, saved and restored with the tab; writes from folded results carrying sidecars, and from results shown as files carrying none.

## 12. Focus peaking

**Why**: a missed focus is seen at fit, without zooming, when what is sharp is marked.

- A picture tool like Exposure Warnings: the edges in focus drawn over the picture in a color, following the zoom.
- From the picture as shown, rendered for the part on screen, one at a time as the warnings are, with Core Image's edge detection and a threshold tuned by hand on a set of sharp and missed pictures.
- Each pane's, kept as the other tools; in the ⋯ menu with its key, **⌃P**, which no command has (P is left for a Pick); over a picture only, so ⌃P never reaches text being edited. A button only if the bar's groups have room.
- **Tests**: a picture half sharp, half blurred, drawn by the test: marked on one half only.

## 13. What the other sidecars say

**Why**: their being there is known; what they say isn't shown.

- `.pp3` (RawTherapee): its `Rank` (0–5) read as a rating, below an XMP's; its `ColorLabel` as a label in the Info panel.
- `.aae` (Photos), `.dop` (DxO), `.on1` (ON1), `.cos` (Capture One), `.acr` (Lightroom): Edited, with the app, in the Info panel.
- `.srt` (DJI's flight log): a movie's place in the Info panel, from its first position.
- `.thm` (a camera's JPEG of a movie) and `.lrv` (GoPro's small copy): a movie's preview in the Previews views, only if Quick Look is measured slow for such movies.
- Read only; nothing is written to these.
- **Tests**: a file of each kind kept by hand, read as expected.

## 14. Compare: moving one picture on its own

**Why**: handheld frames differ by a little; the linked place shows each subject a little off.

- **⌥-drag** moves the picture under the pointer alone; the difference is kept as the two then move together, until Z, fit, or another candidate.
- The caption says "Unlinked"; ⌥Z links them again.
- Behind faces (10), which lines up a moved subject by itself.
- **Tests**: each picture's place as a model through a linked move, an ⌥-move, a zoom.

---

## Left to settle while building

1. **The cost of reading XMP for search results**: the sidecars of the results on screen in Preview Grid and Rows, measured on a local disk and a network share (8).
2. **Movies' previews from `.thm` and `.lrv`**: only if Quick Look is measured slow for them (13).

## Order of work

1. The batch: Make Select and Swap, Undo showing the file again, the tag keys' defaults, All Metadata's filter, the dark bars, hold to zoom, Convert Images' folder (1–7).
2. The mock pages, made: ratings (A chosen) and Survey (A chosen, the captions and zoom since).
3. XMP read: the parser and the apps' fields with their tests; `SidecarForExtension` in the index; the cache, the facts store and the watcher; the Info panel; the turn applied where pictures are drawn; the stars in Preview Grid and Rows, in folders and search results, and in the viewer, Compare and Survey; the Rating filter; the measurements; Help's "Culling a shoot" (8).
4. Survey (9).
5. Faces, sidecars folded in search results (10–11).
6. Focus peaking, the other sidecars, moving one picture in Compare (12–14).

Each step is checked by `scripts/ci.sh` with its scope, and by hand in a scratch `--automation` scenario where it is drawn (`tools/capture/README.md`); the full run at the end of each.

## Set aside for now

- **Ratings written to sidecars**, as planned before reading alone was chosen (2026-12-03): keys 0–5 in the viewer, a Rating menu and a row of stars in the right-click menu, the viewer going on after a rating key; written only to sidecars, never a picture: into the sidecar the rating came from, else a new `IMG_0138.xmp` naming its picture's extension in `photoshop:SidecarForExtension` (`IMG_0138.JPG.xmp` for a JPEG beside a RAW of its name); written whole through ImageIO, which keeps every other field (measured); Undo and Redo putting back the rating alone, a sidecar File Trail made going to the Trash. What it would reach: every app for a RAW; Lightroom and Bridge for a DNG while the sidecar is newer; for a JPEG, a TIFF, a PNG or a HEIC, Capture One and darktable only.
- **A RAW and its JPEG as one item** in the Previews views (Show Both, Show RAW, Show JPEG, each preview view's own, writes carrying the other).
- **Group by burst**: pictures 2 seconds or less apart by Date Taken.
- **Movies**: a frame at a time with , and . while paused, the mute and the volume kept.
