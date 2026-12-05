# Decisions

The owner's decisions about how File Trail behaves and how its code is kept, each with its reason.
A change that goes against one of them needs the owner's yes first;
[principles.md](principles.md) says how a decision is weighed, and when to ask about making an exception or relaxing one.
Open issues are in [state/known-issues.md](state/known-issues.md), engineering work left for later in [state/tech-debt.md](state/tech-debt.md), background work in [state/battery.md](state/battery.md).

The decisions are kept by area.
An entry names another by its title in quotes, which may be in another of these files.
An entry that was changed says in a clause what it replaced and why;
"Dropped:" lists what was tried or weighed and not taken, so it isn't proposed again.
The longer story is in git.

| File | What it holds |
|---|---|
| This file | The standing decisions, below: what the app is built on |
| [decisions/names-and-search.md](decisions/names-and-search.md) | How names are ordered and matched, search, the filters, batch rename's patterns, the Go To, Move To and Extract To box |
| [decisions/views.md](decisions/views.md) | The List, Icons, Compact List, Previews and Viewer views, groups, a folder's own view, the viewer, Quick Look, how items are named and drawn |
| [decisions/windows-and-panes.md](decisions/windows-and-panes.md) | Two panes, tabs, saved views (tab views and window views), the toolbar, the menus and their keys (and the keys that differ from Finder's), Back and Forward, the sidebar, Help and the guide on the web, the Welcome window, Settings |
| [decisions/file-operations.md](decisions/file-operations.md) | Copy, move and Replace, what protects files, Undo, folder sizes, the clipboard, Paste as File, Copy Contents, Share, Convert Images, tags, aliases and symbolic links |
| [decisions/archives.md](decisions/archives.md) | Compress, Extract and Extract To, and the plan to browse archives |
| [decisions/code.md](decisions/code.md) | How work lands, how it is tested and released, how the docs are written |
| [decisions/left-out.md](decisions/left-out.md) | What the app doesn't do on purpose, and why |
| [decisions/must-stay.md](decisions/must-stay.md) | What looks removable in the code and is not |

## The standing decisions

- **The minimum macOS is 26.**
  There are no fallbacks for macOS 14 or 15, and the Liquid Glass look is the only one built.
- **The system's look, not the earlier app's.**
  Matching the earlier app pixel for pixel is not a goal.
  Tabs and toolbars use Liquid Glass.
  Commands use SF Symbols, Finder's where Finder has the command.
  Sheets, the Info panel and Settings use the system's checkboxes, pop-up buttons, switches, number fields and tables.
- **Controls in the content are rounded rectangles;
  capsules are the toolbar's** (2026-11-15).
  On macOS 26 the system draws a control's shape by its size: small and regular are rounded rectangles, large and extra large capsules.
  Segmented controls, buttons, pop-ups and fields in the panes' bars and in sheets are the regular size, 24 pt, so a row of them shares one shape and one height: the search scopes, the Rename sheet's modes and the paste review's "For all conflicts" are regular segmented controls, the results filter's Fuzzy/Contains chip has the small radius inside the field's corners, and the search bar's Done and Stop and the Trash bar's Empty are 24 pt. The selected segment keeps the accent.
  The toolbar's groups and search field stay capsules, as Finder's are.
  Replaced large segmented controls, capsules beside rounded fields.
- **What the folder on screen needs is read for it, ahead of the scroll; nothing is read for what isn't shown** (the owner, 2026-11-27).
  The aim is that the app doesn't work in the background for nothing, not that scrolling waits.
  While a folder or search results are on screen, what their view shows as it is scrolled may be read and prepared ahead, off the main thread and at low priority: the details the view shows (dates, sizes, tags, Date Last Opened), previews, icons and the layout of names, for the whole folder or for the screens around the one shown.
  Reading ahead stops when the folder is left, or its tab or window is hidden, and what was read is kept only while it may be shown again.
  Nothing is read for a folder not shown, and nothing keeps running in the background with no window showing it.
  A field the view doesn't show (a column hidden, an order or groups not chosen) is still read only once something asks for it: an order or groups by it read it for every item, only while chosen, and only the one field.
  What the folder read gives with each item (a file's size, its dates and permissions) is kept, in every view, whatever the order (the owner, 2026-11-21).
  Search results order and group by name, folder and category from what the search gives, and by any other field through a read of that field, the kind the system calls each result among them (2026-11-30; kind was told from the extension before, an order of extensions the Kind column didn't show).
  Replaced "Nothing is read before it is needed" (the owner, 2026-11-20), which read details only for the rows on screen and nothing ahead "in case it is asked for".
  It was there to keep the app from needless background work; the details and previews of a folder being looked at are needed as it is scrolled, and reading them only as rows came on screen left the rows waiting for them (`docs/plans/performance.md`).
- **Font sizes and row heights are the app's own, not Finder's**: sidebar 14 pt, icon labels 13, list 14, path bar 12.
  There is no choice of them (the owner, 2026-12-03): Settings → Browsing → Sizes, Default or Match Finder (Finder's View Options' text and icon sizes, and the folder tree at the sidebar size of System Settings → Appearance), is gone.
  It changed a few points for what it cost: every size was kept twice, once for each choice, in the panes, folder views, tab views and the state file.
  A size set while Match Finder was on is not kept.
  From Finder the app takes the Favorites and Locations icons as system symbols, the Locations icon color, the unfocused selected fill and the toolbar's sizes.
  Favorites icons use the accent.
  The search field keeps its own 200 pt width rather than Finder's, and widens to 380 pt while it has the keyboard, so a long search shows as it is typed (the owner, 2026-11-24; replaced 200 pt always).
  It widens and narrows in one step, not eased, so the items the system moves to and from the » menu go and come back at once (the owner, 2026-11-24).
  In a full toolbar it grows as the system lays it out, taking the items after it first.
  Dropped: growing to the left first, which needs a layout of the app's own: lowering the visibility priority of the items before the field didn't change the system's order.
- **The accent is the system's unless one is chosen** (2026-11-21).
  By default the app uses the accent chosen in System Settings, and follows it when it changes;
  with Multicolor chosen there, that is blue.
  Settings → General's swatches and a custom color set an accent of the app's own instead;
  the first swatch, System, filled with the system's accent and marked with a gear, goes back to it.
  Replaced a blue of the app's own, which ignored the accent the person had chosen.
  A color saved before stays as it was, as a saved Blue can't be told from one picked.
  Tests and scripted runs (`--automation`, `--snapshot`) paint System as the app's blue, so they look the same on every Mac.
  - **Folder icons follow the system's accent too, whatever accent the app uses** (2026-11-21), as macOS draws them in it.
    Half a second after System Settings' colors change, the icons drawn in it (plain folders, the home folder's special folders, anything drawn from its own path) are drawn again, the plain folders first so most rows go straight to the new color;
    a folder with a tag, a document's and an app's icon are kept. Before, a plain folder drawn before the change kept the old color until the next launch, beside folders drawn after it in the new one.
- **Dates, times, sizes and counts follow the Mac's region** (2026-11-21), as Finder's do: a UK or German Mac gets its own date order, 24-hour time, decimal mark and digit grouping, read once at launch (`FormatLocale.current`, which is `Locale.current`).
  The app's words stay English, month names too.
  What a machine reads (file names the app writes, JSON, logs, `AppClock`) stays fixed, and test processes and the README screenshots format as en_US so their text is the same on any Mac.
  Replaced formats tied to the app's language, which gave an English-speaking UK user US dates.
- **Dark mode uses Finder's colors.**
  The content's background is the system's content material, so it takes the desktop's tint as Finder's does.
  The path bar is 3.3% white lighter and the sidebar's gray selection is 13.5% white, both measured from Finder.
  Light mode is unchanged.
- **Glass goes on brief surfaces only.**
  Toasts, the progress card and plain alerts (a title, a message and buttons) are glass, and keep their edge and shadow so they read over a white pane.
  Go To and Move To, the paste review, the Rename sheet, the path bar's suggestion list, and alerts with a list or a field stay opaque, as the system's own sheet is: glass behind lists and fields lets colorful content smear behind the text.
- **The Info panel is a plain split item**, not the system's inspector item.
  The toolbar lays its material over plain items only;
  as an inspector the panel's own color showed through the toolbar in dark mode.
- **File Copy, Cut and Paste use the app's own clipboard**, the one the toolbar's clipboard button lists, not the system's.
  Its list follows its items as they are moved and renamed, keeps each item's mark of copy or cut, and can be added to from several folders ("Each item on the clipboard keeps what it was put there for");
  the system's clipboard holds a fixed list of addresses and has no cut (inferred: the decision came first with no reason written).
  Kept on 2026-11-21, with no bridge to the system's clipboard.
  What it means for people is in known-issues.md.
  Copy Path puts text on the system's clipboard, and Copy Contents a file's image or text.
- **What moves is followed by what is known, never by a guess** (the owner, 2026-11-22).
  What File Trail itself renames or moves is followed everywhere, on every disk, by what the write says of where each item went: tabs and panes, their Back and Forward, the folders' views, the clipboard's list, the selection, search results, and the file a viewer shows.
  What another app renames or moves is followed only where the disk itself tells which file is which: APFS and Mac OS Extended keep an id for each file, and the system finds the file by it.
  A disk that keeps none (exFAT, FAT32) is not followed, and it is never worth building: nothing is paired up from names, sizes or dates, and the file numbers macOS makes up for such disks are not relied on.
  There, what went is said to be no longer there, not deleted, as which it is isn't known.
  Anything new that keeps to a file or a folder across a rename follows this.
- **VoiceOver is not a supported target.**
  Don't add accessibility work;
  the VoiceOver-only code is gone.
  Kept on 2026-11-21.
  Accessibility identifiers stay, as the tests press things through them (see must-stay.md).
- **There is no import or upgrade path from the earlier app.**
  The earliest release of this app is v0.8.0, and its bundle id is `com.filetrail.native`.
  Nothing reads files only the earlier app wrote.
- **A window holds at most 25 tabs.**
  What happens at the limit is in "A tab dropped into a window that already has 25 goes back out".
