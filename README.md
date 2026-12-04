# File Trail

**A fast, native file and photo browser for macOS.** Built in Swift and AppKit (~15 MB, MIT open source, zero telemetry) by a developer and enthusiast photographer for people who live in their files and photos.

<p align="center">
  <img src="docs/screenshots/two-panes.png" alt="File Trail with a real folder tree on the left and two panes side by side: a photos folder in List view on the left with three selected, and the Portfolio folder in Preview Rows on the right where those three have just been copied" width="900">
</p>

<p align="center">
  <a href="https://github.com/mdemirhan/filetrailnative/releases/latest"><strong>Download for Mac</strong></a>
  &nbsp;·&nbsp; <a href="https://mdemirhan.github.io/filetrailnative/"><strong>User Guide</strong></a>
  &nbsp;·&nbsp; macOS 26 Tahoe or later &nbsp;·&nbsp; Apple Silicon
  &nbsp;·&nbsp; <a href="https://mdemirhan.github.io/filetrailnative/features.html">All features</a>
  &nbsp;·&nbsp; <a href="#faq">FAQ</a>
</p>

## Built for how you work

| Developers & Power Users | Photographers |
|---|---|
| **Dual panes (`⌘\`) & a real folder tree** — browse two folders in one tab and copy (`F5`) or move (`F6`) between them with one key. | **Preview Grid (`⌘4`) & Preview Rows (`⌘5`)** — browse large thumbnails with shutter, aperture, and ISO captions, or edge-to-edge uncropped rows. |
| **Instant unindexed search** — walks the disk as you type with glob, regex, and structured conditions (`size:>10mb`, `modified:7d`, `skip:node_modules`). | **Fast RAW viewer & culling** — opens a RAW's embedded JPEG immediately, renders the full RAW in place, and gives you histogram (`H`), clipping (`E`), and Compare (`C`). |
| **In-place code & Markdown viewer** — syntax highlighting for nearly 80 languages, rendered Markdown, PDFs, and Follow mode in the second pane. | **One-key culling & sidecar folding** — tag picks with one key and advance automatically, fold XMP/AAE sidecars into their photos, and group by Date Taken. |
| **True cut & gather clipboard** — `⌘X` / `⌘V` moves files, `⌃⌘C` / `⌃⌘X` gathers items from many folders, and `⇧⌘V` pastes screenshots or text straight to disk. | **Batch rename & image conversion** — rename shoots with regex or Date Taken presets, and convert to JPEG, HEIC, PNG, TIFF, or AVIF without extra apps. |
| **Per-folder, tab & window views** — save Folder Views (`⌘J`) with subfolder inheritance (no `.DS_Store` files written to disk), plus reusable Tab (`⌥⌘1`–`5`) and Window layouts. | **Set your Photos tree once** — save Preview Grid + Date Taken on your root photos folder and every shoot subfolder inherits it automatically, while other folders stay in List view. |

If you know Finder, you already know File Trail: the familiar shortcuts, Quick Look, tabs, drag and drop, Finder tags, and sidebar Locations work the way you expect. **[The User Guide](https://mdemirhan.github.io/filetrailnative/)** shows the rest, with screenshots you can click through and short clips of each feature at work.

## At a glance

| | |
|---|---|
| **Search as you type** | Walks the disk directly — no index to build or fall out of sync. Plain text, glob, or regex, plus structured conditions by kind, size, date, tag, or permissions. |
| **Real folder tree & dual panes** | Expand folders in place, split any tab into two independent panes (`⌘\`), and copy or move straight across with `F5` / `F6`. |
| **Customizable folder, tab & window views** | Save per-folder layouts (`⌘J`) with optional subfolder inheritance — without writing `.DS_Store` or hidden files into your folders — plus reusable Tab Views (`⌥⌘1`–`5`) and Window Views. |
| **Built-in photo browser & RAW viewer** | Grid and edge-to-edge Rows views, instant embedded JPEG to rendered RAW, RGB histogram, highlight/shadow clipping, side-by-side Compare, and tag-key culling. |
| **Read and edit in place** | Highlighted code for nearly 80 languages, rendered Markdown, PDFs, Office documents, images, and media — right in the window or following your selection in the other pane. |
| **True cut, gather & safe writes** | Collect cuts and copies across folders into one paste. Replaced items go to the Trash, cross-disk moves verify every copy, interrupted replaces resume, and Undo (`⌘Z`) takes it back. |
| **On-demand folder sizes & full Info** | Single-pass folder size measurement with proportional bars, plus an Info panel showing EXIF, app signing, disk image details, and live permissions editing. |
| **Keyboard-first** | Go To (`⌘K`), type-to-filter, persistent Filter Bar (`⇧⌘F`), Command Palette (`⇧⌘P`), and two custom shortcuts per command. |
| **Native, small & private** | Written in Swift and AppKit (~15 MB), signed and notarized, no account, no analytics, and zero network connections of its own. MIT licensed. |

---

## Two panes and a real folder tree

Keep your place in deep directory hierarchies without juggling windows.

- **A real folder tree.** Expand any folder in place beside the file list, or focus the tree on a single project folder while you work (`⇧⌘H` returns to Home). Optional tree controls automatically fold branches you have left, shorten crowded directories around your path, pin parent folders while scrolling, and wait to tidy until your pointer or keyboard leaves so nothing shifts mid-click. Type in the tree to filter it, Fuzzy or Contains, as in a file list.
- **Split any tab (`⌘\`).** Each pane keeps its own folder, history, view, filter, and search. Press `F5` to copy or `F6` to move the selection to the other pane, `⌥⌘↓` to open a folder there, `⌘U` to swap panes, or View ▸ Duplicate Pane to duplicate the current pane.
- **Stay on the keyboard.** `Tab` cycles through the tree and both panes, and a subtle line along the top edge marks which pane has focus.

## Customizable views for folders, tabs, and windows

Make File Trail remember the exact layout each kind of work deserves — without littering hidden metadata files across your disk.

<p align="center">
  <img src="docs/screenshots/folder-view.png" alt="A project folder grouped by Date Modified with the Folder View Options popover open, keeping View, Group By, Sort By, and Apply to Subfolders enabled" width="900">
</p>

- **Per-folder views (`⌘J`).** Customize any folder's view mode, sort order, grouping, columns, and thumbnail size — choosing exactly which attributes to save — and optionally toggle **Apply to Subfolders** so an entire directory tree inherits it (for example, keeping your `Photos` tree in Preview Grid sorted by Date Taken, `Downloads` grouped by Date Added, and code repos in List view). Everything is stored in File Trail's own state — never as `.DS_Store` or hidden files inside your folders.

<p align="center">
  <img src="docs/screenshots/tab-view.png" alt="The Save Tab View sheet open over a two-pane code review tab, configuring pane layout, divider position, and per-pane folder, view, and viewer settings" width="900">
</p>

- **Tab Views (`⌥⌘1`–`⌥⌘5`).** Save a tab's full layout — single or dual panes, divider position, views, columns, filters, and Follow viewer — under a name and apply it to any tab in one shortcut, or set any Tab View as the default for new tabs. Unchecked attributes stay untouched on the target tab.
- **Window Views.** Save a multi-tab workspace as a Window View to reopen an entire project setup (tabs, panes, optional window size, and panels) in one step, from the Layout menu or a key you give it in Settings, and manage Folder, Tab, and Window Views together there.

## Photo browsing and RAW culling

Built for sorting a shoot directly on disk — no catalog import required.

<p align="center">
  <img src="docs/screenshots/picture-viewer.png" alt="A photo of Milford Sound in the picture viewer on a black background, with its RGB histogram at the top right, camera, lens, and exposure overlay at the bottom left, and the folder's filmstrip underneath" width="900">
</p>

Press `Space` on any image to inspect and cull at full speed:

- **Instant RAW files.** Camera RAWs display their embedded JPEG immediately while Core Image renders the full RAW in the background, and `J` flips between them. Adjacent files preload ahead so `→` and `←` never stall.
- **Single-key photography tools.** `Z` toggles 100% zoom (with a top-left navigator when zoomed in), `H` shows an RGB histogram with clipping percentages, `E` flags blown highlights in red and blocked shadows in blue, `I` overlays camera, lens, focal length, and exposure, and `R` / `⇧R` rotate on screen without modifying the file.
- **Side-by-side Compare (`C`).** Locks your current select on the left while stepping candidates on the right — zoom, pan, and rotation stay locked together.
- **One-key culling.** Assign up to five Finder tags to shortcuts (including plain letters inside the viewer), enable *Show Next File After a Tag Key*, and step through a shoot with a single keypress per shot. `⌘⌫` moves rejects to the Trash and advances immediately.
- **Sidecar files stay with their photos.** Fold XMP, AAE, and other editor sidecars into their images in the preview views; they automatically travel along when you copy, move, rename, or trash a photo.
- **HDR & neutral backdrops.** HDR photos render with display headroom, and you can switch the backdrop between Window, neutral 18% grey, or black.

<p align="center">
  <img src="docs/screenshots/picture-compare.png" alt="Side-by-side Compare mode in the picture viewer on a black background showing two consecutive coastal lighthouse frames — Select on the left and Candidate on the right — with the coastline filmstrip underneath" width="900">
</p>

<p align="center">
  <img src="docs/screenshots/preview-grid.png" alt="A folder of photos in Preview Grid view with exposure captions, folded XMP sidecar badges, Finder tag dots, and a real photographic contact sheet PDF" width="900">
</p>

Two dedicated views cover both picking and browsing: **Preview Grid (`⌘4`)** arranges items in uniform squares with optional exposure or PDF page captions, while **Preview Rows (`⌘5`)** lays out every photo uncropped in edge-to-edge rows. Scale continuously from 64 to 512 pt via slider, `⌘+` / `⌘−`, or trackpad pinch, and sort or group by **Date Taken** in any view.

<p align="center">
  <img src="docs/screenshots/previews.png" alt="A folder of photos in Preview Rows view, each photo keeping its natural aspect ratio in edge-to-edge rows" width="900">
</p>

## Instant disk-walking search

<p align="center">
  <img src="docs/screenshots/search.png" alt="Structured disk-walking search for size:>1mb skip:node_modules inside the Lighthouse project folder, sorted by size with syntax-tinted operators and relative folder paths" width="900">
</p>

Start typing in the search field and results stream in immediately from the current folder and everything beneath it. Search walks the disk directly — no background index to build, nothing silently omitted, and hidden files are one toggle away.

- **Plain text, glob, or regex.** Plain text is case- and accent-insensitive (`resume` finds `Résumé`), or switch to glob (`*.test.ts`) and regex. Match filenames or full paths.
- **Structured conditions as you type.** Combine terms like `kind:pdf`, `size:>10mb`, `modified:7d`, `tag:red`, `perm:755`, `owner:me`, `from:github.com`, `is:cloud`, `is:downloaded`, or `is:broken` — with or without a filename. Use `skip:node_modules` to prune noisy directories and one toggle to exclude `.git` folders. Open **Advanced Search (`⌥⌘F`)** for a larger builder with live syntax breakdown.
- **Widen, filter, and group.** Expand a search to Home or Macintosh HD in one click, trim results in place without re-searching, and group or sort by folder, kind, date, size, or tag in any view. Each tab runs its own search independently in the background.

## Read and edit code, Markdown, and documents in place

<p align="center">
  <img src="docs/screenshots/viewer.png" alt="A components folder on the left with TripCard.jsx selected, and the syntax-highlighted code viewer open on the right with Follow enabled" width="900">
</p>

Press `Space` to inspect files right inside the pane, or `⌥⌘↓` to open the viewer in the second pane with **Follow** enabled so it tracks your selection as you arrow through a folder.

- **Code and plain text.** Syntax highlighting for nearly 80 languages (including embedded code inside HTML, Vue, Svelte, and Markdown). Switch to **Edit** to make a quick fix and press `⌘S` to save, with unsaved-change protection before moving on.
- **Rendered Markdown.** Renders headings, lists, tables, code blocks, and local images, with clickable links that jump to local files, sections, or folders. Remote images are never fetched from the web.
- **PDFs, Office files, and media.** PDFs and Word documents open fitted to page width, presentations step with `↑`/`↓`, movies and audio play with `Space`, and `⌘F` searches inside text, PDFs, Word, Excel, OpenDocument, RTF, and Markdown previews.
- **Action cards for everything else.** Apps, installers, disk images, archives, web links, and aliases show key details with a single button (Open, Mount, Extract, Show Original) so stepping with `→` and `←` never skips an item.

## True cut, gather clipboard, and safe writes

<p align="center">
  <img src="docs/screenshots/cut-paste.png" alt="Four JavaScript files cut with Command-X, marked with scissors, and the toolbar clipboard popover listing them" width="900">
</p>

- **Real cut and move (`⌘X` / `⌘V`).** Cut files stay marked with scissors until pasted, and a toolbar button opens the clipboard queue so you can review, toggle between cut and copy, remove items, or clear it.
- **Gather from multiple folders.** Press `⌃⌘C` (*Add to Copied Items*) or `⌃⌘X` (*Add to Cut Items*) to append to the clipboard instead of replacing it. Walk across folders collecting what you need, then press `⌘V` once to copy the copied items and move the cut ones together — reversible with a single `⌘Z`. Name collisions are flagged as you gather, not halfway through the paste.
- **Paste screenshots and text straight to disk.** `⇧⌘V` (*Paste as File*) saves a copied screenshot or text snippet as a new file in the current folder, or right-click any folder in the list, tree, or Favorites to paste directly into it. `⇧⌘C` (*Copy Contents*) copies a file's image or text onto the system clipboard for other apps.

<p align="center">
  <img src="docs/screenshots/paste-conflict.png" alt="Paste conflict dialog asking how to handle an existing screens folder, with choices for Skip, Add Missing, Keep All, Replace Older, and Replace" width="900">
</p>

**Engineered not to lose data:**

- **Clear conflict choices:** *Skip*, *Keep Both*, *Replace*, *Add Missing* (copies only files the destination lacks), and *Replace Older* (merges folders and updates only newer files — ideal for incremental backups).
- **Replaced items go to the Trash**, never deleted outright.
- **Verified cross-volume moves:** files moved to another disk are verified and synced to storage before originals are removed.
- **Crash recovery & Undo:** an interrupted Replace finishes on next launch and reports what happened, and `⌘Z` undoes renames, moves, copies, merges, tags, Trash moves, extractions, and conversions step by step.

## Folder sizes and complete file info

<p align="center">
  <img src="docs/screenshots/folder-sizes.png" alt="Project folder in List view sorted by size with proportional bars in the Size column, and the collapsible Info panel open on the right" width="900">
</p>

- **On-demand folder sizes.** Calculate a folder's size — and every subfolder inside it — in a single pass. Sort by Size and each row draws a proportional bar so heavy directories jump out immediately. Nothing is calculated in the background while you browse, keeping large folders instant.
- **Complete Info panel (`⌘I`).** Docked in the window or floating alongside it, with foldable sections: exact bytes and on-disk size, dates, full camera/lens/EXIF data (plus **All Metadata…** for every EXIF, TIFF, GPS, and IPTC field), movie duration, PDF pages, app version and code-signing identity, download origin, and disk image format/capacity without mounting it.
- **Edit permissions & tags in place.** Change read/write permissions, Locked, and Hidden flags for one or many items with Undo, manage named Finder tags, and right-click any Info field to copy its full value.

## Keyboard navigation, Go To, and Command Palette

<p align="center">
  <img src="docs/screenshots/go-to.png" alt="The Go To popover with scr typed, listing two recently visited screens folders with their paths" width="900">
</p>

- **Go To (`⌘K`).** Jump to any visited folder or Favorite in a few keystrokes, ranked by frecency like a browser address bar. Start with `/` or `~` to enter any path with Tab completion.

<p align="center">
  <img src="docs/screenshots/filter.png" alt="The components folder narrowed by typing trtime with Fuzzy matching active, highlighting matched characters alongside the Tags, Category, Date, and Ext filter bar" width="900">
</p>

- **Type to filter & Filter Bar (`⇧⌘F`).** Start typing anywhere in a file list to filter immediately with Fuzzy (`trtime` → `TripTimeline.jsx`) or Contains matching. Open the Filter Bar to stack multi-select filters for tags, category, date, extension, and name — persisted as you navigate across folders and tabs.

<p align="center">
  <img src="docs/screenshots/command-palette.png" alt="The Command Palette with pane typed, listing matching commands with their menu paths, shortcuts, and description" width="900">
</p>

- **Command Palette (`⇧⌘P`) & custom shortcuts.** Run any command by name with recent commands ranked first. Assign up to two shortcuts per command in Settings with conflict warnings, and check the searchable built-in Quick Reference for your live keybindings.

## Batch rename, convert images, and everyday tools

<p align="center">
  <img src="docs/screenshots/batch-rename.png" alt="The Batch Rename sheet numbering 21 photos as Road trip 1, Road trip 2, and so on with a live before-and-after preview" width="900">
</p>

- **Batch Rename.** Replace text (with regex), add text, format with counters or **Date Taken**, or change case — with a live before-and-after table, reusable presets, and collision rules.

<p align="center">
  <img src="docs/screenshots/convert-images.png" alt="The Convert Images sheet for five selected photos showing Format, Quality, Size, and Metadata options" width="900">
</p>

- **Convert Images.** Batch-convert to JPEG, HEIC, PNG, TIFF, or AVIF, resize by longest edge, percentage, or dimensions without upscaling, and keep or strip metadata and GPS location. Originals are never modified, and Undo reverts the batch.
- **Built-in archives & templates.** Compress Finder-compatible zips, extract zip, tar, 7z, RAR, xar, and gzip/bzip2/xz archives right in File Trail (preserving macOS quarantine and detecting non-UTF-8 Windows zip encodings), and create new files from your own Templates folder.

## Native macOS design, Light and Dark

<p align="center">
  <img src="docs/screenshots/dark-mode.png" alt="File Trail in Dark Mode browsing photos in Preview Rows with the Info panel open on the right showing camera, lens, exposure, focal length, and Date Taken details" width="900">
</p>

- **Built with Swift and AppKit (~15 MB).** Follows macOS 26's Liquid Glass chrome, Finder's Dark Mode palette, and your System Settings accent color (or a custom accent of your choice).
- **Five views, grouping everywhere.** Switch between List, Icons, Compact List, Preview Grid, and Preview Rows, with sorting and grouping by name, date, Date Taken, size, kind, category, or tag in every view.
- **Smooth at scale.** Built to scroll smoothly through folders of thousands of items, and slow or unresponsive drives never freeze the interface.

## Download

File Trail is signed and notarized by Apple.

1. Download `FileTrail-arm64.dmg` from the [latest release](https://github.com/mdemirhan/filetrailnative/releases/latest).
2. Drag **File Trail** into your Applications folder.
3. Open it.

**Requirements:** Apple Silicon Mac and macOS 26 Tahoe or later. New releases are posted on the [releases page](https://github.com/mdemirhan/filetrailnative/releases).

## FAQ

**Why does File Trail use its own clipboard for files?**
macOS's system pasteboard stores a static list of file references and has no native Cut state. File Trail's clipboard tracks whether each item is cut or copied, lets you gather items across multiple folders into a single paste, follows files if you rename or move them, and lets you inspect or edit the queue from the toolbar's Clipboard button before pasting. To move files between File Trail and other apps, drag and drop them. To move content in and out of other apps via the system clipboard, use **Paste as File (`⇧⌘V`)** (or right-click any folder to paste directly into it), **Copy Contents (`⇧⌘C`)**, and **Copy Path**.

**Why is there no built-in SFTP/FTP client or automatic update checker?**
By design, File Trail makes zero network connections of its own — no telemetry, no update pings, and no remote image fetches inside Markdown previews. Any SMB, AFP, WebDAV, or FUSE volume mounted through macOS appears in the sidebar under Locations and works natively, as do iCloud and other cloud-synced folders.

**Why macOS 26 Tahoe and Apple Silicon only?**
Focusing on macOS 26 and Apple Silicon keeps the app small, fast, and maintainable: it uses current AppKit, Liquid Glass, and Core Image APIs directly without carrying fallback code paths for older macOS releases.

## Learn more

- [The guide](https://mdemirhan.github.io/filetrailnative/) — getting started, finding files, copying and moving, with screenshots (Help ▸ File Trail Help in the app)
- [Everything File Trail does](https://mdemirhan.github.io/filetrailnative/features.html) — complete feature reference by area
- [Building and contributing](docs/development.md) — Swift package layout, tests, and local builds
- [Privacy](docs/privacy.md) — what stays on your Mac and why nothing leaves it

## License

File Trail is open source under the [MIT License](LICENSE).
