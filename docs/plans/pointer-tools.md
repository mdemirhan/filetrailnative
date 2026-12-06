# Pointer tools in the Viewer: Zoom, Select Area and Live Text, with a double-click to zoom

A double-click on a picture zooms it, in place of a single click, so a click that misses its mark changes nothing.
A single press then belongs to the **pointer tool** that is on: none, **Zoom**, **Live Text** or **Select Area**, one at a time.
Select Area is new: a rectangle drawn on the picture, copied with ⌘C at the picture's own pixels, not the screen's.
Zoom is new: a single click zooms, as a click does today, for whoever wants it.
Live Text moves from the picture tools to the pointer tools.
Pictures only for now; a PDF, a movie's frame and the other kinds are left for later (below).
Planned 2026-12-06 with the owner; nothing is built yet.

## Why

- **A single click zooms by accident.** A click to give the picture the keyboard, to pick the lead among several, or one that misses the text in Live Text, zooms the picture.
  Live Text is hard to use for it: a press a little off a line zooms instead of selecting.
- **A rectangle to copy needs the press.** A drag already moves a zoomed picture, a press held zooms while held, and a press on text selects it. A rectangle can only be drawn by a press that means nothing else, which is a tool.
- **The copy is at the file's pixels.** macOS's own screenshot (⌃⇧⌘4) copies what is on screen; the Viewer can copy a 3,000 × 2,000 part of a 45 MP picture shown fitted at 15%, which no screenshot can.

## Decided (the owner, 2026-12-06)

- **A double-click zooms, in every tool**: Zoom to Fit or Last Zoom, as Z does, at the point double-clicked. Over a word with Live Text on, a double-click selects the word, as now.
  This replaces "Z and a click zoom to the zoom last chosen in the pane" (the owner, 2026-12-04) for the click; Z is unchanged.
- **A ⇧-double-click zooms to 100% or to fit**, as ⌃Z does, at the point double-clicked; with the Zoom tool a ⇧-click does the same.
  ⌥ was proposed first, but it already means "the other way for Sync Pictures" for a click, a drag, a scroll, a pinch and a hold on a picture ("Sync Pictures (L)…"), and would have taken that from the double-click in Compare and over several; ⇧ means nothing on a picture, so nothing is taken. An ⌥ held with the double-click keeps its Sync meaning, and ⇧⌥ is 100% the other way for Sync Pictures.
- **Pointer tools, one at a time**: Zoom, Live Text and Select Area. Turning one on turns the others off; turning the one that is on off leaves none.
- **The Zoom tool**: a click zooms as Z does (Zoom to Fit or Last Zoom), a ⇧-click as ⌃Z does; the pointer is the system's zoom-in cursor where a click would zoom in and zoom-out where it would fit. A drag moves a zoomed picture, and a press held zooms while held, as with no tool.
- **Select Area**: a drag draws a rectangle on the picture; ⌘C copies that part of the picture at its own pixels.
  **Its size in pixels shows beside the rectangle**, at the corner being dragged, not in the bottom bar, where it would be missed.
