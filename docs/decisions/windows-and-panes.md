# Decisions: Windows, tabs, panes and menus

Two panes, tabs, saved views, the toolbar, the menus and their keys, Back and Forward, the sidebar and Settings.
Part of the owner's decisions: [the index](../decisions.md) lists the other parts, and [principles.md](../principles.md) says how a decision is weighed and when to ask about one.

## Two panes

- **A tab can show two panes side by side.**
  Each pane has its own folder, history, view, order, Folders First, filter, search and selection;
  the toolbar, the tree, the Info panel and the commands follow the active pane.
  Panes are side by side only.
  - **The tab keeps one tree for both panes**: it follows the active pane, marks the folders both panes show, and each pane has it start where it had it: a pane switch takes the tree back to where it started for that pane while the pane's folder is inside it, and a new pane starts with the tab's (the owner, 2026-12-02, as the bar under the tree names the active pane's place). ⌥-click or ⌥Return in it opens a folder in the other pane, which stays inactive.
  - **Hidden Files is the tab's, not a pane's.**
    The tree is the tab's and would otherwise change at each pane switch, and hidden items are wanted for what is being done in the tab (a `.git`, a `.env`), as Finder's ⇧⌘. is one setting too.
    Turning it on or off keeps each pane's selection and scroll, but for a hidden item that goes, as after a Refresh.
    A tab saved while each pane had its own takes its active pane's.
  - **Two Panes (⌘\\) opens the second pane where it was last closed in the tab, or else as a copy of the active pane**, and closes the pane that isn't active.
    Coming back where it was is wanted for going back and forth between two places.
    A copy has the active pane's folder, view, order, Folders First, sizes, filter mode and Back and Forward, as Duplicate Tab copies a tab;
    what is typed and what is selected stay behind.
    Go ▸ Show This Folder in Other Pane opens the same copy while the tab has one pane.
  - **Duplicate Pane always opens the copy** (2026-11-18), and with two panes puts it in place of the other one, on its side and at its width.
    From one pane the copy opens with the room shared evenly, not where the divider was for the pane closed last;
    the pane it replaces is asked about its edits first; a pane in the Viewer view chosen is copied in it, as any view is, and a passing look, which saves nothing, as the view under it (2026-12-04; a list was copied, never a viewer beside it, the owner, 2026-11-22, until the viewer beside the list became a pane's Viewer view).
    It has no key to begin with (the owner, 2026-12-04: ⌥⌘\\ until then, used too rarely to keep a key a slip of ⌥ away from Two Panes'); Settings → Shortcuts can give it one.
    It is an item of its own, as an item that only ⌥ shows is hard to find.
    Its toolbar button is in Customize Toolbar only.
  - **Copy and Move to Other Pane are F5 and F6 only**, which the window handles;
    the menus show them beside the items and never take them (the owner, 2026-11-21).
    On most Mac keyboards F5 and F6 need fn.
    They sit in the Edit menu in a group of their own after Cut, Copy and Paste, as AppKit lets an item with ⇧ take the press of the same key without it, should anyone give them ⇧⌘ keys.
    Dropped: ⇧⌘C and ⇧⌘X, as ⇧⌘X a key away from ⌘X would move files at once.
    They do nothing with both panes on one folder (the menu dims them, and the keys do nothing alike) and are dimmed while the other pane shows the Trash;
    Go to Other Pane's Folder is not, as going there writes nothing, nor while the other pane shows search results.
  - **Open in Other Pane is ⌥⌘↓ and Swap Panes ⌘U.**
    A swap keeps the active pane active, on the other side, and the keyboard where it was.
    Tab walks the tree, the left pane and the right pane in that order (⇧Tab back; a hidden tree is left out).
  - **View ▸ Close Other Pane closes the pane that isn't active**, its file's edits asked about first, the active one kept on its side's place as the only pane; dimmed with one pane, and with no key until one is given in Settings → Shortcuts (the owner, 2026-11-30). Two Panes (⌘\\) closes the same pane, but opens a second one with one pane.
  - **The right-click menus have one Other Pane submenu while the tab shows two panes**, an item that can't run now dimmed, not hidden, so the submenu keeps its shape.
    A folder in the tree or the favorites has Open in Other Pane itself.
    With one pane, the right-click menus have Open in Other Pane, which opens the second: for a folder of the tree or the favorites, and for one folder or one file of a list, the file shown there in its Viewer view (the owner, 2026-11-20; "Follow links a Viewer view to the other pane" in [views.md](views.md)); an app or an alias too, as its key takes them.
  - **When a copy, a move or a drag ends, both panes are read at once**, rather than the one not active waiting for the folder watch, and what arrived is selected in the pane that shows it.
    A drag from one pane onto the other's list goes into the folder it shows, search results included, and the pane that takes it becomes active.
  - **New Window and New Tab open with one pane**;
    Duplicate Tab, Reopen Closed Tab, Move Tab to New Window and Merge All Windows keep both.
    A saved tab keeps its second pane, the active pane and the divider in optional fields, so a file from before panes reads as one pane.
  - **When a disk is ejected, a pane showing it goes Home**, and the tab closes only when every pane of it was on that disk;
    a tab whose tree alone was rooted there stays, with the tree at Home.
  - Closing the other pane changes nothing of the active one.
    Return acts in the list that has the keyboard, the other pane's too after a right-click there.
- **A line along the top of the active pane says where the keyboard is** (2026-11-15), with one pane as with two: the accent with a narrow glow while the pane has the keyboard, the accent at 45% with no glow while the keyboard is elsewhere in the window, grey while the window is in the background.
  It follows the same signal as the selection, so the two always agree, and it shows where the keyboard is with nothing selected.
  It stays on the active pane while the sidebar has the keyboard, as the tree drives that pane.
  What is drawn under it starts 10 pt below the pane's top (`DesignTokens.paneContentTop`).
  Dropped: a line over every pane, a fainter line over the pane not active, a line that moves into the sidebar, a border or focus ring round the pane (the drop target's ring is one already), a tint over the sidebar, a glass rim, a capsule, a glow down from the toolbar.

## Tabs and closing

- **⌘W closes the pane it is in first** (2026-11-15).
  In a tab with two panes, File ▸ Close Pane (⌘W) closes the active pane and the other takes the whole width;
  with one pane the same item is Close Tab, and on the last tab it closes the window.
  Close Tab (⌥⌘W), the tab's close button and the window's close the tab with both its panes.
  Closing the innermost thing first is what ⌘W does one level up and in apps with independent splits;
  the cost is a second press to close a tab with two panes.
  Replaced ⌘W closing the whole tab, the pane not looked at included.
  - A key chosen for Close Tab before stays Close Tab's, ⌘W too;
    otherwise Close Pane has ⌘W, whatever other keys Close Tab has, or none (the owner, 2026-11-23).
    Replaced Close Pane having no key for whoever had given Close Tab other keys, or none: it couldn't tell Close Tab's key removed by hand from one another command took in Settings, so giving ⌥⌘W to another command took ⌘W off Close Pane.
    Settings → Shortcuts says under each what it closes.
  - A rename being typed or a dialog open holds ⌘W. With Settings or Help in front the item reads Close Tab, as ⌘W closes that window.
- **A closed tab or pane comes back as it was** (2026-11-18).
  Reopen Closed Tab (⇧⌘T) brings back each pane's folder, view, order, sizes, filters, selection and scroll, its Back and Forward with the place in each folder of the history, the tree, the two panes and the divider, and where the tab was in the row.
  A pane closed with ⌘W or ⌘\\ comes back with ⌘\\ the same way.
  Replaced a tab coming back with its folder only.
  - A search showing as it closed doesn't come back, as it would run again, nor a read error that was on screen.
  - A pane closed inside a tab is not part of the tab: the tab reopened has none to bring back, so ⌘\\ in it opens a copy of the active pane, as in a new tab.
  - Duplicate Tab carries the second pane's selection, filters and scroll too, as it does the first pane's.
  - Neither closed tabs nor closed panes are kept between launches: a launch brings back what was open at quit, and what was closed was put away (inferred).
- **A tab dropped into a window that already has 25 goes back out** into a window of its own, with the tab-limit notice.
  The session save still cuts at 25;
  a folder opened with the app at launch is added as a tab to a restored window even when it has 25, and that stays as it is.

## Saved views: tab views and window views

- **A tab's settings and a window's tabs are saved by name as tab views and window views, beside folder views** (2026-11-21).
  Replaced workspaces, which saved a whole window as it was: removed with no migration, as the owner chose.
  One menu of its own, Layout, after View, holds the three (Folder View's items, then Tab Views, then Window Views, each under a heading; past the first five of each, the ones that can have keys, the rest are in More Tab Views and More Window Views, the owner, 2026-11-22);
  one window, Views, lists them.
  The menu's name is the owner's (2026-11-21): Layout, one word as View and Window beside it;
  Saved Views, its first name, was dropped.
  The plan, with the tests behind it, is [plans/tab-and-window-views.md](../plans/tab-and-window-views.md).
  - **A tab view keeps only what is checked, and applies once to the tab you are in** (Layout ▸ Save Tab View…, the Tab View Options sheet).
    One or two panes, the divider (even, a share between 20% and 80% as now or typed, or the left pane's width now), hidden files, and for each pane its folder, the view it starts in, its grouping, order and Folders First (one each for the pane, in every view, as a pane carries them), each view's own options apart (the icon size; the List's columns, their order and widths; the Compact List's column width; each preview view's size, captions, background and sidecar files, and the Viewer's background, sidecar files, Read or Edit, Follow, picture tools, pointer tool and RAW files, each line apart (the owner, 2026-12-06; the Viewer's together before); the owner, 2026-11-23: before, one Size kept the three sizes together, and the sheet showed only the size of the view chosen), and its search results' view, all of it under one Search View checkbox (the owner, 2026-11-22: no setting of it apart; named Search View, as Search Results read as the results themselves).
    What isn't checked comes from the tab, its folders included.
    Panes not kept: it is for the active pane.
    With one pane kept, Forget the Second Pane (the owner, 2026-11-22) has the tab forget everything it keeps of the second pane closed (its folder, history, view, selection and filters, its Viewer view, and where the divider was), so Two Panes opens a new one, the room shared evenly, instead of bringing back the one a two-pane tab had.
    One pane keeps the active pane and closes the other, as Two Panes does; a Viewer view that followed the closed pane is then a pane in the Viewer view on its own selection (2026-12-04; before, a viewer was never the one pane left, and with the viewer beside the list active, the viewer closed and its list stayed).
    A pane closed with a file's edits not saved asks first.
    Starts In can be Viewer, the sixth view, with the view it closes to beside it (Closes To; the owner, 2026-12-05, "Opens the viewer seems unnecessary when we can now select Viewer in Starts In"): any pane, one, either of two or both, opens the Viewer as a passing look over that view, which the rest of what the tab view keeps for the pane is for, so a pane can start in the Viewer closing to Icons, and its view, order and options show once the Viewer is left.
    Replaced (2026-12-05): Opens the Viewer, a checkbox of its own on the Viewer page beside Starts In (the owner, 2026-11-23); a tab view saved with it reads as starting in the Viewer, closing to the view it kept, or, kept with none, to the view the pane has as it is edited.
    Accepted with it (the owner, 2026-12-05: existing tab views needn't move over exactly): one saved before and edited, then saved, keeps the Viewer's lines it kept (its look's background and sidecars both, as they were written together; since 2026-12-06, each line as it is checked), the others as the pane has them; and one that opened the Viewer over whatever view the tab had keeps the view it closes to from then on.
    With Follow on and two panes, its Viewer view follows what the other pane selects, as Open in Other Pane links it; one pane follows the other at most, so where both would, the one that isn't active does (2026-12-04);
    otherwise it shows its own pane's selection, a file of it selected where none is, as the Viewer shows a file while there is one.
    A tab view keeps whether its Viewer view followed, and one that keeps Viewer as the view doesn't take away a Viewer view that follows; a tab view applied over a Viewer view with edits not saved asks first, and one that turns Follow on over edits too.
    Replaced (2026-12-04): the viewer opening over its own list as a step of Back, in place of the folder, with nothing in it where no file was selected and Esc showing the list (the owner, 2026-11-23), and a viewer that followed showing what the other pane's list selected beside it, as a pane that was only a viewer. That had replaced Viewer as a fifth choice of View that kept nothing else for the pane, and the viewer in only one of two panes, beside the other's list (the owner, 2026-11-21).
    Read or Edit and Follow are the pane's own ("A viewer's Read or Edit and Follow are the pane's" in [views.md](views.md)): a tab view sets them for the Viewer view it opens and for any opened in the pane after, except where a folder's view keeps the Viewer's Read or Edit, which wins while it shows that folder; a tab view sees and keeps the pane's own, not the folder's (2026-12-05).
    The folder tree and the Info panel are the window's, so a tab view doesn't keep them.
  - **Applied, it does what the commands would**: Two Panes opens or closes the second pane as ⌘\ does;
    a folder kept is a step of Back;
    a setting kept is the pane's, as one chosen in the View menu (columns, widths and sizes the pane's, and the app's from then on; a search results view kept shows at once on results the pane shows).
    A folder that is gone opens the nearest one above, with a notice.
    Nothing stays linked: no item is checked, and a tab doesn't take later changes of the tab view.
  - **A tab view leaves folder views alone** (the owner, 2026-11-23).
    A folder with a view of its own shows it over what a tab view gave the pane, as in any pane.
    Replaced a Folder Views choice in each pane (Folder's View First, Tab View First, Not Used) that held only in the folder the pane was on as the tab view was applied, until the pane left it or a Folder View command ran there: it read as lasting, showed only in a tooltip, and cost a state of its own in every pane for a case that changing the folder's own view covers.
    A tab view saved with it reads without it.
  - **A window view is a number of tabs, the tab view each opens with (or none), the tab in front, and, if checked, the window's size (as now, typed between the smallest an explorer window can be and the screen's room, Maximized, or Full Screen; the owner, 2026-11-21), folder tree and Info panel.**
    A size kept on a larger screen is held to the room of the screen it opens on.
    It refers to its tab views by name, so a tab view changed shows in every window view that uses it;
    one removed leaves its tabs plain new tabs, and asks first, naming them.
    Each tab starts as a new tab from the pane you are in, then takes its tab view as it is first shown.
    It opens in a new window;
    with ⌥, in place of this one, as a workspace did.
  - **A tab view can be the one new tabs open with** (the Views window's Tab Views pane, None by default): New Tab and New Window take it once their tab is ready, New Window wherever it is chosen (in a window, from the Dock's menu, while Settings has the keyboard, with no window open).
    With no window open New Window's tab is the one that was in front in the window closed last, with one pane, at that window's place and size, and it takes the new-tab view as any new tab;
    a click on the Dock icon with no window open, and a second launch then, open the same (the owner, 2026-11-22; before, only New Window chosen in a window took it).
    A place of the Go menu chosen with no window open brings that tab back as it was and goes to the place: a tab opened for a folder.
    Duplicate Tab, Reopen Closed Tab, Move Tab to New Window, a window view's tabs, windows at launch and a tab opened for a folder don't.
  - **Keys: ⌥⌘1 to ⌥⌘5 apply tab views 1 to 5;
    the window views have none to begin with** (the owner, 2026-12-04: ⌃⌘1 to ⌃⌘5 until then, as a whole window is opened from a view far less often than a tab is given one).
    The keys go by the list's order, and Settings → Shortcuts gives the first five window views theirs.
    "In This Window" has none to begin with either (the owner, 2026-11-21): with no key on either, ⌥ shows it in the window view's place; given keys, it pairs with the window view's only while the two differ by ⌥ alone, as AppKit pairs only those, and otherwise both show. ⇧⌘1 to ⇧⌘5 were considered and dropped: ⇧⌘3, ⇧⌘4 and ⇧⌘5 are macOS's screenshot keys.
  - **The Views window** has Settings' layout: a toolbar of Folder Views, Tab Views and Window Views, its title the pane's.
    Folder Views is the Folder Views window as it was.
    Tab Views and Window Views list each by name with its key and what it keeps: drag to reorder (the first five can be given keys in Settings → Shortcuts), double-click to rename, Apply or Open, Edit…, Duplicate, Remove (which doesn't ask, but for a tab view in use) and Remove All… (which asks).
    Several rows can be selected (the owner, 2026-11-23): Duplicate copies each after its own, a drag moves them together in their order, and Remove (and ⌫) takes them all;
    Apply or Open, Edit… and a rename act on one alone, and are dimmed for several.
    Settings lists nothing of them.
  - **The sheets' Name is AppKit's combo box** (the owner, 2026-11-21): typed, or a saved view chosen from its list to save over it, which asks whether to load that one's settings into the sheet or keep the sheet's and save them in its place.
    A name counts as chosen only once the list closes on it.
  - **Tab View Options and Window View Options have a sidebar, and keep one height** (the owner, 2026-11-23).
    The Name is in the header;
    the sidebar lists the parts (for a tab view: Tab, then each pane's Folder, View and Search Results, under Left Pane and Right Pane, The Pane or The Active Pane; for a window view: Tabs and Window), and one part's rows show beside it, as Xcode's scheme editor does.
    A pane's View has Starts In, with Closes To beside it where it is the Viewer (each name over its pop-up, as Folder View Options' View);
    In Every View (Group By, Sort By, Folders First);
    and Each View's Options, as Folder View Options has them (the owner, 2026-12-05: "way too tall"): one view at a time, chosen by its icon in a bar of the six (Icons, List, Compact List, Preview Grid, Preview Rows, Viewer), each with a check while its options are all kept and a dash while some are, whatever the view it starts in; the chosen view's checkbox ("Stays as the pane has it" beside it while none are kept) and its lines, each with a checkbox of its own where the view has more than one, the view it starts in at first; a checkbox over them keeps every line of every view or none (2026-12-06, as Folder View Options). The page is as tall whichever view shows. Replaced, the same day: a row a view, opened to its lines, several at once.
    **Each preview view's lines** (the owner, 2026-11-30): Size, Captions (what, then where: two pop-ups), Background (2026-11-30) and Sidecar Files, each kept on its own (2026-12-06), in the order the toolbar's view menu and the status bar list them; replaced one Previews group of a layout, both sizes, captions and sidecars (the same day, before the two views were two), and before it one row of a size, a layout and the captions as one choice, cut off at the sheet's edge.
    **The Viewer's lines** (the owner, 2026-12-05: the Viewer's in one place, as in Folder View Options, rather than split over two parts): Background, Sidecar Files, Read or Edit, Follow and Picture Tools (one pull-down, as Folder View Options has it), each kept on its own by a checkbox of its own (the owner, 2026-12-06; kept all together under the view's checkbox from 2026-12-05). Follow is the one line Folder View Options hasn't. A new tab view from a pane in the Viewer keeps all five to begin with, as before. Replaced a Viewer part of its own with Opens the Viewer, Read or Edit and Follow (the owner, 2026-11-23), Look (the Viewer's background and sidecar choice) and Picture Tools, each checked apart, the tools a line each.
    Its Folder has the folder and Filters, the pane's filter bar kept whole: shown or hidden and what is chosen in it, an empty bar taking a pane's filters off.
    Every value starts at what the pane has now, or at what the tab view being edited keeps;
    Columns names the columns, "as this pane has them now" or "as saved".
    **The sheet shows everything a tab view sets** (the owner, 2026-11-30): no value is kept without a row of its own. Left out because a tab view doesn't set them: the app's own settings (Use More Memory for Speed, the opening rules, the tag keys; what a RAW shows was one until 2026-12-06, when it became each pane's, with the Viewer's other lines) and the moment's state (the selection, the scroll, the zoom).
    Replaced one column of cards that grew with each row, with a Left Pane / Right Pane switch, and a fifth row that showed only the size of the view chosen.
  - **The sheets are made once**: every control exists from the start, and a change shows itself in the controls it touches;
    a row that doesn't apply is hidden or dimmed, never made again, so a field keeps what is typed and the keyboard stays where it is.
    The sidebar's list alone is made again when the panes kept change, as its rows hold nothing typed.
    Tab goes from the Name to the sidebar, whose arrow keys choose the part, then along each row of the part shown, then down.
    A sheet taller than the window scrolls under its buttons.
  - **Names are unique ignoring case and how an accented letter is stored**, up to 80 characters;
    at most 20 of each are kept (the owner, 2026-11-22; 50, as workspaces had, was more than a menu can hold).
    Saving under a name another has saves over that one, which keeps its place and its id.
    A new one past the limit isn't saved, and a notice, Too Many Tab Views (or Window Views), says how many are kept and how to go on (the owner, 2026-11-23): remove one, or save over one by choosing its name;
    the sheet stays up under it, and its Manage Tab Views… (or Manage Window Views…) closes the sheet and opens the Views window.
    Duplicate past the limit adds nothing, and its notice says how many more copies fit.
    Replaced "No more tab views can be saved", which named a menu item that isn't there, and a Duplicate that said only that.
  - Kept with the preferences in `app-state.json` (`tabViews`, `windowViews`, `newTabViewID`);
    a file's `workspaces` is no longer read and is dropped at the next write.

## Back, Forward and the sidebar

- **Back and Forward move the history before the folder is read**, so two quick Backs go two folders back;
  the hold menus do the same.
  While such a move hasn't arrived, the pane remembers where the folder on screen is in the history and puts the index back there when a folder is opened, a read in place starts, or the move fails with the old folder still on screen.
  Back doesn't follow a folder renamed since it was visited, and Quick Look does nothing of its own when the window's folder changes.
- **A click on a sidebar row opens its folder at once.**
  Nothing waits to see whether a second click follows;
  the second click of a double-click only opens or closes the folder's branch in the tree.
  With Expand Folders with a Single Click on (View ▸ Folder Tree, the options bar's panel; no longer in Settings), the first click already does both, and the second does nothing more.
  A click on a path bar segment still waits 250 ms, as a double-click there edits the path.
- **Opening files: what a double-click and Return do is the app's, set apart for the file views and for Previews** (the owner, 2026-11-30).
  Settings → Files → Opening Files is a small grid, its columns Icons, List, Compact List and Previews, its rows Double-click a file (Open with its app, or Show in Viewer) and Return (Rename, or Show in Viewer), and under it "Apps, folders, installers, disk images and scripts always open."
  At first a double-click opens a file in its app in the file views and shows it in the viewer in Previews, as a view of pictures is for looking at them, and Return renames in both, as Finder's does.
  The setting is the app's, not each pane's (the owner, 2026-11-30): how the app answers a key or a click is the same everywhere, as the keys are.
  - **What isn't content always opens**: Show in Viewer sends a file to the viewer only where the viewer shows its content ("The viewer shows a file's content, or a card" in [views.md](views.md)); a folder or a browsable package goes in, an app launches, an installer, a disk image, an archive or a script opens, as Open does.
    Rename is as before.
  - **⌥-double-click makes the other choice once**, between the viewer and the file's app, for a file the viewer shows; what always opens opens.
  - **A double-click on one of several selected items acts on them all**, as in Finder: Open with its app opens them all, Show in Viewer shows the selection in the Viewer view from the one double-clicked ("Several items selected are stepped through as the selection" in [views.md](views.md)).
    The first click of the double-click narrowed the selection to the item clicked, as a click does; the second gives the selection back, the item leading.
    Replaced: a double-click acting on the item double-clicked alone.
  - ⌘O, ⌘↓ and the right-click menu's Open always open, whatever the setting.
  - **"Open" is no longer a choice of Return** (the owner took it back, 2026-11-30): a file saved with it reads as Show in Viewer, in both columns, which opens a folder, an app or what the viewer doesn't show as Open did, and shows the rest.
  - Edit is File ▸ Edit in… (⌘E) and the file's context menu.
  Replaced "Double-click always opens" (it replaced a "Double-click a file to: Edit" setting, which sent zips, pictures and PDFs to the text editor too, and a saved value of that is still ignored), and a Return key setting of Renames or Opens for every view.
- **An item opened from another app waits for the items given before it for 3 seconds at most**, so a disk that doesn't answer holds up only its own item.

## The folder tree's options

The plan they were built from, with the reasons for each and what was dropped, is [records/folder-tree.md](../records/folder-tree.md).

- **Six options, each on or off on its own, the app's** (the owner, 2026-12-01): Fold Folders You've Left, Shorten Long Folders, Pin Parent Folders While Scrolling and Button Back to Your Folder, Expand Folders with a Single Click (today's setting moved out of Settings), and Favorites in Their Own Section (the owner, 2026-12-03: Settings → Browsing's last setting, "Show favorites", moved here, and Browsing went with it), all off at first (Pin Parent Folders and Button Back were on until the owner turned them off, 2026-12-02).
  Mark Your Folder on the Scroll Bar, marks beside the tree's scroll bar for your folder and the other pane's, was taken out (the owner, 2026-12-02).
  Nothing that moves rows by itself is on until it's chosen.
  They are the app's, not a window's or a tab's, as how the app answers a click is the same everywhere; what the tree shows stays the tab's: its root and its open and folded folders, kept as each tab and window is left.
  The options are saved; the open and folded folders aren't kept over a quit.
- **No Return to Home Automatically, and no pin to keep a folder open** (the owner, 2026-12-02): taking the tree back to Home by itself moved the whole tree, often under the click that opened a folder, and the pin was more clutter than it was worth.
  The root moves only for a folder outside it, as before the options; Home in Locations, the home folder kept as a favorite, and Go ▸ Home root it at Home, and Use as Tree Root at the folder until one outside it opens.
  Another favorite in Home leaves the root where it is: rooting the tree at Home for each would be Return to Home again, for favorites.
- **They are in an options bar at the sidebar's foot, View ▸ Folder Tree, and a toolbar item**, Folder Tree Options, in Customize Toolbar only (the owner, 2026-12-02).
  The bar is the status bar's height, its line one with the status bar's across the window.
  It names the tree's top, or the Trash while the folder on screen is in it: the tree, which doesn't show the Trash, stays where it was (the owner, 2026-12-02).
  It holds the root as a pop-up of the places in Locations, each opened as a click on its row there opens it, and Use "…" as Tree Root; Fold Folders You've Left and Shorten Long Folders as buttons, the two turned on and off most; and the button of the options panel, which has all of them.
- **A root change keeps the tree's open folders**, so Home comes back as it was left after a trip to the disk; a branch kept while the tree was elsewhere is read again when it comes back.
  Go ▸ Home with the tree already at Home keeps them too: it no longer closes every folder.
- **A branch folds after two moves away**, a move being any folder opened in the pane, so going back and forth doesn't fold and unfold.
  A favorite or a place in Locations reached by a step of the keyboard opens and leaves the tree's top where it is; a click on one roots the tree as before (the owner, 2026-12-02).
  Steps of the keyboard through the tree (the arrows, Page Up/Down, ⌘↑) aren't moves: they are looking around, and fold nothing; a click, and a folder opened any other way, is a move (the owner, 2026-12-02). The tree knows a step by its open request, which the window hands back with the folder.
  Never folded: a folder above the one on screen and above the other pane's folder; that folder itself folds by the same rule as the one on screen, so a folded row opened in the other pane (⌥-click) stays folded (the owner, 2026-12-02).
  A folder opened only to look in, never gone into, folds too, drawn as a closed row: with nothing inside to lose it is one, and keeping it out of folding left folders open for good (the owner, 2026-12-02).
  Opening a folder never opens or closes its own row: a folded or closed row stays so until a hand opens it, so nothing opens by itself; a folded row whose folder is opened keeps its trail.
  A folded row keeps the folders open inside it and a trail to the last one used, which a click opens, and ⌘↓ (Open Selected Item) on the row too, where Return stays opening and closing it (the owner, 2026-12-02); ← closes it and what it kept, and on a folded row drawn as a closed one (no trail, nothing open inside) also goes to its parent, as on a closed row (the owner, 2026-12-02).
  The trail is plain grey text, in a pill only under the pointer, and the chevron is a closed row's, in its color too: a closed row never has a trail, so the trail is the mark (the owner, 2026-12-02, after a doubled chevron read as "skip ahead" and a pill at rest looked uneven).
- **A long folder is one of more than 9 subfolders; on the path it shows one unbroken run of two on each side**, stretched for the folders open in it (folded ones too), those shown by hand and the other pane's way, with one "N more" above and one below; one folder left out is shown rather than counted.
  A click on "N more" shows its own folders only, until the folder is closed.
  "N more" is a row the arrow keys stop on (the owner, 2026-12-02): it opens nothing; → or Return shows its folders and goes on to the first, ← goes to its folder.
  A long folder has a run of its own: made two on each side of the way in when the way enters it, kept while the keyboard steps among the folders it shows, so nothing slides under the selection and the arrows reach "N more", and made again around the folder for a click (which shows the folders around the one clicked, once the tree tidies) and for a folder it doesn't show (typed, from the pane, Go); a folder it shows, reached any way but a click, keeps it. Opening a folder in a long folder shown whole (the one on screen) shortens it around that folder (the owner, 2026-12-02, after the run re-centred on each arrow step, after keeping rows as drawn left lists whole, and after a click near the run's edge stopped showing the folders around it).
  The top of the tree, the home folder (the owner, 2026-12-02) and a folder never been in list everything; so does the folder on screen, unless it was drawn short as it was opened: opening a folder doesn't change how its subfolders are listed, as it doesn't open or close its row (the owner, 2026-12-02, after the first click of a double-click that closed a long folder listed it whole first). A folded row draws none of its subfolders, so it isn't drawn short: a folded long folder unfolded by a double-click lists everything (the owner, 2026-12-02).
- **A click or a key in the tree waits to tidy until the pointer or the keyboard leaves the tree** (the owner, 2026-12-02; keys, the owner, 2026-12-02). A click opens and selects its folder at once, but nothing folds or shortens and no row moves while the pointer is on the tree: the rows are only added to, by the branch a click or double-click opens and the folders "N more" shows. A key in the tree waits in the same way, a click before it or not: the arrows, Page Up/Down, ⌘↑, Return, ⌘↓, Space and a name typed.
  The tree tidies, folding and shortening as the moves made say, counted in the order they were made, once the pointer leaves the tree (after a drag or a menu holding the pointer has let it go) or the keyboard leaves the sidebar (Tab, a click in the file list, the path bar). There is no wait after the pointer leaves (the owner, 2026-12-02).
  The selected row stays where it is on screen, as far as the tree can scroll for it, the "Folders" label over the tree, which keeps its height while the tree waits, included; the rows that were in view slide to where they now are and those new to the view fade in, at once with Reduce Motion.
  A key keeps the tree waiting, a text typed in it too: while the tree is filtered it doesn't tidy at all, not even for the pointer leaving, so nothing folds under the filter, unless a click opened a row of it ("Typing in the tree filters it"). Anything else tidies first: a folder opened any other way (the file list, the path bar, Go, Back and Forward, File ▸ Open), another pane, tab or window in front.
  It replaced a name typed tidying first, and the arrows waiting only after a click: with no click before them they shortened a long folder listed whole as soon as ↓ went into it (the owner, 2026-12-02: no keyboard navigation tidies).
  While it waits, each folder opened is drawn as the folder on screen is, so the rows are only added to, and a hidden folder or a package listed for the way to the folder on screen stays listed; the tree is scrolled to the selection only for an arrow's step, not for rows coming or going around it, nor to a clicked row the tree's foot cuts.
  A chevron pressed, a "N more" clicked and a pinned parent clicked wait in the same way as a click on a row. A folder read again above the row last pressed, or a note under a row coming or going, doesn't move that row: the tree scrolls for it, as far as it can, with no room added. A branch closed near the foot of a scrolled tree still pulls the rows down, as the tree can't stay scrolled past its end; that is the hand's own change, not tidying.
  It replaced tidying at once with the clicked row kept under the pointer, over room left above the rows where the tree couldn't scroll for it (the owner, 2026-12-02): even with that row still, things moving around the pointer were distracting. Tidying only once the keyboard reaches the file list was weighed and dropped: browsing the tree and then only looking at or scrolling the files would leave it untidy.
- **The button back to your folder is at the tree's right edge**, at most half its width, past where most names end (the owner, 2026-12-02).
- **Typing in the tree filters it** (the owner, 2026-12-03; the mock is `docs/mocks/tree-filter.html`).
  Typing with the keyboard in the tree starts it, as in the file list. A bar across the top of the tree shows it, the list's filter bar with the name typed alone (no Add to Filters, no menus of filters, and no "⇧Space types a space", for want of room): the text typed (no caret), how many rows match of those it looked through, a menu of Fuzzy and Contains, and a ✕ that ends it; red while nothing matches. It takes the place of the Folders label, or in the integrated layout sits over the list. ⌫ takes a letter back, ⌥⌫ a word, ⇧Space types a space.
  - **Fuzzy or Contains, from the bar's menu**, as in the list, Fuzzy at first. The tree is the tab's, so the choice is the tab's, saved with it and kept by Reopen Closed Tab and Duplicate Tab; a new tab or window starts with the mode chosen last in any tree. It is apart from the list's mode.
  - **It looks in the rows the tree lists, every "N more" opened.** At the first letter each "N more" shows its folders, and they are filtered with the rest; they stay shown when the filter is cleared or ended with Esc, and are shortened again only at the tree's next tidy (the pointer or the keyboard leaving the tree, or a folder opened another way).
    A folded row is matched by its own name only, drawn without its trail: it doesn't unfold, and what it keeps isn't looked in. A closed folder's subfolders, never listed, aren't either; nothing is read from the disk for it. Go To finds the rest.
    In the integrated layout the favorites and the places in Locations are filtered with the folders, by their names, under their headings; the separate Favorites list, which hides nothing, keeps selecting the first name that starts with what is typed.
  - **Each match shows with the rows above it**, dimmed, at their indents, and the way to the folder on screen always shows, so the filter never hides where you are; with nothing matching, nothing is shown.
  - **The selection** goes to the nearest name from the row the keyboard is on down that starts with the text, then one that contains it, then the best fit, as in the list. ↑ and ↓ go through every row shown, the dimmed ones too; Home, End, Page Up and Page Down too.
  - **Nothing opens while typing or stepping with the arrows**, so the pane changes only when asked. The row the keyboard is on is drawn selected, and the folder on screen, where it is another row, as an inactive selection.
    Space opens the selected folder in the pane and keeps the filter: no move, as a step of the arrows. Return, →, ⌘↓ and File ▸ Open open it and end the filter, a move that waits to tidy as a key's does ("A click or a key in the tree waits to tidy"); a favorite or a place opens as Return opens it. → also opens the folder's branch, as → opens a row drawn closed (a folded row opens with what it kept open), so its subfolders are there to go on into; Return and ⌘↓ leave the branch as it was (the owner, 2026-12-03, replacing "a second → opens it"). ← and ⌘↑ do nothing while filtering; ⌥Return opens the row in the other pane, ⌘-click in a new tab.
  - **A click opens its folder, and the filter stays while the pointer is on the tree**, so no row goes from under it; it ends, and the tree tidies, when the pointer or the keyboard leaves, unless the text was typed further or erased after the click: the keyboard has the filter again. Meanwhile the way to the folder that was on screen before the click stays shown, dimmed, so the rows are only added to. A click is a move. An ⌥-click opens the row in the other pane and leaves the keyboard's row as it was. A chevron, a heading or a double-click opens and closes nothing while filtering.
  - **Esc ends it on the folder on screen**, its row selected and kept where it was drawn, as far as the tree can scroll for it: the last one Space opened, whatever row the arrows reached since, or the one it started on. It counts no move and folds nothing. The filter also ends when the keyboard leaves the sidebar, when another folder is opened another way (the list, the path bar, Go, Back and Forward), and when another pane or tab comes in front; it isn't kept for a folder, as the list's typed name isn't.
  - While filtering, the pinned parents and the button back are hidden: the dimmed parents and your folder's way say the same.
  - **The window's commands act on the row drawn selected** (Copy, Copy Path, Open in Terminal, Use as Tree Root, Add to Favorites…): the filter's row, not the folder on screen. A press on the empty space of the filtered tree keeps the folder on screen, and the filter. The pointer on the filter's bar is on the tree. A favorite or a place opened from the filter by Space or a click leaves the tree's top where it is, as a step of the arrows onto one does, so no row moves under the filter. A long folder opened from the filter is short again once the tree tidies, as the tree would have drawn it.
  It replaced type-to-select, which looked from the row after the selected one down and round from the top, then behind "N more" and in folded rows, opened each match as it was typed, showed nothing of what was typed, and needed a reset timer, a reveal taken back when the next letter moved the match, and one typed name held to one move. With folding and shortening hiding folders the tree knew, it reached them one hidden match at a time; the filter shows them all at once. It also replaced "the sidebar doesn't filter as the file list does" (`left-out.md`), whose reasons it answers: it keeps the parent folders, and the way to the folder on screen.
  Dropped: matching inside folded rows (a folded row is a branch left on purpose), opening the selection as it changes while typing (each letter would open a folder), → as Space (it would only repeat Space, where as Return it goes on into the tree), Contains alone (the owner wanted the list's choice), and the field alone in the label's place at the label's height (the list's bar, the same in both layouts, was wanted).
- **Favorites and Locations in their own section look as they do in the tree** (the owner, 2026-12-02): the same headings, chevrons and indents; only the list they are in is their own.
- **Favorites are changed where they are shown** (the owner, 2026-12-03), as Finder's sidebar is: Add to Favorites, a drag to reorder, Remove from Favorites, and Change Icon… in a favorite's right-click menu.
  Where they show is Favorites in Their Own Section, among the folder tree's options.
  Replaced a list of the favorites in Settings → Browsing (Add, Remove, Change… and Restore Defaults, and an icon grid of 23): it did what the tree does, and an icon was the one thing only it could change.
  - **Change Icon… offers about 240 of the system's symbols** (SF Symbols), in groups of what they are about, each found by a word for it (its name, its symbol's name, words such as "pets" or "git");
    no icons of the app's own.
    They are a list kept in the app (`FavoriteSymbols`), which a new symbol joins in one line.
    What is typed is split into words as the symbols' names are, at spaces, dots and dashes, so "Wi-Fi", "doc.text" and "aid" (of "first aid") find theirs.
    Only the symbols the running macOS has are offered; a favorite saved with a symbol it hasn't (from a later macOS) shows a folder.
    Dropped: every symbol the system has, about 8,600, read with Apple's search words from the system's undocumented CoreGlyphs files, which a later macOS may change, and most of which are letters, numbers and arrows.
  - **The picker is a popover as Tags… is** (the owner, 2026-12-03): a title, a filter with the keyboard, then the symbols in a grid of 8 with the favorite's own marked, and the name of the one highlighted at its foot.
    The arrows move the highlight while the filter keeps the keyboard, Return or a click gives the favorite that icon and closes it (a favorite has one icon, where an item has several tags), and Esc clears the filter, then closes it.
  - The file keeps a favorite's symbol (`symbol`) and the nearest of the 23 icons there were before (`icon`, a folder for the others), so a release from before keeps the favorite, with that icon.
    A favorite whose icon a file doesn't name, or names wrongly, is kept with a folder's; before, it was dropped.

### How the folder tree behaves

The owner's list (2026-12-02; 7 and 24–27, the filter, 2026-12-03), each line a test in `Tests/FTAppKitTests/Sidebar/FolderTreeBehaviourTests.swift`, 24–27 in `TreeFilterBehaviourTests.swift`, numbered as here:

1. A click opens the folder and leaves its row as it is; a double-click also opens or closes its branch; with "Expand with a single click" a click does that too.
2. ↑ ↓ move one row and open it, past the Favorites and Locations headings, and stop on "N more", which opens nothing.
3. → opens a closed branch, goes into an open one, unfolds a folded row, and on "N more" shows its folders and goes to the first.
4. ← closes an open folder, even an empty one; on a closed one goes to its parent; on a folded row closes it, and also goes to the parent when it looks closed (no trail); on "N more" goes to its folder.
5. Return opens or closes the branch, and on "N more" shows its folders; ⌘↓ does the same, but on a folded row with a trail goes to the trail's folder.
6. Space on "N more" does what → does, on a folder what a click does; Page Up/Down move a page, ⌘↑ goes to the parent.
7. Typing filters the tree: the rows that match, Fuzzy or Contains, each with the rows above it dimmed, and the way to your folder; the keyboard goes to the best match, and nothing opens.
8. An arrow onto a favorite or a place in Locations opens it and leaves the tree's top; a click on Home or a disk roots the tree there, and so does Home kept as a favorite.
9. An open folder folds after two moves away; steps of the keyboard aren't moves.
10. Folders above your folder, and above the other pane's, never fold.
11. A folded row: a closed row's chevron and a trail to where you last were, which a click (or ⌘↓) opens; →, its chevron or a double-click unfolds it with what was open; opening its folder keeps it folded, and its trail.
12. A long folder you pass through shows two on each side of the way, one "N more" above and one below; a single folder left out is shown, not counted.
13. A click in the list makes it again around the folder clicked, two on each side, as the tree tidies.
14. Steps of the keyboard keep the list as it is, so ↓ reaches the "N more" below.
15. A folder the list doesn't show, reached another way (typed, the pane, Go), makes the list again around it; one it shows keeps the list.
16. "N more" shows its folders by a click, →, Return or Space, until the folder is closed.
17. The list stretches for open subfolders, the other pane's way and folders shown from "N more".
18. Your folder lists all its subfolders, unless its list was short when you opened it; a folded row is no list, so a folded long folder double-clicked lists everything.
19. Home, the tree's top, and a folder never been in list everything.
20. A long folder you've left, while still open, shows the run around where you last were.
21. A click or a key in the tree waits to tidy: until the pointer or the keyboard leaves the tree, nothing folds or shortens and no row moves; then it tidies, the selected row staying where it is as far as the tree can scroll for it.
22. Each pane has its own tree top, and each tab its own tree.
23. The bar names the tree's top, or the Trash while it is on screen; its menu lists the places in Locations and "Use … as Tree Root", dimmed where it would do nothing.
24. While filtered, ↑ ↓ go through every row shown and open nothing; Space opens the row's folder and keeps the filter; Return, → and ⌘↓ open it and end the filter, a move that waits, → opening its branch too; ← does nothing.
25. The filter looks in every "N more", which stays shown after it until the tree next tidies; a folded row matches by its name only, and nothing in it is looked in.
26. Esc, the bar's ✕ or the text erased ends the filter on the folder on screen, the last one Space opened; a click opens its row and keeps the filter until the pointer or the keyboard leaves the tree; the keyboard leaving, or a folder opened another way, ends it.
27. Fuzzy or Contains is chosen in the bar and is the tab's, saved with it; a new tab starts with the one chosen last in any tree.

## The Info panel in a window of its own

- **The Info panel can be a window of its own, one for the app** (the owner, 2026-11-26).
  The button left of the panel's close button (the symbol of Advanced Search's button) puts it in a window beside the app's windows;
  the same button there puts it back in the window.
  It is an ordinary window, which goes behind the app's windows as Finder's Inspector does, and is never the main window.
  When the app comes to the front from another (⌘Tab, the Dock, a click on one of its windows), it comes up too, over the window it describes, when that window has the keyboard;
  not while it is minimized, nor over Settings, a sheet or an alert in front (the owner, 2026-11-26: it stayed behind that window and other apps' windows).
  It describes what the window in front selects, and follows another window as it comes to the front. ⌘I shows the panel the way it was last shown, in the window or in its own: there, it comes to the front with the keyboard, and goes when it has the keyboard already (the owner, 2026-11-26: no key of its own; ⌘I and the toolbar's button are the one way).
  Where it is and whether it is shown are kept between launches (`infoPanelPoppedOut`, `infoPanelPopOutShown`), and its size and place as they change, so it opens again as it was.
  It is resized but never zoomed or full screen, and it can be minimized: ⌘I brings it back from the Dock.
  Tab gives the keyboard back to the window it describes (the owner, 2026-11-26).
  Its buttons and the panel's close button are 24 pt, their symbols 13 and heavy, in the text's own color (the owner, 2026-11-26: at 18 and 10 they were too small to see, and in grey, a lighter one at semibold and then the title's at bold, they looked dimmed).
  While it is out, no window shows the panel in its column: one asked to (a window view) shows the other window instead.
  While it has the keyboard, the menus act on the window it describes, ⌘I among them, and Copy and Paste on its text when text in it is selected.
  It comes to the Space in front and beside a window in full screen, hides while the app is hidden, and hides when the window it describes closes until another window comes to the front (the owner, 2026-11-26, from a review).

## The toolbar

- **The default toolbar is groups in pills of their own, and only the title and a search field are always there** (2026-11-17).
  A toolbar not customized holds the folder tree;
  Back, Forward, the title and the clipboard;
  the View Mode Menu and Sort;
  Filters and Search;
  View Options, Two Panes and the Info panel, each group a glass pill of its own.
  A toolbar saved before keeps its items; one saved as an earlier version's default, never customized, takes today's (Filters came so, 2026-11-29).
  The title says where the window is, and ⌘F needs a search item on the toolbar.
  View ▸ Customize Toolbar… and a right-click on the toolbar customize it.
- **Customize Toolbar offers the items in groups, as the menus group them** (2026-11-17): going about, the title, how the folder is shown, the search field, the panes and panels, opening the selection, changing files, the clipboard, undoing, where items are, the app, and the space last, where the system puts its own.
- **The toolbar's title is in the label's color** (2026-11-20), dimmed only while the window isn't key.
  Replaced Finder's grey, which read as disabled beside the toolbar's black symbols.
- **The View Mode Menu is the view switch in one button** (2026-11-17), for a toolbar short of room: 36 pt where the five-segment switch is about 170.
  It shows the symbol of the view on screen, and its menu has the five views.
  It is in the default toolbar;
  the switch stays in Customize Toolbar, and both can be in a toolbar at once.
  Dropped: a switch that folds itself into the button, as Finder's does (the owner asked for two items to choose from).
- **The search field folds to its magnifier when the toolbar is short of room, and Compact Search is the field folded until it is used** (2026-11-17).
  Once the title is down to its least width the field folds, before any other item goes to the » menu, and opens again when there is room for it and 12 pt more, so a window at the edge doesn't open and fold it in turn.
  The room is reckoned with the field at its own width: let go, it narrows before the toolbar decides, or a full toolbar would fold it for want of room it only lacked while the field was wide, and open it again in the room it left.
  In use (the keyboard, text, or results in its pane) it is open whatever the room.
  Compact Search, in Customize Toolbar, is the same field folded until used;
  a toolbar holds one of the two.
  The saved order names the item, never its form.
  Dropped: Finder's one item that decides for itself (the owner asked for two to choose from);
  the system's round magnifier around a stand-in field (items came back from the » menu about 60 pt late);
  holding the system's field folded with width constraints (Esc had to be pressed twice);
  hiding an item for a moment to lay the toolbar out again (it flickered).
- **The hidden-files button is one symbol, shown on while hidden files show** (2026-11-21), so it never looks like Quick Look's eye.

## Menus and keys

- **The menus keep Finder's order and groups, and what Finder doesn't have sits beside the item of Finder's it is most like, in the menu it would be looked for.**
  So Calculate Size sits where Finder has Get Info;
  Compress, Extract and Extract To stay together;
  Deselect All (⌥⌘A, Finder's key) and Invert Selection follow Select All, Deselect All as an item of its own where Finder shows it with ⌥;
  and what goes to and from the system's clipboard (Copy Path, Copy Contents, Paste as File) follows Cut, Copy and Paste.
  Layout is the app's own menu, after View, as Finder has nothing like it (2026-11-21).
  The commands for the two panes stay in the five menus they are in (File, Edit, View, Go, Window), each with the commands of its kind, not in a menu or submenu of their own.
  Window keeps Finder's four tab items together, with Switch to Other Pane after them.
- **An item's right-click menu starts with Open and Open With**, as Finder's does, and has Compress, Extract, Extract To and Convert Images in a group after Rename, Duplicate, Move to… and New Folder;
  the tag colors and Tags… come after both (Tags… under the colors, as in Finder: 2026-11-26).
  Share…, Save as Template, Add to Favorites, Open in Terminal and Show in Finder are one group after them, what hands the items to something else and leaves them as they are (the owner, 2026-11-21).
- **The File menu is in the right-click menu's groups** (the owner, 2026-11-21): opening and looking (Open, Open With ▸, Open in Viewer, the Open in … items, Edit in, Quick Look, Calculate Size, Reveal in Folder, Show Original);
  what changes the items (Rename, Duplicate, Make Alias, Move to…);
  what makes files of them (Compress, Extract, Extract To…, Convert Images…);
  the tag colors and Tags… (2026-11-26: Finder has them at the end of its File menu, where this one has closing);
  what hands them on (Share…, Add to Favorites, Open in Terminal, Show in Finder);
  then Move to Trash, with Delete Immediately… as the item ⌥ shows in its place, and Eject.
  Calculate Size is with opening and looking as it changes nothing.
  Open With ▸ is in File as in Finder's.
  Edit keeps its clipboard items at the top level.
- **A menu shows a key the window handles, and never takes it.**
  The menu bar takes only keys with ⌘ or ⌃ (`ApplicationMainMenu`), so an item may show F2, F5, F6 or ↩ while a text field or a dialog keeps them.
  Rename shows ↩ while Return renames in the view on screen (the menu bar follows the window in front, the right-click menu its pane), and F2 while Return shows the file in the viewer, and in the Viewer view, where Return is the file's; Help and Settings → Shortcuts show ↩ while Return renames in any view, the hint saying where.
  The right-click View As and Sort By submenus show the keys View has.
- **⌘⇧= is ⌘+** when a key is recorded or compared in Settings → Shortcuts, as most keyboards type + with Shift;
  not with ⌥, which types another character.
- **A long name in a menu loses its middle, so the menu keeps its width.**
  Past 24 letters (a Chinese, Japanese or Korean letter or an emoji counts as two) a name keeps its start, its last five letters and its extension around "…", as Finder's menus do, in every menu that names a file, a tab, a saved view or a preset.
  Only menus are shortened: the undo history, notices, tooltips and titles keep the whole name.
- **The keys that differ from Finder's**, each for the reason beside it;
  every other key Finder has means here what it means there:

  | Key | In Finder | In File Trail | Why |
  |---|---|---|---|
  | ⌘K | Connect to Server | Go To | The app has no Connect to Server; ⇧⌘G, Finder's Go to Folder, does the same (inferred). |
  | ⌘E | Eject | Edit in Text Editor | The owner's choice, 2026-11-23; Open in Viewer's from 2026-11-20 until then, now Space alone (⇧⌘E as well until 2026-12-04). Eject has no default key. |
  | Space | Quick Look | Open in Viewer | The owner's choice, 2026-11-23: the viewer shows a file with the keyboard, in the Viewer view as a passing look since 2026-12-04. Quick Look keeps ⌘Y, and Settings can give it Space back (`views.md`). |
  | ⌘R | Show Original | Refresh | Show Original has no default key. |
  | ⌘3 | as Columns | as Compact List | There is no column view; ⌘4 is Preview Grid, as Finder's is Gallery, and Gallery's like, the Viewer, is ⌘6, the next key after the five views (2026-12-04). |
  | ⇧⌘C | Go ▸ Computer | Copy Contents | It pairs with Paste as File's ⇧⌘V, and pressed out of habit only replaces the clipboard. |
  | ⇧⌘P | Show Preview | Command Palette | Sublime Text's and VS Code's key; the app has no preview column. |
  | ⇧⌘T | Show Tab Bar | Reopen Closed Tab | Safari's key; the tab bar shows whenever there are tabs (inferred). |
  | ⇧⌘F | Recents | Show Filters | The filter bar is shown and hidden far more often than the last results are brought back, and the key sits with ⌘F and ⌥⌘F; Show Last Search Results has no key until one is set (the owner, 2026-11-29) |
  | ⇧⌘R | AirDrop | Use as Tree Root | (no reason recorded) |
  | ⌥⌘T | Hide Toolbar | Open in Terminal | (no reason recorded) |
  | ⌥⌘F | Go to the search field | Advanced Search… | ⌘F already goes to the field, results or none; the box is the field made larger (inferred, 2026-11-25). |
  | ⌥⌘W | Close All (Close Other Tabs in a window of tabs) | Close Tab | ⌘W closes the pane first ("⌘W closes the pane it is in first"). |
  | ⌥⌘⌫ | Delete Immediately, anywhere | Delete Immediately, in the Trash only, always asking Finder's question first | Outside the Trash the key does nothing, whichever way it arrives, so a slip can't delete for good. |
  | ⌃⌘1–⌃⌘5 | Group By, Sort By | Nothing to begin with | Sort By and Group By have no keys here; the window views had these until 2026-12-04 (the owner), and Settings → Shortcuts can give them to either. |
  | ← → in the Viewer | In Quick Look, the previous and next item | Select the previous and next item, for every kind of file and folders too (2026-12-06); ⇧← ⇧→ extend the selection; ⌥← ⌥→ move the file sideways (a movie's five seconds, a picture or a PDF page wider than the pane) | Stepping through a folder of pictures is what the viewer is most used for, and it has the keyboard while it shows a file (the owner, 2026-11-29); replaced ⌥← ⌥→ for the files. |
  | ⌘A in the Viewer | In Gallery view, every item | What is in front: inside the one item shown (its text, the text Live Text found, or the whole picture as Select Area's area); every item with two or more shown, or none | "⌘A selects what is in front" in [views.md](views.md) (the owner, 2026-12-06). |
  | Z, J, H, E, I, C, L, R, ⇧R, A, ⇧A, Q in the Viewer | Type to select | The picture's tools: the last zoom or fit, embedded JPEG or RAW, histogram, exposure warnings, info, Compare, Sync Pictures, rotate right and left, the focus point and the zoom to it, Scores | The viewer never filters, so its letters are free while it has the keyboard; Z and C are Lightroom's, and ⌘R is Refresh (the owner, 2026-11-29); A for the camera's AF point, Q for quality (the owner, 2026-12-05). |

  Keys Finder has for the same command here too include ⌃⌘T (Add to Sidebar, here Add to Favorites), ⌃⌘A (Make Alias), ⌃⌘N (New Folder with Selection), ⌥⌘V (Move Items Here), ⌘J (View Options), and Go's ⇧⌘O Documents, ⇧⌘D Desktop, ⌥⌘L Downloads and ⇧⌘A Applications (the owner, 2026-12-04; none of the four had a key before).
  Keys of the app's own that Finder doesn't use: ⌥⌘1 to ⌥⌘5 Tab View 1 to 5, ⇧⌘V Paste as File, ⌘U Swap Panes, ⌘\\ Two Panes, ⌃⌘C and ⌃⌘X for the clipboard you add to, F2, F5 and F6, ⌘9 Zoom to Fit and ⌥⌘G Go to Page, Preview's keys.
- **Keys too rarely used are left for Settings to give, and choices made once are never given one** (the owner, 2026-12-04).
  No key to begin with, each can be given one in Settings → Shortcuts: Window View 1 to 5 (⌃⌘1 to ⌃⌘5 until then), File Trail Help (?), Duplicate Pane (⌥⌘\\), Show Clipboard (⌃⌘V), and the second keys of Open in Other Pane (⌥⌘E) and Open in Viewer (⇧⌘E).
  ? on its own is no command's now, so the list types it as it types any other character.
  Never given a key, and not listed in Settings → Shortcuts (`keyless` in the shortcut table): the captions, the background behind pictures, the sidecar files, the List's column toggles, four of the folder tree's options (Pin Parent Folders While Scrolling, Button Back to Your Folder, Expand Folders with a Single Click, Favorites in Their Own Section), Customize Toolbar…, Manage Folder Views…, Keyboard Shortcuts, Revert to Saved View, Update Folder View and Folders First.
  The menus and the command palette keep them, and a key saved for one before is dropped, so it goes back to the command that has it by default.

- **The command palette lists every command.** ⇧⌘P, or View ▸ Command Palette…, lists every row of the shortcut table and the menu items that aren't in it, so a command with keys but no menu item can be found too.
  Each row has the command's name, where it is in the menus, its keys and a check for what is on, and the selected command's line from Help says what it does.
  What a new command needs to be in it is in `docs/process/commands.md`.
  - **A command that can't run now is dimmed**, as the menu dims it, and listed after the ones that can;
    Return on it beeps.
    Hiding it would make the command seem missing.
  - **Typing matches the name as the list filter does in Fuzzy**, and the menu place after any name, so "go doc" finds Go ▸ Documents.
    Among commands that fit alike, the one named just what was typed comes first, so "copy" and Return run Copy and not Copy to Other Pane;
    then the one run from the palette most recently;
    then a command whose whole name begins another's.
    With nothing typed it lists up to five run lately, then every command by group.
  - **Help's lines say more than the command's name**, so a command whose name isn't enough (Two Panes, Add Name to Filters, Copy Contents) is explained where it is found.
  - **The pointer selects the row it is over only once it has clearly moved** since the keyboard last chose a row, so a hand brushing the trackpad on its way to Return doesn't change the command Return runs.
  - **The command goes as its menu item does**: the box closes first and gives the keyboard back to what had it.
    From Settings or Help, ⇧⌘P brings the browsing window in front and opens the box there.
  - **Nothing is typed into a command** (Go To takes paths), **and files and folders are not listed** (Go To finds them).
    In a tab with one pane, Close Tab isn't listed beside Close Pane, which reads Close Tab there.
    Any key given to the palette in Settings opens and closes it.

## Help

- **The guide is on the web; the app keeps the reference** (the owner, 2026-12-04: the app's Help was out of date and thin, and a guide rich in pictures, videos and things to try would make the download bigger).
  File Trail Help (the Help menu, the toolbar's Help button, any key given it in Settings) opens the guide at `HelpSite.address` in the browser.
  The guide is built from `site/` with the README's screenshots, which `scripts/readme-screenshots.sh` takes from the real app ([site/README.md](../../site/README.md)), and published to the `gh-pages` branch by `scripts/help-site.sh publish`, by the owner or with the owner's yes.
  A page opened in the browser is the browser's connection, as About's GitHub button is, not one of the app's ("No network connections" in [privacy.md](../privacy.md)).
  The Help window stays for what a web page can't do: each command with the keys the person has given it, and the lines the command palette shows.
  Help ▸ Quick Reference (the owner, 2026-12-04; before, Keyboard Shortcuts) and the search field's Help open it, titled File Trail Quick Reference so it is told apart from the guide.
  Its ten topics are the guide's ten guides, in their order, each a short line for each thing with the keys it has now, and each section has a "Guide ↗" link to its place in the guide (`HelpSection.guide`); the search syntax stays whole, as it is needed while typing a search, offline too (the owner, 2026-12-04).
  Replaced five topics of long paragraphs, which the guide now says better, with pictures.
  Each of its topics has Open in the Guide, which opens the guide's page for it (`HelpSite.topicPages`); `site/app-links.json` lists the same pages, so the site's build fails when one is gone, and a test checks that the two agree.
  Replaced: File Trail Help opening the Help window.
- **The first launch shows a Welcome window** (the owner, 2026-12-04).
  It names four things to try, each with the keys its commands have, and Open the Guide (Return) opens the guide and closes it; Close or Esc closes it.
  It comes only while the favorites haven't been set up, which the first window does at once: so once, and only for a new install, never for someone updating.
  A run a script drives starts from nothing every time and never shows it.

## Settings and the app's files

- **Settings keeps its own row and card layout.**
  Its controls are the system's, but the page layout is not a control, and a dozen layout tests pin its frames, so `SettingsMetrics` keeps its layout constants;
  moving it onto `NSGridView` and `NSStackView` is not worth that.
- **Settings opens at 800 by 600, its page at most 600 wide** (the owner, 2026-12-03: 720 by 540 was too small, and Shortcuts' rows had little room; 860 by 640, tried the same day, too big).
  It can be made as small as 680 by 420, and opens at the same size each time.
  Replaced: 720 by 540, the page at most 560 wide.
- **Settings → Shortcuts has fixed columns: ↺, Key 1 and Key 2** (the owner, 2026-12-03: a tag key's place for a key showed only under the pointer, and was missed; keys that moved as they were given were hard to scan).
  Every row has them at the same place, each key as wide as the longest (⌃⌥⇧⌘Space), so nothing moves: an empty key is dashed and named "Key 1" or "Key 2", an empty Key 2 fainter, as most commands have one key or none.
  A click on an empty Key 2 of a command with no key records Key 1, where its key goes.
  ↺ is Restore Default, named by its tooltip, shown only on a row whose keys differ from the default, or a tag key's whose tag isn't its default; its column stays, so the keys don't move.
  It puts a tag key's default tag back with its keys, and Restore Defaults every tag key's, as the tag keys' defaults are the page's too ([file-operations.md](file-operations.md), "The tag keys start with Finder's first five colors").
  A row with keys of the viewer's too has a second line of them, "App" and "Viewer" before the lines, and one ↺ for both.
  Replaced: a key place shown only for the row under the pointer, the keys at the row's end wherever they fell, and a Restore Default button in words.
- **Settings → Shortcuts can be searched by the keys pressed** (the owner, 2026-12-03).
  The keyboard button before the search field takes the keys pressed next, before the menu or the window: a shortcut lists the command that has it, or "No command has ⌥9."; modifiers alone, every key with just those.
  Esc or the button again goes back to the words searched; the keys found stay when the keyboard goes elsewhere, and typing searches words again.
- **The app's own files are written at most twice a minute** (2026-11-19).
  `app-state.json`, `folder-views.json` and the files beside them share one limit: a deliberate change (a size, a column, a setting, a folder's view saved) is written about 1 s later, and after that no sooner than 30 s after the last write.
  Where the user goes (the folder, the view, the tabs, the window) waits up to 5 minutes.
  What is unwritten is written at quit, a file whose text hasn't changed is not written again, and a crash loses at most 30 s of changes.
  Replaced a write 150 ms after each pause, so ⌘+ pressed six times wrote the state file six times.
