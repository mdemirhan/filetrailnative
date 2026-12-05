<!-- The README's own: this introduction, "Why switch to File Trail", the FAQ and the footer. Shared with the guide's
     home page (site/pages/index.html), and changed with it in the same commit: "Start here", "What File Trail can do"
     and "Coming from Finder?", each link going to the guide on the web (CLAUDE.md, "The guide on the web and the
     README"). site/build.ts fails when a guide, capability or heading of those sections is missing here, or a link here
     goes to a page or section the guide doesn't have. -->

<p align="center">
  <img src="Resources/AppIcon.svg" alt="" width="96" height="96">
</p>

<h1 align="center">File Trail</h1>

<p align="center"><strong>A fast, native file and photo browser for macOS.</strong> Two panes and a real folder tree, search that's instant and always finds what's there, a true cut and paste, and a photo viewer built for culling a shoot. Built in Swift and AppKit, about 15 MB, free and open source, with no telemetry and no network connections of its own.</p>

<p align="center">
  <a href="https://github.com/mdemirhan/filetrailnative/releases/latest"><strong>Download for Mac</strong></a>
  &nbsp;·&nbsp; <a href="https://mdemirhan.github.io/filetrailnative/"><strong>User Guide</strong></a>
  &nbsp;·&nbsp; macOS 26 Tahoe or later &nbsp;·&nbsp; Apple Silicon
</p>

<p align="center">
  <img src="docs/screenshots/two-panes.png" alt="File Trail with a folder tree on the left and two panes side by side: a photos folder in List view with three photos selected, and a Portfolio folder in Preview Rows where those three have just been copied" width="900">
</p>

## Why switch to File Trail

- **Search that always finds it.** Results appear as you type, from the folder you're in or the whole disk, with nothing to wait for and nothing quietly left out. Narrow by kind, size, date or tag in the same box. [Finding files →](https://mdemirhan.github.io/filetrailnative/finding-files.html#search)
- **Cut and paste that really moves files.** <kbd>⌘X</kbd> and <kbd>⌘V</kbd> move files as they do text, and you can gather files from several folders and paste them all at once. Anything you do, <kbd>⌘Z</kbd> takes back. [Copying and moving →](https://mdemirhan.github.io/filetrailnative/copy-and-move.html)
- **Two folders at once, without losing your place.** Split any tab into two panes and copy across with one key, while a real folder tree keeps you oriented in deep projects. [Tabs, panes and windows →](https://mdemirhan.github.io/filetrailnative/tabs.html)
- **Every folder the way you like it.** Your photos as large previews sorted by the date taken, your downloads grouped by date added, your code in a list, remembered for each folder and the folders inside it, with nothing written into your folders. [Views and photos →](https://mdemirhan.github.io/filetrailnative/views.html#a-view-for-each-folder)
- **Cull a shoot right where it is.** Flip through RAW files at full speed, check focus and exposure with one key, compare shots side by side and tag your picks, with no catalog to import into first. [Viewing and culling photos →](https://mdemirhan.github.io/filetrailnative/photos.html)
- **Native, small and private.** It looks and behaves like the Mac, it's about 15 MB, it never sends anything anywhere, and it's free and open source under the MIT License.

<h2 align="center">Start here</h2>

<p align="center">Short guides to what you'll do every day. Each takes about five minutes.</p>

<table>
  <tr>
    <td width="33%" valign="top">
      <a href="https://mdemirhan.github.io/filetrailnative/getting-started.html"><img src="docs/screenshots/two-panes.png" alt="Getting started"></a><br>
      <sub>GUIDE 1</sub><br>
      <a href="https://mdemirhan.github.io/filetrailnative/getting-started.html"><strong>Getting started</strong></a><br>
      Install, find your way around the window, and learn the handful of keys that make File Trail fast.
    </td>
    <td width="33%" valign="top">
      <a href="https://mdemirhan.github.io/filetrailnative/finding-files.html"><img src="docs/screenshots/filter.png" alt="Finding files"></a><br>
      <sub>GUIDE 2</sub><br>
      <a href="https://mdemirhan.github.io/filetrailnative/finding-files.html"><strong>Finding files</strong></a><br>
      Jump to a folder with Go To, type to filter, narrow with the Filter Bar, and find any file in moments, with results as you type.
    </td>
    <td width="33%" valign="top">
      <a href="https://mdemirhan.github.io/filetrailnative/copy-and-move.html"><img src="docs/screenshots/cut-paste.png" alt="Copying and moving"></a><br>
      <sub>GUIDE 3</sub><br>
      <a href="https://mdemirhan.github.io/filetrailnative/copy-and-move.html"><strong>Copying and moving</strong></a><br>
      Copy between two panes with one key, cut and paste for real, gather files from many folders, and undo anything.
    </td>
  </tr>
  <tr>
    <td width="33%" valign="top">
      <a href="https://mdemirhan.github.io/filetrailnative/views.html"><img src="docs/screenshots/preview-grid.png" alt="Views and photos"></a><br>
      <sub>GUIDE 4</sub><br>
      <a href="https://mdemirhan.github.io/filetrailnative/views.html"><strong>Views and photos</strong></a><br>
      Six views, captions and backgrounds for pictures, sidecar files folded away, and a view each folder keeps.
    </td>
    <td width="33%" valign="top">
      <a href="https://mdemirhan.github.io/filetrailnative/photos.html"><img src="docs/screenshots/picture-compare.png" alt="Viewing and culling photos"></a><br>
      <sub>GUIDE 5</sub><br>
      <a href="https://mdemirhan.github.io/filetrailnative/photos.html"><strong>Viewing and culling photos</strong></a><br>
      Check focus and exposure with one key, compare shots side by side, and sort a shoot with tag keys.
    </td>
    <td width="33%" valign="top"></td>
  </tr>
</table>

<h2 align="center">What File Trail can do</h2>

<p align="center">A tour of the main capabilities, each with a guide of its own. <a href="https://mdemirhan.github.io/filetrailnative/features.html">All features</a> lists everything, area by area.</p>

<table>
  <tr>
    <td width="50%" valign="top">
      ◫ &nbsp;<strong>Two panes and a real folder tree</strong><br>
      Split any tab with <kbd>⌘\</kbd> and work in two folders at once. Save layouts and bring them back with a key.<br>
      <a href="https://mdemirhan.github.io/filetrailnative/tabs.html">Tabs, panes and windows →</a>
    </td>
    <td width="50%" valign="top">
      🔍 &nbsp;<strong>Search as you type</strong><br>
      Results appear as you type, with nothing to wait for, and always include what's there. Add conditions like <code>size:&gt;10mb</code> or <code>modified:7d</code>.<br>
      <a href="https://mdemirhan.github.io/filetrailnative/finding-files.html#search">Finding files →</a>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      ✂️ &nbsp;<strong>True cut, and a clipboard you add to</strong><br>
      <kbd>⌘X</kbd> then <kbd>⌘V</kbd> moves files. Gather items from many folders and paste them all at once.<br>
      <a href="https://mdemirhan.github.io/filetrailnative/copy-and-move.html#gather">Copying and moving →</a>
    </td>
    <td width="50%" valign="top">
      🖼️ &nbsp;<strong>Photo browsing</strong><br>
      Preview Grid and Preview Rows show large thumbnails with exposure captions, ratings from Lightroom, and tag dots.<br>
      <a href="https://mdemirhan.github.io/filetrailnative/views.html#captions-on-pictures">Views and photos →</a>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      📷 &nbsp;<strong>RAW viewer and culling</strong><br>
      Press <kbd>Space</kbd> on a photo. Check focus, exposure and the histogram, compare two shots, and tag picks with one key.<br>
      <a href="https://mdemirhan.github.io/filetrailnative/photos.html">Viewing and culling photos →</a>
    </td>
    <td width="50%" valign="top">
      📄 &nbsp;<strong>Read and edit in place</strong><br>
      Highlighted code in nearly 80 languages, rendered Markdown, PDFs and Office files, right in the pane.<br>
      <a href="https://mdemirhan.github.io/filetrailnative/reading.html">Reading and editing files →</a>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      🗂️ &nbsp;<strong>A view for every folder</strong><br>
      Give a folder its own view, sort and grouping with <kbd>⌘J</kbd>, and save whole tabs and windows as layouts.<br>
      <a href="https://mdemirhan.github.io/filetrailnative/views.html#a-view-for-each-folder">Views and photos →</a>
    </td>
    <td width="50%" valign="top">
      ✏️ &nbsp;<strong>Batch rename and convert</strong><br>
      Rename a shoot with counters or the date taken, and convert images to JPEG, HEIC, PNG, TIFF or AVIF.<br>
      <a href="https://mdemirhan.github.io/filetrailnative/renaming.html">Renaming, converting and archives →</a>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      📊 &nbsp;<strong>Folder sizes and full info</strong><br>
      Measure a folder and everything in it in one pass, and read every detail of a file in the Info panel.<br>
      <a href="https://mdemirhan.github.io/filetrailnative/sizes.html">Sizes and information →</a>
    </td>
    <td width="50%" valign="top">
      ⌨️ &nbsp;<strong>Your keys, your way</strong><br>
      Run any command by name with <kbd>⇧⌘P</kbd>, and give any command up to two keys of your own.<br>
      <a href="https://mdemirhan.github.io/filetrailnative/keys.html">Keys and settings →</a>
    </td>
  </tr>
</table>

## Coming from Finder?

Finder's keys, Quick Look, tabs, Finder tags, drag and drop and the sidebar all work the way you expect. Three differences are worth knowing on day one:

- <kbd>Space</kbd> opens the file in File Trail's own viewer, right in the pane. Quick Look is on <kbd>⌘Y</kbd>, and you can give it <kbd>Space</kbd> in Settings if you prefer.
- <kbd>⌘X</kbd> really cuts. File Trail keeps its own clipboard for files, so it can remember what was cut and let you gather files from several folders.
- <kbd>F2</kbd> renames. <kbd>Return</kbd> can rename instead, as in Finder: Settings → Files → Opening Files.

[More on what's the same and what's different →](https://mdemirhan.github.io/filetrailnative/getting-started.html#coming-from-finder)

## FAQ

**Why does File Trail use its own clipboard for files?**
The Mac's clipboard holds a plain list of files, with no idea of "cut". File Trail's own clipboard knows what was cut and what was copied, lets you gather files from several folders into one paste, follows files you rename or move before pasting, and lets you check and change what's waiting from the toolbar's Clipboard button. To move files between File Trail and other apps, drag them. To move a picture or text in or out of other apps, use **Paste as File** (<kbd>⇧⌘V</kbd>), **Copy Contents** (<kbd>⇧⌘C</kbd>) and **Copy Path**.

**Why is there no built-in SFTP or FTP, and no automatic update check?**
File Trail makes no network connections of its own: no analytics, no update checks, and no pictures fetched from the web for a Markdown file. Servers you connect to in macOS (SMB, AFP, WebDAV and others) show in the sidebar under Locations and work like any disk, as do iCloud and other synced folders.

**Why macOS 26 Tahoe and Apple Silicon only?**
Supporting only current Macs keeps File Trail small, fast and easy to keep right: it uses today's macOS directly, with no older code paths to carry.

---

<p align="center">
  <img src="Resources/AppIcon.svg" alt="" width="20" height="20">
  File Trail is a native file and photo browser for macOS 26 and Apple Silicon. Free and open source under the <a href="LICENSE">MIT License</a>.
</p>

<p align="center">
  <a href="https://github.com/mdemirhan/filetrailnative/releases/latest">Download</a>
  &nbsp;·&nbsp; <a href="https://github.com/mdemirhan/filetrailnative/issues">Report an issue</a>
  &nbsp;·&nbsp; <a href="docs/privacy.md">Privacy</a>
  &nbsp;·&nbsp; <a href="docs/development.md">Building from source</a>
</p>
