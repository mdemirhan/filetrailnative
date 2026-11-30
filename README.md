# File Trail

**The file browser for people who live in their files.** Instant search, a real folder tree, two panes side by side and true cut and paste, in a fast, native Mac app that keeps the shortcuts you already know.

<p align="center">
  <img src="docs/screenshots/search.png" alt="Search results for the word trip under a project folder, with the folder tree beside them" width="900">
</p>

<p align="center">
  <a href="https://github.com/mdemirhan/filetrailnative/releases/latest"><strong>Download for Mac</strong></a>
  &nbsp;·&nbsp; macOS 26 Tahoe or later &nbsp;·&nbsp; Apple Silicon
  &nbsp;·&nbsp; <a href="docs/features.md">All features</a>
</p>

## Highlights

| | |
|---|---|
| **Search as you type** | Results from the folder you are in appear instantly, by name or full path, in plain text, glob or regex, narrowed by kind, size, date or tag. No index to build, nothing left out. |
| **A real folder tree** | See where you are and what is around it. Expand any folder in place without leaving the one you are in. |
| **Two panes, one window** | Split any tab into two folders and copy or move between them with a single key. |
| **True cut and paste** | ⌘X and ⌘V move files. Gather items from many folders, then paste them all at once. |
| **A photo browser built in** | Browse pictures large in a grid or in rows, step through them with a histogram, the camera's settings and a side-by-side compare, and tag your picks with one key. |
| **Read and edit in place** | Code and text in color for nearly 80 languages, Markdown rendered, PDFs, documents and pictures shown, movies played, all beside the folder they live in. |
| **Everything about a file** | The Info panel shows all an item has, from a photo's camera to who signed an app, and changes its permissions. |
| **Built for the keyboard** | A command palette for every command, Go To for every folder, and shortcuts you choose. |
| **Safe by design** | Every replaced file goes to the Trash, moves across disks are verified, and Undo takes it all back. |
| **Private** | No account, no analytics, no network connections. Open source under the MIT License. |

If you know Finder, you already know File Trail: the familiar shortcuts, Quick Look, tabs, drag and drop and the sidebar's Locations all work the way you expect.

## Search that keeps up with you

Type in the search field and results appear as you type: everything under the folder you are in, each shown with the folder it lives in. Search reads the disk itself, so nothing depends on what an index happens to contain, and hidden files are one option away.

- **Plain text, glob or regex.** Case and accents don't get in the way (`resume` finds Résumé), and `*.test.ts` or a regular expression is a click away. Match against names or full paths.
- **Widen or narrow in one step.** Move the search from this folder to Home or the whole disk with one click, and filter what was found without searching again.
- **Conditions as you type.** Add `kind:pdf`, `size:>10mb`, `modified:7d` or `tag:red` to the name, or search by them alone; `is:cloud`, `is:downloaded`, `is:broken`, `owner:me` and `from:github.com` find what a name can't say. `skip:node_modules` leaves a folder out wherever it is, and one option leaves out every `.git` folder.
- **Group and sort results** by folder, kind, date, size or tag, in any view.
- **Nothing to set up.** Search walks the disk itself, with nothing to index or install. Each tab keeps its own search, and it keeps running while you work in another.

## Two folders side by side

<p align="center">
  <img src="docs/screenshots/two-panes.png" alt="A tab with two panes side by side: a folder of photos in a list on the left with three selected, and on the right the Portfolio folder as icons, where the three have just been copied and are selected" width="900">
</p>

Press ⌘\\ and any tab becomes two panes, each with its own folder, history, view, filter and search. No second window to arrange.

- **Copy or move with one key.** F5 copies the selection to the other pane, F6 moves it, or drag it across. The result appears in both panes, selected.
- **Never leave the keyboard.** Tab cycles through the tree and both panes, ⌥⌘↓ opens a folder in the other pane, and ⌘U swaps them.
- **Save your layout.** Keep a tab's setup, say a list on the left and previews on the right, as a *tab view* and apply it to any tab with ⌥⌘1 to ⌥⌘5. A *window view* opens a whole window of tabs with ⌃⌘1 to ⌃⌘5.

## Cut and paste, gathered from anywhere

<p align="center">
  <img src="docs/screenshots/cut-paste.png" alt="Four files cut with Command-X, dimmed and marked with scissors, and the toolbar's clipboard list open" width="900">
</p>

⌘X cuts and ⌘V moves, within a window or between windows. Cut and copied items stay marked until they are pasted, and a toolbar button lists them so you can review, remove or clear them.

