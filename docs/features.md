# Everything File Trail does

The [README](../README.md) has the highlights.
This page is the complete reference by area, a line or two per capability.
How to use File Trail, with pictures, is in [the guide](https://mdemirhan.github.io/filetrailnative/) (Help ▸ File Trail Help); the app's own Quick Reference (Help ▸ Quick Reference) lists every shortcut, including the ones you changed.

- [Getting around](#getting-around)
- [Tabs, panes, windows and saved views](#tabs-panes-windows-and-saved-views)
- [Search and filtering](#search-and-filtering)
- [Copying, moving and undoing](#copying-moving-and-undoing)
- [Renaming](#renaming)
- [Archives and images](#archives-and-images)
- [Views](#views)
- [The Viewer](#the-viewer)
- [Sizes and information](#sizes-and-information)
- [Keyboard and commands](#keyboard-and-commands)
- [Looks and settings](#looks-and-settings)
- [With the rest of the Mac](#with-the-rest-of-the-mac)

## Getting around

### Folder tree and sidebar

- **A real folder tree** beside the file list: expand any folder's disclosure triangle to look inside without leaving where you are, or root the tree to a single folder while you work inside it.
  `⇧⌘H` returns to Home.
- **Type to filter the tree**, as in the file list: the folders whose names match, Fuzzy or Contains (each tab keeps its choice), each with the folders above it, and the way to the folder you're in.
  It looks behind "N more" too, but never inside folded rows; nothing opens until you press Space, Return or `→`, and `Esc` ends it where you are.
- **Folder tree options**, toggled independently from the bar at the tree's foot, View ▸ Folder Tree, or the toolbar:
  - Fold branches you have left into a single row with a shortcut back to where you were.
  - Shorten folders with many subfolders to the ones near your current path.
  - Keep parent folders pinned at the top as you scroll.
  - Show a pointer back to the current folder when it scrolls out of sight.
  - Expand a folder with a single click.
  - Show Favorites and Locations in their own section above the tree, or at its top.
  - A click or keyboard step in the tree waits to fold or shorten anything until your pointer or keyboard leaves the tree, so rows never jump under the cursor.
- **Favorites** above the tree, reordered by dragging, each with an icon of your choice from the system's symbols (right-click ▸ *Change Icon…*, found by a word for it).
- **Locations**: Home, Macintosh HD, external disks and disk images with an Eject button, mounted servers, and the Trash.

### Jumping and history

- **Go To (`⌘K`)** lists the folders you visit most frequently alongside your Favorites, matching from a few letters, and finds the folders inside the one you're in by name too.
  Start with `/` or `~` to enter a path directly, with Tab completion.
- **The path bar**: click any segment to jump there, click a `›` separator to list sibling folders at that level, or double-click the bar to type a path with live suggestions like Go To.
- **Back and Forward** keep multi-step history: press and hold either button to pick from the folders it leads to.
- **The Go menu** includes Home, Documents, Desktop, Downloads, Library, Macintosh HD, Applications, and the Trash, matching Finder, each customizable in Shortcuts.
- **Live folder updates**: files added, renamed, or removed by other apps appear as they happen.

## Tabs, panes, windows and saved views

<p align="center">
  <img src="screenshots/icon-view-tabs.png" alt="A folder of photos in Icons view with a marquee selection box over ten items, inside a window with three tabs" width="900">
</p>

### Tabs and dual panes

- **Tabs**, up to 25 per window, each keeping its own folder, history, folder tree, view, sort order, and search.
  `⇧⌘T` reopens the last closed tab as you left it.
- **Two panes** in any tab (`⌘\`), each with its own folder, history, view, filter, and search.
  `F5` copies the selection to the other pane and `F6` moves it;
  `⌥⌘↓` opens the selected folder in the other pane, or shows the selected file there in the Viewer, and `⌘U` swaps the two panes.
- **Duplicate Pane**, in the View menu and available as a toolbar button (with no key to begin with; one can be given in Settings → Shortcuts), opens a copy of the active pane beside it with the same folder, view, and history, replacing the other pane if two are already open.
- **Working across panes**: `Tab` cycles through the folder tree, left pane, and right pane;
  `⌥`-click a folder in the tree to open it in the other pane;
  drag files straight across;
  right-click for the *Other Pane* submenu (or *Open in Other Pane* in a single-pane tab).
  Showing hidden files applies to both panes of a tab together.
- **Active-pane indicator**: a thin line along the top of the active pane stays bright while the pane has keyboard focus and dims when the sidebar or search field does.
- **Closing panes and tabs**: `⌘W` closes the active pane when a tab has two, or closes the tab when it has one;
  `⌥⌘W` closes the entire tab with both panes.
  `⌘\` brings a closed pane back as it was.
- **Windows**, each with its own tabs: break a tab out into its own window, or merge all windows back into one.

### Saved views and session restore

- **Tab views**: save any chosen parts of a tab under a name — for example, two panes with List on the left and Preview Grid on the right, with or without their folders — and apply it to any tab from Layout or `⌥⌘1` to `⌥⌘5`.
  A tab view can also preserve the settings of every view (not only the active one), each view's on its own, and how search results display; a pane can start in the Viewer, closing to the view you choose.
  Unchecked attributes stay as the target tab already has them.
  Any tab view can be set as the default for new tabs.
- **Window views**: save a multi-tab window where each tab opens with a tab view, optionally keeping window size and panels.
  Layout opens a window view in a new window, or with `⌥` in place of the current window;
  the first five can be given keys in Settings → Shortcuts.
  The Views window manages folder views, tab views, and window views in one place to reorder, rename, edit, or delete them.
- **Restore on launch**: optionally reopen your windows, tabs, and panes right where you left off.

## Search and filtering

<p align="center">
  <img src="screenshots/search-groups.png" alt="Search results for trip in a project, grouped under the relative folder each result lives in: app › src › components, app › src › pages, and app › tests" width="900">
</p>

### Disk-walking search

- **Search as you type**, walking the disk directly under the current folder by filename or full path, in plain text, glob, or regular expression mode.
  One click widens the scope to Home or the whole startup disk.
- **Plain text matching** ignores case and accents: `resume` finds `Résumé`.
- **Search options**: include hidden files and skip `.git` directories with a single click.
- **Structured conditions** typed directly in the search field, tinted as you type, alongside a filename or on their own (`kind:pdf size:>10mb modified:week`):
  - **Kind & type**: `kind:pdf` (matching the Kind column), `category:code` (broad Category groups), `ext:docx`, `ext:none` (no extension).
  - **Size & dates**: `size:>10mb`, `modified:7d`, `created:`, `added:`, `opened:`.
    A bare size matches to its last digit (`1mb` covers 1 MB up to 2 MB), `>=` and `<=` are inclusive (`size:>=1mb`, `modified:>=2026-03`), `7d` means within the last seven days, and `>7d` means older than seven days.
  - **Tags & attributes**: `tag:red`, `color:red` (tag color regardless of name), `owner:me` (or username/UID), `perm:755` (numeric or symbolic with `?` wildcards like `?5?` or `???r-x???`), `from:github.com` (download origin).
  - **State flags**: `is:` and `not:` accept `file`, `folder`, `alias`, `link`, `hidden`, `locked`, `readonly`, `executable`, `empty`, `tagged`, `cloud` (not downloaded from iCloud or another cloud provider — matching never triggers a download), `downloaded`, and `broken` (broken symlink or alias).
  - **Directory pruning**: `skip:node_modules` excludes matching folders case-insensitively anywhere in the tree.
  - **Logic & quoting**: spaces require all terms, commas give alternatives (`tag:red tag:blue` vs. `tag:red,blue`), `!` negates (`kind:!pdf`, `!draft`), and double quotes preserve spaces (`"annual report"`, `tag:"To Do"`).
- **Suggestions and Advanced Search**: a dropdown under the search field suggests keywords, values, and Syntax Help, and the magnifier menu lists every condition.
  The search field widens to 380 pt while focused, and wider still for long queries.
  **Advanced Search… (`⌥⌘F`)** opens a larger sheet that explains how the query reads and lets you click conditions in.

<p align="center">
  <img src="screenshots/advanced-search.png" alt="The Advanced Search sheet showing a multi-condition query (ext:jsx,js modified:30d skip:node_modules) with syntax tinting, a plain-English breakdown, and clickable condition chips" width="900">
</p>
- **Cheap-first evaluation**: metadata not present in a directory listing is read only for items that passed earlier checks, cheapest first, without ever opening file contents.
  Results narrow after a short pause in typing rather than on every keystroke.

### Working with search results

- **Group and sort results** by folder, name, kind, category, date, size, or tag.
  Dates, sizes, and tags are read in the background whenever results are grouped or sorted by them.
- **Results in any view**, keeping their own columns, sizes, and sort order per pane separate from normal folders, plus a built-in filter field to trim results by name or folder without re-searching.
  Search stops at 50,000 results.
- **Independent per-tab searches**: each tab keeps its own search running in the background while you work elsewhere, and Go ▸ Show Last Search Results brings back the previous result set.
- **Stable results**: items you move away or delete leave the list, items you rename stay in place, and external additions show a *Search Again* prompt instead of resetting your list unexpectedly.

### Filtering the current folder

- **Type to filter** right in any file list — no field to click first.
  **Fuzzy** keeps names containing your letters in order with matches highlighted;
  **Contains** matches substrings side by side.
  Backspace edits what you typed, Space still opens the Viewer and `⇧Space` types a space (Space types directly if unassigned in Settings), `Esc` restores the full list, and `⌘F` turns your typed filter into a subfolder search.
- **The Filter Bar (`⇧⌘F`, or the toolbar funnel)** narrows by tags, rating (where the folder has pictures: "★★★ or More", Unrated, Rejected), category, date, and extension — multiple selections per menu, each showing the live count of items it would leave — plus saved name filters (including exclusions).
  Active filter choices follow you across folders, persist across quits, and are captured by tab views;
  hiding the bar pauses filtering while remembering your selections for when you open it again.

## Copying, moving and undoing

### Cut, copy, gather and paste

- **True cut, copy, and paste** (`⌘X`, `⌘C`, `⌘V`) across tabs and windows.
  Cut and copied items stay visually marked, and a toolbar button counts and lists them.
- **Gather across multiple folders**: *Add to Copied Items* (`⌃⌘C`) and *Add to Cut Items* (`⌃⌘X`) append to the clipboard instead of replacing it.
  One `⌘V` copies the copied items and moves the cut ones together in a single Undo step;
  *Move Items Here* (`⌥⌘V`) moves everything on the clipboard regardless of how it was added.
  The clipboard popover (the toolbar's Clipboard button) separates cuts from copies and switches any item's mode with a click.
  Name collisions are resolved as you add the second item (keep both under a distinct paste name, replace with the new item, or skip adding it), and a gathered clipboard replaced by a normal Copy or Cut can be restored.
- **Clipboard hygiene**: a paste that moves items clears everything it pasted (copies included), leaving only skipped or failed items so you can retry.
  Items renamed or moved inside File Trail stay tracked on the clipboard;
  items deleted or moved externally come off with a notice.
- **Dedicated file clipboard**: File Trail's file clipboard stays inside File Trail so it can track cut state, renames, and gathered batches;
  drag and drop to move files between File Trail and other apps.

### Paste as File and Copy Contents

- **Paste as File (`⇧⌘V`)** saves an image or text copied in another app (such as a screenshot or snippet) as a new file in the folder on screen and opens its name for editing.
- **Paste as File into a specific folder**: right-click a single folder in the file list, a folder tree row, or a Favorite and choose *Paste Image as File into Folder* or *Paste Text as File into Folder* (under *Paste into Folder*; omitted in search results, the Trash, aliases, and packages).
  If that folder is not shown in a pane, the window stays where it is and a toast reports where the file was saved with a *Show* button;
  `⇧⌘V` always writes into the folder on screen regardless of selection.
- **Format preservation and safety**: Paste as File keeps PNG, JPEG, HEIC, and GIF in their original format (TIFF-only images save as PNG), prefers text when a copy carries both image and text, and prompts before writing content marked private by a password manager.
- **Copy Contents (`⇧⌘C`)** places a selected file's image (up to 100 MB) or text (up to 10 MB) onto the system clipboard for other apps.
  It asks before copying files likely to hold secrets (such as `.env` or private SSH keys) and marks them concealed for clipboard history managers.

### Conflicts, safety and Undo

- **Clear conflict resolution**: before overwriting anything, choose *Skip*, *Keep Both*, *Replace*, *Merge*, or *Add Missing* (copies only items the destination lacks), per item or applied to all conflicts.
  Every replaced item goes to the Trash rather than being destroyed.
- **Replace Older**: updates a backup cleanly by merging matching folders and replacing only files newer than the destination's.
  Offered on APFS, HFS+, exFAT, and SMB (omitted on FAT, whose timestamps can drift by an hour).
- **Safe writes**: cross-disk moves verify each copy and sync to disk before removing the original, and a Replace interrupted by a quit or crash resumes cleanly on next launch.
- **Undo and Redo (`⌘Z`, `⇧⌘Z`)** cover renames, moves, copies, folder merges, tags, Move to Trash, New Folder, New Folder with Selection, Compress, Extract, Convert Images, and Paste as File, one step at a time.
  An optional toolbar button lists the undo stack.
  An irreversible step (such as Empty Trash or a cross-disk move) never truncates the stack: Undo notifies you once why that step cannot be undone, then continues to earlier operations.

### Everyday file actions

- **Standard Finder commands**: *Move To* (with a fuzzy folder picker), *Duplicate*, *New Folder*, *New Folder with Selection* (`⌃⌘N`), *Move to Trash* (`⌘⌫`), *Delete Immediately…* (`⌥⌘⌫`), and *Empty Trash…* (`⇧⌘⌫`).
- **Create missing destinations on the fly**: typing a nonexistent path in *Move To* or *Extract To* creates the folder after a second Return, undone separately from the move.
- **New File and Templates**: create an empty text file or start from any file in your Templates folder (right-click a file and choose *Save as Template*, or open File ▸ New File ▸ Open Templates Folder);
  the new file opens inline for naming.
- **Drag and drop** inside File Trail and with Finder or other apps in both directions, following Finder's rules: `⌥` copies, `⌘` moves, and hovering over a folder springs it open.

## Renaming

- **Inline single rename** with `F2` (or Return if enabled in Settings);
  the edit field expands to fit long filenames as you type.
- **Batch rename** for multiple selected items: Replace Text, Add Text, Format (counters, custom text, or dates), and Change Case, with a live before-and-after preview of every filename.
- **Regular expressions, Date Taken, and presets**: Find and Replace supports regex, photos can be named using the date they were taken, and recurring rename rules can be saved as presets.
- **Collision rules**: when a target name already exists, choose whether to add a number, skip colliding items, or cancel the batch.

## Archives and images

- **Compress** creates a Finder-compatible zip beside the selection, preserving macOS extended attributes and resource forks in `__MACOSX`.
- **Extract and Extract To**: unpacks zip, tar (plain, gzip, bzip2, or xz), 7z, RAR, xar, and single files compressed with gzip, bzip2, or xz right inside File Trail.
  Opening an archive extracts it in place and reveals the output without launching another app.
  Single-item archives extract that item directly;
  multi-item archives extract into a folder named after the archive.
- **Encodings and security**: non-UTF-8 zip filenames (such as Windows zips from Japanese, Chinese, Korean, or Western European systems) are decoded automatically, internet quarantine attributes are preserved on everything extracted, and password-protected archives notify you and name Archive Utility.
- **Convert Images**: batch-convert selected images to JPEG, HEIC, PNG, TIFF, or AVIF, at Actual Size or scaled down (longest side, percentage, or custom width and height — never upscaled), with options to keep or strip metadata and GPS location, saved beside the originals or into another folder you choose.
  Converted copies are saved beside the originals (numbered if needed) without modifying originals;
  transparent images converted to JPEG receive a white background, and animated images export their first frame.
- **Cancelable and undoable**: compression, extraction, and image conversion can all be stopped mid-way and reversed with a single `⌘Z`.

## Views

### File views and folder views

<p align="center">
  <img src="screenshots/folder-view.png" alt="A project folder in List view grouped by Date Modified under Today, Yesterday, Previous 7 Days, and Previous 30 Days, with the Folder View Options popover open" width="900">
</p>

- **Icons** displays Quick Look previews for photos, PDFs, and documents at your chosen size.
  Settings → Previews toggles previews on or off by file kind so code or text files can show plain icons instead.
- **List** includes Name, Date Modified, Size, and Kind by default, plus optional Category, Date Created, Date Added, Date Last Opened, Date Taken, and Permissions columns.
  Right-click any header (or open View ▸ Columns) to toggle columns, drag headers to reorder them, and resize widths independently per pane.
- **Compact List** packs large folders into multi-column lists of names.
- **Viewer (`⌘6`)** shows the selected file large over a filmstrip of the folder, as a sixth view: see [The Viewer](#the-viewer).
- **Continuous sizing**: adjust icon size, Compact List column width, or preview scale per pane with the status bar slider or `⌘+`, `⌘−`, and `⌘0`.
- **Per-folder views (`⌘J`)**: give any folder its own view, sort order, grouping, and each view's own options, each kept on its own (the icon size, the List's columns, the Compact List's width, each preview view's size, captions, background and sidecars, and the Viewer's background, sidecars, Read or Edit and picture tools) — for itself or for all subfolders inside it — without writing hidden files into your folders.
  Each view's options show a view at a time under its icon, with a check on each view the folder keeps and a dash on one it keeps some of; each line of a preview view's or the Viewer's options has a checkbox of its own, so a folder can keep just the Viewer's background, just its picture tools or just how RAW files show; a folder that opens in the Viewer says which view it closes to, and closing its Viewer is no change to save; ⌘6 from another view closes back to that view.
  Edits preview immediately and save only when you choose Save (or Layout ▸ Update Folder View).
  A small status-bar icon indicates when a folder has a custom view and opens its options;
  Layout ▸ Manage Folder Views… lists, opens, and clears saved folder views.

### Photo browsing: Preview Grid and Preview Rows

<p align="center">
  <img src="screenshots/preview-grid.png" alt="A folder of photos in Preview Grid view, each showing its filename and shutter speed, aperture, and ISO underneath, with one selected" width="900">
</p>

- **Preview Grid (`⌘4`) and Preview Rows (`⌘5`)** let you browse pictures at any size from 64 to 512 pt via the slider, `⌘+` / `⌘−`, or trackpad pinch.
  **Preview Grid** places each item in a uniform square with captions for fast picking;
  **Preview Rows** keeps every picture uncropped in its natural aspect ratio, filling edge-to-edge rows like Photos.
  Each mode remembers its own size, captions, background, and sidecar preference;
  View ▸ Switch Preview Grid and Rows toggles between them.
- **Captions and badges**: show None, Name, or Details (exposure settings `1/250 s · f/8 · ISO 100` for photos, or size and page count for PDFs), placed under or overlaid at the foot of each thumbnail.
  Mixed-format folders display format badges (RAW, HEIC, PDF, etc.), and Finder tags appear as colored dots.
- **Fast loading and disk cache**: each tile displays the picture's average color immediately and fades the image in over it.
  Photos and camera RAWs (via their embedded JPEG) are read directly and cached on disk (1 GB by default, or up to 2 GB with *Use more memory, disk and processor for speed* in Settings → General), so revisited folders appear instantly even after relaunch.
  Documents, videos, and cloud-only files display Quick Look previews.
- **Background Behind Pictures** (View menu, status-bar options, toolbar view menu): choose Window, neutral 18% grey, or black per preview mode;
  the Viewer has its own.
- **Sidecar Files** (View menu and status-bar options): in Preview Grid, Preview Rows and the Viewer's filmstrip, each with its own choice, display editor sidecars (XMP, Lightroom's ACR, AAE, and related formats) as separate files or fold them into their paired photos.
  Folded photos display an XMP badge and automatically carry their sidecars when copied, moved, renamed, or moved to the Trash.
  A sidecar shared by a RAW and its JPEG stays with whichever is left: moving or renaming only one of them gives it a copy, and moving one to the Trash leaves the sidecar with the other.
  Search results have their own choice: folded, each picture found takes its sidecars, found by the search's walk though it didn't match them.
- **Ratings from Lightroom, Capture One, Bridge and others**: the stars and rejections written in a photo's XMP (its sidecar or its own) show at each picture's bottom left in Preview Grid and Rows, in the viewer's bar, Compare's captions and the info over a picture; labels, keywords, title, caption, creator and copyright are in the Info panel's Rating & Keywords. They are read, never written.
- **Several at once**: select several items and the Viewer shows them side by side, up to twelve, laid out in balanced rows so the smallest picture is as large as it can be; past twelve, the last place says "and N more…" and turns the page. Pictures are drawn, PDFs, documents and movies show their preview, folders and apps their icon. The arrows and a click choose the lead, `⌫` or a place's ✕ takes one out of the selection (the rest slide to fill the room), and the tag keys, `⌘⌫` and the menus act on everything selected, as in a list. The zoom (`⌘+`, `⌘−`, `⌘0`, `⌘9`, `Z`) zooms them together with Sync Pictures on, and Exposure Warnings, Focus Peaking, the focus point, Scores and `J` show on every picture.
- **Sync Pictures (`L`)**: on at first, zooming or moving one picture shown together zooms or moves the others too, in Compare and with several shown; off, each moves alone. Option does the other way for one click or drag.
- **Zoom to Next Face or Subject (`⇧Z`) and Previous (`⌥⇧Z`)**: the eyes of each face in turn, round and round, at the zoom the picture has (fitted, the zoom last chosen in the pane), found on the Mac by Vision; a picture with no face goes to its subjects instead, the largest first, outlined while zoomed, the status bar saying "Subject 1 of 2 · no faces". In Compare and with several shown, with Sync Pictures on, every picture goes round its own faces in step, one press at a time.
- **Focus Peaking (`⌃P`)**: the edges in focus marked in green over the picture, at any zoom.
- **Focus Point (`A`)**: yellow brackets where the camera focused, as Sony's ARWs and JPEGs, Canon's CR2s and JPEGs and iPhones record it (read from the file's header, never its pixels); the status bar says when a file records none, or comes from a camera whose point isn't read (Nikon, Fuji, Canon's CR3). **Zoom to Focus Point (`⇧A`)** zooms there at the zoom `Z` uses, every picture to its own in Compare and with several shown.
- **Scores (`Q`)**: how sharp a picture is where it matters (across the eyes of its largest face, else where the camera focused), its faces with their quality and the ones with an eye closed in orange, and its quality as Vision rates it, worked out on the Mac for the pictures on screen only, once each, four at a time: a panel at the top right, one line on each picture with several shown, and "Sharper" on the sharper of Compare's two.
- **Pointer tools, one at a time**: what a click on a picture does. With none, a click only selects and a double-click zooms. The **Zoom Tool** zooms with a single click, as `Z` does. **Select Area (`M`)** draws an area on the picture, with its size in the picture's own pixels shown beside it, to move and resize by its handles; `⌘C` (or Copy Area in its right-click menu) copies that part of the file at its full resolution, not the screen's, turned as it shows; a double-click inside the area, `Z` or Zoom to Area zooms so it fills the pane, and that zoom becomes the one `Z` goes to afterwards; `⌘A` makes the whole picture the area, choosing Select Area first. **Live Text** selects the text in the picture. Each pane keeps its pointer tool, and Folder View Options and Tab View Options have a Pointer Tool line.
- **Live Text (`T`)**: the text in the picture shown is found on the Mac, every line outlined, to select with a drag, or all of it with ⌘A, and copy with ⌘C; its dates, addresses, phone numbers and links are clicked for their actions. Nothing leaves the Mac: no Look Up, no Translate. One picture shown alone, not over several or in Compare; nothing is analyzed while it is off.
- **Other apps' sidecars**: RawTherapee's rank and label, the app a Photos, DxO, ON1, Capture One or Camera Raw file says edited a picture, and a drone movie's place from its flight log.
- **RAWs turned in Lightroom or Bridge show turned** everywhere: the turn their sidecar records takes the place of the camera's, in the previews, the viewer, the Icons view and the filmstrip.

### Grouping, sorting and tags

- **Grouping in every view**: group by name, dates (including **Date Taken** by day with item counts), size, kind, category, or tag, with items sorted inside each group and an option to reverse group order.
  Search results can group by folder too, and folder views remember grouping.
- **Sorting**: sort by name, Date Modified, Date Created, Date Last Opened, Date Added, Date Taken, size, kind, or tags, with optional *Folders First* and hidden files toggled on `⇧⌘.`.
- **Locale-aware names and dates**: names sort naturally according to your language (`file2` before `file10`), macOS document packages (such as Keynote files) appear as single items, and recent dates read naturally ("24 min ago", "Yesterday, 6:03 PM").
- **Finder tags**: shown as colored dots, by name in the Tags column, in tooltips, and in the Info panel.
  Assign tag colors from the File or right-click menu, or open **Tags…** to apply or remove any named tag on your Mac (with mixed-state dashes across multi-selections).
- **Tag keys**: `⌥1` to `⌥5` put Red, Orange, Yellow, Green and Blue on the selection from the start, and `⌥0` removes all tags; change the five tags and their keys in Settings → Shortcuts → Tags, where *Tags…* and *Remove All Tags* take their keys too.
  Pressing a tag key adds that tag to any selected item that lacks it (never un-tagging) in one Undo step, in every view, the Viewer's too however many items it shows.
  *Remove All Tags* in the File menu clears tags the same way with its own shortcut.
  Each tag key and *Remove All Tags* can also take a viewer-only key on the same row, a plain letter too, and *Show Next File After a Tag Key* advances automatically after each press.

## The Viewer

### A sixth view

- **The Viewer (`⌘6`, View ▸ as Viewer, or the toolbar's view control)** is a way of showing a folder, as Icons and List are: the selected file large, the folder's items in a filmstrip under it, and one selection, the same in every view.
  Switch to another view (`⌘1`–`⌘5`) and the selection is still there; a folder, a tab view or a window view can keep the Viewer, so a shoot's folder opens in it.
  It works over search results too.
- **A quick look with `Space`**: `Space` (Open in Viewer), and Return or a double-click set to Show in Viewer, show the selection in the Viewer without changing the pane's or the folder's view, and `Esc` goes back to the view you were in.
  Quick Look stays on `⌘Y` (or give `Space` to Quick Look in Settings → Shortcuts).
- **Selecting is looking**: `→` and `←` select the next and previous item, of any kind, folders too, as in every view; `⇧→` and `⇧←` extend the selection, over text being read too; with several selected, they show together and the arrows move among them ("3 of 12 selected"). With nothing selected the Viewer says so, and `→` shows the first item.
  `Esc` goes back a step at a time (a find bar, Edit, Compare, then the view before), and Back and Forward go between folders, as in every view.
- **`⌘A` selects what is in front**: with one file shown, all of its text, a PDF's, a document's, the text Live Text found in a picture, or the whole picture as Select Area's area, ready for `⌘C`; with several shown together, or nothing selected, every item in the filmstrip. Over a movie, a sound or a folder's card there is nothing to select.
- **The filmstrip is the list**: the same items in the same order, after your filters, hidden files and sidecars, the selection ringed.
  Click, `⌘`-click and `⇧`-click select as in a list (a click on one of several selected selects it alone); folders are in it too, and a folder selected shows a card with how many items it holds and Open, which goes inside, staying in the Viewer.
  Going to another folder (the tree, the path bar, Back, a favorite) keeps the Viewer.
- **Commands act on the selection, as in a list**: Rename (in a dialog), Duplicate, tags, Move to Trash, Copy, Share, Get Info; Paste and New Folder go into the folder shown; Sort By, Hidden Files and folder views work; Reveal in Folder goes back to the view before with the item selected.
  With several shown, and in Compare, they act on everything selected.
- **The status bar is every view's**: the selection's count and size on the right; on the left, what the item on screen is (a picture's size and zoom, a PDF's page, a text's line and format).
- **Right-click menus are the list's**: on the filmstrip, for what is selected (or the item right-clicked, selected first), and the folder's menu on its empty part; on the large area, for the file shown, with Rotate, Compare's moves, and a text's or a PDF's own items above them.
- **Drag and drop**: drag from the filmstrip to move or copy what is selected; drop files on the Viewer to put them in the folder shown, or on a folder in the filmstrip or a folder's card to put them in that folder.
- **Filters in the Viewer**: the Filter Bar (`⇧⌘F`) narrows the filmstrip as it narrows a list, and a name typed in another view shows in the bar, with an ✕ to clear it and + to keep it as a filter.
  Letters in the Viewer are its tools, so typing doesn't filter there.
- **Its own background and sidecars**: View ▸ Background Behind Pictures (Window, neutral grey, black) and Sidecar Files (folded into their pictures at first) are the Viewer's own, kept with each pane, by a folder's view (the Viewer's options in Folder View Options, in any view, which keeps Read or Edit, the picture tools, the pointer tool and how RAW files show too, each line on its own) and by a tab view (the Viewer's options in Tab View Options). A look with Space shows them too, whatever view it's over. The status bar's options button has them too, as in Preview Grid and Rows. The folder view's symbol stays at the right of the status bar in the Viewer, with its dot when a change made there waits for Save.

### Two panes: Follow and Open in Other Pane

- **Open in Other Pane (`⌥⌘↓`)** shows the selected file in the other pane's Viewer, opening a second pane if there is only one.
- **Follow**: a Viewer in the other pane, with Follow on in its bar, shows what this pane selects as you move through the list, going to its folder if needed, including while editing (asking before leaving unsaved changes).
  One pane follows the other at a time.
  Tab views and relaunches keep it.

### Code, Markdown, PDFs and documents

<p align="center">
  <img src="screenshots/markdown-pane.png" alt="A project folder on the left with README.md selected, and the right pane rendering the Markdown with headings, bullet points, a table, and numbered steps" width="900">
</p>

- **Syntax-highlighted code and in-place editing**: highlights nearly 80 languages and formats, including embedded scripts/styles inside HTML, Vue, Svelte, and Markdown code blocks.
  Switch between Read and Edit (`⌘S` saves), with smooth arrow-key scrolling in Read mode, `⌘↑` and `⌘↓` to the top and the end, and prompts before discarding unsaved edits.
- **Rendered Markdown**: links jump directly to local files (selected in the Viewer) and heading anchors, folders, or web pages in your browser.
  Scroll with arrows, Space, or page keys;
  press Return to jump into Edit mode at your reading line, and `Esc` to return to the preview at the same spot.
  Local images render inline;
  remote web images are never fetched for privacy and display their alt description instead.
- **PDFs, Office documents, presentations and media**: keyboard-ready immediately on open, with smooth scrolling, `↑`/`↓` for presentation slides, `⌥←`/`⌥→` for panning wide pages or seeking five seconds in audio/video, `Space` to play/pause media, Go to Page (`⌥⌘G`), zoom (`⌘+`, `⌘−`, `⌘0`), and Zoom to Fit (`⌘9`, carried across stepped files).
  `⌘F` searches with highlighted matches in text, PDFs, Word, Excel, OpenDocument, RTF (rendered formatted), and Markdown previews, and text can be selected and copied from PDFs, Word files, and spreadsheets.
- **Action cards for non-previewable items**: apps, installers, disk images, archives, web links, and aliases show their icon, metadata, key detail (app version, URL, or alias target), and a primary action button (*Open*, *Mount*, *Extract*, *Show Original*).
  `⌘O` opens the selected file in its default app.
- **Double-click behavior**: double-clicking a picture in Preview Grid or Rows opens it in the Viewer;
  Settings → Files → Opening Files configures double-click and Return per view kind, and `⌥`-double-click triggers the alternate action once.
- **Viewer bar and menus**: Read/Edit toggle, Save, Follow, a Picture menu for pictures, and a `⋯` menu for Find, zoom, language override, independent Light/Dark appearance with three themes each, text size, line wrapping, and line numbers; right-click the bar to choose its buttons.

### Picture viewer and RAW culling

<p align="center">
  <img src="screenshots/picture-viewer.png" alt="A photo of Milford Sound in the picture viewer on black, with its RGB histogram at the top right, camera, lens, and exposure at the bottom left, and the folder's filmstrip underneath" width="900">
</p>

- **Zero-lag stepping and preloading**: `→` and `←` move through a folder's pictures (respecting active filters) while adjacent files prepare in advance on either side.
- **Instant RAW pipeline**: camera RAW files show their embedded JPEG immediately, then swap in the Core Image RAW render once ready;
  `J` (*Embedded JPEG* in the Picture menu, ticked while it shows) switches the picture shown between them, and RAW Files in the Picture menu chooses what the pane's RAWs show: *Embedded JPEG, Then RAW*, *Embedded JPEG Only*, or *RAW Only*.
  RAWs from cameras macOS does not yet decode still display their embedded JPEG.
- **Saved edits and Auto-Adjust for RAWs**: under RAW Files in the Picture menu, *Use Saved Edits* renders a RAW with the edits Lightroom, Camera Raw or Capture One saved for it (a Capture One session's settings file first, else an XMP sidecar or a DNG's own settings), an estimate of its look in that app: exposure, white balance, tone, curves, color, texture and clarity, sharpening and noise reduction, vignette, but no crop, straightening or local adjustments.
  *Auto-Adjust* renders a RAW with no saved edits applied with Core Image's automatic adjustment.
  Both are off at first, each pane's own, kept by tab views and folder views; the badge says *RAW · Edits* or *RAW · Auto*, and the picture changes once, from its embedded JPEG to the adjusted RAW.
  Each can have a button on the viewer's bar, after *Embedded JPEG*'s: tick it in Show in Toolbar (right-click the bar, or ⋯ ▸ Toolbar).
- **Single-key photography tools** (all customizable in Settings → Shortcuts → Viewer):
  - `Z`: toggle between fit and the zoom last chosen in the pane (100% until another is chosen), or the area drawn with Select Area, at the place last zoomed to (the middle at first); double-click a point to zoom there (Shift-double-click for 100%) and drag to pan; hold the mouse on the photo for a loupe at that zoom that follows the pointer and springs back when let go; `⌃Z` toggles 100% and fit.
  - **Navigator**: when zoomed past the pane, a top-left overview shows the full frame with the visible region outlined — drag the box or click anywhere in it to jump (can be hidden from the Picture menu); with several pictures shown, every zoomed picture has one, all the same size.
  - `H`: RGB histogram with shadow and highlight clipping percentages.
  - `E`: exposure warnings highlighting blown highlights in red and blocked shadows in blue.
  - `I`: overlay with filename, camera, lens, focal length, exposure, capture time, and tags.
  - `R` / `⇧R`: rotate right or left on screen without modifying the file.
  - `C`: side-by-side **Compare** pinning your select on the left while stepping candidates on the right, zoomed and moved together with Sync Pictures on;
    the filmstrip marks the select with an "S".
    With several pictures selected, the candidate steps through them; from one, through the folder.
    From any other view, `⌃⌘Y` (View ▸ Compare) switches to the Viewer in Compare.
    `S` makes the candidate the new select and moves on to the next shot, stopping with the last shot the candidate, and `⇧S` swaps the two, so a burst is culled to its best in one pass.
  - `L`: **Sync Pictures** (above).
- **Filmstrip, culling and HDR**: a filmstrip runs along the bottom for jumping directly to any shot, `⌘⌫` moves what is selected to the Trash and advances to the next, HDR images render with display headroom, and backdrops follow Window, neutral grey, or black, the viewer's bars and status bar turning dark over grey and black so the photo isn't framed in glare.
  Each pane remembers its active viewer tools with its tab, and new panes inherit the last used set.

## Sizes and information

- **On-demand folder sizes**: request a folder's size and File Trail measures it — along with every subfolder inside it — in a single pass.
  Where a size isn't known, the status bar offers *Calculate size* in its place; a measured size has a refresh button beside it, which turns into a small stop ring while it is measured again, the size staying in place.
  Sorted by Size in List view, each row displays a proportional bar.
  Manual size requests queue ahead of automatic reads without canceling each other, and measured sizes update across all open windows.
- **Available space**: the status bar says how much room is left on a disk at its top folder and when it is selected, or in every folder with *Show available space in every folder* in Settings.
- **Honest measurements**: folders that change mid-read are skipped, unreadable folders count as empty (matching Finder), external edits wait until you click Calculate Size or refresh, and queued folders display "Waiting…".
- **Zero browsing overhead**: nothing is measured automatically while you browse so large folders open instantaneously.
  When the Info panel is visible, selected folders inside your Home directory measure automatically (configurable in Settings).
- **Activity indicator**: a progress ring at the end of the toolbar title fills during copies, moves, deletes, or size calculations (with `+N` when additional tasks run or wait).
  Click it to inspect every active and queued task with a *Stop* button;
  finished rows stay dimmed in place while the popover is open so *Stop* never shifts under your pointer.
- **The Info panel (`⌘I`)**: docked in the window or popped out as a floating window following the frontmost File Trail window, with foldable sections that remember their state.
  Shows kind, exact bytes and on-disk size, location (with a one-click path copy button), tags, dates, permissions, download origin, and format-specific details:
  - **Photos**: dimensions, color profile, camera, lens, focal length (and 35 mm equivalent), exposure, compensation, mode, metering, white balance, flash, date taken, location, embedded RAW preview details, plus **All Metadata…** listing every EXIF, TIFF, GPS, and IPTC field with per-row Copy and a filter that finds a field by its name or value.
  - **Other files**: movie length, PDF page count, app version and code-signing identity, disk format, disk image format/file system/capacity/encryption without mounting, and alias or symlink targets.
  - **Multi-item selection**: summarized cleanly on one line per section.
  - **Copy anything**: every value stays on one line, reveals in full on hover, and copies whole via right-click Copy (exact byte counts, full download URLs).
- **Edit permissions in place**: click *Edit…* beside Sharing & Permissions to modify owner/group/others access, numeric mode, Locked, and Hidden flags for one or many items, applied immediately with a single Undo.

## Keyboard and commands

<p align="center">
  <img src="screenshots/settings-shortcuts.png" alt="The Shortcuts section of File Trail Settings showing commands with dual keyboard shortcut slots and a search field" width="560">
</p>

- **Selection helpers**: *Select All* (`⌘A`), *Deselect All* (`⌥⌘A`), and *Invert Selection* act on the currently visible list (select the few files to skip, then invert to grab the rest).
- **Full keyboard navigation**: `Tab` switches between tree and panes, `⌘↑` goes up a folder, `⌘↓` opens the selection, and `⌃D` / `⌃U` scroll half a page.
- **Command Palette (`⇧⌘P`)**: lists every command with its menu location, active shortcut, and a short description, ranking recently used commands first.
- **Two custom shortcuts per command**: assign up to two shortcuts to any command in Settings → Shortcuts, with conflict warnings before reassigning an existing key.
  Search the page by name, or click the keyboard button and press keys to see which command has them, or that they're free.
  Only core system shortcuts (`⌘C`, `⌘V`, `⌘Z`, `⌘Q`, and the like) stay fixed.
- **The guide and the Quick Reference**: Help ▸ File Trail Help opens the guide on the web, with screenshots of each part of the app, and the first launch points to it; the built-in Quick Reference (Help ▸ Quick Reference) has a short line for each thing in the app, the keys you set, and links to the guide's sections, and filters as you type.

## Looks and settings

- **Light, Dark, and Accent Color**: follow macOS or lock Light or Dark mode, using Finder's native Dark Mode palette and either your System Settings accent or a custom color.
- **Customizable toolbar**: choose View ▸ Customize Toolbar (or right-click the toolbar) to drag controls in, reorder them, or remove them just as in Finder.
- **Middle-truncating menus**: long names in menus truncate in the middle so menus stay compact and readable.
- **Everyday preferences**: choose your preferred text editor and terminal app, prioritize apps in Open With, configure double-click and Return behavior separately for file views and preview views (open, rename, or open in viewer), choose whether mounted disk images and extracted archives open in a new tab or window, and toggle session restore.

## With the rest of the Mac

- **Open With, Edit, Terminal and Copy Path**: launch in your chosen apps, open in your external editor (`⌘E`), open the current folder in your terminal via shortcut, and copy paths to the system clipboard.
- **macOS Share**: share selected files via AirDrop, Mail, Messages, and system extensions from the File menu, right-click menu, Info panel, or toolbar.
- **Disk images and volumes**: disk images open directly in File Trail rather than spawning a Finder window, and volumes eject from the sidebar.
- **Show in Finder**: jump straight to the same selected item in Finder whenever needed.
- **Aliases and symbolic links**: Finder aliases resolve and sort as in Finder (`⌃⌘A` makes an alias; *Show Original* reveals the target), while symbolic links are clearly labeled as symbolic links.
- **Native system icons**: every file and folder renders with macOS's own icons.