- **Pictures only**, for now.
- **The pointer tool is kept per pane**, as the picture tools are: the pane's, and the app's when chosen, so a new pane starts with the last chosen; kept in a saved tab, at quit, by a pane opened from another, by Swap Panes, by tab views and by a folder's own view.
- **In Folder View Options and Tab View Options, a line of its own**, "Pointer Tool", with a pop-up of None, Zoom, Live Text and Select Area, under the Picture Tools line. Live Text leaves the Picture Tools pull-down.
  Folder View Options grows by that line, about 28 pt, for every view, as it keeps one height whichever view is chosen (the owner chose the line over sharing Picture Tools' line).
  Tab View Options has the line with its own checkbox, apart from the Picture Tools row, so a tab view can set the histogram without setting a tool, and the other way.

## Decided while planning (the owner may overrule)

### What a press does

| Tool | Pointer | Click | Drag | Press held | Double-click |
|---|---|---|---|---|---|
| None | Arrow; open hand over a picture larger than the pane (the open hand over every picture since 2026-12-06, below) | Gives the picture the keyboard; among several or in Compare, makes the picture the lead; nothing more | Moves a picture larger than the pane | Zooms while held, on a picture fitted | Zooms |
| Zoom | Zoom in, or zoom out where a click would fit | Zooms as Z | Moves a picture larger than the pane | Zooms while held | Zooms |
| Live Text | I-beam over text; elsewhere as None | Over text: selects or acts (a date, a link). Elsewhere: clears the selection, nothing more | Over text: selects. Elsewhere: moves the picture | Elsewhere: zooms while held | On a word: selects it. Elsewhere: zooms |
| Select Area | Crosshair; open hand inside the area; the resize cursors on its handles | Outside the area: clears it | Draws an area; inside one moves it; on a handle resizes it | Nothing: a press is the start of an area | Zooms |

- **With ⇧, every zoom in the table goes to 100% or to fit** (⌃Z's), in place of the zoom last chosen (Z's).
- **A click and a double-click add up, so nothing waits.** The first click of a double-click does what a click does (the keyboard, the lead, a selection cleared), and the second zooms; a click is never held back to see whether a second comes.
- **Among several and in Compare, a click picks the lead without zooming**, where today it zooms too. The Zoom tool's click zooms there too, with Sync Pictures as a click does today.
- **Scroll, pinch, the arrow keys, Z, ⌃Z, the zoom keys and the bar's zoom work in every tool.** With Select Area on, they are how a picture is moved, as a drag draws.

### Where each tool applies

- **Zoom** applies wherever pictures show in the Viewer: one, several, Compare.
- **Live Text and Select Area** apply to one picture shown alone, as Live Text does today: with several shown or in Compare their buttons are hidden and their menu items dimmed, and T or M beeps. The pane's tool stays chosen, and comes back on one picture.
- **Not over a PDF, text or a document**: the tools are the Picture menu's and the bar's over a picture only. Nor in Quick Look, Preview Grid or Rows, the Info panel's picture or the Navigator.
- **Not over an animation**: Select Area's area would be of one frame; M beeps and the item is dimmed, as Live Text's is.

### Select Area

- **The area is in the picture's own pixels**, kept as the picture zooms, moves and turns, as a Live Text selection is: whole pixels, inside the picture, at least 1 × 1. A drag shorter than a click's 3 points is a click.
- **A drag past the pane's edge with the picture zoomed scrolls it**, as a selection drag does in any Mac view (`autoscroll(with:)`).
- **How it looks**: the picture outside the area dimmed a little, the area's edge a thin light line with a dark one beside it so it shows on any picture, eight small handles, all of it drawn by the app over the picture (no system marquee exists).
- **The size**: a small capsule, dark and translucent, with the width and height in the picture's own pixels ("3,104 × 2,071"), digits of one width so it doesn't jitter. It sits just outside the corner being dragged, below and right of it as the pointer is, and comes inside the area where the pane's edge would cut it. After the drag it stays at the area's lower right corner, so what ⌘C will copy is always said. While the area is moved, the size doesn't change and the capsule moves with it.
- **⌘C copies the area** while there is one, as it copies the text selected with Live Text: Edit ▸ Copy, one command acting on what is selected, its title still "Copy" (as Live Text's is). With no area, ⌘C does what it does today.
- **A right-click inside the area** gives a menu of one item, Copy Area, which does what ⌘C does. Outside it, the right-click is the list's item menu, as today.
- **Esc clears the area**, at the level a Live Text selection is cleared now; it doesn't turn the tool off.
- **The area is cleared** when another file shows, when the file changes on disk, when the picture is turned, when several show and when the tool is turned off. Zoom, moves and a resized pane keep it.
- **No area is drawn ahead**: turning the tool on shows the crosshair and nothing else.

### What is copied

- **The part of the file at its own pixels** (`PictureReader.part`, which the Viewer already uses for the part shown at 100%): a RAW rendered from its data, any other picture decoded and cut. Off the main thread, as `part` is used now.
- **What the picture shows**: turned as it is turned in the Viewer; a RAW's rendering, or its embedded JPEG at that JPEG's own pixels where Embedded JPEG (J) shows it, so the copy looks as the picture does. The size beside the area is of the version shown, so it changes with J.
- **On the clipboard as PNG and TIFF**, its colour profile kept, as Copy Contents does; light above white is left out (made for the display's usual range), as most apps that paste read none.
- **A toast says what was copied**: "Copied area", with its size in pixels, as Copy Text in Picture's says its lines.
- **Large areas**: Copy Contents copies up to 100 MB of image. An area of a 100 MP picture as TIFF is about 400 MB; how large an area can be copied, and whether TIFF is given only when asked for (a pasteboard item's data provider), is measured in step 1.
- **It is the general clipboard, not the app's own clipboard of files**, as Copy Contents and Copy Text in Picture are.

### Live Text

- **Live Text is a pointer tool**: on, it takes the press over text as today, and analyzes the picture shown as today. Turned off by Zoom or Select Area, its outlines go and nothing is analyzed, as when it is turned off now.
- **Copy Text in Picture** stays as it is, beside Live Text, dimmed while Live Text is off.
- **Saved settings with Live Text on** (`PictureToolsShown.liveText` in a pane, a saved tab, a tab view, a folder's view, the app's) are read as Pointer Tool: Live Text, so no one's Viewer changes.

## The commands, buttons and keys

Every new command is a row of `ShortcutCommands.all` and follows [process/commands.md](../process/commands.md). Two new commands; Live Text keeps its row and key.

### Zoom Tool (new)

| | |
|---|---|
| Table row | `viewerZoomTool`, label "Zoom Tool", group Viewer ("Zoom" alone reads as a zoom command) |
| Key at first | None: chosen once and left, as the Navigator has none. Settings → Shortcuts can give it one (not `keyless`). Free single letters today: B, D, G, K, N, O, P, U, V, W, X, Y. |
| Picture menu | "Zoom Tool", checked while on, first of the pointer tools' group |
| Viewer bar | A button with `plus.magnifyingglass`, tooltip "Zoom Tool", first of the pointer tools' group, blue while on. Shown over one picture, several and Compare. |
| Show in Toolbar | `ViewerToolbarItem.zoomTool` under a new heading, Pointer Tools, **ticked at first**, so the group shows as a group. Left out for room early: after Focus Peaking, as Z and the double-click do what it does. |
| Command palette | Listed by the table; named in `CommandPalette.run(of:)`'s `.windowKey` case. No symbol, as no Viewer tool has one there. |
| Help | `HelpContent.shortcutItems`, under Photos: "Zoom the picture with a single click, as Z does, until turned off". A row in the Photos topic's tools: "{viewerZoomTool} zooms with a click; with no tool, a double-click zooms." |

### Select Area (new)

| | |
|---|---|
| Table row | `viewerSelectArea`, label "Select Area", group Viewer |
| Key at first | **M**, the marquee's key in most picture editors; free today. A viewer key as T is: the Viewer's while it has the keyboard, typed by text being edited and by the find bar. |
| Picture menu | "Select Area", with its checkmark and M, after Zoom Tool. Dimmed with several shown, in Compare, for an animation and before the picture is drawn. |
| Viewer bar | A button with `rectangle.dashed`, tooltip "Select Area (M)", after Zoom Tool's, blue while on. Hidden with several shown or in Compare, as Live Text's is. Left out for room with "each other picture tool". |
| Show in Toolbar | `ViewerToolbarItem.selectArea` under Pointer Tools, **ticked at first**. |
| Command palette | Listed by the table, named in the `.windowKey` case. |
| Help | Under Photos: "Draw an area on the picture to copy it at the picture's own pixels". A row in the Photos topic: "{viewerSelectArea} draws an area on the picture; ⌘C copies it at its full size." |

### Live Text (moved)

Its row, T and its symbol stay. In the Picture menu and on the bar it moves from the picture tools' group into the pointer tools', after Select Area, with Copy Text in Picture after it where ticked. Show in Toolbar lists it under Pointer Tools, still ticked at first. Its Help row says it is one of the pointer tools.

### The Viewer's Picture menu

The pointer tools are a group of their own, right after the picture tools (Histogram, Exposure Warnings, Focus Peaking, Info over Picture, Navigator, Embedded JPEG), each with its checkmark (none checked when no tool is on):

| Item | Key | Dimmed |
|---|---|---|
| Zoom Tool | none at first | before a picture is drawn |
| Select Area | M | several shown, Compare, an animation, before the picture is drawn |
| Live Text | T | as today |
| Copy Text in Picture | none at first | as today |

### The bar

The pointer tools sit together as one group of the bar, 4 pt apart within and 10 pt from the groups beside them, right after the picture's tools group, so that one turning the others off reads as one control. Over several or in Compare the group is Zoom Tool's button alone.

### What doesn't get a new command

- **Copy Area**: no row. ⌘C (Edit ▸ Copy) copies the area, and the right-click menu inside the area has the item; as with Live Text's selection, which has no Copy row of its own.
- **A key or item for "no tool"**: the tool on is turned off by its own key, button or item.
- **The app's menu bar**: nothing new, as the Viewer keeps what it does in its own bar and menus.

### The tables and goldens they touch

- `PictureTool` (`zoomTool`, `selectArea`; `liveText` moved to the pointer tools' group), `PictureToolsShown` (`liveText: Bool` replaced by `pointerTool: PointerTool`, `none`, `zoom`, `liveText`, `selectArea`, decoded from `liveText` where a setting was saved before it; `rows`, `summary`, `changes(from:appliedTo:)`), `ViewerToolbarItem` (`zoomTool`, `selectArea`, the Pointer Tools heading, the default ticks).
- `ShortcutCommandTable` (two rows), `ShortcutSettingsModel` where the viewer's rows are listed, `CommandPalette` (`.windowKey`), `HelpTopics` (two lines, three rows).
- Folder View Options' and Tab View Options' rows (a Pointer Tool line, its unsaved dot, its checkbox in Tab View Options).
- Goldens, by hand: `shortcut-resolution.json` (two bindings, M in `commandByShortcut`) and `help-content.json` (the lines, and the searches their words now match).
- The lists kept by hand in `ShortcutsTests` and `ApplicationMenuLayoutTests` where they name the viewer's commands.

## How it is built

- **The press** stays in `PictureCanvas` (`ViewerImageView.swift`): `mouseUp` sends the click count with the click; `ViewerImageView` zooms on a count of 2 (and, with the Zoom tool, on 1), so `clickZooms` becomes the tool's question. The hold (`canHold`) asks the tool too.
- **The area** is a view of its own over the canvas, as `PictureTextView` is over the picture, given the picture's place as drawn at every zoom, move and layout, its area kept in upright picture pixels and turned for drawing with `uprightRect(of:pixelSize:rotation:)`'s inverse. It takes presses only while Select Area is on; its geometry (an area from a drag, clamped and made whole; the handle hit; the capsule's place by the corner and the pane's edges) is plain functions in FTFoundation, tested without a window.
- **The copy**: the canvas's `copy(_:)` asks for the area first, then the text, then as today; `copiesWhatIsSelected` says yes while there is an area. The part is read off the main thread, as the part at 100% is, and written to the pasteboard when made; a second ⌘C meanwhile is the same copy, not a second one.
- **The cursors**: macOS 15's `NSCursor.zoomIn`, `.zoomOut` and `frameResize(position:directions:)`, `NSCursor.crosshair` and the hands, set in `resetCursorRects` as the open hand is today.
- **No work in the background**: nothing is read until ⌘C; the area costs only its drawing. No line in [state/battery.md](../state/battery.md).

## Steps

1. **A spike, kept out of the branch**, its answers written here before anything is built:
   - a click and a double-click on the canvas with Live Text's overlay over it: the double-click off text reaches the canvas, on a word it selects the word;
   - `NSCursor.zoomIn`, `.zoomOut` and `frameResize` on macOS 26, and the cursor rects with the overlay over the picture;
   - `PictureReader.part` for areas of a 24 MP JPEG, a 45 MP and a 50 MP RAW, a HEIC with a gain map and a picture turned in the Viewer: the time, the memory, the colour profile kept, the copy the same as the picture shown at 100%, and the embedded JPEG's part where J shows it;
   - the pasteboard: PNG and TIFF of a whole 50 MP area (sizes, time to write), and whether TIFF given when asked for is read by Preview, Pages, Keynote, Mail, Slack and a browser.
2. **The double-click**: the click count, the zoom on a double-click, a click no longer zooming, the lead picked without a zoom among several; the hold unchanged. Its tests, and the decision and the guide changed with it.
3. **The model and the commands**: `PointerTool` and `PictureToolsShown.pointerTool` read from settings saved with `liveText`, one tool at a time; the two table rows, the palette, Help and the goldens, with their tests passing (`scripts/ci.sh --scope 'CommandPalette|Shortcut|CommandAvailability|ApplicationMenu|Toolbar|HelpContent|PictureTools'`).
4. **The Zoom tool**: its click, its cursors, its button and menu item, over one, several and Compare.
5. **Select Area**: the area view, its drawing, handles, capsule, autoscroll, Esc, clearing, the right-click menu, and ⌘C's copy with its toast.
6. **Folder View Options and Tab View Options**: the Pointer Tool line, its unsaved dot and Save, its checkbox in Tab View Options, the popover one line taller.
7. **Tests**: the settings read back from `liveText`; one tool at a time; availability alone, with several, in Compare and for an animation; the bar's group and its hiding; the area's geometry (a drag to whole pixels inside the picture, turned, zoomed; the handles; the capsule at each corner and edge); the copy of a fixture's area at its own pixels, its size and type on a test pasteboard. The hand check runs through a scratch `--automation` scenario ([tools/capture/README.md](../../tools/capture/README.md)) on a JPEG, a RAW with J on and off, and a turned picture; never with real keys, real clicks or windows taking the keyboard.
8. **The docs**: [decisions/views.md](../decisions/views.md): the click and Z decision (a double-click zooms; replaced the click), the hold's lines, the lead's click among several, Live Text's lines (a pointer tool; elsewhere a click no longer zooms), the Picture Tools pull-down and the tab view's row, the bar's groups and the order left out for room, Show in Toolbar's headings and defaults, the Picture menu's list, Esc's levels, and the Previews' "Dropped" line (copying part of a picture is back, in the Viewer); a new decision for the pointer tools and Select Area. [features.md](../features.md) and the guide's Photos page; Help as above.

## Left for later

- **PDFs**: an area of a page copied as PDF (still vector, so it pastes sharp) and as a PNG at about 300 dpi. The most useful kind after pictures; the PDF view's own selection would have to give way to the tool.
- **A movie's frame**: Copy Frame at the movie's own size, and an area of a paused frame.
- **Not planned**: presentations, Word, Excel, Keynote and Pages, whose pictures are Quick Look's at a fixed size (an area would be a screenshot under another name), and text, which has no size of its own and selects as text.
- **More for an area**: Save Area as…, Crop to Area, ⇧ to keep a square, the arrow keys to nudge it, a ratio. None asked for.
- **VoiceOver for the area**: the tool and ⌘C are reachable, the area itself not yet adjustable without a pointer.

## Built (2026-12-06)

The spike was folded into the building: each of its questions was answered in the app and in the tests.

### What changed while building

- **Folder View Options and Tab View Options keep the Pointer Tool line with the Viewer's other lines.** The plan gave it its own unsaved dot and, in Tab View Options, its own checkbox apart from a Picture Tools row; the code had moved on since the decision that plan line read from. Both now keep the Viewer's lines as one setting under one Viewer checkbox (Background, Sidecar Files, Read or Edit, Follow in a tab view, Picture Tools), so a checkbox of its own would have been the only one of its kind. The line is a fifth line of the Viewer's, the popover one line taller as decided. The pointer tool is kept inside the picture tools' record (`PictureToolsShown.pointer`), which every place that keeps the picture tools already carries (a pane, the app, a saved tab, a tab view, a folder's view).
- **Copy Area leads the Viewer's right-click menu inside the area**, a separator, then the file's items, rather than a menu of one item: as the text's own items lead the menu over text. Outside the area the menu is the file's, as before.
- **The copy is the file's own pixels, whichever version shows.** A picture ImageIO reads is decoded as the file stores it, cut there (`PictureAreaGeometry.storedRect`, checked against turning the whole picture for all eight orientations) and turned upright, so its colour space and its pixels are kept exactly; a RAW is rendered from its data in Display P3, as the Viewer renders it; a RAW macOS can't render is cut from its embedded JPEG. The plan had the embedded JPEG's pixels where J shows it: that is the camera's preview, often smaller than the sensor, so the size beside the area would have had to be read from the JPEG first, and the copy wouldn't have been the picture's own pixels.
- **PNG only, not PNG and TIFF.** Every app that pastes a picture reads PNG, and Copy Contents already gives a JPEG alone as its own bytes; a TIFF of a whole 50 MP area is about 200 MB more on the clipboard for nothing.
- **What a toast says**: "Copied area" and the size in pixels; "Couldn't copy the area" where the part couldn't be made.
- **The automation's `picture` step** takes `modifiers`, a timed drag (`ms`), a held press (`hold`) and points of the part on screen (`"of": "shown"`), and says the area and the pointer tool after; the `command` step runs the window's key commands as the palette does (the Zoom tool has no key).

### Measured (debug build, Apple M4 Max)

| File | Area | Made | PNG | Size |
|---|---|---|---|---|
| 50 MP Sony ARW | 576 × 864 | 0.14 s | 0.01 s | under 1 MB |
| 50 MP Sony ARW | 2,880 × 4,320 | 0.16 s | 0.33 s | 16 MB |
| 50 MP Sony ARW | whole, 5,760 × 8,640 | 0.51 s | 1.36 s | 65 MB |
| 50 MP JPEG | 576 × 864 | 0.04 s | 0.01 s | under 1 MB |
| 50 MP JPEG | 2,880 × 4,320 | 0.09 s | 0.24 s | 11 MB |
| 50 MP JPEG | whole | 0.33 s | 1.02 s | 48 MB |

All of it off the main thread. A drag changes the paths of four shape layers and the label's frame, and the bars hear only of an area coming or going, not of each step.

ImageIO's PNG has one setting, its row filter, and no compression level. On a whole 50 MP picture (median of three, debug build): its default took 1.38 s and 65 MB for the RAW, 1.01 s and 48 MB for the JPEG; no filter was slower and larger (1.58 s, 89 MB; 1.16 s, 65 MB); Sub and Up were within 0.1 s either way. The memory the PNG adds is about its own size, beside the picture decoded (about 200 MB at 50 MP). The default stays.

### After the first reviews (2026-12-06)

Opus, Gemini and Fable reviewed the branch; none found a blocker. Fixed:

- **Copy is made one at a time.** Copy asked again for the same area while it is made (a key held, a second press) is that copy; one of another area waits for the one before, whose work can't be stopped once begun and whose result is let go; a RAW's part takes its turn with the loader's RAW renderings. Before, each press began another decode and PNG beside the others.
- **A copy never takes the place of a newer one**: something copied while it is made, it is let go. A viewer closed meanwhile still lands its copy.
- **The toast says the size of the picture put on the clipboard**, which for a RAW whose rendering trims the sensor's edges, or one cut from its embedded JPEG, isn't the header's.
- **"Copying…"** shows past half a second, as Copy Contents' toast does for a slow disk.
- **CMYK and Lab pictures** are rendered to RGB by Core Image, float ones drawn into RGB before the PNG is written; before, the PNG couldn't be written and the copy failed.
- **The area leaves the scroll bars alone** (its room is the clip view's, so a scroll bar kept beside the picture keeps its presses; an overlay one, over the picture, was first excluded while showing, then left to the area, as it says nothing of whether it shows: see "After the second reviews"), **doesn't take the click that brings the window forward**, and **ends a drag** the window losing the keyboard, the view leaving its window, Esc, another file or a turn cuts short, its display link with it.
- **The pointers**: the Zoom tool's says which way a click zooms (a small picture shown as it opens is enlarged by a click, so its pointer is zoom in), set again for each picture; with Select Area on, the picture asks for no open hand under the area's crosshair; during a drag the pointer is the drag's (the closed hand moving, the resize pointer of the handle), its places set again once it ends, not at every step.
- **Empty rects**: the dimming and the edges are drawn only where there is something to draw, an area a few pixels wide on a picture fitted small showing a point wide.
- A duplicate entry in `tools/capture/elements.json`.

Left, with why: a saved Live Text pointer tool shows as None in the pop-up on a Mac whose VisionKit reads no text (it can't run there, and the value is kept unless the pop-up is changed); the PNG's encoding settings (measured, above: nothing worth taking).

### After the second reviews, and Zoom to Area (2026-12-06)

The fixes were reviewed again by the three models: no fault blocked but three that came from the fixes themselves, fixed: the latest copy is known after the viewer is let go (the count is a reference each copy holds); a repeated Copy of the same area is that copy only while the clipboard is unchanged since it began; Select Area chosen where it can't show (an animation, nothing drawn) gives the picture no pointer tool, so it keeps its open hand. Also: a palette picture is cut as stored; a float picture is drawn into RGB before its PNG, as ImageIO writes one as it is but black; an extended-range or input-only space falls back to sRGB, turned in the Viewer too; empty cursor rects are skipped. The overlay scroll bars were left to the area after all: checked in the app, they report full opacity while faded, so excluding them kept a strip along two edges of every zoomed picture from drawing an area. The deinit that invalidated the display link went: the link holds the view, so it never ran while it mattered.

**Zoom to Area** (the owner, 2026-12-06): a double-click inside the area, on a handle too, zooms so the area fills the pane, its shape kept, at its middle; again, the zoom changing nothing on screen, the picture fits; not the zoom chosen. In the area's right-click menu after Copy Area, never in the Picture menu. A setting zooming to an area as it is drawn was weighed and left: it would take the overview away just as the area is checked. Reviewed by Opus and Fable: the toggle back missed an area at the picture's edge, where the place stops short of the area's middle, so it now compares what the zoom changes on screen, not where the area is; a double-click in an area a few points wide hit a handle, so a handle's double-click inside the area is Zoom to Area too.

Left, with why: a float picture is copied at 8 bits (a 16-bit copy would need ImageIO's PNG checked for it, which wrote float black; the owner may want it if float pictures matter); "Copying…" goes and comes back between two copies one after the other (looks only).

### Z and Zoom to Area are one (2026-12-06)

The owner, after trying it: a double-click and Z are one, so **Zoom to Area is a zoom chosen by hand**, as ⌘+ and a pinch are, which Z, a double-click elsewhere, the holds and the faces go to once the area is gone; and **Z with an area drawn is Zoom to Area**, Z again fitting. ⌃Z stays 100% or fit. Drawing, moving, resizing or clearing an area chooses no zoom. A tiny area's 1600% becomes the zoom Z goes to until another is chosen: a limit on what counts was weighed and left, as the bar shows the zoom and any zoom chosen after replaces it.

Reviewed by Opus and Fable, no fault blocking. Fixed: an area already filling the pane with the picture fitted (as wide as the picture where its width decides the fit) zoomed to nothing, so Z, which used to change what shows, did nothing there; Zoom to Area makes the ordinary zoom at its middle then. The Z decision, Help's Z line, the guide's key table and the comments listing what chooses a zoom now say Zoom to Area. Left, with why: the menu's title stays "Zoom to Fit or Last Zoom" while an area is drawn (a title changing with the area would give one command two names across the menus, the palette and Settings); an area nearly the picture's size makes the zoom chosen barely above fit, the other end of the tiny area's 1600%, left for the same reason.

### The open hand over pictures (2026-12-06)

The owner: with no tool, the arrow over a picture said nothing of what a press does. The pointer over a picture is now the open hand whenever no tool claims it, fitted or zoomed, as Capture One shows it; the magnifier stays the Zoom tool's. Other kinds of file keep their views' own pointers, which already say what a press does (the I-beam over text, PDFKit's and Quick Look's own, the player's).

Reviewed by Opus and Fable, no fault blocking. Fixed: the ✕ of a picture among several, inside the picture's corner, would have shown the hand over a control that takes the picture out, as AppKit doesn't clip a view's pointer places under the views over it; the picture's hand now leaves the ✕ out (`PointerRects`), set again as the ✕ comes, goes or moves. Left for the owner to see in the app, as no check here shows the pointer: Live Text's I-beam over text on a fitted picture, which VisionKit sets itself over the picture's hand (the two met before only on a picture zoomed past the pane).

### The hand over the picture alone, and none under Live Text (2026-12-06)

The owner, trying the build: the hand showed over the empty sides of a portrait picture fitted, and Live Text's I-beam showed only now and then. Found: centred in a clip view whose bounds reach past it, the picture's view is given the whole room shown as its visible rect, so its pointer place covered the room around it, the Zoom tool's too; the place is now cut to the picture's bounds, and set again at every zoom, move, layout and picture, as a zoom changes none of the view's own frame. With Live Text on, the picture sets no pointer: VisionKit sets its I-beam itself, and a hand under it contended with it. Other kinds of file were checked against the same rule (only over the content) and needed nothing: their views give their own pointers.