**Collect files from many folders, then paste once.** ⌃⌘C and ⌃⌘X add to what is already on the clipboard instead of replacing it. Walk from folder to folder adding what you need, and a single ⌘V copies the copied items and moves the cut ones together. One Undo reverses the whole paste. Name clashes are raised as you add items, not halfway through the paste.

<p align="center">
  <img src="docs/screenshots/paste-conflict.png" alt="A paste of a folder into a place that already has one of that name, asking what to do: Skip, Add Missing, Keep All or Replace" width="900">
</p>

**Built never to lose your files.**

- **You decide what happens on a name clash:** Skip, Keep Both, Replace, or for folders, Add Missing, which copies only what the destination lacks.
- **Replace Older** brings a backup up to date: folders merge, and only newer files replace older ones.
- **Nothing replaced is destroyed.** It goes to the Trash. A move to another disk verifies each copy, and that the disk has saved it, before removing the original.
- **Interrupted operations resume.** If File Trail stops in the middle of a Replace, it finishes the next time it opens and tells you where everything is.
- **Undo (⌘Z)** reverses renames, moves, copies and Move to Trash, one step at a time.

File Trail's clipboard for files is its own, so cut and copied files are pasted within File Trail. To move files to other apps, drag them.

## Read and edit files where they are

<p align="center">
  <img src="docs/screenshots/viewer.png" alt="A folder of components in a list, with TripCard.jsx selected and its code shown in color in the pane beside it, Follow checked" width="900">
</p>

Press Space or ⇧⌘E to open the selected file right in the window, highlighted for nearly 80 languages and formats. Switch to Edit to make a change and ⌘S to save. Or show files in the other pane and they follow your selection as you move through the list.

- **More than text.** Markdown is rendered, and its links open the files they point to. PDFs and Word documents open at the width of their page, slides step with the arrow keys, pictures zoom, movies and sounds play, and everything else appears as Quick Look shows it.
- **Part of browsing.** Back returns to the folder with the file selected, → and ← step through files, and unsaved edits are never lost without asking.
- **Find in documents too.** ⌘F finds in text, PDFs, Word and Excel files and Markdown previews, with every match marked.
- **Read your way.** Light and dark themes, text size, line numbers, wrapping and Find.

## Browse and pick your photos

<p align="center">
  <img src="docs/screenshots/preview-grid.png" alt="A folder of photos in Preview Grid, each with its name and its shutter speed, aperture and ISO under it, one selected" width="900">
</p>

Two views are made for folders of pictures. **Preview Grid (⌘4)** puts each picture in a square of its own with its name below, or its exposure too, for picking out files. **Preview Rows (⌘5)** is for looking: every picture keeps its own shape, uncropped, and the rows fill the window edge to edge, as in Photos. Make them any size with the slider, ⌘+ and ⌘−, or a pinch, and show them on the window, a neutral 18% grey or black. It's still a folder: select, rename, drag, cut and paste as in any other view.

<p align="center">
  <img src="docs/screenshots/previews.png" alt="A folder of photos in Preview Rows, each photo in its own shape, the rows filling the pane, one selected" width="900">
</p>

Press Space and go through them one by one in the viewer, with the tools photographers reach for.

<p align="center">
  <img src="docs/screenshots/picture-viewer.png" alt="A photo of Milford Sound in the viewer on black, with its histogram at the top right, the camera, lens and exposure at the bottom left, and the folder's other photos in a filmstrip under it" width="900">
</p>

- **One key for each tool.** Z for 100% and back, H for the histogram, E for blown highlights and blocked shadows, I for the camera, lens and exposure over the picture, and a navigator to find your way around a zoomed picture.
- **RAW files at once.** A camera's RAW shows its embedded JPEG straight away, then the RAW itself, and J switches between them. Large pictures open in a fraction of a second, and the next ones are ready before you get there.
- **Compare (C)** keeps the picture you're on at the left and steps through the others at the right, zoomed and moved together, to pick the better shot.
- **Cull with a key.** Give up to five tags a key of their own, turn on Show Next File After a Tag Key, and going through a shoot is one key per picture. ⌘⌫ moves a picture to the Trash and goes on to the next.
- **Sidecar files fold away.** The XMP and AAE files a photo editor leaves beside your pictures can fold into them, and go along when a picture is copied, moved, renamed or trashed.
- **Date Taken** to sort and group by, in every view.

## Small jobs, no extra apps

<p align="center">
  <img src="docs/screenshots/convert-images.png" alt="The Convert Images sheet for five selected photos, with its format, quality, size and metadata choices" width="900">
</p>

