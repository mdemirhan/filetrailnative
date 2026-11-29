# The Previews view and the viewer for pictures

The Previews view becomes a browser that scrolls like any other view, and the viewer gets what judging a picture needs: RAWs shown at once from their embedded preview and then rendered, zoom to a point, a histogram, exposure warnings, info over the picture and Compare.
The Info panel shows a picture's EXIF after its dates.
The mocks are on the page "File Trail Previews and Viewer" (revision 2), `docs/mocks/previews-and-viewer.html`; this plan follows them.
It goes with [quick-filters.md](quick-filters.md): culling is tag keys and the filter bar in this view and the viewer.
Video stays out, and XMP sidecars wait.

## The Previews view

### What goes

Previews showed 9, 4, 2 or 1 previews at a time because there was no viewer when it was made.
Now the viewer is where one picture is looked at, so these go (the owner, 2026-11-29):

- **One at a time**, with its rules: the file a scroll rests on is selected, arriving by Show Previews selects the file shown, a view put back at one at a time shows the selected file.
- **View ▸ Show Previews' items** (9, 4, 2 and 1 at a Time), their keys in the shortcut table, and the toolbar segment's menu on a press held.
- **The places sharing the pane's height exactly** and **the scroll that settles on a whole row**: the view scrolls, selects and keeps its place as the other views do.

### Size

- **Any size from 64 to 512 pt**, in steps of 8, by the status bar's slider, View ▸ Make Bigger and Make Smaller (⌘+, ⌘-) and a pinch on the trackpad; Default Size (⌘0) gives 160.
  The size is the height of a row in Rows and the side of a place in Grid.
- The count of 9 / 4 / 2 / 1 kept today in each pane, its tab views and folder views is read once as a size (9 as 160, 4 as 256, 2 and 1 as 512), then forgotten.

### Layouts

- **Grid**: square places, each picture whole inside its own, centered, a fixed rhythm.
- **Rows**: every picture at the row's height and its width by its own shape, each row filled to the pane's width by growing its height a little, as Photos and Lightroom's grid lay out; the last row keeps the height chosen.
  Upright and wide pictures waste no room.
  A file without a picture (a document Quick Look draws, a folder) takes its preview's shape, or a square.
- **Rows at first**; chosen in the status bar and View ▸ Layout.

### Captions

- **Two choices**: what they show, None, Name or Details; and where, Under the picture or Over its foot (on a dark fade).
  Details is the name and a second line: the exposure for a picture with EXIF (`1/250 s · f/8 · ISO 100`), otherwise the size and, for a PDF, its pages.
- **Name under at first.**
- In the status bar and View ▸ Captions.

### Kept

- The layout, the captions and where they are, and the size are the pane's, kept with its tab, by tab views and folder views, and at quit, as Icons' size is (the owner, 2026-11-29: "persist them like any other view options").

### On the pictures

- **Format at the top left** (RAW for a camera RAW, HEIC, PDF and the rest by extension), only where the folder has more than one format.
- **Tags at the top right**, as dots.
- **The selection** a ring in the accent.

### Groups

- **Off until chosen**, as in every view (the owner, 2026-11-29).
  Group By gains Date Taken, by day, in every view: a sticky header per day with its count.
  Date Taken is read for the folder on screen, as read-ahead allows, from the picture's EXIF or its file's creation date where it has none.
  It also becomes a sort, Date Taken, and a List column.

### Background behind pictures

- **View ▸ Background Behind Pictures: Window, Neutral Grey, Black** (the owner, 2026-11-29), one setting for the Previews view and the viewer, for the app; also in the toolbar's View Options.
  Neutral grey is 18% grey in light and dark alike, so a picture is judged against the same grey.
  Captions and group titles over grey or black are light.

### Speed

- **Quick Look keeps what it has made on disk; ImageIO doesn't** (the owner, 2026-11-29).
  Quick Look's thumbnails come back from its own disk cache on a second visit, after a quit, and after the app's memory cache let them go; ImageIO reads and decodes the file again each time.
  So the likely split is **Quick Look for previews** (Previews, Icons, the Info panel, the filmstrip), where its cache pays on every return, and **ImageIO for full views** (the viewer, Compare, zoom), where a picture is needed at the display's size or larger, which no thumbnail cache holds anyway, and where a RAW's embedded JPEG and its rendering need ImageIO and Core Image.
