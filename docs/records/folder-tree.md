# Plan: the folder tree's options

Built (2026-12-01), and kept for the record: the decisions are in [decisions/windows-and-panes.md](../decisions/windows-and-panes.md), "The folder tree's options".
The mocks it was decided with were removed once it was built.
Where the building changed the design after the owner tried it, this plan says so where it does ("As built", "As first planned").

**Changed after the owner used it (2026-12-02).** What follows is the plan as first built; these changes replace the parts of it they name, and the decision has them:

- **Return to Home Automatically is gone**, with everything that was only for it: the look-around and fixed roots, the pin beside a fixed root's name, Let the Tree Return to Home, ↑ in the bar, and a tab's saved fixed root. It moved the whole tree by itself, often under the click that opened a folder. The root moves as before the options; Use as Tree Root lasts until a folder outside it opens.
- **The pin that kept a folder from folding is gone**, and a tab's saved pins with it: more clutter than it was worth.
- **The bar** is the status bar's height, its line one with the status bar's; its root pop-up lists the places in Locations and opens each as Locations does, then Use "…" as Tree Root; Fold Folders You've Left and Shorten Long Folders have buttons in it.
- **Home kept as a favorite roots the tree at Home**, as Home in Locations does; other favorites don't move the root.
- **Folding**: a folded row keeps its trail when its folder is opened, and the trail, plain grey text with a pill only under the pointer, is the mark of a folded row (a doubled chevron was tried and read as "skip ahead", and a pill at rest looked uneven). Keeping folders with no trail and nothing open inside from folding was tried too, and left them open for good; they fold, drawn as closed rows.
- **Shortening**: the home folder lists everything; folders open in a long folder stretch its run, as pins did; a long folder opened while drawn short stays short while on screen, until it is closed.
- **The button back** sits at the tree's right edge; **a click waits to tidy** until the pointer or the keyboard leaves the tree, the selected row then staying where it is (before, a click tidied at once and kept the clicked row still, over room left above the rows where the tree couldn't scroll for it: a cap of two rows on the room let the row move, tidying above the click only as far as the tree could scroll left folds and shortening waiting near the top, and even with the row still, things moving around the pointer were distracting); **type to select** looks from the selected row down.
- **Mark Your Folder on the Scroll Bar is gone**, with its command and its place in the options panel.
- **Favorites and Locations in their own section** are drawn as in the tree.
- **Every option is off at first**: Pin Parent Folders While Scrolling and Button Back to Your Folder too.

## The problem

Opening a folder outside Home, Applications most often, roots the tree at the startup disk, and opening folders in Home afterwards keeps it there:
Applications, Library, System and Users stay above Home, two levels deeper, and the tree is harder to read.
Over a session the tree also grows long with every branch ever opened (about 81 rows in a morning's use, four times the sidebar), and once it is long, nothing shows where the folder on screen is.

## Decisions

All the owner's, 2026-12-01.

- **Seven options, each on or off on its own** (none needs another), in four groups: Tree Root, Keep the Tree Short, Show Where You Are, Clicking a Folder, with the names and tooltips in the table below.
- **The defaults**: Return to Home Automatically **off**, Fold Folders You've Left **off**, Shorten Long Folders **off**, Pin Parent Folders While Scrolling **on**, Button Back to Your Folder **on**, Mark Your Folder on the Scroll Bar **off**, Expand Folders with a Single Click **off** (today's).
  Nothing that moves rows by itself is on until it's chosen; the two helps that only show when the folder is out of sight cost nothing when it isn't; the marks need a scroll bar of the tree's own, away from the system's look.
- **Off, Return to Home Automatically is exactly today's app** (see Tree Root).
- **The options are the app's**, not a window's or a tab's: they are how the tree behaves, as single-click expand is today and as the Opening Files decision says of clicks ("how the app answers a key or a click is the same everywhere"); two tabs whose trees fold differently would look broken, and a branch to keep open in one tab is what a pin is for.
  What the tree shows stays the tab's: the root, whether it is fixed, the pins, the open and folded folders.
- **Saved**: the options come back at the next launch; so do each tab's fixed root and pins.
  The open and folded folders are not kept over a quit, as today.
