# Battery and background work

**Smooth first, then battery** (the owner, 2026-11-22).
What can't be seen may keep its data current where that is cheap, so it is right the moment it is shown.
Nothing that happens out of sight changes what the user is doing: a viewer, a selection, the keyboard, a question.
A cost is cut only where it is measured, and never by making a view slower or less smooth to show.
The rows below are weighed by this.

Background work costs little, so nothing further is planned here.
Measure before adding anything more elaborate.

## Measured (2026-10-31)

A release build with its own `--user-data-dir`, one window on a folder, 60 s per sample, CPU time from `ps` and power from `top`.
The Mac was busy with other work, so small differences mean nothing.
A hidden window does the same work as these visible ones, as the watcher doesn't look at visibility.

| Folder watcher latency | Subfolder activity | App CPU per minute | `top` power |
|---|---|---|---|
| 0.05 s | None | 0.39 s | 0.6 |
| 0.05 s | 10 writes a second | 0.38 s | 0.6 |
| 0.25 s | None | 0.37 s | 0.3 |
| 0.25 s | 10 writes a second | 0.37 s | 0.6 |
| 0.05 s | 200 files touched in a tight loop | 1.66 s | 2.7 |
| 0.25 s | 200 files touched in a tight loop | 0.92 s | 1.8 |

Reading the details of 20,000 selected files took under 0.9 s once, in a debug build.

## Decisions

| Item | Decision | Why |
|---|---|---|
| Folder watcher | Latency is 0.25 s. It keeps running while the window is hidden or covered. | The longer latency nearly halves the cost under extreme activity, and the first change still arrives at once. Stopping while hidden would save little and force a full read on each return. |
| Info panel re-reads | Left as is: with the panel open, every outside change re-reads its item. | One extra read per settled change, at most a few a second. With nothing selected it has to re-read anyway. |
| Details during search | Left as is: details of selected files are read during search too, rather than after it ends. | The worst case is a second, once, and waiting would leave the selection's total unknown until the search ends. |
| Date groups | Grouped by a date, the folder on screen is grouped again on the system's day-changed notification, which also comes after a wake or a clock change. No timer of the app's own; nothing at all while no pane groups by a date. | The groups move on only at midnight. |
| Date refresh timer | Ticks once a minute only while a window can be seen and its List shows a date under an hour old; otherwise only at midnight. | The pause logic already existed. |

The Info panel on a volume reads its free space again at each tick of that timer, and when its window comes back to the front.
The status bar's room left on the disk has no timer: it is read again, for every pane that shows it, when a folder on screen is read again (at most every 2 s), when a write of the app's ends and when the app comes to the front, each a `statfs` of a few microseconds off the main thread.

Other repeating timers run only while something is going on, and stop when it ends:

- **A search** asks for new results every 0.12 s while it runs, and once a second while its tab is in the background.
- **A folder size** being calculated is asked about every 0.2 s.
  While a walk stores sizes, every window looks up again, at most every 0.5 s, the sizes of the folders it shows (no walk: lookups in what is stored).
- **A marquee** (dragging to select in the List, Icons or Compact List) looks at the pointer 60 times a second while the button is held, to scroll when it is past the edge.
- **Leftover writes**: when a start finds crash-journal entries it can't finish yet (a disk not connected or not answering), they are tried again once a minute, while nothing is being written, until none is left.
- **The Undo History list**, while it is open and lists an operation under an hour old, waits for the next minute one of them turns, to tell its times again;
  closed, nothing waits.
- **The Previews view** waits a moment after a mouse wheel or a drag-to-select scrolled it, to settle on a row, ten seconds after its last pane went, to let go of its previews, a fifth of a second for a preview not known yet before it shows the file's icon, a quarter of a second after the pane's size last changed before it asks for its previews at that size, and two seconds after a preview being made was told to stop, to see whether it did;
  each fires once.
  It asks Quick Look for the page past the one on screen and the page before it, ahead of need: those kept already cost nothing, and the others are asked for once.
- **A filter typed in a folder of 500 items or more**, while keys wait to be handled, leaves the list undrawn for the last of them, and a timer draws it 0.15 s later if nothing else has;
  it fires once.
  When macOS says memory is short, one listener tells every cache of previews, icons and names, and each lets go of its oldest half; when very short, the pictures go whole.
- **A copy** updates its progress while it runs;
  **an open menu** that changes with Option checks the key 20 times a second;
  **animations** (a tree row's arrow turning, the Info panel sliding) run at 60 frames a second while they last.