- **Measured before anything changes**, cold and warm, since a cache wins only on the second look:
  - **First visit**, nothing cached (a folder never opened, Quick Look's cache for it emptied): time to first previews on screen and until all on screen are in, Quick Look against ImageIO.
  - **Return**, both in the same run (back into the folder after the memory cache let it go) and **after a quit and relaunch**, when only Quick Look's disk cache can answer.
  - On a folder of 2,000 CR3s on the startup disk and on a card, and on one of 2,000 JPEGs and HEICs; with `scripts/stalls.sh` for the main thread's stalls.
  - The numbers go in `docs/records/`.
- **What the numbers decide**: if ImageIO wins the first visit clearly and Quick Look the return, both can serve previews: ImageIO for a picture Quick Look hasn't cached yet, Quick Look once it has (the app can't ask Quick Look whether it has, so this is only worth it if a first request is cheap to make on both). A disk cache of the app's own for ImageIO's thumbnails is the last resort, as it is a store to size, clean and keep in step with the files.
  Quick Look stays for every kind that isn't a picture, whatever is found.
- **Each place shows the picture's average color at once**, kept beside the preview in its cache (three bytes), and the picture fades in over it in a tenth of a second, so scrolling shows color, never empty places.
  No fade with Reduce Motion.
- The rows ahead of and behind the screen are read, as now; the cache's share of memory stays as decided.

## The viewer

### Keys

Plain letters are free while the viewer has the keyboard, as it never filters, except in Edit and the find bar (the owner, 2026-11-29).
Each is a command of the shortcut table under Viewer, so Settings → Shortcuts changes it.
The same keys for every file: a tool that doesn't apply is dimmed in the ⋯ menu and its key beeps.

| Key | Does |
|---|---|
| ← → | Previous and next file, for every kind, after the filter bar's choices (agreed with the filter bar) |
| ↑ ↓, Space, ⇧Space, page keys | Within the file: glide a PDF, a picture or text; ↑ ↓ step a slide |
| ⌥← ⌥→ | The file's sideways movement: five seconds of a movie, a wide or zoomed picture or PDF page moved sideways |
| Z | 100% at the middle, and back to fit; a click zooms at the point clicked, a drag moves a zoomed picture |
| J | A RAW's embedded preview ⇄ the RAW rendered |
| H | Histogram |
| E | Exposure warnings |
| I | Info over the picture |
| C | Compare |
| R, ⇧R | Rotate right and left on screen only (⌘R is Refresh, so Preview's keys can't be used) |
| ⌥1…, ⌘⌫ | Tag keys and Move to Trash, going on to the next picture |
| Esc | Ends Compare first, then closes the viewer |

### Where the tools are

- **The bar** shows the tools' symbols (Histogram, Exposure Warnings, Info, Compare, Filmstrip) only while a picture is shown, each key in its tooltip; text, PDFs and documents keep today's quiet bar (the owner, 2026-11-29).
- **The ⋯ menu** lists every tool with its key for every file, dimmed where it doesn't apply, with Background Behind Pictures and a line saying keys are set in Settings → Shortcuts → Viewer.
- **They remember themselves** for the app: the filmstrip shown at first, histogram, warnings and info hidden.

### RAW: embedded, then rendered

- **The embedded JPEG shows the moment the file is chosen**; Core Image's RAW filter renders the RAW off the main thread, and the picture changes in place.
  The bar's badge says which is shown: "Embedded JPEG" or "RAW", with a spinner while rendering.
- **Setting: RAW files show Embedded, then RAW (default), Embedded only, or RAW only.**
- **The two files on either side are made ahead**, both kinds, so ← and → never wait; a step cancels what is being made for a file left behind.
- **Zoom renders the RAW at 100%** for the part shown, rather than enlarging the embedded JPEG.
- A camera macOS doesn't know: its embedded JPEG is read from the file's own structure where ImageIO refuses it; the RAW badge says "Not supported by macOS". LibRaw waits.