- **Paste as File (⇧⌘V)** saves a copied screenshot or text as a new file in the current folder.
- **Copy Contents (⇧⌘C)** puts a file's image or text on the clipboard without opening it.
- **Convert Images** to JPEG, HEIC, PNG, TIFF or AVIF, resized or not, with or without metadata and location.
- **Extract** zip, tar, 7z, RAR and xar archives in place or into a folder you choose.
- **Rename many files at once**, and **Compress** with a single command.

## Any folder, any command, in a few keystrokes

<p align="center">
  <img src="docs/screenshots/go-to.png" alt="The Go To box with the letters scr typed, listing the two folders called screens that were used lately, each with its path" width="900">
</p>

- **Go To (⌘K)** finds any folder you have visited from a few letters, ranking the ones you use most first, the way a browser's address bar does. Type `/` or `~` to enter a path, with Tab completion.
- **Type to filter.** Start typing in any folder to narrow it, no field to click. Fuzzy matching means `trtime` finds TripTimeline.jsx.
- **Filters that follow you.** The filter bar (⇧⌘F) narrows by tags, category, date and extension, choosing several at once, and keeps a name typed as a filter of its own. Its choices stay as you go from folder to folder, and come back with the tab.

<p align="center">
  <img src="docs/screenshots/filter.png" alt="A folder of components narrowed by typing trtime to TripTimeline.jsx and its test, with Tr and Time marked in each name and the filter bar over the list saying 2 of 14, Fuzzy chosen" width="900">
</p>

- **Command palette (⇧⌘P).** Every command, with its menu, shortcut and a short description. Recently used commands come first.
- **Your shortcuts.** Assign up to two shortcuts to any command in Settings, with a warning before one is taken from another command. Built-in Help lists every shortcut, including the ones you changed.

<p align="center">
  <img src="docs/screenshots/command-palette.png" alt="The command palette with the letters pane typed, listing the commands that match with their menus and keys" width="900">
</p>

## See what's taking up space

<p align="center">
  <img src="docs/screenshots/folder-sizes.png" alt="A project folder in List view sorted by size, each folder with a bar, and the Info panel open" width="900">
</p>

Ask for a folder's size and File Trail measures it, and every folder inside it, in a single pass. Sort by size and each row gets a bar, so the heavy folders stand out at a glance. Sizes are computed only when you ask, so browsing large folders stays instant.

## Everything about a file

The Info panel (⌘I) shows all an item has, in sections you fold: its size to the byte and on disk, its dates, who may read and write it, where a download came from, and what it is, from a photo's camera, lens and exposure (and every field it holds, with All Metadata…) and a movie's length to an app's version and who signed it, or a disk image's format and capacity without opening it. Keep it in the window, or in a window of its own that follows the window in front.

- **Change permissions** for one item or many, Locked and Hidden included, with one Undo for it all.
- **Tags by name**, not only colors: put any tag used on your Mac on the selection, then sort, group and search by it.
- **Tag keys.** Give up to five of your tags a key in Settings → Shortcuts → Tags, and one press puts a tag on the selection, in any view or the viewer, with Remove All Tags beside them.
- **Copy any value** from its right-click menu, whole: the exact bytes, a download's full address.

## Every folder the way you want it

<p align="center">
  <img src="docs/screenshots/folder-view.png" alt="A project folder in List view grouped by date modified, under Today, Yesterday, Previous 7 Days and earlier months, with the Folder View Options popover open" width="900">
</p>

- **Five views:** List, Icons, Compact List, Preview Grid and Preview Rows.
- **Grouping in every view** by name, a date (Date Taken too), size, kind, category or tag.
- **Views that stay with their folders.** Give a folder its own view, sort order, columns and grouping, for itself or everything inside it (⌘J). Changes are kept only when you save them, and nothing is ever written into your folders.

## Fast, private and open source

- **Built for big folders.** Scrolling stays smooth with thousands of files, and a slow or unresponsive disk or server never freezes the window.
- **Nothing leaves your Mac.** No account, no analytics, and no network connections of its own.
- **Native and small.** Written in Swift with AppKit, about 15 MB, in the system's look in Light and Dark.
- **Open source** under the [MIT License](LICENSE).

## Download

File Trail is signed and notarized by Apple.

1. Download `FileTrail-arm64.dmg` from the [latest release](https://github.com/mdemirhan/filetrailnative/releases/latest).
2. Drag **File Trail** into your Applications folder.
3. Open it.

**Requirements:** a Mac with Apple Silicon and macOS 26 Tahoe or later. New versions are announced on the [releases page](https://github.com/mdemirhan/filetrailnative/releases).

## Learn more

- [Everything File Trail does](docs/features.md), by area
- [Building and contributing](docs/development.md)
- [Privacy](docs/privacy.md)

## License

File Trail is open source under the [MIT License](LICENSE).
