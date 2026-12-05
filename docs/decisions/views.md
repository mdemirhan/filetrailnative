# Decisions: Views and what they show

The List, Icons, Compact List, Preview Grid, Preview Rows and Viewer views, their sizes, groups, a folder's own view, the viewer, Quick Look, and how items are named and drawn.
Part of the owner's decisions: [the index](../decisions.md) lists the other parts, and [principles.md](../principles.md) says how a decision is weighed and when to ask about one.

## Groups

- **A folder's items, and search results, can be put in groups** (2026-11-20).
  View ▸ Group By, in every view: a folder by name, one of the four dates (Finder's relative groups, counted from midnight), size, kind, category or the first of an item's tags A to Z (the owner, 2026-11-26: as Sort by Tags reads them; before, the tag put on first);
  search results by any of these or by Folder.
  A group's title is the name alone, in the system's secondary label color and Finder's layout with the app's own fonts;
  the Previews label keeps the label's own color, as it sits on glass over the pictures.
  The plan is [records/group-by.md](../records/group-by.md).
  - The groups keep a fixed order whatever the sort (newest dates and smallest sizes first, the rest A to Z), and the sort orders the items inside each, as in Finder.
    Reverse Group Order turns the groups around, those without a value still last.
    Dropped: the sort's direction ordering the groups too.
  - Groups don't collapse: chevrons, Collapse All and Expand All were built and taken out, as no need was seen.
  - In the List every group, the first too, has its title in a row of its own, and every title but the first has half a row above it;
    the Name column's title stays Name with its sort arrow.
    The stripes start again under each title.
    Replaced the first group's name standing in the column's title, which read as a column called "Today".
  - The Compact List's groups follow one another down a column, each under its title over a hairline, and go on in the next column only when there is no room left;
    a column that goes on with a group starts with its title again, fainter. ← and → go to the item at the same height in the column beside.
    Replaced each group starting a column of its own, which read as disjointed.
  - The grouping is the pane's, as its order is;
    a saved tab keeps it, and a folder's view and a tab view can keep it.
  - **Kind is what the system calls an item; Category is the app's own broad group** (the owner, 2026-11-30).
    Kind, wherever it is (the column, Sort By, Group By, `kind:` in a search, the Info panel), is the system's word for the item, the one Finder's Kind column shows ("JPEG image", "Swift Source", "Folder"), asked once for each extension (`FileKind`, through `KindLabeler`); the words the app gives itself (Folder, Symbolic Link, Alias, Application, "MD File" where the system gives none) are in one place (`KindNames`).
    Category is a few broad groups of the app's own (Pictures, Movies, Music, Presentations, PDFs, Documents, Fonts and 3D Models, Spreadsheets, Text, Source Code, Archives, Disk Images, Applications, Folders, Other), from the extension's type where macOS knows one and the app's own lists for the code and text it doesn't know or names otherwise (`.ts` is TypeScript), so it is the same on every Mac (`FileCategory`).
    Category has a column of its own after Kind (hidden until chosen), Sort By, Group By, `category:` in a search and the filter bar's Category; Settings → Previews' switches are categories, those it doesn't name going by Everything else; the Info panel's section for what a file is follows it too.
    Grouped by Kind, each kind is a group, A to Z, the folders' first with Folders First, items whose kind isn't read yet last; grouped by Category, Other last.
    Replaced Group by Kind's thirteen hard-coded groups (Documents, Images…), which said other things than the Kind column beside them, and three lists of the app's own that disagreed with each other (Group By's, Settings → Previews', and `kind:`'s extension lists: `.ts` was a movie to one and code to another, `.csv` text to one and a spreadsheet to another).
    It reverses "Each kind as its own group: too many small groups" in [records/group-by.md](../records/group-by.md): the broad groups are still there, as Category.
  - **Date Taken groups by day** (the owner, 2026-11-29), in every view, off until chosen: a group for each day by its own date ("Wed, Oct 14", with the year when it isn't this one's), the latest first, its title followed by how many items it holds, as a shoot's photos are counted;
    the items without a date last.
    A day's groups don't change at midnight, as they are no Today or Yesterday.
  - For search results, dates, sizes and tags are read in the background, only the field needed and only while the results are ordered or grouped by it ("What the folder on screen needs is read for it" in decisions.md).
    The list is ordered and grouped again when the read ends and at most once a second while it goes on.
    Values read stay while the same folder is searched;
    the same search run again reads them again.

## Columns and sizes

- **The List has Date Added and Date Last Opened columns, and sorts by them** (2026-11-19), as Finder's.
  Both are hidden until shown and sort newest first;
  items without the date sort last.
  Date Added (what Downloads is most often sorted by) comes with the folder's read, at no cost;
  disks that don't keep it (FAT, exFAT, most shares) leave it empty.
  The Info panel shows it under Dates (the owner, 2026-11-26: it is the date Downloads is most often sorted by, and costs nothing to read; replaced leaving it out, as Finder's Get Info does).
  Date Last Opened is read for the rows on screen, and for every item only while the folder is sorted by it;
  the home folder's Desktop, Documents and Downloads show none of their own, as reading it there asks for permission.
- **The List has a Tags column, and sorts by tags** (the owner, 2026-11-26), in a folder's List and in search results'.
  Hidden until shown;
  each tag's dot (a ring for a tag without a color) and its name, with commas, as Finder's column has them.
  It shows the tags read for the rows on screen, which the dots read already, so it reads nothing of its own.
  Sort by Tags (View ▸ Sort By ▸ Tags, or the column's title) orders by each item's names A to Z, name by name, so items with the same tags sit together whatever order the tags were put on in (the owner, 2026-11-26; first built on the order they were put on in, which set "Work, Apple" apart from "Apple, Work");
  the column still shows them in that stored order.
  Items without tags come last either way.
  The names are read for every item only while the list is sorted by them ("What the folder on screen needs is read for it" in decisions.md), and for search results as a date is.
  The column's header groups by Tags.
  The dots beside a name say the tags' names as their tooltip, as a tag without a color has no dot.
- **Date Taken is a group, an order and a List column** (the owner, 2026-11-29).
  A photo's is when it was taken, from its EXIF (DateTimeOriginal, else DateTimeDigitized), the camera's clock as it showed it, read on this Mac's clock whatever offset the camera wrote (the owner, 2026-11-29: 15:00 abroad reads 15:00 here, not moved into this Mac's zone; the Info panel says the offset beside it), read from the file's header with ImageIO's properties and never its pixels;
  anything else, and a photo without the date, goes by its creation date.
  A file in iCloud only is not read, so nothing is downloaded for it, and goes by its creation date.
  The order and the groups read it for every item of the folder, only while chosen, as the listing is made ("What the folder on screen needs is read for it" in decisions.md); the column, hidden until shown, reads it for the rows on screen off the main thread and fills in as it comes.
  It sorts newest first, as the other dates.
- **Fields and columns are listed in one order** (2026-11-19): Name, Date Modified, Date Created, Date Last Opened, Date Added, Date Taken (2026-11-29), Size, Kind, Category (2026-11-30), Tags, Permissions (search results put Folder after Name; Tags after Kind as Finder has it, 2026-11-26, and Category between them as Kind's companion), in every menu, the palette, Settings and Help: the order of Finder's column header menu, used everywhere.
  A column shown takes its standard place among those shown;
  one moved by hand stays there until it is hidden.
  Date Created sorts too, newest first.
- **The List's columns are chosen on its header** (2026-11-19).
  A right-click on a column title checks the columns shown, moves the one clicked left or right, sizes all to fit and resets them;
  a title dragged sideways moves its column;
  Name is always on and first.
  View ▸ Columns has the same items, dimmed outside the List, as the captions are outside the preview views (2026-12-04: they changed columns out of sight in the other views).
  A change goes to every folder the pane shows without columns of its own, or to the folder's view, unsaved until Save.
  The menu doesn't say which (the owner, 2026-11-26: a grey line at its top, "Changes are for every folder in this pane…", read as out of place; the folder view's symbol in the status bar says whether the folder has a view).
  A folder's columns become its own in Folder View Options (the Column Visibility, Order and Sizes box), as every other setting does.
  Search results have the same menu with Group by for the column clicked, Folder too, and a title dragged there moves the results' own column.
  Settings has no column checklists.
  Dropped: an Edit Columns popover and a button at the header's end (the header's own menu is where a Mac list keeps its columns);
  Keep Columns for "…" at the top of the header's menu (the owner, 2026-11-22: a second way to do what the box in Folder View Options does, and different from it only under a view from above).
- **List view's columns keep the widths they were given.**
  A pane narrower than the columns scrolls sideways;
  no column shrinks or hides to fit, and Name is never squeezed.
  Widths change only when someone drags, steps or double-clicks a divider.
  - A column narrowed with the list scrolled to its right end leaves empty room past the last column until the list is scrolled back, so nothing moves under the pointer (2026-11-15).
    Dropped: closing the list up when the drag ended, as the columns then moved at the release.
  - The List's own scrolls go through the scroll view, not its clip view alone: macOS keeps its own record of where a trackpad left a list, and jumped back there the next time the width changed.
- **The Icons view's icon size and the Compact List's column width are set with one slider in the status bar**, and with View ▸ Make Bigger, Make Smaller and Default Size (⌘+, ⌘- and ⌘0; ⌘= and ⌘⇧= are ⌘+ too, as most keyboards type + with Shift).
  Icons go from 32 to 128 pt in steps of 8, columns from 160 to 600 pt in steps of 40, the slider as the commands (the owner, 2026-11-23: the slider had set a column width of any point, 279 say, which no command gives);
  only Default Size gives the Compact List's default between steps;
  the List has none.
  An Icons item's column is its icon plus 40 pt, never below 80, so a name keeps a 78 pt label for its two lines.
  Dropped: dragging the gaps between columns, as nothing on screen shows they can be dragged.
- **Settings → Previews turns the Icons view's previews on or off by kind of file** (the owner, 2026-11-28), its kinds the categories ("Kind is what the system calls an item; Category is the app's own broad group").
  A section of its own in Settings, with one switch for each kind: Pictures, Movies, Music, Presentations, PDFs, Documents, Fonts and 3D models, Spreadsheets, Text, Source code, and Everything else for the rest (often an app's own documents, whose app may draw their previews).
  A note under the section's title, above the switches, says what they do. Every kind is on at first, as Finder shows icon previews; Restore Defaults turns them all on again.
  Files with no extension, archives, disk images, links and email stay in Everything else (the owner, 2026-11-28).
  A file of a kind turned off shows its kind's icon at once and is never asked of Quick Look; the items on screen change as the switch does, in every window.
  The Previews view shows every preview whatever the switches say, as previews are what it is for; the List and the Compact List show icons only, as before.
  A file's kind is found from its extension: its type where macOS knows one, and the app's own lists for the code and text macOS doesn't know (Rust, Go, Kotlin…) or takes for something else (`.ts` is TypeScript, not a video stream).
  Measured: with only pictures, movies, PDFs and presentations on, a folder's previews came in 2 to 5 times sooner the first time and Quick Look did 60 to 90% less work; the same once its cache had them (`docs/records/preview-kinds.md`).
- **The Icons view's previews, and the app's other caches, keep what this Mac's memory allows** (the owner, 2026-11-28).
  The Icons view's previews take a sixty-fourth of the Mac's memory, no less than 128 MB and no more than 512 MB, counting the pictures' bytes only: 512 MB keeps all of a folder of 10,000 files at 64 pt, so going back into one asks Quick Look for nothing again.
  The answers that a file has no preview cost nothing and are kept apart, 50,000 at most, so they never push a picture out.
  Sixteen previews are asked of Quick Look at once: Quick Look limits itself to about three cores however many are asked, so more costs no more, and past sixteen nothing came sooner.
  The icons drawn for the views take a five-hundred-and-twelfth of the memory, from 48 to 128 MB, so no Mac keeps fewer than before; macOS's own icons are kept by number, 2,048, as their memory can't be counted;
  the names laid out, the Compact List's name widths and Open With's answers keep their numbers and let the least recently used go first.
  When macOS says memory is short, one listener tells every cache, and each lets go of its oldest half; when very short, the pictures go whole and the names by half.
  Open With's answers are not told: they are few, and all go each time a window comes forward.
  No setting and no time-out: the share follows the Mac, and a cache lets go of what it no longer needs only when memory is wanted.
  Before: 2,000 previews and at most 96 MB, the answers of no preview counted in the 2,000 (a third of a large folder's files), twelve asked at once, the drawn icons at 48 MB, the name caches emptied whole when full, and everything dropped when memory was short.
  The measurements are in `docs/records/preview-loads-and-cache/`.
- **Each pane has its own columns** (the owner, 2026-11-22).
  The columns a folder's List shows and their order belong to the pane, as their widths do: a change in one pane reaches no other, and two panes can show different columns.
  The ones set last in any pane are the app's, which a pane with none to copy starts from;
  a pane opened from another takes that pane's (as sizes, below).
  A folder's view that keeps columns shows them in every pane, as before.
  Replaced columns shown for the whole app, which a change in one pane changed in every window.
- **Each pane has its own sizes** (2026-11-15).
  The icon size, the Compact List's column width, the Previews view's sizes (one for each layout, with its layout and captions) and the List's column widths (a folder's and search results' apart, the owner, 2026-11-22) belong to the pane, as its view and order do, and are saved with it in a saved tab, and kept by a tab view that keeps the size.
  The size set last in any pane is the app's: a pane with none of its own starts from it, and a pane opened from another takes that pane's.
  Replaced one size for the app and column widths for the window, so a workspace could not bring its sizes back and a size set for one folder's photos changed every other pane.
  Panes saved before start from the app's sizes and their window's widths.
- **A pane's search results have a view of their own** (the owner, 2026-11-22): the view, the order, the grouping, the List's columns shown, their order and widths, the icon size, the Compact List's column width and the Previews view's sizes (one for each layout), layout and captions, kept apart from the pane's folders'.
  A change made over results is the pane's and is saved with it, every search the pane opens after shows it, and a folder's view never touches it.
  As with sizes, the one set last in any pane is the app's, which a pane with none to copy starts from;
  a pane opened from another (New Tab, Duplicate Pane, Duplicate Tab, Reopen Closed Tab, Swap Panes, Move Tab to New Window) takes that pane's, and a launch brings each pane's back.
  The view and the grouping are written to the app's as they are set, as the rest is, not taken from whichever pane is in front when the window is saved (the owner, 2026-11-22).
  A pane saved before it had these of its own takes what it doesn't say from its window, which showed the same columns, order and search options in every pane, and starts its results at its folders' sizes, as results showed at those;
  the app's results sizes start at the app's folder sizes the same way (the owner, 2026-11-22).
  Replaced reading what such a pane doesn't say as a new install's, which put the columns, the order and the search options back to their defaults in every tab at the upgrade.
  Replaced results kept in order by the search and shown with the app's columns and the folder's sizes.
  Folders First isn't there for results (they have no folders-first order) and is dimmed while they show.
- **A folder opened afresh in the List starts at its top and its left**;
  Back and Forward put back where it was scrolled.
  A rename with Name scrolled out of view scrolls back to the left first.
- **The rename field shows the whole name, growing as it is typed** (the owner, 2026-11-29).
  In the Icons, Previews and Compact List views it wraps the name onto lines over the items under it:
  centered under the icon and wider than the label up to 1¾ times its width (at most 320 unless the label is wider) in the Icons view, as wide as the picture's place in the Previews view, at its caption, and as wide as its column, lined up with the name, in the Compact List, up to 8 lines before it scrolls,
  inside what is in view: moved up over the item where it would go below it, with no more lines than there is room for.
  In the List it stays one line and grows to the right over the columns after Name, as far as the list in view goes, moved left where there is no room to the right.
  A name never had line breaks and still has none: one pasted in becomes a space.
  Finder's List view keeps the field in the Name column; here it grows past it, as a field the width of a column was too small to edit a long name in.
  Dropped: the Compact List's field growing to the right as the List's does (the owner, 2026-11-29: across other columns it ran over other items' names and was too busy).
  Replaced a field of one line the width of the label, which scrolled a long name out of view and cut off its last letter.
- **A size step keeps the place being looked at** (inferred).
  A new icon size or column width keeps the item at the top left (Icons) or the column at the left (Compact List) in place.
  The selection's lead stays in view if it was in view just before the step;
  one out of view is left there.

## A folder's own view

- **A folder can keep its own view** (2026-11-19).
  Layout ▸ Remember View for This Folder keeps seven settings: the view, the order, Folders First, the List's columns, the size, the grouping, and the Viewer's (its background and sidecar choice, Read or Edit and picture tools, 2026-12-05).
  A pane still carries its own settings from folder to folder;
  a folder's view is laid over them while the pane shows that folder, and leaving puts back what the pane carried, so a photo folder kept in Previews doesn't bring Previews into Downloads.
  A setting the folder's view doesn't keep follows the pane.
  Hidden files stay the tab's, and search results keep their own view.
  Dropped: a default view for every other folder, as Finder's Use as Defaults (the pane would stop carrying its settings);
  remembering every folder visited, as Finder does (a quick look in Icons would change a folder for good);
  hidden files per folder.
- **A folder's view is saved only when asked** (2026-11-19).
  In a folder with a view, a change of view, sort, Folders First, column or size changes only what is on screen;
  Update Folder View (Save in Folder View Options) saves it, Revert to Saved View drops it, and leaving the folder drops it without a question.
  Only Remember, Save and Layout ▸ Reset Folder View save.
  A setting changed back by hand is no change.
  Replaced saving each change as it was made, which made every quick look a lasting change.
  A question on leaving was not considered: it would add a step to the commonest thing done.
  - A pane or tab opened from another (Duplicate Pane, Duplicate Tab, Reopen Closed Tab) shows the folder's view as saved, not unsaved changes of the pane it came from (2026-11-20).
- **Folder View Options chooses what a folder's view keeps, and saves what is changed** (2026-11-19).
  One popover (⌘J, Finder's key for View Options; also from the menus and the status bar's symbol) with a Keep checkbox titled with each setting's name and a control for each, Apply to Subfolders, Reset, All Folder Views…, Revert and Save.
  What is changed in it shows at once;
  Save keeps it, Revert or leaving the folder drops it, and Reset waits for Save too.
  With every box unchecked and Apply to Subfolders off, Save removes the folder's view.
  Replaced two popovers with two rules for saving the same settings.
  - In a folder that uses a view from above, the popover says whose the settings are, with a Go to button to that folder;
    Save gives this folder a view of its own, and Apply to Subfolders starts off.
    Dropped: saving to the folder above from below, and a Customize This Folder button (two ways to save from a subfolder, where Go to already leads there).
  - There are always four setting rows and the buttons are dimmed rather than removed, so the popover keeps its height; but in Previews, whose size row has the layout and that layout's size, and two lines under it for the captions (what, then where) and the sidecars (the owner, 2026-11-30: every value a folder's view keeps has a control).
    A changed row has an orange dot whose tooltip says what is saved.
    No control has the keyboard as it opens.
    Folders First is a pop-up.
    Dropped: an earlier layout with a subtitle saying whose view it was, a slider, arrows, a switch, grey cards and controls stretched to one width (unclear words, a cheap look).
    In the Viewer view the Size row's place is left empty, so the popover keeps its height: the Viewer has no size of its own, as the file's zoom isn't the folder's (2026-12-05).
    **A Viewer row, in every view, keeps the Viewer's background and sidecar choice, Read or Edit and picture tools** (the owner, 2026-12-05: "viewer specific options such as background, sidecar files, and many other options shown in the tab view options"), with Background, Sidecar Files, Read or Edit and Picture Tools lines under it as a preview view's size has, so a folder kept in the List can keep a black Viewer, or notes that open to be edited, without the Viewer being its view, and a look with Space shows them as ⌘6 does ("The Viewer has its own background behind pictures and sidecar choice").
    The picture tools are one pull-down, ticked as the Picture menu ticks them, its title naming those shown, so the row stays four lines (decided while building it; Tab View Options has a line for each tool).
    A Read or Edit or a tool chosen in the Viewer in a folder whose view keeps them is that view's, unsaved until Save, as its look is; one chosen there shows on the text or picture shown, but a text with edits not saved stays as it is.
    Follow isn't a folder's: it says how two panes go together, and a tab view keeps it (decided while building it; the owner may overrule).
    **Over a passing look the rows are the folder's view under it** (recommended and built, 2026-12-05, the owner having asked for it): the view Esc goes back to and Save keeps, so over Preview Grid the size, captions, background and sidecar lines are Preview Grid's; the Viewer row's lines are what the look shows.
- **A setting a folder starts to keep is given back to the pane** (2026-11-19).
  What is changed in a folder before it is customized is the pane's, and would be carried to every folder after it;
  so once the folder keeps a setting, the pane goes back to the value it carried in.
  Of the app's columns and sizes, the pane puts back only what it changed itself in that folder, and only where it is still as the pane left it (2026-11-20).
  Replaced the first Remember leaving the pane with the folder's view everywhere after.
- **A folder's view can cover the folders inside it, and the nearest view wins whole** (2026-11-19).
  With Apply to Subfolders, every folder below without a view of its own uses it.
  A folder uses one view only, its own or the nearest covering one above, never settings from several, so what is on screen can always be explained.
  A view that keeps nothing and covers the folders inside is how a branch stops using a view from above;
  anywhere else that switch is dimmed.
  Save in a folder that uses a view from above gives that folder its own view;
  the folder above is changed in it, by Go to.
  Dropped: settings looked up one at a time across levels (a folder could take its view from one folder and its order from another);
  Update asking which folder to save to, and the folder above's options listing the folders inside (Folder Views lists those instead).
- **A folder's view shows as a symbol at the right end of the status bar** (2026-11-19), in every folder, left of the size slider: accent when the folder has its own view, the label's color when it comes from a folder above, grey when it has none, with an orange dot while something is unsaved;
  13.5 pt in an 18 pt place.
  A click opens Folder View Options.
  It is there in every folder, as it is a way to the options, and keeps its place whether or not the view has a slider, so an open popover doesn't move.
  Search results, and a pane that let go of its folder, have none, and Folder View Options closes with it.
  Dropped: a pill with words (it took 130 to 190 pt from the path).
- **The Folder View commands are a submenu of the list's right-click menu and of the toolbar's View Options menu, and the first group of Layout** (2026-11-19; moved from View to Layout on 2026-11-21, with tab views and window views).
  An item's right-click menu has none, as "this folder" would be ambiguous there.
  The names are whole ("Update Folder View") as the palette, Help and Settings show them alone.
  The toolbar button is in Customize Toolbar only.
  Dropped: a headed section in the View Options menu, as no other part of that menu has a heading.
  - Manage Folder Views… opens the Views window on its Folder Views pane (2026-11-21; before, a window of its own), listing every customized folder as a tree, one row a folder: the path with tags of what it keeps.
    Remove forgets the selected folders' customizations, Remove with Subfolders those inside them too;
    neither asks, as each says what it does.
    Remove All… asks.
- **Folders' views are kept in `folder-views.json`, and a folder's view is found by its full path only** (2026-11-20).
  In Application Support, with nothing written into the folders, so views work on disks and shares that can't be written;
  finding one is a look in memory, with no call to the disk.
  Replaced finding a view by disk, canonical path and file ID, which made opening a folder read the disk on the main thread.
  Old files load, and their `volume` and `fileID` are dropped at the next write.
  - Accepted with it: a folder renamed or moved outside File Trail loses its view and stays in Folder Views as Not Found;
    a folder at the same path on another disk of the same name uses the same view.
    Views are never removed on their own.
  - A rename or move made in File Trail, and its Undo, take the folder's view and every view below it along, the new place resolved to its real path once.
    One operation's views are all taken before any is put back, so a batch rename that swaps names leaves each folder its own.
  - A folder reached through a link shows the view saved for its real path, which its listing gives;
    it is read once more only where that view's order differs.
  - A view's parts are read one by one, a missing one taking its default, so a column added to the app costs no folder its columns.
    A file that can't be read is renamed to `folder-views.json.unreadable` just before it would be written over, so nothing in it is lost.
  - Dropped: `app-state.json` (written with every tab and window change), SQLite (more than a few hundred entries need), an extended attribute on each folder (writes into the folders and fails on many disks).

## Previews

- **Preview Grid and Preview Rows are two views** (the owner, 2026-11-30: each layout came to keep its own size, captions and sidecar files, so each is a view of its own, "more consistent and easy to understand").
  View ▸ as Preview Grid (⌘4) and as Preview Rows (⌘5), the toolbar's view switch with five segments (`photo.on.rectangle`, `rectangle.grid.1x2`), Starts In and a folder's View list five views (six since 2026-12-04, with the Viewer).
  Each keeps its own size, its captions (what, then where) and how it shows sidecar files, the pane's and the app's as set last, by a tab view (a Preview Grid row and a Preview Rows row, each with its size, Captions and Sidecar Files) and by a folder's view (the size row of the view on screen, with its Captions and Sidecar Files lines).
  Preview Grid starts with the name below, Preview Rows with no captions, as Photos' rows are one surface of pictures.
  View ▸ Switch Preview Grid and Rows (no key until one is given) goes from one to the other, and does nothing in the other views.
  Opening Files' second column is "Preview Grid and Rows", the two opening pictures alike.
  A file saved before reads its one Previews view as Preview Grid or Preview Rows by the layout it kept, its captions and sidecar choice as both views', and a key given to View as Previews or Previews in a Grid as View as Preview Grid's, to Previews in Rows as View as Preview Rows'.
  Replaced: one Previews view (⌘4) with a layout, Grid or Rows, of View ▸ Layout and the status bar's options, which shared one set of captions and sidecar choice. Kept as one view in the code where the two are the same (`PreviewsViewController`, `PreviewsLayout` naming which).
  What below says of "the Previews view" is said of both, each with its own options.
- **Previews is the fourth view, a browser of pictures that scrolls as the other views do** (the owner, 2026-11-29, from the page "File Trail Previews and Viewer").
  View ▸ as Previews (⌘4) shows a pane's files as large previews.
  Everything else is the Icons view's: selection, keys, drags, rename, every command; it scrolls, selects and keeps its place as the other views do.
  The plan is [plans/previews-and-viewer.md](../plans/previews-and-viewer.md).
  - **Any size from 64 to 512 pt** by the status bar's slider, Make Bigger and Make Smaller (⌘+, ⌘-) and a pinch on the trackpad; Default Size gives 160 in Grid and 192 in Rows.
    The size is a row's height in Rows and a place's side in Grid.
    **Grid starts at 160, Rows at 192** (the owner, 2026-12-01; set the other way round at first by mistake, the same day).
    A pane, app or file with a size of its own keeps it; only what has none starts at the new default, and an earlier build's count of nine previews at a time is read as each layout's default.
    Replaced: 160 in each.
    **Grid and Rows each have their own size** (the owner, 2026-11-30): the same number showed pictures at very different sizes in the two, and they step differently (Rows by the pictures a row holds, Grid by 8 points).
    The slider, Make Bigger, Make Smaller, Default Size (each layout's own), a pinch and the size the status bar shows act on the size of the layout shown; switching layout brings back that layout's last size, and nothing is converted between them.
    Each layout's size is kept wherever the size was (the owner: "everything that keeps the Previews size today keeps both"): the pane's own (`PaneViewSizes.previewSizes`, a `PreviewSizes` of `grid` and `rows`), with its saved tab and at quit; the app's as set last in any pane, each layout on its own (`previewPointSizes`), which a pane with none to copy starts from; a pane opened from another (Duplicate Tab, a second pane) takes that pane's; a tab view that keeps the Previews size and a folder's view that keeps the size keep both; and search results have both of their own (`searchPreviewSizes`).
    As every size is, the pane's are its own from its first folder on: a layout the pane never set keeps the app's as they were then, not as another pane sets them after.
    **A preview view's size in Folder View Options and Tab View Options is chosen from a list or typed** (the owner, 2026-12-01: more choice than the list's steps), in a combo box as the Fonts panel's size is: the list has every fourth step of the slider (64, 96 … 512), and the size on screen where it is between two; a number typed, with or without "pt", is held to 64–512 in steps of 8, as the slider's are.
    In the popover a size typed is taken by Return, Tab or a click elsewhere (Return then doesn't press Save, and the popover's buttons take a size still being typed first), and Escape drops it with the popover; in the sheet it is kept as it is typed, as Return saves the sheet at once, and held once the field is left.
    The Icons view's size and the Compact List's width stay pop-ups: their lists have every step already.
    Replaced: a pop-up of every fourth step alone.
    Folder View Options' Size row shows the size of the layout beside it, which choosing the other layout changes to that one's; its tooltip names both, the layout shown first: "Previews Grid 160 pt (Rows 240 pt), name under", as both are kept and a change to either is told in what is saved.
    A file saved with one size starts both layouts at it, so nothing jumps after the update; a layout's size that a file doesn't have, or has as something other than a number, is the other layout's, then the default.
    Replaced: one size shared by the two layouts, a row's height in Rows and a place's side in Grid (2026-11-29).
    Grid goes in steps of 8 points.
    **In Rows, Make Bigger and Make Smaller go by the pictures a full row holds, as Photos steps its grid** (the owner, 2026-11-30, after trying the steps below: ⌘+ stopped short of the largest size now and then, and the same view stepped differently after a scroll).
    Each step is the row height at which pictures of the folder's shape on average fill the pane's width with one picture fewer or more a row, from the most at the smallest size down to the fewest the sizes allow (one, or two in a wide pane); worked out from the whole folder's shapes and the pane's width, so the steps are the same wherever the pane is scrolled.
    The largest size is a step too where mixed shapes still hold fewer a row there; pictures that all fit in one row go 8 points a step.
    The slider and a pinch set any size, as in Grid.
    A row filled to the pane's width changes only when a picture more or fewer fits, which is why the steps go by pictures and not by points.
    Replaced: steps of 8 points in Rows (2026-11-29), then steps worked out from the pictures in view and a screen below, each the first size at which a row held half a picture fewer, with the slider and a pinch held to them (2026-11-29).
  - **Two layouts: Grid at first, and Rows** (the owner, 2026-11-30: "the very initial default should be Grid, Names under"; Rows was first before).
    Rows lays every picture at the row's height and its width by its own shape, and fills each row to the pane's width by growing its height a little, or shrinking it where that is the nearer to the size chosen (taking the next picture in), as Photos and Lightroom lay out;
    the last row of each group keeps the size chosen.
    A file without a picture (a document Quick Look draws, a folder) takes its preview's shape, or a square;
    a shape past eight times as wide as high, or as high as wide, is laid out at that and drawn whole inside its place, so a panorama doesn't make a row a few points high.
    Grid has square places of the size, the columns sharing the pane's width, each picture whole and in the middle of its square.
    The pictures' shapes are read from their files' headers (ImageIO's properties, never the pixels) ahead of their previews, the files in view first and then the rest of the folder, off the main thread and outside Swift's shared pool ("What the folder on screen needs is read for it, ahead of the scroll" in decisions.md), so a row is laid out once:
    those known already are in place before the first row is laid out, the files in view are told of as soon as they are read, and as the pane scrolls the files coming into view, and the next screen the way it goes, are read before the rest.
    A document's shape comes with its preview, and follows a new preview of another shape, as a document edited has.
    Shapes that come are laid out at once for the items within a screen of the view, from the row they change until the rows fall in step with those before; those further away wait until the scroll rests, at most once a second, so a folder being read doesn't lay itself out ten times a second for items no one sees (while rows wait to show too).
    Files put in or taken out go in place, as in the Icons view, the shapes known kept; a file changed in place (a picture cropped or turned and saved, one still being copied in when it was first read) has its header read again.
    A file in iCloud only is not read, and is looked at again by the next reading of the folder, so its shape comes once it is on the Mac.
    **Rows fill in from the top, and a row shown never moves** (the owner, 2026-11-30, after trying it: "This looks much better than how it shows up today"):
    a row shows once the shapes of its pictures are known, and that of the picture after it, which it looked at to choose between growing and shrinking; every row after the first that isn't waits with it, and the rows before it never move whatever shapes come (`PreviewPlaces.settledEnd`).
    Their previews are asked for while they wait, so a row shows whole; the files in view are read first and told a frame's worth at a time.
    **A file whose read takes more than half a second, while its row waits on screen, is late**: its row shows with it as a square, and the rows after go on as theirs come. The files behind it in the list aren't late: another reader goes on to them after 0.3 s. The files in view are read at the pictures' priority, so their reads don't wait behind the pictures' on a slow disk.
    Its shape, once it comes, changes its own row alone: narrower, the picture takes its width and the rest of the row slides left, animated (the owner, 2026-11-30: "slide them animated"), the row ending short of the edge; wider, it keeps its place and is drawn whole inside it.
    So does a shape that comes for a picture shown, or for the picture a row shown looked at, while that row is on screen or above it (a document's or a movie's, from its preview); below the screen, where nothing seen moves, it is laid out with the rows after it, as a new layout would.
    A file put in, or changed in place (turned, cropped), is laid out by its shape with the rows after it, which its coming moved already.
    The next listing lays a late picture out by its shape; so does any new layout of the pane (another width, size or order).
    On a disk where every read is slow, the rows come in as their files are read; where every reader is held (a share that stopped answering), the first row waiting on screen shows at once with the files not read yet as squares.
    Replaced (all the same day): a wait of the whole screen with a cap, after which rows laid out with guesses moved as shapes came (the owner: guessed boxes without their pictures don't help); fixing a late row when it is out of sight (a change of what a row holds ripples to the rows after it); a square laid out and laid out again for every picture until its shape came.
    **A pane gone past the rows waiting** (a jump deep into a folder never seen, Back to a place far down it) shows them laid out with the shapes known, and moves them as the rest come, as before: waiting would leave its screen empty until every shape above it is read.
    Grid waits for nothing, as no shape moves its squares.
    A file that holds the reading past 0.3 s (a share that stopped answering) lets another go on with the list, up to four, and what was read before it is told at once.
    **The facts read are kept on disk between launches** (the owner, 2026-11-30: "with in disk caching of the shapes as well"): the shape, the exposure, the pages and the date taken of each file, one small file a folder beside the previews' cache (`PreviewFactsDiskStore`), checked against each file's modification time and size, looked up before any header is read, behind the facts kept in memory for the session; so a folder seen before is laid out once, at once, after a relaunch too.
    Nothing is kept for a folder on an encrypted volume other than the cache's own, as for the previews, asked each time; at most 20,000 folders, the least recently written or read first out; a folder's facts are written once they stop coming for a second, at most every 30 seconds while a large folder is read, and at quit.
  - **Captions: what they show, None, Name or Details, and where, Below or On Top** (the owner, 2026-11-29; before, "Under the Picture" and "Over the Picture": captions are of every item, not only pictures).
    Name below at first.
    Details is the name and a second line: the exposure for a picture with EXIF ("1/250 s · f/8 · ISO 100", written as the Info panel and the viewer write it), otherwise the file's size and, for a PDF, its pages.
    **Below is on one line for each row, as Finder sets icons on a line** (the owner, 2026-11-30, "let's try Finder's way"): a picture that doesn't fill its room (in Grid, one not square; in Rows, a panorama past the shapes laid out) and an icon (a folder, a file with no picture, two thirds of the room) stand on the room's foot in its middle across, and every caption of a row is under the rooms, on one line.
    Replaced: below right under what is drawn, the picture or the icon and its caption together in the middle of the place (2026-11-29), which left the names of a row at as many heights as the pictures had shapes; it is kept on the branch `claude/captions-under-each-picture`.
    On Top is white on a fade from clear to dark at the picture's foot, for pictures and movies' frames only (the owner, 2026-11-29, to try): a folder, a document's page or an icon keeps its caption below it, inside its place, with no fade, as the dark fade spoiled their light shapes.
    The name keeps its extension and loses the middle of its stem where it doesn't fit, with what a search matched marked.
  - The status bar has the view's options left of the slider, small as the slider is; View ▸ Captions has the same, under the preview views, dimmed in the other views, and the captions' place is dimmed while they show nothing.
    **The options are one small pull-down** (the owner, 2026-11-30), with the captions' symbol: its menu has the view's Captions (what, then where) and Sidecar Files, under headings and checked (Sidecar Files in every folder, as the toolbar's view menu has it: the owner, 2026-11-30, so the menu is the same in every folder), the same groups as the toolbar's view menu lists (`PreviewOptionGroup`). What each chose shows already, in the pictures and in the status text's "with sidecars" while they fold, so one button does, and leaves the path its room.
    Replaced, the same day: two segments for the layout, a pull-down for the captions and two segments for the sidecars; then one button each for the layout and the sidecars that a click turned, which was odd to use; then three pull-downs.
  - **The toolbar's view menu has the view's own options under the five views** (the owner, 2026-11-30), checked, dimmed and named as the View menu has them: in a preview view, Captions (what, then where) and Sidecar Files under headings, then the size; in Icons and the Compact List, the size (Make Bigger, Make Smaller, Default Size); the List has none.
  - **A click in Previews takes only what is drawn** (the owner, 2026-11-30: a click on empty space selected the nearest item most of the time): the picture or the icon as drawn, a few points around it, and the caption's text as wide as it shows; the room above a wide picture in its square, beside a short name, around an icon, is empty space, where a click clears the selection and a drag starts a box, which touches an item on screen only where a click would take it. Replaced: the whole place and the caption's strip took clicks, as Finder's icon view doesn't.
  - **The list keeps the keyboard through the status bar and the view's options** (the owner, 2026-11-30: using the status bar, and now and then ⌘+ and ⌘−, left the list without it): the bar's controls never take the keyboard, using one gives it to that pane's list as a click on the bar does, and the commands that change how a pane shows its folder (the view, its size, layout, captions, sidecars, Hidden Files, Folders First, the background, Sort By and Group By) give it back to the list if the change left it with nothing or in the status bar, at once and again once the change has settled.
  - **In a narrow pane the status bar gives way in an order** (the owner, 2026-11-30): first the view's options, then the slider (with the size it shows), then the status text's details, the room left on the disk first, then the size and its Calculate size, refresh button or Stop (its first part stays: "3 of 120 selected"), then the status text; the path keeps 160 points or three tenths of the room, whichever is more, shortening its middle folders as it does; the folder view's symbol at the right end stays. Each comes back in the reverse order as the pane widens, and nothing is drawn over the path. Everything that gives way is in the toolbar's view menu and the View menu. Replaced: the controls kept their room and were drawn over the path.
  - **The layout, the captions and their place are kept with the size** (the owner, 2026-11-29: "persist them like any other view options"): the pane's own, the app's as set last, kept with its tab, by a tab view that keeps the Previews size and by a folder's view that keeps the size (Folder View Options' Size row has the size of the layout shown, the layout and the captions), and at quit.
    How sidecar files show is kept with them, as one of the Previews view's options (below).
    Search results have their own, as their size.
  - **On the pictures: the tags at the top right as dots** on a dark backdrop, and the clipboard's badge beside them, on the corners of what is drawn, the picture or the icon (an icon is two thirds of its place: the corners of the place left them far from it); **the format at the top left only where Settings → Previews ▸ Show the format on pictures turns it on, off at first** (the owner, 2026-12-04: "the image previews are too busy"; a caption's name already ends in the extension), one value for the whole app, not a pane's (the owner, 2026-12-04), its group first on that page, above the icon previews' kinds (the owner, 2026-12-04), and then only where the folder has pictures of more than one format (to tell a RAW from a JPEG of the same shot; a document's page says what it is; RAW for a camera's RAW, JPG for a JPEG, the extension in capitals for the rest).
    The switch is the app's, in a section "Preview Grid and Preview Rows" above the icon previews' switches, not each view's as the captions are: whether one wants the format drawn is a taste, not something of a folder.
    Replaced: the format always drawn where the folder's formats were mixed (2026-11-29).
  - **The selection never tints the picture** (the owner, 2026-11-30: the tint showed the picture in the wrong colors).
    **In Preview Grid it is the Icons view's**: a backdrop of the text color behind the whole square place, three points past it, as Icons draws behind an icon (the owner, 2026-11-30: "mimic the icon view's selection style for grid").
    Over neutral grey and black it is a light veil instead, in both themes, as the light theme's dark tint all but vanished into them (the owner, 2026-11-30: "the selection borders and colors should adjust based on app theme as well as background color").
    **In Preview Rows it is a ring of 3 points in the accent on the edge of what is drawn, a thin gap of the background inside it**, as Photos marks a picture, each picture having its own shape there; grey where the pane hasn't the keyboard or the window is behind. The ring stays within the place, so it never reaches over the next.
    **A caption below is on the Icons view's pill**, in its text color, in both; a caption on top keeps its fade.
    Replaced: a ring and a light tint of the accent over the picture in both (2026-11-29, after a ring alone was "almost invisible" on photos).
  - **Groups** have their titles over their rows, held at the top as the group scrolls, as in the Icons view; each group starts a row of its own.
    The titles, and the captions under the pictures, are light over grey or black ("Background behind pictures").
  - **Each place shows its picture's average color at once, and the picture fades in over it in a tenth of a second when it comes late**, 0.15 s or more after its place showed; one that comes sooner shows at once, as those read ahead of the scroll do (the owner, 2026-11-29: scrolling down showed "almost like a thick line going over my entire screen from top down", every row fading in from its color); no fade with Reduce Motion.
    Another picture of the file a place shows (the folder read again, a sharper size, another screen) takes its place without a fade, and lets a fade under way end.
    The color is three bytes, worked out from a copy of the preview 16 pixels a side when it is made, and kept apart from the previews, fifty thousand at most, after the preview itself is let go: a place scrolled back to, or a folder gone back into, shows its color while Quick Look gives the picture again.
    The first time, before a color is known, a place shows a faint grey; a page or a cut-out, which has transparency, has no color behind it, and a file that isn't a picture shows its icon if its preview hasn't come in a fifth of a second.
  - Previews are asked for at a square twice the size in Rows (which a picture up to twice as wide as high fills at the row's height) and the size in Grid, at most the screen's longer side, in steps of 256 pixels, again once a new size has rested a quarter of a second.
    Four are asked at once.
    Pages ahead load the way the pane last scrolled, and fewer the other way, so the rows a scroll brings in have their pictures: two and one at Standard, four and two with More ("Use more memory, disk and processor for speed", below), More's further pages only as far as half the previews' memory holds them and the screen, so the pictures read ahead don't push each other out.
    One page ahead where a page holds more than 120, as at the smallest sizes, where the pictures coming in held the scroll's frames up (32% of a slow scroll's frames late at 64 pt in a folder of 20,000 JPEGs with two pages, 21% with one, 15% before).
  - **Every picture ImageIO reads is read by ImageIO, with a cache of the app's own on disk; everything else is Quick Look's** (the owner, 2026-11-29, from the numbers and the recommendation in [the record](../records/previews-quick-look-and-imageio.md)).
    A picture is a file of a kind of image ImageIO lists (JPEG, HEIC, PNG, TIFF, WebP, GIF, whose first frame shows, a camera's RAW, a DNG…), but not an icon file (`.icns`, `.ico`, `.cur`), which Quick Look draws as the icon it is; documents, PDFs, vector drawings, movies and folders are Quick Look's, and so is a file in iCloud only, which Quick Look has the system's preview of and ImageIO would download, and a picture ImageIO can't read.
    The picture the file holds of itself is taken when it has nine tenths of the pixels across asked for (a RAW's own JPEG, as its camera shows it; a HEIC's thumbnail at the smallest sizes), and the image itself is decoded otherwise (a RAW from its sensor's data), two at most at once, which a picture too large for Quick Look in the Icons view shares. A decode that hasn't returned in 5 seconds (a file on a share gone away) gives its place to the next, eight at most so, each keeping its thread: two such files no longer hold every first visit's pictures up.
    Why: ImageIO brought a screen of 2,000 24 MP pictures in twice as soon as Quick Look on a first visit for JPEGs, four times for RAWs and as soon for HEICs, but never sooner than that on a return (0.65 to 1.2 s a screen every time), and Quick Look's own cache held none of 2,000 across a relaunch; the same pictures read back from a cache of JPEGs of the app's own came in 40 ms a screen and a second the folder, after a relaunch too, for about a millisecond a picture written on the first visit.
    Each picture is made in the colour space of the screen the window is on (sRGB until one is known), its bytes in the order Core Animation draws as they are, where it is made, off the main thread, and so is one read back from the disk cache: pictures in Display P3, Adobe RGB and the like were converted by Core Animation on the main thread as each place drew them, which held a scroll's frames up at the smallest sizes. A window moved to a screen of another space lets go of the previews kept in memory, which come back from the disk cache drawn in it.
    Replaced (2026-11-29): a camera's RAW by ImageIO and every other file by Quick Look, with no disk cache of the app's own, from the same record's first numbers (JPEGs and HEICs lost about ten times over to Quick Look on a return its cache still held).
    The viewer's pictures aren't kept on disk: at the screen's size one is decoded in 60 to 80 ms, which the next picture read ahead hides, and kept it would take half a megabyte, twelve times a preview.
  - **The disk cache** (`PreviewDiskCache`): in `~/Library/Caches/com.filetrail.native/Previews/`, nothing written beside the pictures, so it serves disks and shares that can't be written, and the system may empty it when space is short; spread over 256 folders by a hash of the name, so none holds tens of thousands of files.
    - One JPEG at 0.8 for each file and size step (a PNG for a picture with transparency, which a JPEG would lose); HEIC was half the size but cost 25 ms a picture to write and three times as long to read.
      The steps are 256, 512, 768, 1024, 1536 and 2048 pixels on the longer side: the view asks in steps of 256, from 256 to 1024 in Grid and to 2048 in Rows; up to 1024 each step is kept, as each is a half to two and a quarter again the pixels of the one before, while 1280 and 1792 (rows of 320 and 448 points) take 1536's and 2048's, a third to a half more pixels, drawn scaled.
      A picture is made at its step, so one read back and one made are the same; past 2048 nothing is kept.
    - Its key is the file's volume (its UUID; for a share without one, what it was mounted from) and file ID, and the step: a rename or a move on the same volume keeps it, a copy is another file.
      Each entry holds the version it was made from, the file's ID, its modification time to the nanosecond and its size, checked on every read: a file changed is made again and its entry replaced, so an old picture never shows.
      Its change time isn't taken, as a rename, a tag or a permission changes it.
      A file changed while its folder is on screen is told by the folder watch, as before: the previews in memory are checked against it, the entry on disk is found of another version, and the new picture shows.
      A picture of a file that changed while it was read isn't kept.
    - It is read before ImageIO is asked, and written after, on a queue of its own at a low priority, never in the way of a picture on screen; more than 64 MB of pictures waiting to be written are dropped rather than held, and written the next time.
      A file in iCloud only is never read nor written.
      **A picture of an encrypted volume other than the cache's own** (an encrypted external disk, an encrypted disk image) **is neither written nor read** (2026-11-30, from a review, a default for the owner to confirm): the cache is on the startup disk, and only the trim would remove such a picture, so it stayed readable there after the encrypted disk was ejected. Unencrypted volumes and network shares keep the cache, and so does the startup disk itself, encrypted by FileVault or not; such a volume's pictures come from ImageIO on every visit.
    - Its size: 1 GB at Standard, about 25,000 pictures at the default size (40 MB per 1,000), 2 GB with More; least recently used first out.
      A read sets an entry's date at most once a day; the entries are walked in the background 20 seconds after launch, after every 50 MB written once the limit may have been passed, and when the limit is lowered, and the oldest removed down to 80% of the limit; temporary files a write left go once an hour old.
      None of it runs on the main thread.
    - An entry is written to a temporary file and renamed into place; one damaged, cut short or of another format is a miss and is replaced.
      A full disk, or a folder that can't be written, means nothing is written for a minute, then it is tried again.
    - There is no command to empty it: the system's own cleaning and the limit keep it, and an entry never shows for a file it wasn't made from.
  - Their cache in memory is apart from the Icons view's: a thirty-second of the Mac's memory at Standard, a sixteenth with More, no less than 128 MB and no more than 1 GB, counting the pictures' bytes only, least recently used first, 8 bits a color;
    the oldest half is let go when macOS says memory is short, all of it when very short, and all of it ten seconds after the last Previews pane goes.
    With More, the previews of the last three folders a pane left are kept apart, in half of that at most, those that were on screen first, so the next folder's don't push them out and Back shows them at once; at Standard the next folder's push them out, the least recently used first, as before. They go first when memory is short.
    Before (until 2026-11-28): a sixteenth of the memory, at most 1 GB, 500 previews at most, and all of it dropped whenever memory was short.
    The share was halved on purpose (the owner, 2026-11-28): a 16 GB Mac keeps 512 MB instead of 1 GB; those let go come back from the disk cache, or from Quick Look's cache for what isn't a picture.
    Quick Look's own disk cache is left alone.
  - The count of 9, 4, 2 or 1 at a time an earlier build kept (in each pane, the app's, search results', tab views and folder views) is read once as a size, 9 as 160, 4 as 256, 2 and 1 as 512, and goes at the next write.
  - Replaced (the owner, 2026-11-29) 9, 4, 2 or 1 previews at a time sharing the pane's width and height exactly, with a scroll that settled on a whole row, View ▸ Show Previews' four items with their keys and the toolbar segment's menu on a press held, and 1 at a time, whose file a scroll rested on was selected: made when there was no viewer, they went once the viewer became where one picture is looked at.
  - Dropped: a triage mode with single-letter keys (tag keys with ⌥ do it, in every view), kind chips in the filter (back as the filter bar's Kind, in every view: "The filter bar is across the top of the pane"), Trash Others on Page, retake groups, copying an image or its text, renaming from the text in a picture, live previews, a magnifier while ⌥ is held, one at a time and its rules (the viewer shows one picture).
- **Background behind pictures: Window, Neutral Grey or Black** (the owner, 2026-11-29).
  **Each preview view has its own, kept by the pane** (the owner, 2026-11-30: "i should be able to select different backgrounds for grid vs rows"; "saved as pane options, not app options"): kept with the view's captions (`PreviewLook.background`), so with the tab and at quit, by tab views, by folder views and for search results, as the captions are; View ▸ Background Behind Pictures, the status bar's options and the toolbar's view menu set the one of the preview view on screen, and Folder View Options and Tab View Options have a Background line in each preview view's group.
  **The Viewer view has its own** (the owner, 2026-12-04, "The Viewer has its own background behind pictures and sidecar choice" below), set there by the same commands; the viewer's ⋯ menu has none. In the List, the Icons view and the Compact List the commands are dimmed, as Captions are.
  **A passing look shows the Viewer's own too**, and the commands change the Viewer's there (the owner, 2026-12-05: "drop borrowing").
  Replaced, the same day: a passing look over a preview view showing that view's, the commands changing that view's.
  Replaced (2026-12-04): the viewer borrowing it in every case, a file shown in place having the background of the preview view the pane was in, and from the other views Preview Grid's, which the commands set while the file showed.
  A Viewer view following the other pane keeps the background of the pane it is in, not the one it follows (the owner, 2026-11-30: "it should not follow").
  An earlier file's one background for the app becomes both views', and a pane saved without one takes the app's.
  Replaced: one setting for the app, shared by the Previews view and the viewer, in the toolbar's View Options and the viewer's ⋯ menu too (2026-11-29).
  Window is the pane's own background, at first; Neutral Grey is 18% grey, a photographer's grey card, 118 of 255 in sRGB, the same in light and dark, so a picture is judged against the same grey; Black is black.
  Over grey and black the captions and the group titles are light, and so is what the pane says in place of items (an empty folder, Loading, no matches), which was written in the theme's colors and all but vanished there.
  Over grey nothing written is dimmed (the owner, 2026-12-01, from screenshots of the empty folder's line and the viewer's card): 18% grey is midway between black and white, so white on it is about 4.6 to 1 and no color does better, and anything dimmed falls well below what reads easily; what matters less is told by its size and weight. Over black the details stay dimmed, as the dark look has them, at 6 to 1 or more.
- **Sidecar files show as files, or fold into their pictures** (the owner, 2026-11-30, from the page "File Trail Sidecar Files": "we should do C for the folded case, and show as regular files as the other option… A should be the default").
  A sidecar is a file a photo editor keeps beside a picture: a name that is a picture's (or a movie's) with `.xmp`, `.acr` (Lightroom Classic's heavy edits beside the XMP since 15.0, added 2026-12-03), `.aae`, `.thm`, `.lrv`, `.dop`, `.pp3`, `.on1`, `.cos`, or `.srt` beside a movie, in the same folder; both `IMG_0138.xmp` and darktable's `IMG_0138.ARW.xmp`.
  `IMG_0138.ARW.xmp` belongs to `IMG_0138.ARW` alone, `IMG_0138.xmp` to every picture named `IMG_0138` (a RAW and its JPEG); a file of those extensions with no picture of its name is an item as any other, so nothing goes unseen.
  Names are compared as the folder's disk compares them: any case on a disk that ignores it, an accent encoded either way.
  Which items are sidecars of which pictures is worked out from the listing's names alone, in one pass, off the main thread as the folder is read (`SidecarIndex`, `ListingSidecars`); a folder with no file of those extensions costs a look at each extension, and choosing the other way of showing them reads nothing again.
  - **Only the Previews view folds them** (the owner, 2026-11-30: "Folding sidecar files should be an option only in the Previews view. Other views are focused on files, and hiding XMPs there would be surprising"), **and the Viewer view's strip, by a choice of its own** (2026-12-04, "The Viewer has its own background behind pictures and sidecar choice"), a passing look's too.
    In the Icons view, the List and the Compact List every sidecar shows as a file, whatever the pane's choice, which is kept: back in Previews they fold again.
    Switching views takes the items shown again from the listing as it was read, with or without its sidecars, and reads nothing again; a sidecar selected in another view leaves the selection as Previews folds it away.
    Replaced: folding in every view (2026-11-30, the same day), the List leaving them out with no rows under a file.
  - **View ▸ Sidecar Files ▸ Show as Files, at first, or Fold into Pictures**, beside Hidden Files, checked; no keys; dimmed outside the preview views and the Viewer view.
    The choice is each preview view's own (the owner, 2026-11-30: "sidecar folding should not be common between these"), the pane's and the app's as set last, kept as the view's captions are, as one of its options (the owner, 2026-11-30: "make sure that sidecar shown or hidden is also saved in the pane settings"): with its tab, in a pane opened from it, at quit (`PaneViewSizes.previewSidecars`), by a tab view that keeps that view's size (`PreviewViewKeeps.sidecars`) and by a folder's view that keeps the size (`FolderViewSizes.previewSidecars`; a change while the folder's view keeps the size is the view's, unsaved until Save, as a layout chosen is).
    Folder View Options and Tab View Options each have a Sidecar Files line in each preview view's group (the owner, 2026-11-30); replaced keeping what showed when the view was saved, with no control, the Size row's tooltip naming it where folded.
    Replaced: tab views and folder views not keeping it, as they don't keep Hidden Files (2026-11-30, the same day).
  - **The status bar's options have the same**, dimmed where the toolbar's view menu dims it, over search results, and nowhere else, whether or not the folder has sidecars (the owner, 2026-11-30: dimmed in a folder without, it disagreed with the toolbar).
  - **Folded, the sidecars leave the Previews view**, or the Viewer view's steps and filmstrip where its own choice folds them, and the filter bar's counts, which follow what is shown.
    A picture that has some shows the first one's extension in capitals, "XMP", **on its caption's name line** (the owner, 2026-12-04, look B and F of the badges mock: above a caption on the picture it was a second band of marks over the name): after the name under the picture, the two in the middle of the caption together, in a box of the caption's colors (the details' color on the text's faint, white on the pill of a selected name); at the right end of the name's line on a caption on the picture's foot, white on a faint white box; and with no caption at the bottom right of what is drawn, white on the format's dark box.
    The name is cut in its middle to leave the badge its room; the badge gives way only before the name would be under 40 points. The rename field covers the line and the badge with it.
    Replaced: at the bottom right of what is drawn, above a caption on top of the picture (2026-11-30).
    The status bar's count says how many: "7 items · 6 with sidecars".
  - **Search results fold their sidecars with a choice of their own** (the owner, 2026-12-03, `docs/plans/photo-culling.md` item 10: "revert that decision and fold them if the feature is enabled"): Show as Files or Fold into Pictures, one for each preview view, kept with the results' sizes and captions in the pane's settings and by a tab view; the app's as set last starts results that have none; Show as Files at first. A folder's choice and the results' never change each other. View ▸ Sidecar Files, the status bar's options and the toolbar's view menu choose the results' over results; only the Previews views fold, as in a folder.
    - **The walk finds them, nothing more read**: it notes each name with a sidecar's extension in the folder it is listing and, at the end of the folder (`ft_search_folder_done`), keeps those whose picture it matched (`SidecarIndex`), as results' sidecars beside the results; `kind:image` finds the XMPs of the pictures it finds. A link is noted as a file, picture or sidecar, as a folder's listing pairs it, though links are results only when asked for (2026-12-04, after a review). Each result and each sidecar beside it has its time and size as the folder's listing gives them, dot-named or not, so what is read of it is kept as a folder's item's is; a link has neither, as in a listing, and what was read of it (its facts, what a shared sidecar says it is for) holds only until the folder is listed, or the search run, again (2026-12-04, after a review). A sidecar the search matched folds into its picture where the picture is a result too, and is an item where it isn't (`ext:xmp`). The pane pairs them per folder (`ListingSidecars.ofResults`); Show Last Search Results folds as before, the sidecars kept with the results.
      A folder the walk didn't list to its end (the search stopped, or met its limit) keeps no sidecars: one it noted might be shared with a picture it hadn't reached, and taken for one picture's alone would be moved with it; its pictures show no mark and a write from the results leaves their sidecars where they are, the status saying the results stopped short (2026-12-04, after a review).
      **One rule pairs them** (2026-12-04, after a review found pairings that could act on the wrong file): only a folder the walk on screen listed to its end, holding a result and a sidecar, pairs its sidecars (`SearchUpdate.foldersListedWhole`), and there everything the walk found counts for which pictures share a sidecar: the results the typed text narrowed away as well as those shown, and the companions; only the results shown are items. So a sidecar a RAW and its JPEG share stays shared when typing narrows the results to one of them, and a Move to Trash or Delete Immediately of it leaves the sidecar, a Move copies it. A new search, narrowed or not, keeps nothing of what the last walk found beside its results: the results it keeps pair nothing until its own walk lists their folders. A write from this tab that puts a name into such a folder (a picture renamed, a sidecar copied) may give a sidecar there a picture the results don't know of (`Trip.ARW` beside a `Trip.JPG` renamed from the results): the sidecars that name could belong to are unpaired at once, the folder is listed again off the main thread, and its sidecars pair again as the folder is now. A change made in another window or app is not seen until the search runs again, as the results don't watch their folders.
    - Replaced: "Search results show sidecars as files, and View ▸ Sidecar Files is dimmed over them" (2026-12-01), whose reasons were the reading a fold would need, which the walk now does as it goes, and pictures found without their sidecars.
  - Writes carry the sidecars of a folded picture: "Sidecars go with their pictures while folded" in [file-operations.md](file-operations.md).
  - Dropped: hiding sidecars with no mark (B), which gives no sign that a Move to Trash takes more than is seen, and stacks that open to their files (D), a second selection model and keys for files never looked at.

- **A picture's XMP is read and shown, never written** (the owner, 2026-12-03, `docs/plans/photo-culling.md` item 7): stars and rejections where pictures are drawn, labels and keywords in the Info panel, a sidecar's turn of a RAW applied; nothing sorts, groups or searches by them, and the filter bar's Rating menu is the one way to narrow by them.
  - Read from a picture's sidecars (as `SidecarIndex` pairs them, and by name beside the picture for the views that read no facts) and from its own XMP, by ImageIO, field by field from the packet that wins (`XMPSummary`); a rating of 0 unrates as a rating would, from a sidecar or from the picture's own XMP an app has written since (dated), but not the 0 a camera writes into its own pictures, which says only that nothing rated them yet (2026-12-04, found when a Sony ARW's 0 hid its `.pp3`'s stars).
    **A picture's own XMP with no date gives way to its XMP sidecar, for every field and every picture** (the owner, 2026-12-04, after a review: what a camera wrote, stars included, is older than any app's word on it); both dated, the newer wins; the picture's own dated beside a sidecar with no date wins for a picture that isn't a RAW and gives way for a RAW. Replaced: an undated picture's own XMP winning over the sidecar for a JPEG or a HEIC, which let a camera's stars hide a sidecar's (2026-12-04, the same day).
    A sidecar that names another picture's extension is that picture's alone, for reading, and for folding and the writes that carry it once read after the folder shows.
  - The rating and the turn travel with the facts (`PreviewFacts`), checked against the picture's and its sidecars' stamps, kept on disk with them; a sidecar in iCloud only isn't read, which would download it: the picture's own shape, exposure and date are its facts for now, laid out and shown at once, but kept neither as final nor on disk, and read again as a picture in iCloud only is, so the stars and a RAW's turn come once the sidecar is on the Mac (2026-12-04, after a review: kept under a stamp a download doesn't change, they never came); the Rating filter keeps such a rating as for now too, and asks for it again once a listing. Only a sidecar whose contents are read (XMP, `.pp3`) holds the facts back so: one only named (an editing app's file, a camera's thumbnail) says the same in iCloud as on the Mac (2026-12-04, after a review); a picture's own XMP is read from the header already open (measured free: 2.08 ms an ARW header with it or without). A RAW with sidecars waits for its facts before its preview is asked for, so it is never drawn on its side and then turned; previews are kept by the turn, so a sidecar rewritten with the same turn makes nothing again.
    A sidecar changed on disk reaches every view of its picture in the window (2026-12-04, after a review): the viewers of both panes, whichever pane's list found it (one in the other pane follows this one's), with their filmstrips and the pictures they keep, made ahead or viewed before, and the Info panel's picture, drawn again by a new turn though the file itself didn't change; search results draw a picture again when its sidecars come or go.
  - The stars at the picture's bottom left in the format badge's dark box, "★4" under 100 points wide, a white ✕ on red for Rejected (look A of the ratings mock); where a picture is too small for every badge the stars stay and the format's and the sidecars' badges give way (2026-12-04).
    **On a caption on the picture's foot, "★4" before the name on its line**, white with no box (the ✕ keeps its red box), the name after it (the owner, 2026-12-04, look F of the badges mock): always counted there, as the line is only as wide as the picture and five stars would leave a portrait's name a few letters. Under the picture and with no caption they stay at the bottom left, in full where there is room, where they read at a glance down a column (look B, chosen over C, which put them on the caption's line too: centred names put the stars at another place under each picture). Survey's pictures have the same.
    Replaced: above a caption on the picture's foot (2026-12-03).
  - The Info panel's Dimensions stay as the file stores them, as Finder's; the turn a sidecar gives a RAW is a row of Rating & Keywords (2026-12-04).
  - Search results show the stars of a picture's own XMP; their sidecars come with search results' sidecars (item 10).
  - **What the stars and the sidecars cost is taken where a folder has sidecars, and nothing where it has none** (the owner, 2026-12-04: "accept it as long as there is no penalty for folders without xmp files"): 3 to 9% more of the main thread in a folder of 5,000 RAWs with their XMPs, and a folder without any measured as before (`docs/records/photo-culling-speed.md`). A picture with no sidecar is looked for none on disk: the folder's listing says which have one, for the facts and for the Icons view's pictures of RAWs alike (`ListedXMPSidecars`).

## The viewer

- **The Viewer is a sixth view of the folder, as Icons and List are** (the owner, 2026-12-04, taking every recommendation of [plans/viewer-as-a-view.md](../plans/viewer-as-a-view.md)).
  One file large, the folder's items in the filmstrip under it, and one selection, the pane's, with no list hidden under it.
  View ▸ as Viewer (⌘6, the next key after the five views: Finder's Gallery is ⌘4, which is Preview Grid here), a sixth segment of the toolbar's view control, and the right-click's View As; Starts In, a folder's View and a tab view's list the six views, so a folder, a tab view or a window view can keep it, and a shoot's folder opens in it.
  It shows a folder or search results, which keep a view of their own as before; over results Paste is dimmed and Reveal in Folder goes to the result's folder.
  Why: a viewer that covered a live list made every command choose between the file shown and the list's selection out of sight (what waited, what acted on the file shown, the clipboard's own rules, Paste going into the hidden folder), and Space on several items, Compare and Survey each kept their pictures their own way.
  Replaced, the same day: "A file shown in place is a step of the pane's Back and Forward", what acted on the folder or its items dimmed or waiting while it showed, and what was added to it (the menus and keys acting on the file shown, 2026-12-04); "The viewer on several items steps through them as a set" (2026-11-30); the viewer closing when a command sent its pane to another folder; "Right-click menus over the file shown are the list's own", the file shown having a short list of the list's items (2026-11-30), and the strip's right-click making a picture active; Survey's own membership and strip clicks; Compare from the list as Space then C (2026-12-04); "Back returns to the file a Markdown link was in"; and the viewer beside the list, a second kind of viewer with its own rules ("Follow links a Viewer view to the other pane").
  The other way, weighed and left: today's ways in only, never a saved view, built as a view underneath; cheaper in menus and settings, but a folder could never open in it, and Esc and ✕ would be its only ways out.
  - **Space, Return and a double-click are a passing look** (the owner, 2026-12-05).
    Space (Open in Viewer), and Return or a double-click set to Show in Viewer, show the selection in the Viewer view and save nothing: not the pane's view, not search results' view, not a folder's view. Compare and Survey from another view are a passing look too, and so is Open in Other Pane on a file.
    ⌘6, View ▸ as Viewer and the toolbar's segment choose the Viewer view as any view is chosen, and save it as one; ⌘6 over a passing look makes it the pane's view.
    During a look, Remember View, Folder View Options' Keep box and Save Tab View… record the view under it, and a tab view saved over a look keeps that view and Opens the Viewer, as a saved session does (decided while building it, from the owner's "a passing look saves nothing"; the owner may overrule). A look saved with a pane comes back as a look over the view under it.
    Space on folders alone beeps, as before.
  - **The file shown is the selection's lead**, the item last clicked or moved to; the other selected items are ringed in the strip, more lightly.
    Switching views keeps the selection, the list scrolled to it, as it did between the other views.
    ← and → select the next and previous file, folders passed over, stopping at the ends; with several selected they move the lead among them and keep the selection, the bar saying "3 of 12 selected" and the status bar adding it to what it says of the file.
    ⇧→ and ⇧← (Extend Selection Right and Left in Settings → Shortcuts' Viewer group) run the selection from its anchor to the next or previous file, as a list's ⇧ and an arrow do; held down they repeat.
    ⌘A selects every file the strip shows, the file shown leading; Deselect All keeps the file shown alone, as the Viewer shows a file while there is one; Invert Selection inverts, keeping a lead.
    Nothing selected (a folder just opened, the selection gone), the file that took the place of those that went is selected, or the one before it at the end, or the first file; with no file at all, the Viewer says "No Files Here" over the strip of the folders.
    A selected file that goes (the Trash, another app, a filter that hides it) leaves the selection, the next file taking its place, as ⌘⌫ goes on.
  - **The strip is the list**: the same items in the same order, after the filters and hidden files, with sidecars as the Viewer's own choice folds them.
    **Folders are in it, as their icons** (the owner, 2026-12-04): one selected shows a card (its name, how many items its listing has, and Open), and Return, a double-click or Open goes into it, the pane staying in the Viewer view; the arrows pass over folders.
    The home folder's Desktop, Documents and Downloads aren't counted for a card, as macOS would ask for permission first though nothing was opened.
    A click selects as a list's does: alone and shown, ⌘ adds or takes out, ⇧ runs from the anchor. The strip never takes the keyboard, which stays with the large area, as before.
    A right-click follows the list's rule (on a selected item, the menu is for the selection; on another, for that item, selected first, no longer made active without being selected), and on the strip's empty part opens the list's background menu (New Folder, Paste, View As, Sort By).
  - **Esc goes back one level at a time** (the owner, 2026-12-04): a find bar, then Edit (to Read), then Compare or Survey (to one file, the selection kept), then out of the Viewer view to the view before.
    The bar's ✕, Close Viewer and ⌘W leave it at once, after asking about edits not saved; ⌘W then closes the pane, then the tab, as before.
    The view before is the one the pane entered the Viewer view from; with none (a folder that opens in it by its own view), the pane's last other view, or List.
    ⌘1 to ⌘5 switch at once, the selection kept and the list scrolled to it.
  - **Back and Forward are folder steps only**, as in every other view; looking at files is selecting (the owner, 2026-12-04).
  - **Going to another folder keeps the Viewer view** (the owner, 2026-12-04): the tree, the path bar, Back and Forward, Enclosing Folder, Go, a favorite, a search's result, after asking about edits not saved; the new folder shows its first file or its remembered selection.
    A folder's own view wins over the Viewer view as over any view; but a Viewer view following the other pane, sent there by Open in Other Pane, taken there by a Markdown link, or brought back by a saved session stays, as a passing look over the folder's view.
    A disk ejected or a folder that can't be read takes the pane where the list would go, staying in the Viewer view.
  - **Commands act on the selection, as in a list; in Compare and Survey on the active picture** (the owner, 2026-12-04): there the keys and the menu bar act on Compare's candidate or Survey's active picture, as Lightroom does and as culling wants (⌘⌫ throws away one, not the six), and a right-click on a picture of the large area is for that picture.
    What has the keyboard keeps its keys: text being edited takes typing and its editing keys, and a text, a PDF or a movie with a selection of its own copies that with ⌘C (Copy File copies the file); with nothing selected in it, ⌘C over a movie, a sound, a PDF or text being read copies the file, as over a picture or a card.
    Paste, Paste as File and Move Items Here go into the folder shown, and what comes in appears in the strip, selected.
    Rename asks in the Rename dialog for one item and opens the Rename sheet for several, as there is no row to edit; New Folder, New File and New Folder with Selection are named in the Rename dialog, then selected (the owner, 2026-12-04).
    Reveal in Folder switches to the view before, the item selected, its folder opened first over search results (the owner, 2026-12-04); Show Original, from the menu or a card's button, leaves the Viewer view first too (decided while building it; the owner may overrule).
    Sort By, Folders First, Hidden Files, Sidecar Files, the filters and the folder view commands work, reordering or narrowing the strip.
    **Group By is dimmed**, as the strip has no groups (the owner, 2026-12-04), and so are Columns, Captions, Switch Preview Grid and Rows, and Open in Viewer.
    The size commands zoom the file, and the status bar says what it said of the file shown (its size, pixels or lines), as before.
  - **Edits not saved are asked about whenever the selection would leave them**: an arrow, a click in the strip, a view switch, a folder change (the sidebar letting go of the folder too), a search beginning or ending, Follow turned on, a tab view, a window view in place of the window, and the writes that take the file or a folder it is in away (Move to Trash, Move to… once its folder is chosen, Move to Other Pane, New Folder with Selection); Save, Don't Save or Cancel, Cancel keeping the file and its edits. A write that would be refused is refused before it asks, and a drag doesn't spring folders open over edits. Delete Immediately, which asks first already, lets them go with the file. A filter that hides the file keeps it on screen with its edits, nothing selected, until another file is chosen; a write that makes something (New Folder, Paste, Duplicate) leaves the selection on the file rather than asking (decided while building it, as a reviewer recommended); Merge All Windows leaves a window with edits where it is, and a disk ejected takes such a tab Home rather than closing it.
  - **⌘↑ and ⌘↓ in a text being read scroll it to its top and its end** (the owner, 2026-12-05), as in any text, before Enclosing Folder and Open take them.
  - **Drag and drop as from and onto a list** (the owner, 2026-12-04): a drag from the strip drags the selection, or the item pressed alone where it wasn't selected before the press; in Compare, a picture pressed that wasn't selected goes alone (decided while building it, as the reviewers recommended). Files dropped on the large area or the strip's empty part go into the folder shown, on a folder of the strip or a folder's card into that folder, copied or moved by the list's rules.
  - **Type-to-filter is the one filter the Viewer doesn't have**: its letters are the viewer's tools, as before ("the viewer never filters, so its letters are free"); every other filter works, and a name typed in another view shows in the filter bar ("A filtered Viewer says so" in [names-and-search.md](names-and-search.md)).
  - **Kept with the pane**: panes, tabs and windows keep the Viewer view as they keep any view, a passing look as a look, with the selection's lead, Read or Edit and the tools, the layout one file (Compare and Survey aren't kept); a tab duplicated in the Viewer view is in it.
    A pane an earlier version saved with a file shown in place opens in the Viewer view on that file, the view it had as the one before; a file it showed beside the other pane's list comes back as a Viewer view on its own.
  - Dropped: inline rename in the Viewer (the dialog names); a setting of its own for Opening Files (Show in Viewer stays the one choice).
- **The Viewer has its own background behind pictures and sidecar choice** (the owner, 2026-12-04), **a passing look's as well** (the owner, 2026-12-05: "drop borrowing").
  View ▸ Background Behind Pictures (Window, Neutral Grey, Black) and View ▸ Sidecar Files (Show as Files, Fold into Pictures) set them in the Viewer view, and the toolbar's view menu has them under headings, without the preview views' captions; Window and Fold into Pictures at first (the owner, 2026-12-05: culling with Space then ⌘⌫ carries a RAW's XMP along; Show as Files at first before).
  Its own shows however the Viewer came: chosen (⌘6), a folder that opens in it, a look (Space, Return, a double-click, Compare or Survey) over any view, Follow, a link, Open in Other Pane, a tab view's Opens the Viewer; the commands change its own there. A look over Preview Grid on black shows the Viewer's own, Window at first, until the Viewer is set to black once.
  Why: the Viewer looks one way, and the Viewer row of Folder View Options is always what it shows; a look still saves nothing as the folder's view ("Space, Return and a double-click are a passing look").
  Its own is the pane's and the app's as set last, as a preview view's options are: kept with the pane in its tab and at quit, taken by a pane opened from it; **a folder's view keeps it in a Viewer row of Folder View Options, offered in every view, and a tab view on the Viewer page of Tab View Options (Look)** (the owner, 2026-12-05). A change made in the Viewer in a folder whose view keeps it is that view's, unsaved until Save.
  One sidecar choice serves the Viewer over a folder and over search results, where the preview views have one each; over search results a folder's view doesn't decide it.
  Considered and dropped (2026-12-05): the Viewer always borrowing from the view it came from, as a folder that opens in the Viewer would then look as the view before it did, whatever the route; borrowing the background but not the sidecar choice, which is inconsistent.
  Replaced (the owner, 2026-12-05, the same day): a look begun by Space, Return or a double-click over Preview Grid or Preview Rows showing that view's background and sidecar choice, the commands changing that view's: Folder View Options' Viewer row then wasn't what such a look showed.
  Replaced: the viewer borrowing the background of the preview view the pane was in in every case ("Background behind pictures" above), and a viewer opened from a list folding sidecars as that view did.

- **One file, Compare and Survey are three layouts of the selection** (the owner, 2026-12-04), chosen by a command; they hold no pictures of their own.
  Pictures alone take part: other kinds selected with them stay selected and ringed in the strip.
  ⌘-click, ⇧-click, ⇧→ and ⇧← change the selection in every layout.
  **Compare and Survey from another view go to the Viewer view, as a passing look, and begin there.**
  - **Compare (C in the Viewer, ⌃⌘Y anywhere)**: the select on the left, pinned, and the candidate, the selection's lead, on the right.
    From several pictures selected, the first is the select and the second the candidate, and ← and → step the candidate through the selected pictures where three or more are selected; from one picture, the next in the folder is the candidate (the one before it, from the last), the selection becomes the two, and ← and → step the candidate through the folder's pictures, the selection following. One picture among other items, or none, has nothing to compare with, and beeps.
    **The strip marks the select with a small "S"**, the candidate with the accent's ring (the owner, 2026-12-04).
    A click in the strip on another picture makes it the candidate; on what can't be one, it is selected alone and Compare ends, as in Survey, with no beep (decided while building it, as the reviewer recommended).
    Esc or C ends Compare, the candidate shown alone, the selection kept; replaced the select shown alone again and selected.
    Replaced "Compare runs from the list too" (2026-12-04, the same day), which did what Space and then C did: the chosen pictures alone in the strip from the list, the folder's from C. There is one way now, the folder in the strip and the two ringed.
  - **Survey (⇧⌘Y anywhere, N in the Viewer)** (the owner, 2026-12-04: N, Lightroom's key): the selected pictures, the first six, the lead active. ⇧⌘Y in the Viewer turns it on and off as N does; Settings → Shortcuts has one Survey row with an App line (⇧⌘Y) and a Viewer line (N), as Compare's, and the palette one Survey (decided while building it, as the reviewers recommended).
    **The viewer's own gestures that grow or shrink the selection show Survey** (2026-12-04, as the owner put it: "they grow the selection, and Survey shows it"): ⇧→ and ⇧←, and a ⌘- or ⇧-click in the strip, over a picture, Compare's or Survey's, show Survey once two pictures are selected; the run's far end moves by a picture, what was put in apart from it stays, and Survey stays at six, a seventh refused with a beep. Elsewhere (Select All, a list's selection) the layout doesn't change.
    Survey's active picture is the selection's lead, so ⇧⌘Y over pictures selected by a ⇧-click from the first to the last opens on the last; Survey follows the list's order, a picture renamed moving to its new place, its zoom kept; Undo of a Move to Trash selects the picture again, and so puts it back into Survey, active.
    More than six selected show the first six, "Showing 6 of 9".
    Replaced: Survey's set kept apart from the list's selection (`SurveyState` held its own pictures, and the window worked out each change from the pictures stepped through), and the strip's clicks as Survey's own.
- **Survey shows two to six pictures together** (the owner, 2026-12-03, `docs/plans/photo-culling.md` item 8, look A of the Survey mock): ⇧⌘Y or View ▸ Survey with two or more pictures selected (N in the Viewer), the first six shown; every way of putting them in rows is tried and the one whose smallest picture is largest taken (`SurveyLayout`).
  - The captions are the pane's Previews captions (Preview Grid's, whatever view a look is over), the stars as in Preview Grid; the active picture has the accent's ring and its tag dots beside its ✕, nothing dimmed; the arrows and a click choose it, and it leads the selection, so the tag keys, ⌘⌫, the menus and the Info panel act on it. The ✕ at a picture's top right shows on the active picture and on the one under the pointer, and takes out the picture it is on, the active one staying active (the owner, 2026-12-04, replacing "on the active picture alone", as Lightroom's Survey takes out the picture under the pointer without choosing it first).
  - ⌫ takes it out of the selection, and so of Survey, nothing done to its file, the rest sliding to their new places in 0.2 s (none with Reduce Motion); Move to Trash takes it out too and Undo puts it back; one left shows alone; Return shows the active one alone and Return again comes back, ending a Compare begun on it meanwhile, as ⇧→ growing the Survey waiting does (2026-12-04, after a review: both stayed on); C with two left compares them, the active picture the select; Esc ends Survey, the lead shown alone, the selection kept, however Survey was begun (2026-12-04; replaced Esc closing the viewer, those left selected, for a Survey opened from the list).
  - Z zooms every picture together, by the share of each one's width and height, to the zoom last chosen in the pane, the active picture leading at the place last zoomed to (below, "The keys zoom to the place last zoomed to"), a drag or a pinch in one moving all, as Compare's two; the mouse held on any picture shows them all zoomed while held, and chooses no place; R and ⇧R turn them all (2026-12-04), from the turn of a picture drawn; a RAW shows its embedded JPEG until zoomed. ⇧Z and ⌥⇧Z walk the active picture's faces (below), and Zoom to 25%, 50% and 200% zoom the active picture, the others following it as they follow Z (the owner, 2026-12-04). The picture tools and the bar's zoom are off. Replaced (2026-12-04, after a review, the entry had kept the first build's words): Z at the point under the pointer, and Z held as 100% while held.
  - A click only makes a picture active (the viewer's click-to-zoom is off in Survey), and a click on a picture's ✕ is the ✕'s alone; a caption below sits just under its picture, as the mock has it (2026-12-04).
  - Each picture keeps its own place on the stage as others come and go, sliding from where it was, its zoom and the part made at its own pixels kept, nothing read again (2026-12-04, after a review: the pictures after one taken out were shown anew in the place before, soft until made again).
  - A picture that can't be drawn says so in its place, "Can’t Show This File", in the viewer's words, with its caption and ✕ as any other; the file under Survey failing so doesn't end Survey, and shows as Quick Look's once it shows alone. Return on another picture shows that one alone, the file under Survey giving way to it at once, and Survey waits behind it as ever; Return on the one that can't be drawn shows it as Quick Look's, which ends Survey, as any file shown that isn't a picture does: Return can't bring Survey back from there (2026-12-04, after a review). To VoiceOver each picture is an image named by its file, the active one selected (2026-12-04, after a review).
  - A picture the pane's filters come to hide (a tag key taking off the tag the bar keeps) leaves the selection, and so Survey, as one trashed does: Survey shows what the list shows, which culling with the filter bar narrows (2026-12-04, after a review). The file under Survey gone another way (Finder, Delete Immediately), or hidden by the filters, leaves it so too, Survey's active picture the file under it from then on. A picture renamed or moved by File Trail goes on in Survey under its new name, as Compare's candidate does.
  - Survey's own keys are plain (⇧⌫ and ⇧Return aren't theirs); Compare's key is the one Settings gives, with ⌘, ⌥ or ⌃ too. Paths are told apart by their bytes, as everywhere (`must-stay.md`).
- **Survey grows and shrinks with the selection** (the owner, 2026-12-04, replacing "Not from the viewer, which shows one file" of `docs/plans/photo-culling.md` item 8, and the filmstrip hidden in Survey; since the same day the selection's, "One file, Compare and Survey are three layouts of the selection").
  - **⇧→ and ⇧← extend the selection as ⇧ and an arrow extend a list's**: the picture shown is the anchor; ⇧→ brings the next picture in (Survey opens with two), ⇧← takes the last one added back out, and past the anchor the other way it grows that way. Down to one, that one shows alone. In Compare the select is the anchor and the candidate the end that moves, so ⇧→ makes Compare's two a Survey of three. The picture the moving end comes to is the active one. Extend Selection Right and Extend Selection Left in Settings → Shortcuts' Viewer group (Extend Survey Right and Left until 2026-12-04), the Picture menu after Compare's moves, and the palette; held down they repeat, as ← and → step.
  - **At six they beep**, as Next File does at the last file. A window sliding along the folder was left out: it mixes adding pictures with stepping through them.
  - **Pictures only, the other files passed over**, as Compare's candidate steps through the folder's pictures: a PDF or a movie between two shots is skipped. Over a file that isn't a picture they run the selection to the next or previous file, as in a list; over text being edited they are the text's. A RAW and its JPEG are two pictures and both come in (the owner, 2026-12-04: not skipped).
  - **They work with the filmstrip hidden** (the owner, 2026-12-04, from the view of someone using it, after first asking for them only with the strip shown): no other key of the viewer depends on what the viewer shows (← → step without the strip, Z zooms without the navigator), ⇧ and an arrow mean "and the next one too" in every list, and the picture comes in at once where it can be seen, as a step shows its file; a key that beeps because a panel is off would be a mode nobody can see. The strip shows more, and lets the mouse do it; it doesn't switch the keys on.
  - **The filmstrip stays in Survey, by the pane's one Filmstrip setting (F)** (the owner, 2026-12-04: a setting of Survey's own would hide the strip just as ⇧→ is pressed, and showing it by mode is what "one setting for every kind of file" left behind). It rings each picture of Survey, the active one in the accent and the rest in a thinner, lighter ring.
  - **Clicks in the strip as in a list**: ⌘-click puts a picture in the selection, and so in Survey, up to six, making it the anchor, or takes it out; ⇧-click makes the run from the anchor to it the selection, keeping pictures ⌘-clicked in apart from the run (more than six beeps and changes nothing, rather than taking the first six); a click on a picture of Survey makes it active; a click on any other file selects it alone, ending Survey, as a click shows a file. From one picture or Compare, a ⌘- or ⇧-click begins Survey as the keys do. A right-click follows the list's rule ("The strip is the list").
  - **The strip never takes the keyboard**: it is a place to look and to click, and the viewer keeps every key, so a key does the same whatever was clicked last; a ⌘- or ⇧-click passes on which keys were held, and the keyboard stays where it was.
  - **⌫, a picture moved to the Trash or hidden by the filters** from the moving end moves that end in toward the anchor; from the anchor, the anchor moves toward the other end; both, to the active picture. ⇧→ and ⇧← go on from what is left as if it had never come in. Undo puts it back, selected and active, and not into a Survey grown back to six since, which never shows seven.
  - **After Return, a step on to another file forgets the Survey waiting behind** (the owner, 2026-12-04, after a review, replacing "the Survey waiting behind left" for the keys alone, which kept it for Return and Esc): ← →, a click in the filmstrip on another file and ⌘⌫ on the picture shown alone, which goes on to the next file as a step does, each forget it; Return, Esc and the keys then act on the picture on screen as with no Survey (Esc leaves the Viewer view, ⇧→ grows anew from it), and Return straight back, with no step, still brings Survey back. A Survey waiting behind is never left with fewer than two pictures (its files gone another way): it is forgotten, so Return never shows one picture as a Survey. Compare begun on the picture shown alone (C) keeps it: a step of the candidate isn't a step away, as the picture Return showed stays on screen as the select (the owner, 2026-12-04, asked after a review). In Compare a ⌘-click on the select takes it out and shows the candidate alone, as one on the candidate shows the select alone.
  - **Another file the pane is sent to ends Compare and Survey**: Follow bringing another file, Open in Other Pane, or a file chosen outside them shows that file alone (2026-12-04, after a review: Survey stayed on screen over another file).
  - Growing makes no step of Back, as nothing in the Viewer does.

- **Compare's key from anywhere is ⌃⌘Y, View ▸ Compare** (the owner, 2026-12-04, `docs/mocks/letters-and-filter.html`); in the Viewer it is the viewer's C, beginning or ending Compare, and in a Survey of two comparing them (the Picture menu's Compare too). What it does from another view is in "One file, Compare and Survey are three layouts of the selection".
  - ⌃⌘Y sits beside Quick Look's ⌘Y and Survey's ⇧⌘Y; ⌥⌘Y is Finder's Quick Look slideshow.
  - Settings → Shortcuts has one Compare row under View with two lines of keys, "App" (⌃⌘Y) and "Viewer" (C), as the tag keys' rows have (`ViewerKeyRows`); the Viewer group has no Compare of its own, and the palette lists one Compare. Survey's row is the same, "App" (⇧⌘Y) and "Viewer" (N).
  - **Letters still filter the list; no command outside the viewer takes a key without ⌘, ⌃ or ⌥.** Weighed and left (the owner, 2026-12-04): a key that starts the filter (/), with single keys for a short list of commands (Compare, Survey, the tag keys); single keys set per view (Icons and the lists, the preview views, the viewer); a selection of two pictures or more turning the viewer's letters into commands; ⌥ and the viewer's letter. Each brought edge cases (keyboard layouts, text fields, the folder tree, which commands may have one key) for the one gain of a modifier less on a few culling commands, which ⌥1 to ⌥5 and the ⌘ keys already serve. Of the viewer's other commands none is brought to the list: its tools only change what the viewer shows next, rotation is on screen only, and the zooms and Compare's moves need the viewer open.
- **Zoom to Next Face is ⇧Z, Zoom to Previous Face ⌥⇧Z** (`docs/plans/photo-culling.md` item 9, 2026-12-04): the next face's eyes, or the one before, round from the last to the first and back (the owner, 2026-12-04, replacing "after the last the picture fits again": ⇧Z is always the next face, and Z or ⌘0 fits); at the zoom the picture has when zoomed in already, and a picture fitted at the zoom last chosen in the pane, at first 100% (the owner, 2026-12-04, so a shoot is checked at the zoom chosen); faces left to right, one above another the largest first (`PictureFaces`); a picture fitted again since starts the walk over. Found by Vision on the Mac (`FaceFinder`), from the picture drawn, the first time ⇧Z is pressed for the file, kept with it. No face: a beep. **In Compare and Survey the select, or Survey's active picture, guides** (the owner, 2026-12-04, replacing "Not in Survey"): ⇧Z walks its faces, and each other picture goes to its own face nearest the guide's, by the share of each picture's width and height, no further across than the wider of the two faces and up or down than the taller (`PictureFaces.match`); one with no face that near follows the guide, linked, on the same part of itself. Replaced each picture going to its face of the same rank, which a face Vision missed in one picture moved on by one for every face after it; the picture with the most faces as the guide was weighed and left, as it is hidden which picture that is and the guide would change under the walk as Compare's candidate steps or Survey grows. The pictures then move together with the differences kept, as after an ⌥-drag. Another guide (Make Select, Swap, another picture of Survey made active) goes on from its face nearest the one the walk was on. A candidate stepped to, or a picture coming into Survey, goes to its own face nearest once drawn; a picture not drawn yet doesn't hold the others back. The guide fitted again (Z, a click, ⌘0) or the pictures linked again (L) starts the walk over. **Its button leads the bar's zoom** (the owner, 2026-12-04: "a great feature" that warrants a button, to be found): `person.crop.rectangle`, a click the next face and an ⌥-click the one before, as ⌥⇧Z; over a picture only, not a PDF, which has the zoom too; left out for room after the zoom's steps and before the zoom; in ⋯ after the picture's zooms.
- **Focus Peaking is ⌃P** (item 11, 2026-12-04): a picture tool kept per pane as the others, off at first; green over each edge whose Sobel |x| + |y| on the luminance is 180 or more (`FocusPeaking`), from the picture drawn and, zoomed past it, from the part at its own pixels, whose marks take the place of the picture drawn's also where nothing in the part is sharp (2026-12-04, after a review: the smaller picture's marks showed again over a soft part); its button is the first the bar leaves out for room, ⌃P and the Picture menu always have it. Off in Survey.
- **An ⌥-drag moves one picture alone in Compare and Survey** (item 13, 2026-12-04): the difference is kept as they move together (`PictureLinks`) until Z, fit, another candidate or L (Link Pictures Again: the owner, 2026-12-04, replacing ⌥Z, so the Z keys are the zoom's); Compare's captions and Survey's bar say "Unlinked".
- **The other sidecars are read** (item 12, 2026-12-04): a `.pp3`'s `Rank` (1–5, RawTherapee's stars; 0 none) and `ColorLabel` below an XMP's, in the stars, the Rating filter and Info; a `.aae`, `.dop`, `.on1`, `.cos` or `.acr` says its app edited the picture where no XMP names one, and beside an XMP that does, or another such file, is no disagreement on Edited, as several apps' files are no dispute about who edited it (2026-12-04, after a review: Lightroom Classic's `.acr` beside its `.xmp` was said to say otherwise); a drone's `.srt` gives its movie's Location in Info. `.thm` and `.lrv` aren't used: Quick Look was measured fast enough for movies (the plan's condition).

- **A file is shown in its pane, in the Viewer view** (2026-11-20; a view of its own since 2026-12-04, "The Viewer is a sixth view of the folder", which replaced Open in Viewer in place of the folder and Open in Other Pane beside the list).
  The plan, with what is built and what waits for the owner's word (the size limits, the themes, tree-sitter), is [plans/text-viewer.md](../plans/text-viewer.md).
  What was decided:
  - **The ways in, and nothing else in the menu bar.**
    File ▸ Open in Viewer (Space), and a file's right-click menu after Open With, for one file, as a passing look; View ▸ as Viewer (⌘6), the toolbar's view control and View As, as a view chosen.
    Open in Other Pane (⌥⌘↓) takes a file as well as a folder: the other pane shows it in its Viewer view ("Follow links a Viewer view to the other pane").
    Dropped: View File, a Viewer Pane toggle, Follow Selection, Next and Previous File, Edit Text and Save in the menus (dimmed items, and a toggle that could disagree with Two Panes).
  - **The viewer shows a file's content, or a card for a file it has nothing to show of** (the owner, 2026-11-30).
    Content is what a file is opened to be looked at: pictures (camera RAWs, DNG and HEIC among them), PDFs, text and source code, Markdown, movies and sound, fonts and 3D models, and the documents Quick Look draws (Word, Excel and PowerPoint, Pages, Numbers and Keynote, RTF), the kinds Settings → Previews names; a name it doesn't know is content when the file holds text (a README, a Makefile).
    Apps, installers (`.pkg`, `.mpkg`), disk images, archives, scripts that run when opened (`.command`, `.tool`, compiled AppleScript), web links (`.webloc`, `.url`, `.inetloc`), other packages and files of unknown formats that aren't text are not; a link or an alias whose original isn't content is its own kind.
    A shell or a Python script is source code, shown as text: opening it doesn't run it.
    The rule is one, `ViewerContent` in FTFoundation, and double-click and Return set to Show in Viewer go by it ([windows-and-panes.md](windows-and-panes.md), "Opening files").
    - **Stepping never skips a file**: through the folder or through a selection, every file of the list is a stop, an app or another package too; folders are passed over, as before, and the count counts files only.
      Replaced: apps and packages passed over like folders, and every file not text, a picture, a PDF or a movie given to Quick Look, which shows an app, an installer or an archive as a large icon.
    - **The card**, centered on the stage as Quick Look draws a file it can't preview: the file's own icon at 128 pt, its name, its kind and size (none for a package, whose size is Calculate Size's to work out), "Modified" and its date, a line its kind has, and one button, in the system's fonts, the details in the secondary color, light and dark, on the background behind pictures (grey and black take the dark look, and over grey nothing is dimmed: "Background behind pictures").
      Each button runs the command it names, by the same code, and is dimmed with a tooltip saying why where that command can't run now:
      an app's is Open, its line its version;
      an archive's Extract, as File ▸ Extract (dimmed while another file operation runs, as the menus dim it);
      a disk image's Mount, as opening it does;
      an installer's Open with Installer (the app macOS opens it with);
      a link's or an alias's Show Original, its line where it leads, the Viewer view giving way to the view before first;
      a web link's Open in the browser's name, its line the address;
      any other file's Open with its default app's name.
      a folder's Open, its line how many items it holds (2026-12-04, "The strip is the list"), going into it in the Viewer view.
      An archive's count of items isn't shown: reading it means reading the archive.
      The tag keys, Move to Trash, the filmstrip and the bottom bar (its size) work on a card as on any file, and the bar has no picture tools for it.
    - **The right-click menu starts with Open** (the owner, 2026-11-30), above Open With, for every kind, so a card's action is there too: it is the list's item menu ("Right-click menus in the Viewer are the list's"); ⌘O opens the selection, the file shown where it is the one selected.
      Neither is on the viewer's toolbar.
  - **What the viewer does is in the viewer**: its bar shows what applies now (Read or Edit, Save while there are edits, Follow with two panes, the next and previous file, the buttons Show in Toolbar has ticked), and its menus the rest, with the keys it takes while it has the keyboard (⌘S, ⌘F, → and ←, the picture's letters, Esc): over a picture the Picture menu what acts on it, and ⋯ what every file has.
    Save File, Next File, Previous File and the picture's tools can be given other keys in Settings → Shortcuts.
  - **⌘S in Edit with nothing to save does nothing, without a beep** (the owner, 2026-12-04: "an editor should not do that … beep is annoying"), as an editor's Save does; in Read, where there is nothing to save, it beeps as any viewer key that doesn't apply.
  - **Next File stops at the last file and Previous File at the first** (the owner, 2026-11-30), as the list's arrows stop at its ends: the key beeps there, and the bar's buttons and the ⋯ menu's items are dimmed. Compare's candidate stops so too. Move to Trash on the last file shows the one before it, and Compare begun on the last picture takes the one before it as the candidate.
    Replaced: the steps went round from the last file to the first and back.
  - **The bar says the file's tags after its name** (the owner, 2026-11-30, "it would be nice to show the tags on the viewer"): the dots of its colored tags, as a row of the list draws them, then every tag's name ("Green, Keep") in the bar's secondary color, cut short at the end past 220 points with all of them in the tooltip; nothing for a file with none.
    They are the tags as the list knows them now, so a tag key changes them at once; in Compare, the candidate's, whose name the bar says. Left out of the bar when it is narrow after each picture tool, before the place among the folder's files.
    A viewer's key of + (Settings records ⇧= as +) is what ⇧= pressed runs, as ⌘⇧= runs a command whose key is ⌘+.
  - **A ✕ at the bar's right end leaves the Viewer** (the owner, 2026-11-26), after the ⋯ menu, with the tooltip "Close Viewer (Esc)".
    It is Close Viewer: edits not saved are asked about first, in Read or Edit, and the pane shows the view it was in before (2026-12-04; before, the pane showed its folder again, the viewer closed over it).
    It stays where it is as Save comes and goes, and a narrow bar never leaves it out.
    At the left end, macOS's side for closing, it would sit beside Previous File, one click too far from closing while stepping through a folder.
    Before, only Esc and the ⋯ menu closed the viewer, and Back one in place: beside the list there was nothing to click for it.
  - **→ and ← go to the next and previous file, for every kind** (the owner, 2026-11-29), with ⌥⌘] and ⌥⌘[ as their second keys, and the list's order after the filter bar's choices; since 2026-12-04 they select it ("The file shown is the selection's lead").
    They work the same over every kind of file in Read, taken before the view with the keyboard (a movie, Quick Look's preview) can keep them; in text being edited and in the find bar they move the caret, as in any text.
    Within a file, ↑ and ↓, Space, ⇧Space and the page keys move it: they glide a PDF, a picture or text, and step a presentation's slides and Keynote's and Pages' pages.
    ⌥→ and ⌥← are the file's sideways movement: five seconds of a movie, and a picture or a PDF's page wider than the pane moved sideways; in text being edited they move by a word.
    ⌥↑ and ⌥↓ move within a picture as ⌥→ and ⌥← do (the owner, 2026-11-29), whatever its zoom: ⌥ with any arrow moves within the picture, and one that fits the pane has nowhere to move.
    A PDF's pages are stepped by the page keys and Go to Page, no longer by the arrows.
    ⌘→ and ⌘← are Back and Forward, and ⌃→ and ⌃← are macOS's for Spaces.
    Where Settings → Shortcuts gives Next and Previous File other keys, → and ← are the file's (a PDF's page, a slide, a picture moved sideways).
    The bar's buttons are ← and → arrows, which name their keys, and not chevrons, which the toolbar's Back and Forward are.
    Replaced ⌥→ and ⌥← for the files (2026-11-23 to 2026-11-29), which left plain → and ← to the file: stepping through a folder of pictures is the commonest use of the viewer, and ⌥ letters and digits are the tag keys'.
    Before that, ⌥⌘] and ⌥⌘[ alone, and ↑ and ↓ chevrons in the bar.
  - **What the bar does, and three zooms, can be given keys, none to begin with** (the owner, 2026-12-04): First File and Last File (in Compare, the candidate's first and last picture past the select), Close Viewer (as the ✕: no steps back from Edit or Compare first; Esc still goes back a level at a time), Read or Edit (text), Follow (where the bar shows it), and Zoom to 25%, Zoom to 50% and Zoom to 200% (a picture, Survey's active picture, a PDF or Quick Look's document, which zooms from 50% and so has no 25%; 200% to look closer than Z's 100%, 50% and 25% to see more; 25% added by the owner the same day).
    The three zooms are in ⋯ too, among the zoom's steps, smallest first: Zoom In, Zoom Out, Zoom to 25%, Zoom to 50%, Actual Size, Zoom to 200%, Zoom to Fit (the owner, 2026-12-04: a key or the palette alone left them to be found).
    They are rows of Settings → Shortcuts' Viewer group and of the command palette, taken while the viewer has the keyboard, as the picture's tools are, and may be a letter on its own.
    Left out: 75% and 150%, which ⌘+ and ⌘- step past (the owner, 2026-12-04).
    Its appearance and theme are its own, one for the app, in that menu.
  - **The pane's bottom bar tells of the file** (its line, language and format, a picture's pixels and zoom) in place of the folder's path, and with several selected how many are.
    **The folder view's symbol stays at its right end, with its dot**, in the Viewer chosen and in a passing look (the owner, 2026-12-05): a change made in the Viewer is the folder's view's where it keeps the Viewer row, and nothing else would show it unsaved. Replaced: the bar given over to the file whole.
  - **A viewer's Read or Edit and Follow are the pane's** (the owner, 2026-11-23).
    Each pane has its own, kept with it in a saved tab and taken by a pane opened from it, as its sizes are.
    Read or Edit starts at the one chosen last in any pane, which is the app's, and one chosen by hand is the pane's and the app's from then on.
    Follow starts on;
    turned on or off by hand it is the pane's from then on, and Open in Other Pane links the other pane's Viewer view or not as that pane's says.
    A Viewer view entered by ⌘6, Space or a double-click starts unlinked, showing its own pane's selection, whatever the setting; only Open in Other Pane, a saved session and a tab view link it (2026-12-05: Space shows this pane's selection by its nature).
    A tab view can set both for a pane, and a folder's view its Read or Edit, over the pane's while it shows that folder (2026-12-05, "A folder's own view").
    The picture tools follow the same rule (2026-11-30, "Where the tools are" below).
    Replaced Read or Edit for the whole app and a viewer beside the list always following when opened.
  - **Follow links a Viewer view to the other pane** (the owner, 2026-12-04: "the viewer beside the list becomes the Viewer view of the other pane, which can follow this pane's selection": one kind of viewer).
    Follow is offered in a Viewer view whenever the tab shows two panes; on, the pane selects what the other pane selects, a moment after the last change (as the Info panel waits), going to its folder first where it is another; off, it is a pane in the Viewer view on its own selection. Each pane keeps its own view and selection.
    Open in Other Pane on a file opens the other pane in the Viewer view at that file, a passing look over its view, linked as its Follow says; with one pane, the second opens first. The keyboard stays where it was.
    **One pane follows the other at most** (decided while building it, as the reviewers recommended): Follow turned on in one turns it off in the other, so neither sends back what it was sent; a tab view giving both a following Viewer view makes the one not active follow.
    **Follow keeps the Viewer over a folder's own view** (decided while building it): a pane Follow takes to a folder that keeps another view stays in the Viewer view there, as a passing look over that view (`BrowserPane.viewerStaysIn`), as Follow is a link between the panes.
    **Follow replaces its own Back steps** (decided while building it): while the pane is still where Follow took it, the next folder Follow takes it to takes that place in Back and Forward, so Back goes to where the pane was before it followed; arrived somewhere another way, the next is a step of its own.
    An item the follower's filters hide leaves it on its own selection, its filters kept (decided while building it).
    Follow doesn't outlive the second pane: the pane left alone is unlinked, and a saved first pane without a second, or beside one that follows it, reads back unlinked. Two Panes closes a pane and brings it back as it was, its Viewer view and its link with it; a tab view keeps whether its Viewer view followed, and one of one pane closes the pane that isn't active, as Two Panes does, a Viewer view that followed it then a pane on its own.
    ⌘W in a Viewer view leaves it first, then closes the pane.
    Following goes on while editing: a new selection asks Save, Don't Save or Cancel when there are edits.
    Replaced: a viewer beside the list as the second pane, a pane that was only a viewer with its commands on the file shown, which Two Panes closed and brought back, and Follow offered while the other pane showed a folder (2026-11-30), on turning a file shown in place into a viewer beside that folder.
  - **The Viewer view keeps to its file** (the owner, 2026-11-22).
    Never because of what the pane reads on its own (its first folder, the folder again, the folder above one that went, a folder followed to its new name, Home for a disk that went) does the file shown change but as the list's selection does.
    **With edits, a command that sends the pane to another folder asks Save, Don't Save or Cancel before the pane moves** (the owner, 2026-12-04): Save or Don't Save, and the pane goes where it was sent, staying in the Viewer view ("Going to another folder keeps the Viewer view"); Don't Save puts the text back as the file has it, so edits let go never show as if saved (2026-12-04, after a review). Choosing the folder search results show the items of moves the pane too, from the results to the folder: it asks the same. Cancel leaves the pane, the file and its edits as they were, and the sidebar's row goes back to the folder on screen.
    Replaced: the viewer closing when a command sent its pane to another folder (the owner, 2026-11-22, until 2026-12-04), and before that the pane going to the new folder under the viewer, which stayed with its edits, and closing it later showed a folder nothing had asked about.
    A Viewer view following the other pane isn't asked about when that pane goes elsewhere: its own pane hasn't moved, and Follow asks only once it brings another file.
    It knows its file by what it is, not by its path: renamed or moved, by this app or another, the file is shown, watched and saved where it went, its edits kept, and the selection follows it where the list shows it; moved out of the folder, it has left, as a file moved to the Trash leaves, the next file taking its place.
    What File Trail itself renames or moves it follows by the write, on any disk;
    what another app does, only on a disk that tells which file is which ("What moves is followed by what is known, never by a guess" in [decisions.md](../decisions.md)).
    Moved to the Trash, or no longer to be found (deleted, moved to another disk, or renamed by another app on an exFAT or FAT32 disk), the file leaves the selection and the next takes its place; with edits they stay, the viewer saying how it went, "was moved to the Trash" or "is no longer there", never "was deleted", which it can't know, and Save asks first, then puts it back where it was.
    Before, the viewer compared its pane's folder with one it had kept, and closed when the two differed: a second pane opened again where it was closed lost the viewer a tab view had just given it.
  - **Read or Edit is remembered** for the next file, and with each pane in a saved tab.
    Save is ⌘S, only in the pane that shows the file, written beside the file and put in its place so it keeps its permissions, tags and dates.
    Edited means the text differs from the file.
    Leaving a file with edits asks: another file selected, its pane sent to another folder, another view, leaving the Viewer view, closing the pane, the tab or the window, and quitting ("Edits not saved are asked about whenever the selection would leave them").
  - **The keyboard goes into the text when its pane is focused**, and a click anywhere in the viewer makes its pane active and gives it the keyboard.
    In Read the arrows, Space, Home and End move the text, and Tab goes on to the next pane.
    Esc in Edit goes to Read and Return in Read goes to Edit, for that file only;
    Esc in Read goes back a level, out of the Viewer view to the view before where nothing else is open ("Esc goes back one level at a time").
    Replaced a different Esc beside the list, which confused, and Esc in Read closing the viewer, the pane showing its folder again (until 2026-12-04).
    With the keyboard in a find bar, Esc closes the bar only and gives the keyboard back to the text, in Edit and in Read; the next Esc is the viewer's (the owner, 2026-12-04: Esc in the source's find bar had gone on to leave Edit too).
    With the bar open and the keyboard back in the text, Esc is the viewer's, as in TextEdit.
    The match Return went to stays selected, so typing replaces it, drawn in the theme's color of a match until the selection moves (a selection made before the bar opened, the bar finding nothing since, keeps the color of a selection: 2026-12-04, after a review), and in Edit its line is marked as the caret's line is: a selection within one line marks its line (the owner, 2026-12-04: after Esc the caret seemed lost, the match in the pale color of a selection with no caret and no line marked; chosen over a caret after the match).
  - **A PDF, a Word document, a presentation or a spreadsheet takes the keyboard and the page keys** (2026-11-23, as the owner asked).
    A PDF is drawn by the viewer with PDFKit, as Preview draws one, so it can zoom and step its pages;
    one locked with a password stays Quick Look's, which asks for it.
    Every other file whose content the viewer shows (a document, a font) is Quick Look's preview, as before; what isn't content has its card (above).
    As the file opens the keyboard goes into it, a PDF at once and Quick Look's preview once it has loaded, so the arrows and Space move it with no click;
    only when the viewer had the keyboard, so a Viewer view following the other pane never takes it from that pane.
    The app's page and half-page keys move it, ↑ and ↓ step a presentation's slides, ⌥→ and ⌥← move a page wider than the pane sideways, Tab goes on to the next pane and Esc goes back a level, all taken before the view with the keyboard sees them.
    Before, the keyboard stayed on the viewer itself and the arrows did nothing until the file was clicked.
    - **The View menu's size commands zoom the file a pane shows**: Make Bigger, Make Smaller and Default Size are Zoom In, Zoom Out and Actual Size, with ⌘+, ⌘- and ⌘0 (⌘= too, which the viewer takes before the view with the keyboard keeps it), and View ▸ Zoom to Fit (⌘9) fits it.
      A PDF opens at the pane's width, as Quick Look showed it;
      the bottom bar gives its page, of how many, and its scale.
      A Word document, a spreadsheet or a Pages document, Quick Look's web view, zooms from 50% to 500%: its page keeps its layout and grows, as wide as the pane allows and sideways past it (Quick Look's centering view widens with the page's own zoom);
      Before (the owner, 2026-11-23) the web view was magnified inside the page's width Quick Look gave it, which cropped it.
      A presentation's slides, drawn by Quick Look's own pages, don't zoom: the commands are dimmed.
      They are in the viewer's ⋯ menu too, with their keys.
    - **A PDF or a Word document opens with its page as wide as the pane, and Zoom to Fit takes it back there** (the owner, 2026-11-23: "zoom to fit as default", and the file types made the same).
      It stays as wide as the pane as the pane is resized, until it is zoomed.
      A PDF opens at the top of its first page, at whatever zoom it opens (the owner, 2026-11-23: it opened a sixth of a page down, the top cut off, as PDFKit kept another place while it set the scale).
      Before, a Word document opened at Quick Look's own 100%, a column about 625 points wide in the middle of a wider pane, and Zoom to Fit showed a whole PDF page but a Word page's width.
      No setting for it for now (the owner);
      Actual Size, chosen once, goes on to the next document as any zoom does.
      A spreadsheet or a Pages document fills the pane already;
      a picture opens shrunk to fit and never enlarged, as Preview opens one, and Zoom to Fit fits it whole.
    - **↑ and ↓ glide a PDF, a picture and text in Read, as a web page's arrows do** (the owner, 2026-11-23: a PDF scrolled "very slow and choppy" where a Word document was smooth, and then text in Read "too slowly", a line for each key repeat).
      In Edit they move the caret, as in any text.
      The speeds are about two thirds of a web view's, timed on one (the owner: 2,400 points a second at first was too fast, and a web view's own speeds felt faster than a Word document's preview, so a fifth slower twice): a press moves about 30 points, a key held reaches about 665 points a second within a sixth of a second, and letting go stops it within about 25 points;
      ⌥→ and ⌥← too where the page or picture is wider than the pane.
      Before, PDFKit moved a line for each key repeat, jumping a few times a second, and a picture a tenth of the pane;
      Quick Look's web view does this itself.
    - **In text they are Bigger Text, Smaller Text and Default Text Size**, the viewer's one text size, which Settings keeps, as the ⋯ menu's Bigger Text and Smaller Text set it;
      Zoom to Fit is dimmed.
    - **A picture is the viewer's, and zooms**: it opens shrunk to fit and never enlarged, as before;
      Actual Size shows its pixels as points, as a browser does (and as Markdown's Preview draws one);
      Zoom to Fit fits it in the pane, enlarging a small one;
      a pinch zooms it.
      ↑ and ↓, and ⌥→ and ⌥←, move one larger than the pane, Space and Shift-Space a page, a drag moves it, and the bottom bar gives its size in pixels and its scale.
    - **A picture's tools are plain letters while the viewer has the keyboard** (the owner, 2026-11-29), as the viewer never filters; text being edited and the find bar type them.
      Z shows 100% at the middle and goes back to fit, and a click zooms to 100% at the point clicked and back; a picture smaller than the pane, which opens at 100%, Z and a click enlarge to fit and take back to 100%, so they always change what shows (2026-12-04, after a review: Z did nothing there, and the next picture opened at the 100% kept), back as it opened, not as a zoom chosen, so the next picture opens as pictures open (2026-12-04, after a second review: the next opened at 100%); ⌘0 and ⌃Z still choose 100%;
      **Z and a click zoom to the zoom last chosen in the pane** (the owner, 2026-12-04, as Lightroom's Z goes back to the Navigator's zoom, since 100% of a 45 MP picture is closer than most culling wants): Zoom to Fit or Last Zoom, from fitted to that zoom and from any zoom back to fit; the zoom last chosen is where it rests after a zoom by hand (⌘+ and ⌘−, a pinch, ⌘0, Zoom to 25%, 50%, 100% or 200%) above the picture fitted, not what Z, a hold or a face step does; kept by the pane while the app runs, through viewers closed and opened, never saved; 100% before any is chosen, and for a picture the zoom chosen doesn't enlarge past its fit. The holds and the faces zoom to it too. Zoom to 100% or to Fit is a command of its own, ⌃Z (the owner, 2026-12-04). **The keys zoom to the place last zoomed to in the pane, the mouse at the pointer** (the owner, 2026-12-04, replacing Z at the pointer the same day: when culling from the keyboard the pointer rests anywhere, and a burst keeps its subject in about one place, as Lightroom's Lock Zoom Position carries a place from picture to picture): Z and ⌃Z zoom the select, or Survey's active picture, at where it last rested zoomed in (a Z, a click, a drag, a face), the middle before there is one, kept by the pane as the last zoom is; a click zooms at the point clicked;
      **The mouse held springs back** (the owner, 2026-12-03, to check sharpness without losing the place): held 0.3 s without moving on a picture shown fitted, it shows the zoom last chosen at the point pressed, the part shown following the pointer while held, and fits again when let go; a click zooms as before. In Compare and Survey the pictures follow, linked. The window losing the keyboard, or another picture shown, lets go. **Z has no hold** (the owner, 2026-12-04, replacing "Z held springs back" of 2026-12-03): a Z pressed a little long sprang back where it was meant to stay, as a tap is told from a hold only by the key's repeat delay; Z once, then the arrows through a burst zoomed, then Z, does what the hold did, as a step keeps the zoom and the place.
      J switches a RAW between its embedded JPEG and the RAW rendered;
      H the histogram, E the exposure warnings, I the info over the picture, C Compare, N Survey (2026-12-04);
      R and ⇧R turn the picture right and left (⌘R is Refresh, so Preview's keys can't be used).
      F shows and hides the filmstrip, for every kind of file (the owner, 2026-11-29; it had no key before).
      Each is a row of the shortcut table under Viewer, so Settings → Shortcuts changes it; a viewer's command may be given a letter or an arrow on its own, which is the viewer's only while it has the keyboard, so the list still filters by it, and no other command may.
      Whichever viewer command has such a key, Save File's too, text being edited and the find bar type it (2026-11-29: Save File given S took the letter from the text in Edit); a function key, which types nothing, stays the command's there, the tag keys' and Remove All Tags' too (2026-12-04, after a review).
      The tag keys and Remove All Tags have rows of their own there, with no key at first (the owner, 2026-11-30: "Each tag key has a row of the viewer's too" in [file-operations.md](file-operations.md)).
      The same keys for every file: a tool's key beeps where it doesn't apply.
    - **Where the tools are** (the owner, 2026-11-29): the bar shows the symbols of Histogram, Exposure Warnings, Info and Compare only while a picture shows, and Filmstrip's for every file, each key in its tooltip, so text, PDFs and documents keep their quiet bar;
      **the bar's menus hold only what applies to the file shown**, each item with its key (the owner, 2026-11-29: a menu listing every tool, dimmed, and text's items under a picture "looks very weird").
      **Over a picture, a Picture menu left of ⋯ holds what acts on the picture** (the owner, 2026-12-04, as ⋯ had grown to 31 rows for a JPEG and nothing was to be hidden from it): its tools (Histogram, Exposure Warnings, Focus Peaking, Info over Picture, Navigator, Embedded Preview or RAW), Compare and its moves (Make Select, Swap, Link Pictures Again), Survey (N) with Extend Selection Right and Left (Extend Survey Right and Left until 2026-12-04), Rotate Right and Left, each group between separators, then RAW Files Show's three choices under a heading, in the menu itself (the owner, 2026-11-30: flat "to make it more discoverable"; replaced a Pictures submenu with the background too); in Survey too, whose bar has no tools; none for other files.
      Chosen over submenus in one ⋯ (both stay flat, and they split by what an item acts on, which can be guessed, not by how often it is used) and over a Viewer and a Picture menu in the menu bar (the viewer keeps what it does in itself).
      **⋯ holds what every file has**: Save and Revert for text, Source and Preview for Markdown in Read (2026-12-02: a narrow bar left them out and nothing else switched them), Next and Previous File, Find, Language for text, the zoom for what zooms (Zoom to 25%, 50% and 200% among its steps, Survey's three alone) and for a picture its own zooms after it (Zoom to Fit or Last Zoom, Zoom to 100% or to Fit, Zoom to Next Face and Previous Face), then Filmstrip and Show Next File After a Tag Key, text's look for text, Toolbar (Show in Toolbar, below), Edit in Text Editor for text and RTF, and Close Viewer.
      Within a picture, a tool that doesn't apply to it (J for a JPEG, Compare with no other picture) is dimmed.
      **The two menu buttons show their symbol and a small chevron as one face, centered** (the owner, 2026-12-04, as the pop-up's arrow at the far edge left a gap after `ellipsis.circle`, which drew a circle inside the button's): `camera.aperture` for Picture, a photographer's sign over a generic settings one, and `ellipsis` for ⋯; 4 pt apart, never left out for room.
      Replaced the menu that listed every tool for every file, dimmed where it didn't apply, with text's items under every file and "Set Keys in Settings → Shortcuts → Viewer…" (dropped as help text, the owner).
    - **The bar's buttons sit in groups** (the owner, 2026-11-29: keep the current look and make it better, rather than a toolbar's): the picture's tools (Histogram, Exposure Warnings, Focus Peaking, Info, then the Navigator and Embedded Preview or RAW where ticked), text's (Find, Wrap Lines, Line Numbers, Smaller and Bigger Text, Edit in Text Editor, where ticked), then Compare, its moves and Survey's where ticked, Filmstrip and Show Next File After a Tag Key, then the faces and the zoom (Zoom Out, the zoom, Zoom In) for a picture, a PDF or a document that zooms, then Rotate Left and Right for a picture, then the Picture menu, ⋯ and Close; 4 pt within a group, 10 pt between.
      The zoom says the percent, as the bottom bar does, and a click sets 100% or goes back to fit, its tooltip naming the key that does the same: Zoom to 100% or to Fit (⌃Z) over a picture, Actual Size and Zoom to Fit (⌘0, ⌘9) over a PDF or a document (2026-12-04, after a review: it named Z, which goes to the zoom last chosen); text's size is in ⋯, and in Smaller and Bigger Text where Show in Toolbar ticks Text Size.
      Survey's pictures have the buttons that act in Survey (the faces, the Navigator, Rotate, Link Pictures Again, Extend Selection), the other picture tools and the zoom being off there.
      A narrow pane leaves them out a step at a time, the least needed first: Focus Peaking, the buttons ticked beyond the default's, Rotate, text's buttons, the zoom's steps, the faces, the zoom, Source or Preview, the RAW's badge, Find, each picture tool, Filmstrip, Compare, the tags, the place among the folder's files; the Picture menu and ⋯, which hold all of it, and Close never.
      A zoom changing alone (a pinch) writes the zoom and nothing else, the ⋯ menu made again as it opens.
      The bar's look (button kind, sizes, gaps) is one value (`ViewerBarStyle`), so another look is tried there alone.
    - **Show in Toolbar ticks the buttons the bar shows** (the owner, 2026-12-04): a right-click anywhere on the viewer's bar, its buttons too, as on a Mac's toolbar, and ⋯ ▸ Toolbar, list the buttons the bar can show for the kind of file shown (a picture, text, a PDF, a movie or a sound, another document) under headings (Picture Tools, Compare and Survey, Text, Zoom and Turn, Every File), each checked while ticked, then Restore Default Toolbar.
      Ticked, a button shows wherever it applies, in its place in the order above, and a narrow pane leaves it out in the order above; nothing is dragged or put in another order.
      What can't be ticked: the steps and the name, Save, Read or Edit, Source or Preview, Follow, the RAW's badge, the two menus and ✕, which show by the file's state or lead to everything else. Unticked, a command stays in the Picture menu or ⋯ with its key.
      **The app's, not the pane's** (the owner, 2026-12-04): one choice for every viewer, kept with the viewer's settings (`TextViewerSettings.toolbarItems`); none kept until a tick changes the default, and none again once the ticks are the default's, so a bar never changed takes the buttons later versions add to the default. The default is the bar before Show in Toolbar with the faces: the picture's four tools, Compare, the filmstrip, the faces, the zoom and the turn.
      Chosen over the sheet of a customizable bar planned on 2026-11-29 (dragging items in and out and in order, a preview for each kind of file): AppKit's sheet works only for a window's own toolbar, and the bar's order and the steps it leaves out for room were the tested ones to keep.
      **The tools are each pane's, as Read or Edit is** (the owner, 2026-11-30): Filmstrip, Histogram, Exposure Warnings, Info over Picture and Navigator, at first the filmstrip and the navigator shown and the histogram, the warnings and the info hidden.
      A pane that never chose starts with the last choice made in any pane, which is the app's;
      a tool turned on or off in a pane is that pane's from then on, and the app's, so the next new pane starts with it (each tool on its own: one turned in another pane meanwhile stays as it was turned there).
      They are kept with the pane in a saved tab and at quit and come back at launch, a pane opened from it takes them (Duplicate Tab, Two Panes on the active pane's folder, Open in Other Pane), and Swap Panes moves them with their panes.
      A tab view sets them where its Picture Tools row is checked (the owner, 2026-11-30), all five together, as the pane's and the app's from then on, a viewer open in the pane showing them at once; unchecked, a viewer it opens shows its pane's tools, as any viewer does. Replaced: a tab view never setting them.
      A folder's view that keeps the Viewer's keeps them too, shown over the pane's while it shows that folder, a tool turned there being the view's, unsaved until Save (2026-12-05, "A folder's own view").
      Show Next File After a Tag Key, what a RAW shows and the text's look stay the app's; the background behind pictures is the Viewer's own ("The Viewer has its own background behind pictures and sidecar choice").
      Replaced: the tools remembered for the whole app, with the viewer's look (2026-11-29), so turning the histogram on in one pane turned it on in every pane and every window.
      Left out of the bar when it is narrow, after Source or Preview and the RAW's badge, before the place among the folder's files.
    - **The histogram** is red, green and blue over the picture's top right, with how much of it is clipped in the shadows and the highlights, counted from what is shown (the embedded JPEG or the RAW rendered).
      Blown is a pixel whose brightest channel is at 254 or 255, blocked one whose brightest is at 0 or 1, so a deep blue sky with no red in it is neither; the bars are drawn against the highest level but the two ends, which much black or white would make tower.
      **The exposure warnings** draw blown highlights in red and blocked shadows in blue over the picture, a block for each pixel, following its zoom and its turn.
      **The info** is the name, the camera and lens, the exposure and focal length ("1/250 s · f/8 · ISO 100 · 35 mm") and the time taken at the bottom left, and the tags at the bottom right, on the system's dark HUD panel, so it reads over a light picture and a dark one.
    - **The navigator** (the owner, 2026-11-30: "When zoomed in, can we have an image map — show from Capture One"): while a picture is larger than the pane, at 100%, ⌘+ or a pinch, the whole picture shows small at the top left, the part on screen marked with a light line and the rest dimmed, as Capture One's and Lightroom's Navigator show it; it goes when the picture fits again.
      A drag of the mark, or a click beside it, moves the picture there, held at its edges; a scroll or a pinch over it goes to the picture.
      The mark follows every pan, scroll, zoom and turn as it happens, and the overview is turned as the picture is.
      On the same dark HUD panel as the histogram and the info, its longest side 176 points, or less in a small pane (a third of its smaller side at most), and none in a pane too small for 80.
      The top left because the histogram has the top right and the info and the tags the foot (Lightroom's Navigator is at the top left too); in Compare each picture has its own, under its caption, since each picture's shape and part shown are its own and the two move together.
      **It shows the picture the viewer drew already**, the one made at the screen's size (a RAW's embedded JPEG, then the RAW rendered), scaled down by the graphics card: nothing is decoded or drawn for it, a pan only moves its mark (about 30 µs a move, measured 2026-11-30 in a debug build), and a step holds no picture of its own, so holding → costs what it did.
      A picture over 50 megapixels, made in parts once zoomed, has its overview from the same picture at the screen's size.
      **On at first; the Picture menu's Navigator turns it off and on**, kept with the viewer's other picture tools, each pane's. It has no button in the default bar, which is full enough (Show in Toolbar can tick one), and no key: N, the letter of its name, is Lightroom's Survey, which is Survey's in the Viewer (2026-12-04); Settings → Shortcuts can give it one.
    - **The filmstrip** shows the folder's items under the file shown, after the filter bar's choices and in the list's order, each with its tags at its top right on a dark backdrop as Preview Grid's (the owner, 2026-12-05: under it, they took room from the picture), the file shown ringed in the accent, the rest of the selection more lightly, and in Compare the select marked with a small "S"; a click selects as a list's does ("The strip is the list", 2026-12-04; before, it showed the files alone, and a click showed that file).
      **It is one setting for every kind of file** (the owner, 2026-11-29: shown or hidden by the file's kind "is quite confusing"): shown at first, F or its button in the bar turns it off or on, and it stays so for whatever file shows. Before, it showed only under a picture.
      Its previews are the Icons view's, from Quick Look, asked for the strip on screen and a screen either side only, so a folder of thousands costs what a screen of it does; they are asked for as soon as the strip has its width, so they show the first time.
      A step moves the strip only when the file shown comes within two places of an edge, as far as keeps two beside it, gliding there (at once with Reduce Motion); a new list opens with the file shown in its middle. Before, the strip jumped to put the file shown in its middle.
    - **Right-click menus in the Viewer are the list's** (the owner, 2026-12-04, replacing "Right-click menus over the file shown are the list's own" of 2026-11-30, whose file shown had a short list of the list's items; "do not reimplement anything from scratch here — just reuse if you can" holds).
      **The strip** follows the list's rules in every layout: on a selected item, the menu is for the selection; on another, for that item, selected first; on its empty part, the list's background menu.
      **The large area** has the list's item menu for the item under the pointer: in one file, the selection's lead, so the menu is for the selection when the lead is selected with others; in Compare and Survey, the picture clicked alone (the owner, 2026-12-04).
      Above it, the viewer's own items for what it shows: Compare's moves (Make Select over the candidate, Swap over either), Rotate Left and Right over a picture, with their keys, and a text's or a PDF's own.
      Left out is Open in Viewer, as the Viewer shows the items already; New Folder with Selection names its folder in the Rename dialog.
      **A text being read keeps only what it can do** (the owner, 2026-12-04): Copy, Look Up, Translate, Search and Speech, without Cut, the Pastes, Font, Substitutions, Transformations and Spelling; text being edited keeps its editing items. The list's Copy and Share… are named Copy File and Share File… beside the text's;
      a PDF keeps PDFKit's items for its selection, without PDFKit's zoom, page layouts and page steps;
      a movie and a Quick Look preview have the list's menu in place of their own, the viewer taking the keyboard first.
      The zoom and the viewer's tools stay in the Picture menu and ⋯.
      Copy Image is Copy Contents, which names it so for a picture (⇧⌘C in the list), and the turns are R and ⇧R's; no command was added.
      Reveal in Folder switches to the view before, the item selected; Move to Trash goes on to the next file, as ⌘⌫ does, and isn't offered where ⌘⌫ wouldn't take it; Rename asks for the name in a dialog; Duplicate puts the copy beside the file.
      **The keys shown are those that would act there and then on the same items**, as the menu bar's: none over Compare's select, whose keys act on the candidate, nor over the selection in Compare and Survey, whose keys act on one picture; ⌘C beside Copy where it copies the files (a picture, Survey, a card, text being read with nothing selected in it), none where text, a PDF's selection or a field takes ⌘C; ⌘X beside Cut; R and ⇧R beside the turns; no ↩ beside Rename, as Return in the Viewer is the file's (File ▸ Rename shows F2 there). Paste into Folder shows no ⌘V, as ⌘V pastes into the folder on screen, not the one right-clicked (2026-12-05).
      Replaced (2026-12-04): a right-click in the strip on another file than the one shown showing it first, not selecting it, and on a picture of Survey making it active; the file shown's own short list (Open With, Reveal in Folder, Copy, Copy Image, Copy Path, tags, Rename, Duplicate, Move to Trash, the turns, Share… and Get Info); New Folder with Selection left out.
    - **A RAW shows its embedded JPEG at once, then the RAW rendered in its place** (the owner, 2026-11-29).
      The camera's own JPEG is read by ImageIO without rendering the RAW; Core Image's RAW filter renders the RAW off the main thread, and the picture changes in place, its zoom and place kept.
      The bar's badge says which is shown, "Embedded JPEG" or "RAW", with a spinner while rendering.
      Settings: RAW Files Show Embedded JPEG, Then RAW (at first), Embedded JPEG Only, or RAW Only, in the Picture menu; J shows the other for the picture shown.
      A camera macOS doesn't know shows its embedded JPEG, read from the file's own structure where ImageIO refuses the file, the badge saying "Not supported by macOS"; LibRaw waits.
    - **Pictures are made off the main thread at the screen's size, and the files on either side ahead** (the owner, 2026-11-29: "performance is the top priority").
      A picture is decoded no larger than it shows fitted to the screen the viewer is on, so a 24-megapixel picture on a 3456-pixel-wide screen is decoded at 3351 pixels wide;
      **Settings → General ▸ "Use more memory, disk and processor for speed": Standard or More** (the owner, 2026-11-29: stepping fast "doesn't catch up well"; named for memory alone at first; the owner asked the same day for its name to say it uses memory, disk and processor, as it came to take them for the Previews view's previews too, read further ahead and kept in memory and on disk, "Previews" above). The files ahead in the direction the last step went and behind it are made ready, nearest first, each with its embedded JPEG, or its picture for one that isn't a RAW:
      Standard makes three ahead and one behind, More six ahead and two behind; each renders the RAW of every file ahead (the owner, 2026-11-30; before, Standard rendered the next file's only), so → lands on a RAW rendered while the steps don't outrun it, and More also keeps the part made at its own pixels of the file before, so ← back and Z show it at once.
      **With More, the picture shown is made whole fitted too** (the owner, 2026-12-04): once it has rested half a second, so Z shows 100% at once; a RAW rendered then is rendered whole once and its picture at the screen's size made from that (0.02 to 0.2 s more than that picture alone), any other picture is decoded whole by a step of its own after its picture at the screen's size, which shows as soon as before. The file just left keeps its whole as it kept its part, stepped back to as well as away from. Survey's pictures never are made whole. A whole is shared by every picture showing its file, counted once: Compare's after Make Select or Swap, another pane's on the same file. Replaced (the same day, the owner: "remove item 4"): the next file ahead was made whole too (the two next from 32 GB), with More's memory an eighth of the Mac's; it rendered each RAW again as it became the next (0.2 to 0.65 s, 1 to 3.4 GB at its peak, holding the one turn RAWs are rendered in), for a step zoomed in that lands sharp rather than sharp about 0.3 s later.
      Before, the file after and the one before, both kinds of a RAW.
      Two pictures are made at a time, three with More, the file shown's first, and a step shows a picture after a picture without waiting for the file to be read; RAWs are rendered one at a time, a part at its own pixels for the file shown before any rendering ahead (a 24-megapixel rendering takes near 1 GB while it runs), and no rendering ahead begins while the file shown waits for its own.
      A step takes back the work not begun for the files left behind, while work begun runs to its end (ImageIO and Core Image can't be stopped part way) and is kept, so a step back finds it; that work no longer holds the file shown's place, and no more than two pieces of it run beside the pictures being made, so holding → doesn't begin a decoding for each file stepped past: the file shown waits first in line for one to end, and is taken back if stepped past before it begins.
      Zoomed past the size it was made at, **the picture is made whole at its own pixels where its rules allow, so a pan and any zoom up to that need nothing more** (the owner, 2026-12-04; before, a RAW had only the part shown made, rendered again from its data at each place panned to): a RAW of up to 37 megapixels on any Mac and a larger one from 16 GB of memory, as its rendering whole took 2.1 to 3.4 GB while it ran against 1.0 to 1.6 GB up to 36 MP, and past 50 MP, beyond what was measured, from memory in proportion (a 100 MP RAW from 32 GB); any other picture of up to 50 megapixels, as before; never one past 16,384 pixels on a side, which the GPU doesn't draw as one; a RAW's light above white counted as twice its pixels, and any picture's as 8 bytes a pixel in the room it takes (`PictureWholeRules`, measured in `docs/records/whole-pictures.md`).
      A RAW of 37 MP or fewer is made whole at once (it took 0.02 to 0.07 s more whole than at the screen's size, and an area as long); a larger one zoomed in to half its pixels or more has the area shown made first (0.35 s against 0.64 s whole, a 50 MP A1), then its whole once it is moved or has rested half a second, so a step before then begins no rendering that can't be stopped.
      **What is on screen is outside the pictures' memory** (the owner, 2026-12-04: "whatever is being viewed should not even count towards these, should not kick off other items from the cache"): the whole or the part of each picture shown takes all it needs and pushes nothing out, so looking at a large picture never empties the pictures made ahead; its size is bounded by the rules above (about 150 MB for a RAW on an 8 GB Mac, 200 MB at 50 MP, 400 MB with light above white), and when macOS says memory is very short it is let go, the part shown made in its place. A whole is made by the loader one RAW at a time with the RAWs rendered ahead, and drawn over the picture once the view is still (zoomed in, once the zoom and the place have rested a moment, at once where they have, or on landing on a file that kept its whole; fitted with More, after the rest a step takes), never on the frames of a zoom or a pan, as handing 150 to 400 MB to the screen takes the frame it is handed on; once drawn it stays, fitted too, so the next zoom shows it at once. An area of the picture stays drawn until its whole takes its place in one frame. Replaced (the same day): a whole of the file shown fitted into three quarters of the memory less the other files shown, else made at the share the zoom showed, else areas, the pictures kept giving way to it down to a quarter.
      A JPEG is decoded by ImageIO and handed to Core Image (2026-12-04): Core Image reading the file itself took 2.5 s for a 50 MP JPEG saved without chroma subsampling (an export at the highest quality), 0.3 s so, and as long as before for every other JPEG.
      A part, where no whole is made, is the part shown with a quarter more on each side, made at the share of its pixels the screen shows below 100% (rounded up to a step of a half of a power of two), so it takes about what the screen does: a JPEG of 144 megapixels made whole took 1.2 GB while it was decoded, 3.4 s, and kept 576 MB; a part of it 4500 by 3000 took 0.1 s and 0.5 GB while it was made (decoded by ImageIO, 2026-12-04; read by Core Image itself, 0.36 s and 0.35 GB, and a part 3000 by 2000 0.3 s and 250 MB on 2026-11-29; before that, every picture but a RAW was made whole).
      A picture made at its own size already, and an animation, has no part made: the first would be decoded twice, and over the second a still part would stop it.
      One part is made at a time for each picture, and the last asked for waits in place of any before it, so a pan with pauses renders two parts at most, not one for each pause side by side; the histogram and the warnings likewise.
      What the folder's files are, and which are pictures, is worked out once for each list the pane shows, and a step finds the next file beside the last: a step and Compare's step cost the same in a folder of thousands, and the filmstrip moves its ring without being given its files again.
      They are kept under a thirty-second of the Mac's memory, from 256 MB to 1 GB (with More a sixteenth, from 512 MB to 2 GB), the least recently used first out, half let go when macOS says memory is short and all when very short, as the other caches do, the part kept of the file before too; what is on screen is outside it; the part kept of the file left counts in it and uses only what the pictures at the screen's size of the files wanted (shown, ahead, behind) leave free, giving way to them as the read-ahead fills; the pictures of files no viewer wants any more (stepped past long ago) give way to it, the least recently used first, so a long session keeps room for it.
      An animation (a GIF) plays; a kind ImageIO can't read is Quick Look's.
    - **Compare (C)**: the picture shown stays on the left as the select, and the next picture shows on the right as the candidate (the owner, 2026-11-29); since 2026-12-04 a layout of the selection ("One file, Compare and Survey are three layouts of the selection"), the candidate its lead.
      → and ← step the candidate, past the select, through the selected pictures where three or more are selected, else through the folder's, the selection following, so the tag keys and Move to Trash act on it.
      Zoom, place and rotation move together, by the share of each picture, so the same part of two pictures of other sizes shows.
      Esc or C ends it, the candidate shown alone, the selection kept (2026-12-04; before, the select alone again and selected); another file the selection moves to ends it too.
      The bottom bar tells of the candidate, its pixels, its zoom and its size, and the bar's zoom its zoom, as the bar above names it and shows its tags (2026-12-02; they told of the select's while the bar above named the candidate).
      Each half's caption is at its top left; where a half is too narrow for it beside the histogram, the histogram goes under it, as it goes under the navigator in any pane too narrow for both (2026-12-02; they were drawn over each other).
      **Make Select (S) and Swap (⇧S)** (the owner, 2026-12-03, Lightroom's moves): Make Select makes the candidate the select and the picture after it the candidate, the one before it from the last, passing over the old select, which leaves Compare; with no other picture left, Compare ends on the new select. Swap changes the two round. The candidate leads the selection, and stepping among the folder's pictures the selection is the two; the turn, zoom and place go on as they were shown, the pictures each was made as taken again, nothing read twice. In the Picture menu after Compare, dimmed outside it; a right-click in Compare has Make Select over the candidate and Swap over either, with their keys, above the file's items.
    - **Rotate for viewing (R, ⇧R)**: the picture turns on screen only, a quarter at a time, while the viewer shows it; nothing is written, and the next picture opens upright.
    - **HDR as HDR**: a picture with a gain map, and a ProRAW, are made with the light above white they hold and drawn with the display's extra brightness where the display has it (Core Animation's high dynamic range); on another display, and for any other picture, as before.
    - **Full screen is the system's (⌃⌘F)**: with a picture shown in a pane alone, the viewer's bar and the filmstrip hide until the pointer nears the top or the foot, and the window's toolbar hides with the menu bar, as the system hides them; the keys work as ever. With two panes a picture doesn't hide the window's toolbar (decided while building it).
    - **The background behind pictures** is the Viewer's own, the pane's or its folder's view's (View ▸ Background Behind Pictures: Window, Neutral Grey, Black; "The Viewer has its own background behind pictures and sidecar choice"), a passing look's too (2026-12-05); before 2026-12-04, that of the preview view the pane was in, or Preview Grid's from the other views.
      Neutral grey is 18% of white's light, the photographer's middle grey, which sRGB writes as 46%, the same in light and dark.
      **The bars are dark over Neutral Grey and Black** (the owner, 2026-12-03: white bars framed the picture in glare in the light theme): while a picture, or the card of a file without one, shows on grey or black, the viewer's bar, its filmstrip and find bar, and the pane's status bar under it take the dark look, as the card does; over Window, and over text, a PDF or a document, the theme's. A picture in full screen has them dark whatever the background.
    - **⌘⌫ moves the selection to the Trash and goes on to the next file** (the owner, 2026-11-29; the selection since 2026-12-04, the file shown before), in Compare the candidate and on to the next picture, in Survey the active picture, as culling wants; the last file goes and the one before it shows.
      Undo brings it back. Edits not saved are asked about first.
    - **The next file of a kind opens at the zoom the one before was given** (the owner, 2026-11-23): stepping through a folder of PDFs, pictures or documents, with Next File or a viewer following the list, keeps Zoom to Fit, Actual Size or a scale chosen, each kind its own.
      A viewer opened anew starts as a file opens.
      **A picture zoomed in opens on the same part as the one before** (the owner, 2026-12-01: "so that i can quickly compare two similar pictures around the same area… a relative position with percentage based"): the middle of what showed, as a share of the picture's width and height, upright (a point of a picture shown turned is taken back to where it is on the picture upright, as the next one opens upright), as near as the new picture's edges allow; a picture of another size or shape shows the same part of the scene, as Compare lines two pictures up.
      Fitted, or as it opened, the next opens whole; the zoom itself is kept as before, as a scale, not a share.
      Replaced: the next picture opened at its top left.
    - **⌘F finds in what the viewer shows, in its own bar** (2026-11-24): a PDF, Markdown's Preview (where the system's find bar would leave for the source), and a document Quick Look shows: a Word document, a spreadsheet, a web archive, OpenDocument text, RTF and RTFD.
      Every match is marked, without regard to case or accents, Return and Shift-Return go to the next and the one before, and Done or Esc closes it;
      it stays open, and looks again, from one file to the next.
      The source has the system's find bar, with Replace while editing.
      A document Quick Look shows in a web view is found in by a script of the app's own in its page and in the frames in it (a spreadsheet's sheet comes in one, from an origin of its own, so the script runs in every frame and the page asks each by messages);
      it marks the matches with the page's highlights and leaves the text as it is.
      A match doesn't run from one paragraph to the next, and a spreadsheet is found in on the sheet shown.
      Quick Look shows Keynote, Pages and Numbers documents as pictures, and draws a PowerPoint presentation's slides itself, so these have no find.
    - **Copy and Select All act on the PDF, the picture or Quick Look's preview with the keyboard**: the text or the picture selected there, never the file, which isn't what is in front (before, Copy copied the file).
    - **The text of a Word document, a spreadsheet or HTML can be selected, as a PDF's can** (the owner, 2026-11-23).
      Quick Look shows them in a web view it gives a style sheet of its own, which turns selecting off (`-webkit-user-select: none !important`, which no style of the page's undoes) and keeps the arrow pointer;
      the viewer takes that style sheet out as each loads (`_removeAllUserStyleSheets`, asked first as Quick Look's other calls are), so the pointer is the I-beam over text.
      Finder's Quick Look keeps it off.
      A presentation's slides are pictures Quick Look draws, with no text to select.
    - **Go ▸ Go to Page… (⌥⌘G)** asks for a page of a PDF, or a slide of a presentation, by its number;
      one the file doesn't have is refused under the field.
      The bottom bar says "Page 3 of 12", or "Slide 3 of 40", as the page changes.
    - **Keynote's slides and Pages' pages step as a presentation's do** (2026-11-24).
      Quick Look shows them as pictures one below another in a web view;
      the viewer reads them as pages, so ↑ and ↓ step a slide or a page, Go to Page goes to one, and the bottom bar says "Slide 2 of 3" or "Page 2 of 3" as the page scrolls.
    - **RTF is shown as the document it is, by Quick Look** (2026-11-24), not as its markup: the system calls it text, but its text is RTF's codes.
      Edit in Text Editor opens it in the app that edits it.
    - **A movie or a sound plays in the pane, with AVKit's player**, paused as it opens: Space plays and pauses, and ⌥→ and ⌥← go five seconds forward and back.
      It stops when the viewer shows another file or leaves the window, so nothing plays out of sight.
      A kind the system can't play (an AVI, an MKV) is Quick Look's.
      Before, Quick Look's player, whose place in the file can't be read, played it.
    - **Space is the file's while it has the keyboard**: it scrolls a PDF, a document or a picture and plays a movie, never the selection's Open in Viewer or Quick Look, which it opened before for a viewer without text.
    - **What Quick Look's preview answers to beyond its headers is used, asked first**: the part of the preview it gives the keyboard to (`_previewFirstResponder`), its pages (`numberOfPages`, `currentPage`) and the moment it has loaded (`displayedDisplayBundle`), the calls Finder's own Quick Look uses.
      Each is asked whether it is there before it is called, so a macOS without one shows the preview as before, without what it gave.
      Quick Look's own setting to give the keyboard on as it loads was left out: it takes the keyboard from the other pane, whose selection a Viewer view following it shows.
  - **Space opens the selected file in the viewer** (the owner, 2026-11-23; ⇧⌘E did too until 2026-12-04), the Viewer view as a passing look since 2026-12-04;
    ⌘Y is Quick Look, which shows the selection in the Viewer as in a list, Space staying the file's there.
    The viewer shows what Quick Look shows and more (it draws a Word document, a presentation or a movie the system can't play with Quick Look's own preview), with the keyboard, the page keys and zoom;
    Quick Look of a folder shows little more than its icon, so on folders alone Space beeps, and Quick Look isn't its fallback (the owner).
    Several items selected: below.
    Settings → Shortcuts can give Space back to Quick Look, and no other command can have it.
    Replaced Space as Quick Look, as in Finder, which this app kept until then.
  - **Several items selected are stepped through as the selection** (the owner, 2026-11-30; since 2026-12-04 the selection itself, "The file shown is the selection's lead").
    Space, Return and a double-click set to Show in Viewer, on one of several selected items, show the selection in the Viewer view, its lead large (for a double-click, the one double-clicked);
    → and ← step through the selected files only, the folders among them passed over and what the viewer doesn't show as cards, and stop at the ends;
    the bar says "3 of 12 selected" in place of "3 of 400", and the strip shows the whole folder, the selection ringed.
    The commands act on the selection, as in a list: the tag keys and ⌘⌫ on all of it, not the file shown alone ("Commands act on the selection").
    **⌘C over a picture copies the file, as ⌘X cuts it**, and Copy Image (⇧⌘C) copies its pixels (the owner, 2026-11-30: "Make Cmd+C copy", and the clipboard's Add commands with it); text, a PDF or a movie with a selection of its own copies that. Replaced: ⌘C over a picture copying its pixels, which left ⌘C and ⌘X acting on different things.
    With no file among the selection (only folders) Space beeps.
    Replaced: Space beeping on several items; then (2026-11-30 to 2026-12-04) the viewer stepping through the set with the list's selection unchanged under it, the filmstrip showing the selection alone, and the tag keys, ⌘⌫, ⌘O, Cut, Copy and the clipboard's Add commands taking the file shown, never the set out of sight under it.
  - **Highlighting is the app's own lexer**, a line at a time with a state carried between lines;
    no dependency.
  - **Code inside other text is colored as its own language** (2026-11-24): a `<script>` as JavaScript and a `<style>` as CSS, or as their `lang` or `type` names (`lang="ts"`, `type="application/ld+json"`), in HTML, Vue and Svelte;
    a Markdown fence, a reST code block, an AsciiDoc `[source,…]` block, an Org `#+BEGIN_SRC` block and a Typst raw block as the language they name.
    Only one level: code inside that code is its text.
    A script ends at its first `</script`, in a string or not, as in a browser (inferred).
  - **A file's language is found by its whole name, its extension, then its `#!` line;
    a name with no extension goes by its `#!` line first** (2026-11-24, inferred), so a script called `build` stays a script while a `BUILD` file is Bazel's.
    The `#!` line is read past `env`, its options and a runner to the program it runs (`env -S uv run --script` is Python).
  - **Markdown's Preview shows the pictures on the disk, never one on the web** (the owner, 2026-11-21).
    A relative path is read from the file's folder;
    the picture is drawn at its pixels as points, as a browser shows it, shrunk to fit the pane and never enlarged.
    An HTML `<img>`, as READMEs write one to size or center a picture, is drawn the same way at its `width` and `height`, centered by `align="center"`, with the tags around it left out (the owner, 2026-11-21, on this project's README).
    A picture that starts a list item has the bullet at its top.
    One on the web shows as its description: fetching it tells whoever serves it that the file was read (a tracking pixel), and the viewer reads nothing from the network.
    The text shows first and the pictures once they are read, off the main thread, the Preview keeping its place (2026-11-21: read with the file, a file of a hundred photos showed nothing for seconds);
    read again when the file changes on disk, those shown staying until then.
    At most 2048 pixels on a side and 256 MB of them for one file, so a file of many photos can't take gigabytes;
    one past that is told by its size in pixels and not decoded.
    A picture that is a symbolic link is read as its original.
    Before, every picture showed as its description.
  - **A link in Markdown's Preview opens what it names, in the app where it can** (the owner, 2026-11-23).
    A relative path is read from the file's folder, as a picture's is.
    `#name` goes to that heading of the file, by the name GitHub gives it (its text in lowercase, spaces as hyphens, punctuation left out; a second heading of the same text `-1`), with no step of Back;
    one the file doesn't have beeps.
    **A file in the same folder is selected**, and shown at the heading the link names, if any; Back stays a folder step, and the selection is how to go back (the owner, 2026-12-05).
    A file in another folder opens its folder first, a step of Back, the pane staying in the Viewer view there, and is selected.
    A Viewer view following the other pane stops following it.
    Replaced (2026-12-05): a file a link led to as a step of Back of its own, so Back returned to the file the link was in, and Esc after it showed the folder as a step of its own.
    A folder opens in the pane as a step of Back, and a package (an app, a bundle) is selected in its folder, never opened or launched.
    One that isn't there says so in an alert, and so does one the folder doesn't show, hidden or a sidecar folded into its picture (decided while building it).
    A web page, an email address or any other address opens in the app the system has for it, which is a click's choice, not the viewer reading the network.
    A file with edits not saved is asked about first.
    Before, the system was handed every link, and a path it had no app for showed its Choose Application panel.

## Quick Look and drawing

- **Quick Look is ⌘Y**, as in Finder;
  Space, Finder's other key for it, shows the selection in the Viewer view (above).
  The File menu, Help and the toolbar's tooltip name ⌘Y; Open in Viewer's item shows Space, which the window handles, as Rename's shows F2.
  Quick Look's button is Finder's eye, and no other button shows an eye.
- **The Info panel shows the file's own picture** (2026-11-20).
  Where Quick Look has a preview (a photo, a PDF's first page) the panel's large icon is that preview, in its own proportions;
  the icon shows until it comes, and stays for a file with none, for folders and for several items.
  It is read for the one item shown, from the Icons view's store.
  The List's rows keep the icon.
- **The Info panel shows all an item has, in sections that keep their places** (the owner, 2026-11-26, from the page "File Trail Info Proposals").
  General (Kind; in one place, Opens with for a file, Contains for a folder, Original for a link or an alias; Size, with its size on disk where there is room and its exact bytes in its tooltip and its Copy, an alias's own; Tags; Where), Dates (Created, Modified, Last opened, Added; a disk's only Created and Modified), a section for what the item is (Image, Movie, Sound, Document, Text, Application, Volume or Disk Image), Sharing & Permissions (Owner and Group, each who it is and what it may do on one line; Everyone; Mode as `644 · rw-r--r--`; Locked, Hidden and a hidden extension when set), Downloaded for a file that says where it came from, and More (the path, its type, iCloud, its Disk, its file ID and links, its extended attributes, Finder's comments).
  Original takes the second row of a link or an alias, where a file has Opens with and a folder Contains, so every item but a disk has the same five rows in General in the same places;
  a link or an alias has no Opens with, as Finder's Get Info has none for an alias, the Open button and Open With having the app (the owner, 2026-11-26: Original last and nothing in the second row moved Size, Tags and Where up a row from a file to an alias).
  An alias's Size is its own, as Finder's (the owner, 2026-11-26).
  More's Disk was Volume, a word the disk's own section and Kind now have (the owner, 2026-11-26).
  Attributes are named in words where macOS or Finder keeps them (Quarantined, Downloaded from, Download date, Tags, Finder comment, Finder info, Resource fork, Last opened date, Text encoding, App access, Protected by macOS, Code signature once for all its parts), any other by its own name, and com.apple.provenance, which macOS puts on nearly every file, is left out;
  their own names are the row's tooltip (the owner, 2026-11-26: the raw names were noise for most files).
  The item's own section comes right after Dates, before Sharing & Permissions, for every kind (the owner, 2026-11-29, with the plan for pictures: what a picture is, its camera and exposure, is what is looked for first in a folder of photos; replaced the section after Sharing & Permissions, where Sharing & Permissions kept its place from a file to a folder, which General and Dates still do).
  General and Dates keep their rows from item to item, a dash where a value isn't known or read yet, so moving from item to item moves nothing there;
  the section of what a file is comes from its name, so it is there, with its dashes, before anything is read, and has the same rows for every file of its kind, but for a picture's EXIF.
  - **Image is Dimensions and Color for every picture, then what its EXIF says, each row only where the picture has it** (the owner, 2026-11-29, from the plan "The Previews view and the viewer for pictures"): Camera, Lens, Focal Length (`50 mm (75 mm equivalent)`, the 35 mm equivalent where the file gives one that differs), Exposure (`1/250 s · f/8 · ISO 200`), Compensation (in thirds and halves, `−2/3 EV`; none at 0 EV, which most cameras write on every picture, the owner, 2026-11-29), Mode (the exposure program), Metering, White Balance (`Manual (Daylight)`), Flash (`Fired, auto, red-eye reduction`, `Off`), Taken (the camera's clock, as Date Taken reads it, with the offset it wrote after it where there is room: `Nov 24, 2026, 9:12 AM (UTC+3)`), Location, and Previews, what the file holds besides its picture: `Embedded JPEG 8192 × 5464 · RAW` for a camera RAW, `Thumbnail 160 × 120` for a JPEG or a HEIC with one of its own.
    The EXIF rows come in with the rest of the picture's details, in the panel's one change, so a picture without EXIF (a screenshot) has no rows of dashes.
    Resolution (its dpi) went: it says nothing of a photo, and All Metadata… has it.
    Replaced Camera with its lens on one line and an Exposure that said the flash.
    All of it is read from the picture's header by ImageIO, off the main thread, for the one item shown: a RAW (CR2, CR3, NEF, ARW, RAF, DNG…) too, whose embedded JPEG's size ImageIO's RAW reader gives without decoding it (its `{raw}` thumbnails), as a HEIC's thumbnails are in its file contents;
    a JPEG's EXIF thumbnail is found in its own header, in its first 256 KB, as ImageIO doesn't say whether there is one and asking it for one decodes the whole picture where there is none.
    A picture kept only in the cloud has what Spotlight says of it.
  - **All Metadata… ends Image** (the owner, 2026-11-29): the system's small push button, as Edit… is, at the section's end where the values end, for a picture whose header ImageIO read (never one kept only in the cloud, which reading would download).
    It opens a popover beside the panel, read when it opens, of every field ImageIO reads of the picture, grouped by where the file keeps it (Image, the plain values, then EXIF, EXIF Aux, TIFF, GPS, IPTC, DNG, then any other A to Z), A to Z within each, its name in words (ImageIO's own its tooltip) and its value as people read it: an exposure, an aperture, a focal length and a compensation as the rows say them, a mode in words, a date as the app writes one with its seconds, a version with dots, a list joined with commas.
    A maker's own notes (`{MakerCanon}`, `{MakerApple}`) are left out: their fields are the maker's, mostly numbers no one can read.
    **The picture's XMP follows, by namespace** (`docs/plans/photo-culling.md` item 7, 2026-12-04): a group for each namespace of its own XMP ("XMP · Dublin Core"), then of each XMP sidecar ("IMG_0138.xmp · Camera Raw"); the known namespaces first (Basic, the rating's and the dates', then Dublin Core, Photoshop, Lightroom, Camera Raw), the rest by name, ImageIO's own (`hasXMP`, which no file holds) left out; a field named in words, capitalized, its tooltip `prefix:Name`; structures (masks, a tone curve's points) left out. Of the picture's own, EXIF and TIFF aren't repeated: ImageIO fills them from the file's EXIF, which their groups show.
    **A filter at its top** (the owner, 2026-12-03: a RAW has 80 to 150 fields), with the keyboard in it as it opens: every word typed must be in a field's name, its ImageIO name, its value or its group's name, case and accents aside; a group with nothing found goes, the groups keep their order, and "No Fields Match" stands in the table's place. The popover keeps the size it opened at, so nothing moves while typing. Esc empties it, a second Esc closes the popover; ↓ goes into the fields, the first selected. A group's Copy, ⌘A and ⌘C act on the fields shown. Empty each time it opens.
    A right-click on a field copies its value, on a group's name its fields, a "Name: value" line each, on one of several fields selected those fields;
    ⌘C copies the fields selected and ⌘A selects them all, as in a text.
    It is not a command of the menus or the palette, as Edit… isn't: it acts on what the panel shows.
  A click on a section's title folds it;
  what is folded stays folded for every item and every window, and from one launch to the next, a preference (`infoFoldedSections`);
  More is folded until it is first opened (the owner, 2026-11-26: first only while the app ran, which brought More back folded at each launch).
  Every section folds, and says so with a chevron at the right end of its title.
  The titles are in the text's own color and weight 600 at the rows' size, with a rule between one section and the next and none between the rows (the owner, 2026-11-26, from mockups: small grey titles with a chevron at their left and a rule under every row looked amateurish).
  Owner and Group are one line each, `demo (you) · Read & Write`, which shortens to the room it has: `demo (you) · rw`, then the name cut short at its end, `de… (you) · rw`;
  its tooltip and its Copy have the whole of it (the owner, 2026-11-26: the name on a second line made the rows twice as tall as they need be).
  There is no You can row (the owner, 2026-11-26: it was too much).
  Where is the folder it is in, as text on one line cut at its start so the folder it is in stays, with a small button that copies the item's path (the owner, 2026-11-26: on one line, with a copy button; no copy button on the other rows, which would look bad).
  It is not a link: a click that opened the folder moved the panel to it and left the list where it was (the owner, 2026-11-26), and More has no Path of its own, which said the same.
  A right-click anywhere gives a Copy (the owner, 2026-11-26): a row's title or value copies its value whole, a dash too, Opens with the app's name;
  the name and the line under it theirs;
  a section's title its rows, a "Label: value" line each.
  Plain text is selectable;
  a right-click on a value selects the whole of it, whichever word it lands on, and gives the system's text menu, whose Copy copies it, every value alike (the owner, 2026-11-26: the system's own right-click selected the word under the pointer, all of a one-word value and part of a longer one).
  That menu's Copy copies the row's value whole, as a right-click on its title does, where what shows was shortened to fit: Size with its bytes, an owner's access in words (the owner, 2026-11-26: it copied the shortened text).
  Where keeps the system's right-click, which selects in it (the owner, 2026-11-26: a right-click that showed the path from its start was first to be changed, then left as it was).
  Its text is drawn by the system's own text field, so selecting it doesn't move it (the owner, 2026-11-26: drawn by the app's text box it moved by up to 1.5 pt, as the selection's editor lays the letters out a little wider or narrower).
  Values are one line each, their whole text in their tooltip and there to select, so no row grows as its value comes in;
  the tags, the attributes and the comments take their lines.
  The name under the icon is one line too, cut short at its end, the whole of it in its tooltip, to select and in its Copy (the owner, 2026-11-26: a name on two lines moved everything under it from item to item).
  A list in More (Attributes, Comments) takes a line for each item however short they are, and is as wide as its longest line, so the room beside it gives the row's Copy as beside any value.
  What was a second line goes first where a value doesn't fit (the owner, 2026-11-26): Size `18 KB (20 KB on disk)`, then `18 KB`;
  Dimensions `4032 × 3024 (12.2 MP)`, then `4032 × 3024`;
  Color `Display P3 · 8-bit, alpha`, then `Display P3 · 8-bit`, then `Display P3`;
  Focal Length with its equivalent, then the length; White Balance with its light, then the balance; a RAW's Previews, `Embedded JPEG 8192 × 5464 · RAW`, then `JPEG 8192 × 5464 · RAW`;
  Available with what is purgeable, then the space;
  From the site, the whole address in its tooltip and its Copy.
  A disk's Sharing & Permissions has no Edit…: it says whether the disk respects ownership, and only where it does Owner, Group and Everyone (the owner, 2026-11-26: the startup disk is the system's, owned by root on a disk that can only be read, so Edit… led to a popover that changes nothing and looked dangerous; a disk that ignores ownership gives its owner and mode no say).
  Its Ownership row is there, not in Volume.
  A disk's Kind is Volume in the panel, where its listing calls it a folder (the owner, 2026-11-26).
  A disk image (a .dmg, .sparseimage, .sparsebundle, .iso and the rest DiskImageMounter opens) has Disk Image: Format (`Compressed (LZFSE)`, `Read-only`, `Read/write`, `DVD/CD master`, `Sparse`, `Sparse bundle`), File system (as Disk Utility names it, each one once, in the order of the partitions, the EFI System Partition left out), Capacity (what it holds once mounted) and Encrypted.
  They are read from the image's own bytes, never by attaching it or asking hdiutil or diskutil (the owner, 2026-11-26: hdiutil's imageinfo took 30 to 400 ms, is deprecated, named no file system for ExFAT or UDF, failed on an ISO with UDF, and waited for a password on an encrypted image; diskutil can't read a sparse image).
  What is read: UDIF stored as it is or compressed with zlib, bzip2, LZFSE or LZMA, sparse images and bundles, raw images;
  GPT, Apple and MBR partition maps with 512-byte sectors;
  APFS, Mac OS Extended (journaled, case-sensitive), ExFAT, MS-DOS (FAT12, 16, 32), NTFS, ISO 9660 and UDF.
  Anything else is a dash, never a guess (the owner, 2026-11-26: support only what the information at hand allows): an encrypted image says only that it is, ADC compression and split images say no file system, and raw bytes in which no disk is recognized say nothing.
  A link to an image says what the image it leads to holds, as a link to a picture says the picture's size;
  a folder named as an image file ("Backups.img") is a folder, with no Disk Image, as only a sparse bundle is an image kept in one (the owner, 2026-11-26: both showed four dashes).
  Nothing in an image is trusted, as most are downloads: a place in one that is past any disk isn't followed, and only plain files are read, so a pipe where a sparse bundle keeps a file isn't waited for (2026-11-26: an image made for it crashed the app when selected).
  No Mounted row, which would need hdiutil, and no Signed by.
  The images are often downloads, so nothing in one is trusted: every offset is checked against the file, and no plist or chunk over 16 MB is read.
  The panel has no quick actions (the owner, 2026-11-26): what they did is in the menus, the right-click menus and the toolbar.
  Replaced one Information section of seven to nine rows, the owner's access alone of the permissions, and a row of eleven quick actions (Quick Look, Edit, Copy Path, Copy Name, Copy Contents, Share, Convert, Terminal, Finder, Favorites, Tree Root).
  - **It changes once, whole, and in place** (the owner, 2026-11-26).
    Another item is read at once, and the panel keeps the item it shows until its quick answers are in (its properties, its details, its apps, its tags), then show it in one change: 20 to 40 ms on a local disk.
    Past 100 ms (`InfoMetrics.holdGrace`, under the tenth of a second within which a change still reads as immediate) it shows it with what the list knows of it and a dash for the rest, and each answer fills its value where it is;
    the 100 ms run from the first change not yet shown, so an arrow key held down shows an item every tenth of a second at least.
    While it keeps the item before, what its buttons and links act on is that item: Tags… and Edit… stay with it, and Open, Open With and the size controls do nothing for that moment.
    Answers that come within a frame of each other are shown in one change, and the panel is built anew only when its rows are others.
    The apps a kind of file opens with are kept by its extension, so the next file of a kind shows them at once while macOS is asked again.
    A folder read again waits 80 ms before it is read, as before.
    Replaced, the same day, the item shown at once with dashes, which emptied Opens with and filled it again from one PDF to the next.
    The hero's icon and picture load only for another item, the Open button's app icon only for another app, and its title keeps the icon's room while the icon comes.
  - **What is read for it is read in the background, after the item settles.**
    Most of it comes from the file system's attributes.
    A picture's header, a PDF's pages and a movie's or a sound's tracks are read from the file itself, which costs less than asking Spotlight (a millisecond or less against three to six) and needs no index;
    Spotlight is asked for a file kept only in iCloud, which reading would download, and for what only it reads (a Word or Pages document).
    A disk's name and format are kept for each disk while the app runs, as asking for them took 6 ms an item (the owner, 2026-11-26, from the timings);
    the lines of a text file are counted only for one on disk under 10 MB, once for the file as it is: a folder read again asks for its item's details again, and a file that hasn't changed (its file ID, size and time) isn't read whole a second time, while one that couldn't be read is asked again (2026-11-26, from a review: five changes in the folder read a 10 MB log five times).
    An app's version and the rest of its Info.plist are read from the file each time, not through `Bundle`, which answers what it read first for as long as the app runs, so an app updated meanwhile showed its version of before.
    Who signed an app and whether Apple notarized it is a code check without going online, read after the rest with a dash until it comes (the owner, 2026-11-26, after a few ms up to a few hundred for a large app was named as its cost).
  - **Several items show only what fits.**
    Kinds (each kind with how many, the most first), Contains with folders among them, Size, Tags, Where (their folder, or "Several folders");
    Created and Modified as one range each;
    Mode (each with how many).
    A value that grows with the items is on one line, or says how many there are where it doesn't fit ("3 kinds", "3 modes"): the owner, 2026-11-26.
    All of it comes from the window's listing;
    nothing more is read for several items.
- **Permissions are changed from the Info panel** (the owner, 2026-11-26).
  Edit…, the system's small push button before the chevron of the Sharing & Permissions title (the owner, 2026-11-26, from mockups, in place of a link in the accent color), opens a popover for the items the panel describes, the one item or the several selected: their name and what they are, Read, Write and Run (Open for folders, Run/Open for both) for the owner, the group and everyone, the Mode (`644`, or Mixed) with its letters, Locked and the Hidden flag.
  A box on some of the items shows –;
  a click puts it on all of them, the next takes it off all of them, and only that bit changes on each item, so a Write for the group keeps a script's Run.
  A mode typed (`644`, `0644` or `rw-r--r--`) and Return sets the nine bits of every item.
  Each change is written at once, after the ones before it, as Tags… writes: there is no Done, and Esc or a click outside closes it.
  Only taking away your own Open of a folder of yours asks first ("Turn Off Open for You?").
  Everything changed while it is open is one Undo, named "Permissions of “a.txt”" or "Permissions of 3 Items": Undo puts back each item's mode and flags as they were when it opened, and Redo the last of it;
  an item changed since by something else is left as it is, and said.
  A link is left as it is.
  Items that aren't yours, in the Trash or on a disk that can only be read show their permissions with nothing to change, and a line that says why.
  Left out: changing the owner or the group, asking for an administrator's password, and applying the change to the items inside a folder.
- **There is no Info Row** (the owner, 2026-12-03: its value was small).
  Almost all it said is said elsewhere: its name and icon by the list, its kind and when it changed by the List's columns and the Info panel, the one fact of its kind (a picture's size in pixels, a song's length, a document's pages) by the Info panel.
  What was its own moves to the status bar: Calculate for a folder not measured yet, and the room left on the disk (below).
  With it went View ▸ Info Row and its toolbar button; ⇧⌘I has no command.
  Folders are measured by themselves only while the Info panel is open; the status bar, always on screen, starts no measurement.
  Replaced: a strip under the list (2026-11-26) with the item's icon, name, kind, the one fact of its kind and when it changed, which left out what the status bar said.
- **The status bar says the room left on the disk where it is asked for** (the owner, 2026-12-03).
  At a disk's top folder with nothing selected ("4 items · 1.3 TB available"), and for a disk that is the one item selected, its own.
  With Settings → General ▸ Show available space in every folder, in every folder too, with a selection or without, after the size and its control: "17 items · 3.2 GB · 1.3 TB available".
  The setting is the app's, one value everywhere, and off at first (the owner, 2026-12-03: the line kept short; Finder too shows it only with its status bar, which is off at first).
  None over search results, or in a Trash that lists other disks' items.
  It is the file system's count of free blocks (`statfs`, a few microseconds), not Finder's, which adds what macOS can clear (snapshots, caches) and takes a system service some 6 ms; the two read the same ("1.3 TB") but on a nearly full disk, and the free blocks are what a copy can count on.
  It is kept by disk, the mount a folder is in by the kernel's mount table, which asks no disk: every folder on one disk shares what was read of it, so a pane going into another folder there keeps saying it while it is read again, and the line stays still.
  It is read off the main thread, at most once at a time for a disk shown, and again when a pane goes to another folder, when a folder shown is read again (every folder shown, so two panes on one disk agree, at most every 2 s), when a write of the app's ends and when the app comes to the front.
  No timer reads it (the owner, 2026-12-03: "we dont need a minute by minute timer"), so a change made elsewhere shows at the next of those.
  In a narrow pane it is the first of the status text's details to give way.
  Replaced: the Info Row's "212 GB available" with nothing selected.
- **The folders drawn by the system are the real special folders, by path:** the startup disk's `/Applications`, `/Developer`, `/Library`, `/System` and `/Users`, and the home folder's Applications, Desktop, Documents, Downloads, Library, Movies, Music, Pictures and Public.
  A folder of one of these names elsewhere is someone's own and an ordinary folder, tag color and all (inferred).
- **A folder is one item when the system says it is a package** (2026-11-21).
  A folder with one of 37 known package extensions (`.app`, `.rtfd`, `.photoslibrary`, `.sparsebundle`, `.key` and the rest) is one without asking.
  A folder with any other extension is one when it has the bundle bit, which the folder read gives already, or when its extension is a package type macOS or an installed app declares (a UTM or Parallels machine, a script bundle, a `.dSYM`), asked of the type database once per extension per read, about 6 µs.
  It then shows with the system's kind, sorts with the files and isn't in the tree.
  A name without an extension is a plain folder.
  Search results go by the list and the type alone, as a search reads nothing of an item but its folder's entry.
  The folder itself is never asked (`isPackageKey`): that read cost 2.2 s for the 186 folders of `~/Library/Group Containers`, as macOS checks every look into another app's data, and could ask for permission.
  Replaced the list alone, which called every other package a folder.
- **The startup disk is shown by its real name**, as other disks are, and windows and the Go menu follow a rename.
  Help and Settings → Shortcuts keep "Macintosh HD", as they name a command.