### Tools

- **Histogram**: RGB over the picture's top right, with how much of it is clipped in the shadows and highlights; drawn from what is shown (embedded or RAW).
- **Exposure warnings**: blown highlights in red and blocked shadows in blue, drawn over the picture, following zoom.
- **Info over the picture**: name, camera, lens, exposure, focal length and time taken at the bottom left; tags at the bottom right.
- **Filmstrip**: the folder's files after the filter bar, with their tags, under the picture; a click goes there.
- **Compare** (C): the picture shown stays on the left as the select; ← → step the right one, the candidate, through the folder; zoom, place and rotation move together.
  Tag keys act on the candidate.
  Survey, 2 to 6 pictures side by side, comes later.
- **Rotate for viewing** (R, ⇧R): the picture turns on screen only, kept while the viewer shows it; nothing is written.
- **HDR as HDR**: a gain map or a ProRAW drawn with the display's extra brightness where the display has it.
- **Full screen** is the system's (⌃⌘F): the bars hide until the pointer nears them; the keys stay.

## Later

- **The viewer's bar is customizable** (the owner, 2026-11-29): "Customize Viewer Toolbar…", a sheet like the window's Customize Toolbar (drag items in and out, Restore Default), one arrangement for every viewer, items that don't apply to the file shown hidden.
  AppKit's palette works only for an `NSToolbar`, which lives in the window's title bar, so the sheet is the app's own.
  First the bar takes a toolbar's look, smaller, with its look kept apart from its items so another look can be tried without touching them.

## The Info panel

- **The item's own section (Image, Movie, Sound, Document…) comes after Dates**, before Sharing & Permissions, for every kind (agreed with the filter bar).
- **Image's rows**: Dimensions, Color, then Camera, Lens, Focal Length (with its 35 mm equivalent), Exposure (shutter, aperture, ISO), Compensation, Mode, Metering, White Balance, Flash, Taken, Location, and Previews (what the file holds: "Embedded JPEG 8192 × 5464 · RAW").
  Each row only where the picture has it.
- **All Metadata…** at the section's end opens every EXIF, TIFF, GPS and IPTC field ImageIO reads, grouped, each with its Copy.

## Decisions to write

When it is built, in `docs/decisions/views.md`: "Previews is the fourth view" rewritten (sizes, layouts, captions, what went, kept like other options), the background, Date Taken as a sort, group and column, the viewer's picture tools and keys, RAW embedded then rendered, Compare, rotation for viewing, the Info panel's order and Image rows; the "Dropped" line under Previews updated.
In `docs/decisions/windows-and-panes.md`: the keys that differ from Finder's (← → in the viewer, the viewer's letters), Show Previews' items removed.

## Order of work

1. **Previews' model**: size, layout, captions and their place as the pane's options, saved and restored with tabs, tab views, folder views and at quit; the old count read once as a size. One at a time and Show Previews' items removed.
2. **Layouts**: Grid and Rows in `PreviewGridGeometry`, captions under and over, badges and tags, ordinary scrolling and keeping place in `PreviewsViewController`.
3. **Background Behind Pictures** for Previews and the viewer.
4. **Date Taken**: read for the folder on screen; sort, group by day and List column.
5. **Measure Quick Look against ImageIO** for previews, cold, on return and after a relaunch, as above; the average color kept with each preview whichever makes it; ImageIO used for previews only where the numbers say, the numbers in `docs/records/`. ImageIO for full views goes ahead with step 7.
6. **The viewer's keys**: ← → for every kind, ⌥← ⌥→ sideways, the letter commands under Viewer in the shortcut table, the ⋯ menu.
7. **RAW in the viewer**: embedded then rendered, the setting, the files on either side made ahead, 100% rendered.
8. **Tools**: histogram, exposure warnings, info, filmstrip, rotation, HDR.
9. **Compare.**
10. **Info**: the section's place, Image's rows, All Metadata….