- **Where they are**: an options bar at the foot of the sidebar, **View ▸ Folder Tree**, and a new toolbar item, Folder Tree Options, in Customize Toolbar only (none of today's items fits them).
- **Expand folders with a single click leaves Settings** for the bar, the View menu and the toolbar item, and is a plain on/off switch like the others.
- **↑ and the root pop-up's Home and Macintosh HD are a look around; Use as Tree Root fixes the root**, with Let the Tree Return to Home to undo it (the owner found no way back after ↑ in an earlier mock).
- **A branch folds after two moves** elsewhere, so going back and forth between two places doesn't fold and unfold them.
- **A long folder is one of more than 9 subfolders, and shows two on each side of the path**; one that was left stays short until it folds (it used to show all its subfolders for one move).
- **Pinned parents: up to five rows.**
- **The folder clicked in the tree stays under the pointer**, always, not as an option (replacing Hold Still Under the Pointer); nothing waits (see the section on it).
- **Type to select**: the rows on screen first; then the folders behind "N more" and inside folded rows, without reading the disk; a reveal made for one letter is taken back if the next moves the match; one typed name is one move.
- **Help** gets a topic for the tree (The folder tree's options).
- **Dropped:** *Shows only where you are*, *Hold Still Under the Pointer*, and the click setting as two choices (see Dropped).

## The options

| Group | Option | Tooltip (also the line under the name in the bar's panel) |
|---|---|---|
| Tree Root | **Return to Home Automatically** | After you open a folder outside your home folder, the tree goes back to Home as soon as you open a folder in Home again. |
| Keep the Tree Short | **Fold Folders You've Left** | Open folders you haven't used for two moves fold into one row, with a shortcut to where you last were. Click to bring them back. |
| | **Shorten Long Folders** | In a folder with many subfolders that you're passing through, only the ones near your path show. The rest are behind "N more". |
| Show Where You Are | **Pin Parent Folders While Scrolling** | The folders that hold the rows at the top stay at the top as you scroll, so you know which branch you're in. |
| | **Button Back to Your Folder** | When the folder you're in is scrolled out of sight, a button points to it. Click it to scroll back. |
| | **Mark Your Folder on the Scroll Bar** | Marks on the scroll bar show where your folder (filled) and the other pane's (outlined) are. |
| Clicking a Folder | **Expand Folders with a Single Click** | A click opens the folder and also opens or closes its branch. When this is off, a double-click does that. |

The names the ideas had while they were discussed, for reading older notes and the first mock: *Returns to Home* (and *Stays put* for off), Tidy Tree's *fold branches I've left* and *quiet long folders*, Never Lost's *sticky parents*, *way back* and *scroller marks*, and *Click Opens, Double-Click Expands* / *Click Opens and Expands* for the click setting.

## How each behaves

A **move** is opening a folder in the pane, however it's done (the tree, the list, the path bar, Favorites, Locations, Go, Back and Forward).

### Tree Root

- **Off is exactly today's app.** The root moves only for a folder outside it (`TreePaths.resolveRootPath`: Home for a folder in Home, the disk's top otherwise), and what roots it today still does:
  Home in the sidebar's Locations and Go ▸ Home (⇧⌘H) root it at Home, the startup disk in Locations at the disk, Use as Tree Root where asked.
  Someone rooted at the disk after a trip to Applications gets back to Home as today, by clicking Home.
- **On**: all of that, and when the root is a folder above Home that wasn't fixed by Use as Tree Root (it got there by a trip outside Home, ↑, the startup disk in Locations or the root pop-up), opening a folder in Home moves it back to Home.
- **A look around**: ↑ in the bar (the root one folder higher), and Home and Macintosh HD in the root pop-up.
  With the option on, the tree goes back to Home the next time a folder in Home is opened, as after any trip.
- **A fixed root**: Use as Tree Root (⇧⌘R, a folder's right-click menu, the root pop-up's Use "…" as Tree Root).
  A pin shows beside the root's name in the bar; the tree stays there, even for folders in Home, until a folder outside it is opened, which moves the root as above and lets go of the pin.
  The root pop-up's **Let the Tree Return to Home** (shown only while the root is fixed and the option is on) lets go of the pin, and the tree goes back to Home at once when the folder on screen is in Home.
  Go ▸ Home goes Home with the tree at Home, not fixed.
  With the option off, fixed or not makes no difference, and the pin isn't shown.
- **Open folders are kept when the root moves**, by path, so Home comes back as it was left, and a trip to the disk and back loses nothing.
  Today `SidebarModel.initializeTree` forgets them all.
  This holds with the option off too: it's what makes any root change cheap.

### Keep the Tree Short

**Fold Folders You've Left**
- An open folder folds when its branch hasn't been used for two moves.
  A folder is used when the folder opened is it or inside it.
- Never folded: a folder above the one on screen, the other pane's folder and those above it, a pinned folder.
- **Opening a folder never opens or closes its own row**, however it's opened: a folded or closed one stays so (a double-click, its chevron, →, or the click with Expand Folders with a Single Click on, opens it), and an open one counts as used.
  As built: the owner found folders opening by themselves when the folder on screen was unfolded for being opened.
- A tab's first folder, and the folders open when a tab starts from another, count as used when it starts, so nothing folds at its first move.
- **Folded isn't closed**: the row keeps every folder that was open inside it, and opening it (double-click, →, its chevron, or the click with single-click expand) brings all of them back.
- **The trail**: after a folded row's name, in grey, the folder last used inside it, relative to it: "› infra › k8s", or "› … › FTAppKit › Sidebar" past two levels.
  A click on the trail opens that folder, unfolding the way to it.
- **The pin**: shows on hover over an open folder's row, and stays shown while on; a pinned folder never folds.
  Pins are the tab's, saved with it.
- **When**: only when a folder is opened, never while the tree is read or scrolled.
  Folding is animated (rows close to no height).
- Keys: ← on a folded row closes it (it no longer keeps its open folders), → unfolds it.

**Shorten Long Folders**
- A folder of more than 9 subfolders on the path to the folder on screen shows **one unbroken run**: two on each side of the path, stretched to take in pinned folders, those shown by hand and the other pane's way; the rest are one dashed "N more" above the run and one below.
  One folder left out is shown rather than counted.
  As built: runs with gaps between them gave several "N more" in one folder, which the owner found confusing.
- A click on "N more" shows its own folders only (not the other "N more"), until the folder is closed; opened again, it is short again.
- Once the path leaves it, it stays short around the folder last used inside it, until it folds.
- The top of the tree, the folder on screen and a folder never been in list all their subfolders.

**Type to select, with folded rows and "N more"** (the owner's order, 2026-12-01, with the two additions agreed)
- Today (`SidebarKeyboard.typeaheadMatch`): the first visible row, from the top, whose name starts with what was typed; the match is selected and its folder opened. The prefix rule and its reset timer stay ([decisions/left-out.md](../decisions/left-out.md): no "contains" fallback).
- **First the rows on screen**, from the top, as today.
- **Then, only if none matches, the folders the tree already knows but hides**: behind "N more", and inside folded rows (the open folders a folded row keeps, and their listed subfolders), in the tree's order from the top.
  Nothing is read from the disk for it: a closed folder's subfolders are not searched, as today.
- **Landing on a hidden folder shows just the way to it**: its "N more" run is shown, or the folded rows above it unfold along its path only (what else they keep stays folded).
- **Addition 1: a reveal made while typing is taken back if the next letter moves the match elsewhere**, so typing through several matches doesn't leave the tree opened up; the last one stays, and is tidied by the usual rules after that.
- **Addition 2: one typed name is one move.** Each match opens its folder, so with folding on, every letter would count as a move and fold the branch just left; the matches of one typed name (until the reset timer) count as one move, and folding is worked out when the typing stops.
- The tree scrolls to show the match, as with the keyboard; the clicked-row rule doesn't apply.

### Show Where You Are

Nothing in the tree changes; each is drawn over it.

- **Pin Parent Folders While Scrolling**: while scrolled, the folders holding the rows at the top stay pinned at the top, up to five, each at its own depth; a click opens that folder.
  An overlay of its own: AppKit's floating group rows float one level only.
- **Button Back to Your Folder**: when the folder on screen's row is out of sight (above the pinned parents, or below the bottom), a small button with an arrow toward it and its name floats at that edge; a click scrolls it to the middle. It hides when the row is in sight.
- **Mark Your Folder on the Scroll Bar**: a filled mark for the folder on screen and an outlined one for the other pane's, beside the scroll bar; a click on a mark scrolls there.
  As built: the marks are drawn in the system scroll bar's gutter rather than on a scroll bar of the tree's own, which would have left the system's look.

### Clicking a Folder

- **Expand Folders with a Single Click**: today's *Expand folders with a single click*, unchanged in what it does (`singleClickExpandTreeItems`; [decisions/windows-and-panes.md](../decisions/windows-and-panes.md), "A click on a sidebar row opens its folder at once"): off, a click opens the folder and a double-click opens or closes its branch; on, the click does both and the double-click's second click does nothing more.
- Its saved value is kept; it only moves out of Settings → Browsing → Views.

### The folder clicked stays under the pointer (not an option)

- After a click on a tree row, the row stays where the pointer is: the tree scrolls by what folds or shortens above it.
- Where scrolling can't make up for it (near the top, or near the end), room is left above or below the rows; it closes, animated, when the pointer leaves the tree, the tree is scrolled by hand, or a key is pressed.
- **Nothing waits.** As first planned, what was above the row waited ("Tidying waits"), and with the root changing, the whole tree did; the owner found the root moving late, rows moving after the fact and folders changing on their own, so the tree now changes at once and only the room around it is left until the pointer goes.
- It doesn't apply, on purpose:
  - to a folder opened any other way (Favorites, Locations, the list, the path bar, Go, Back and Forward): the tree scrolls to show it, as today;
  - with the keyboard in the tree: the selection is kept in view, as today;
  - to a command that roots the tree (Home in Locations, Go ▸ Home, Use as Tree Root, the root pop-up, ↑): it was asked for, and the tree changes at once;
  - to what the disk changes (a folder made, renamed or deleted, read by the folder watch): as today.
- During a drag over the tree nothing folds, as nothing is opened in the pane.

## Where the options are

- **The options bar**, a strip at the foot of the sidebar, hidden with the tree:
  - the root as a pop-up button: its icon and name (Home's, the disk's, or a folder's), the pin while fixed; its menu: Home, Macintosh HD, a separator, Use "…" as Tree Root (the folder on screen), and Let the Tree Return to Home while fixed, with a line saying what the root does now;
  - ↑: roots the tree one folder higher, a look around; dimmed at the disk's top;
  - the options button (a sliders symbol, "Folder Tree Options"): a popover listing the seven options by group, each a switch with its tooltip as a line under the name.
- **View ▸ Folder Tree**: a submenu right after Hide Folder Tree, the options as checkmarked items in the same groups and order, separated by group, then Let the Tree Return to Home.
- **The toolbar**: a new **Folder Tree Options** item, a menu button with the same items as the submenu, in Customize Toolbar's group of the panes and panels next to Folder Tree, and in the » menu when the toolbar is short of room.
  Today's Folder Tree button only shows or hides the tree, and View Options is the pane's folder's, so neither can hold them.
- **Settings**: Expand folders with a single click goes from Browsing → Views; nothing else is added to Settings.
- Each option is a command, as [process/commands.md](../process/commands.md) asks: a row of `ShortcutCommands.all` (group `.view`, no key, `menuPath` "View > Folder Tree > …"), an `AppCommand`, a Help line, the palette, a checkmark in `ApplicationMenu.itemStates`, and `TreeFocusBuckets` (they run with the keyboard in the tree).
  So does Let the Tree Return to Home.

## Saved

- The options: seven booleans in `AppPreferences`, as `singleClickExpandTreeItems` is (`PreferenceKey`, `PreferencesSanitizer`, `PreferenceAreas`), so a change in one window shows in all and comes back at the next launch.
  `singleClickExpandTreeItems` keeps its key.
- Each tab, with its root (`treeRootPath`, in `ExplorerTabs` and the saved tab of `PreferenceTypes`): whether the root is fixed, and the pinned folders, by path, respelled as the tab's other paths are (`SavedSpellings`) and followed when moved (`ExplorerTabs.followMovedPath`).
  A tab saved before reads as not fixed, no pins.
- Not saved: the open and folded folders, the move count, the last-used folder inside each.
  A tab started from another in the same run (a new tab, Duplicate) takes them with it.

## Building it

As first planned; steps 6 and 8 were built otherwise, as the sections above say.

1. **Open folders kept by path when the root moves.** Nothing shows yet.
   - `SidebarModel`: a root change keeps `nodes` (today `initializeTree` replaces them; `rerootTree`, the Locations path in `folderOpened`, and `syncTree` all call it). Nodes outside the new root stay as they are; an expanded one coming back into the tree is read again (`refreshBranches(from:)`), its old rows shown meanwhile.
   - The request numbering stays the whole tree's ([decisions/must-stay.md](../decisions/must-stay.md)).
   - Tests in `SidebarModelTests`: Home → disk → Home keeps Home's open folders; a disk ejected still takes the tree Home.
2. **The options in preferences, their commands, View ▸ Folder Tree; Expand Folders with a Single Click leaves Settings.**
   - `AppPreferences` (and the sanitizer, keys, areas), `AppCommand`, `ShortcutCommandTable`, `HelpContent.shortcutItems`, `CommandPalette` where needed, `ApplicationMenuBuilder` (the submenu after `toggleFolderTree`), `ApplicationMenu.itemStates`, `CommandAvailability`, `TreeFocusBuckets`; `SettingsPages.buildBrowsing` loses the toggle.
   - Goldens: `Tests/Golden/prefs-sanitize.json` gains the new keys, by hand, each value checked.
   - Tests: the command table, palette and Help tests pass as they are written (they walk the table); a preferences round trip.
3. **Return to Home Automatically, the look-around and fixed roots, Let the Tree Return to Home.**
   - `TreePaths`: the rule as a pure function (root, fixed or not, folder opened, option → next root), with `TreePathsTests` for each case above.
   - `SidebarModel`: the fixed flag per tab, set by `rootTree(at:)` for Use as Tree Root only, cleared by a root move; the tab's saved fields.
   - Help: the paragraph on Use as Tree Root in `HelpTopics` ("until you open a folder outside it") gains the option and Let the Tree Return to Home.
4. **The options bar**: the strip at the sidebar's foot (`SidebarViewController`'s layout), the root pop-up, ↑, the options popover (switches with secondary lines); accessibility labels; light and dark.
5. **Fold Folders You've Left and Shorten Long Folders.**
   - Model: per tab, a move count; per open folder, the move it was last used and the folder last used inside it; the pins.
   - Presentation: `TreePresentationItem` gains a folded row's trail and a "N more" row (a kind of its own, its parent and count); `SidebarListRow`/`SidebarRowState` and the cells draw them (`SidebarCells`, `SidebarRowViews`); the pin button on hover.
   - Keys in `SidebarKeyboard`; type-to-select (`typeaheadMatch` gains the hidden candidates after the visible ones; `SidebarModel.type` reveals the match's way, takes back the previous letter's reveal, and holds the move count for one typed name).
   - Tests: the fold rule (two moves, never above, other pane, pins, the folder on screen by click or not), the trail text, the shortened lists (on the path, left, the folder on screen), type-to-select's order and reveals, in `SidebarModelTests` and `SidebarKeyboardTests`.
6. **The clicked folder stays under the pointer.**
   As built: `SidebarListView.apply(_:keepingRowsInPlace:pinned:)` keeps the row clicked at its place on every update, and says when the rows can't fill the room above or below it; the sidebar then adds that room to the list's spacers, and takes it away, animated, when the pointer leaves the tree, the tree is scrolled by hand or a key is pressed.
7. **Show Where You Are**: the button back, the pinned parents (an overlay over `SidebarScrollView`), the scroll bar's marks (a scroller of the tree's own).
   Frame times while scrolling a long tree with all three on, by `scripts/frame-times.sh`, on demand.
8. **The toolbar item** (`ToolbarItemTable`, `ToolbarItems`, `ExplorerToolbar`, `ToolbarMenus`' overflow item, `Tooltips`, a `CommandIcon`), **Help** (a topic, The Folder Tree, a paragraph per option; an image block in `HelpContent` and `HelpPage`, which are text only today; the pictures by `tools/capture` scenarios), and **the decisions**: what the owner settles goes into [decisions/windows-and-panes.md](../decisions/windows-and-panes.md), and "A click on a sidebar row opens its folder at once" names the setting's new name and place.

Each step that changes what someone sees was tried with a debug build and scratch `--automation` scenarios ([tools/capture/README.md](../../tools/capture/README.md)): `treeState` lists the tree's rows as drawn, `clickTreeRow` clicks a row and says how far it moved.

## Dropped

- **Hold Still Under the Pointer, as an option** (the owner, 2026-12-01): it held every change while the pointer was in the sidebar, so it turned the other options off in effect.
  Replaced by the rule that the folder clicked stays under the pointer.
- **Tidying that waits for the pointer to leave** (the owner, after trying it, 2026-12-01): see the section on the folder clicked.
- **"Shows only where you are"** (the owner, 2026-12-01): outside Home, the tree rooted at the top folder opened (Applications, Library) rather than the disk, so opening Home again would move the root back by the existing rule.
  Dropped as confusing and not useful.
- **The click setting as two choices** (the owner, 2026-12-01): *Click Opens, Double-Click Expands* / *Click Opens and Expands* became one switch, like the other options.
- From the first Tidy Tree proposal, at the owner's word in another session: a "Trail" section of recent folders, and the Stack and Scope views.
