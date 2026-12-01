# Everything File Trail does

The [README](../README.md) has the highlights.
This page lists everything, by area, a line or two each.
How to do each thing is in the app's own Help, which also lists every shortcut, the ones you changed included.

- [Getting around](#getting-around)
- [Tabs, panes, windows and saved views](#tabs-panes-windows-and-saved-views)
- [Search and filtering](#search-and-filtering)
- [Copying, moving and undoing](#copying-moving-and-undoing)
- [Renaming](#renaming)
- [Archives and images](#archives-and-images)
- [Views](#views)
- [Sizes and information](#sizes-and-information)
- [Keyboard and commands](#keyboard-and-commands)
- [Looks and settings](#looks-and-settings)
- [With the rest of the Mac](#with-the-rest-of-the-mac)

## Getting around

- **A folder tree** beside the files: open a folder's arrow to look inside without leaving, or make one folder the top of the tree while you work inside it. ⇧⌘H goes back to Home.
- **The folder tree's options**, in a bar at its foot, View ▸ Folder Tree and the toolbar, each on or off on its own: the tree can go back to Home by itself after a trip outside it, fold the folders you've left into one row with a shortcut to where you were, shorten folders of many subfolders to the ones near your path, keep the parent folders at the top as you scroll, point back to your folder when it's out of sight, mark it on the scroll bar, and expand a folder with a single click.
  The folder you click stays under the pointer.
- **Favorites** above the tree, with an icon of your choice for each, in the order you drag them to.
- **Locations**: Home, Macintosh HD, other disks and disk images with an Eject button, servers, and the Trash.
- **Go To (⌘K)** lists the folders you use most lately and your favorites, and finds one from a few letters.
  Start with `/` or `~` to type a path, and Tab completes it.
- **The path bar**: click a folder to jump to it, click a `›` to see the folders at that level, or double-click the bar to type a path, with the folders it could lead to listed under it, as in Go To.
- **Back and Forward** remember more than one step: hold either button to pick from the folders it leads to.
- **The Go menu** has Home, Documents, Desktop, Downloads, Library, Macintosh HD, Applications and the Trash, like Finder's, each on a shortcut you choose.
- **The folder on screen stays current**: what other apps add, rename or remove there shows up as it happens.

## Tabs, panes, windows and saved views

<p align="center">
  <img src="screenshots/icon-view-tabs.png" alt="A folder of photos in Icons view, with a selection box over ten of them, in a window with three tabs" width="900">
</p>

- **Tabs**, up to 25 in a window, each with its own folder, history, folder tree, view, sort order and search. ⇧⌘T reopens the tab closed last, as it was.
- **Two panes** in a tab (⌘\\), each with its own folder, history, view, filter and search.
  F5 copies what is selected to the other pane and F6 moves it;
  ⌥⌘↓ opens the selected folder there, and ⌘U swaps the panes.
  **Duplicate Pane** (⌥⌘\\, in the View menu, and a toolbar button you can add) opens a copy of the pane you are in beside it, with the same folder, view and history, in place of the other pane when two are open.
- **Between the panes**: Tab walks the folder tree, the left pane and the right pane;
  ⌥-click a folder in the tree to open it in the other pane;
  drag from one pane onto the other;
  and right-click for an Other Pane submenu, or with one pane, Open in Other Pane.
  Hidden files show in both panes of a tab or in neither.
- **A line along the top of the active pane** shows where the keyboard is: bright while the pane has it, dimmer while the sidebar or the search field does.
- **⌘W closes the pane you are in** when a tab has two, and the tab when it has one;
  ⌥⌘W closes the tab with both. ⌘\\ brings a closed pane back as it was.
- **Windows**, each with its own tabs.
  Move a tab into a window of its own, or merge every window back into one.
- **Tab views**: save what you choose of a tab under a name, two panes with the left in List and the right in Preview Grid, say, with or without their folders, and give any tab that setup with one choice from Layout, or ⌥⌘1 to ⌥⌘5.
  It can keep the look of every view, not only the one it opened in, and how search results look.
  What you don't choose stays as the tab has it.
  A tab view can also be what every new tab opens with.
- **Window views**: a window of tabs, each opened with a tab view, its size and panels if you like.
  Layout opens it in a new window, or with ⌥ in place of the one you are in, and the first five open with ⌃⌘1 to ⌃⌘5.
  The Views window lists folder views, tab views and window views, to reorder, rename, edit and remove.
- **Back as you left it**: your windows, tabs and panes come back when you open File Trail again, if you want them.

## Search and filtering

<p align="center">
  <img src="screenshots/search-groups.png" alt="Search results for trip in a project, grouped under the folder each result is in: app › src › components, app › src › pages and app › tests" width="900">
</p>

- **Search as you type**, of everything under the folder you are in, by name or full path, in plain text, glob or regex.
  One click widens it to Home or the whole disk.
- **Plain text** ignores case, and a plain letter finds its accented forms: `resume` finds Résumé.
- **Options**: hidden files, and leaving out `.git` folders.
- **Conditions typed in the search**: `kind:pdf` (what the Kind column says), `category:code` (the broad groups of the Category column), `ext:docx`, `size:>10mb`, `modified:7d` (and `created:`, `added:`, `opened:`), `tag:red`, `color:red` (a tag's color, whatever its name), `is:locked`, `not:hidden`, `owner:me` (or a user's name or number), `perm:755`, `from:github.com` (where it was downloaded from), `skip:node_modules`, beside the name to find;
  `ext:none` is a name without an extension, and `is:` takes file, folder, alias, link, hidden, locked, readonly, executable, empty, tagged, cloud (a file not downloaded from iCloud or another cloud, which finding it doesn't download), downloaded and broken (a link or an alias whose original is gone), tinted in the field as you type.
  Every word must match and a comma gives a choice (`tag:red tag:blue` has both tags, `tag:red,blue` either);
  `!` asks for anything else (`kind:!pdf`, `!draft` for names without “draft”);
  double quotes keep words together (`"annual report"`), and a tag or a folder with a space in its name (`tag:"To Do"`).
  `skip:` leaves a folder out whatever its capitals.
  A size alone is that size to its last digit (`1mb` is 1 MB up to 2 MB), `>=` and `<=` take the value itself in (`size:>=1mb`, `modified:>=2026-03`), `7d` is the last seven days and `>7d` everything before them, and `perm:` takes digits or letters with `?` for any (`?5?`, `???r-x???`).
  The list under the field offers each word's values, the words themselves in an empty field or after a condition, and Syntax Help;
  the magnifier's menu lists the words too.
  With a condition the name can be left out, so `kind:pdf size:>10mb modified:week` is a search of its own.
  The field widens to 380 points while you type, and once more, as far as back and forward, for a long search.
  **Advanced Search…** (⌥⌘F, or the button at the field's end) opens the search in a larger box that says how it reads and lists every word to click.
  What a name or a folder's listing can't say is read only for the items the rest of the search kept, the cheapest first, and no file is opened for it.
  Results narrow a moment after you stop typing, not at each letter.
- **Results grouped and sorted your way**: by the folder each result is in, by name, kind or category, or by a date, size or tag, which File Trail reads for the results in the background while they are grouped or sorted by it.
- **Results in any view**, with columns, sizes and an order of their own in each pane, apart from its folders', and a filter field that trims them by name or by folder without searching again.
  A search stops at 50,000 results.
- **Each tab keeps its own search**, a search keeps running while you look at another tab, and Go ▸ Show Last Search Results shows the last results again.
- **Results stay put while you work in them**: what you move away or delete leaves the list, what you rename keeps its place, and when you add something to the folder searched a note offers Search Again rather than searching on its own.
- **Type in the file list** to narrow the folder on screen.
  Fuzzy keeps the names with your letters in order, and marks them;
  Contains keeps the names with the letters side by side.
  Backspace edits what you typed, Space still opens the viewer and ⇧Space types a space in it (Space types it while Settings gives Space to no command), Esc brings the rest back, and ⌘F turns the same text into a search of the subfolders.
- **The filter bar** (⇧⌘F, or the funnel in the toolbar) across the top of the list narrows by tags, category, date and extension, several of each at once, each with how many items choosing it would leave, and keeps a name typed as a filter of its own (or one that leaves out what it matches).
  Its choices stay while you go from folder to folder, come back with the tab after a quit, and are kept by tab views; hidden, nothing filters and they wait for the bar to show again.

## Copying, moving and undoing

- **Cut, copy and paste** with ⌘X, ⌘C and ⌘V, between tabs and windows.
  Cut and copied items stay marked, and a toolbar button counts and lists them.
- **A paste asks before it overwrites**: Skip, Keep Both or Replace for each item, Merge for a folder, or one choice for all of them, with Add Missing for folders.
  Anything replaced goes to the Trash.
- **Careful with your files**: a move to another disk checks each copy before it removes the original, and a Replace that was cut short carries on the next time File Trail opens.
- **Move To** asks for a folder and finds it from a few letters;
  **Duplicate**, **New Folder**, **New Folder with Selection (⌃⌘N)**, **Move to Trash (⌘⌫)**, **Delete Immediately… (⌥⌘⌫)** and **Empty Trash… (⇧⌘⌫)** work as in Finder.
- **A folder that isn't there yet**, typed in Move To or Extract To, is made on the way after a second Return, and undone apart from the move.
- **Drag and drop** inside File Trail and with Finder and other apps, in both directions, by Finder's rules: Option copies, Command moves, and resting on a folder opens it.
- **Replace Older** brings a backup up to date: when the same folders meet, only files newer than the ones there replace them.
  It is offered on APFS, HFS+, exFAT and SMB, not on FAT, whose dates can be an hour off.
- **Undo and Redo (⌘Z, ⇧⌘Z)** for renames, moves, copies, folders merged into one of their name, tags, Move to Trash, New Folder, New Folder with Selection, Compress, Extract and Convert Images, one step at a time.
  The toolbar can hold a button that lists what each would do.
  Something that can't be undone (a move to another disk, Empty Trash) doesn't end the list: Undo says once that it can't be undone, and why, then goes on to what was done before it.
- **New File** makes an empty text file, or a copy of a file you keep in the Templates folder (right-click a file and choose Save as Template, or File ▸ New File ▸ Open Templates Folder): a letter, a Markdown note, a spreadsheet to start from.
  It opens for naming, as New Folder does.
- **Paste as File (⇧⌘V)** saves a screenshot or text you copied in another app as a new file in the folder you are in, and **Copy Contents (⇧⌘C)** copies a file's image or text to paste in another app.
- **Paste as File** keeps an image in the format it was copied in, and takes the text when a copy carries both.
  **Copy Contents** copies up to 10 MB of text or 100 MB of image, and asks before copying a file that usually holds a password or a key (`.env`, a private SSH key), marking it private for clipboard history apps.
- **File Trail's clipboard for files is its own**: files cut or copied here are pasted here, not in Finder or other apps.
  Between apps, drag them.
- **Gather from several folders**: Add to Copied Items (⌃⌘C) and Add to Cut Items (⌃⌘X) add to what is on the clipboard instead of replacing it. ⌘V copies the copied items and moves the cut ones in one paste and one Undo;
  Move Items Here (⌥⌘V) moves them all, as in Finder after Copy.
  The clipboard's list (⌃⌘V) shows what moves apart from what is copied, and switches an item with a click.
  Two items of one name are asked about as the second is added: keep both (the one added is pasted under a name of its own), use the new one, or leave it off.
  A clipboard built this way that a Copy or Cut replaces can be put back.
- **A paste that moves anything empties the clipboard** of what it pasted, copies too;
  only what failed or was skipped stays, to try again.
  A cut item you rename or move in File Trail stays on the clipboard;
  one you delete or move elsewhere comes off, and a note says so.

## Renaming

<p align="center">
  <img src="screenshots/batch-rename.png" alt="The Rename sheet numbering 21 photos as Road trip 1, Road trip 2 and so on, with a preview of each new name" width="900">
</p>

- **Rename one item** in place with F2, or with Return if you choose that in Settings; the field grows to show the whole of a long name as you type.
- **Rename many at once**: replace or add text, number items or add their date, or change their case, with every new name shown before anything is renamed.
- **Find and replace can use regular expressions**, photos can be named by the date they were taken, and renames you repeat can be saved as presets.
- **When a new name is already taken**, you choose: add a number, skip those items, or rename nothing.

## Archives and images

- **Compress** makes a zip of the selected items next to them, as Finder's does.
- **Extract** takes zip, tar, 7z, RAR and xar archives apart next to themselves, and **Extract To** into a folder you choose.
  Opening an archive extracts it in File Trail and shows you what came out, with no other app opening.
  A zip whose names aren't UTF-8 (made on a Japanese, Chinese, Korean or Western European Windows) has them read in the encoding they fit.
- **What comes out**: an archive holding one item gives that item, and one holding several a folder named after the archive.
  A file compressed alone with gzip, bzip2 or xz is extracted too.
  Password-protected archives are not extracted yet: File Trail says so and names Archive Utility.
- **An archive from the internet** keeps its quarantine on everything it gives.
- **Convert Images** makes copies of the selected images as JPEG, HEIC, PNG, TIFF or AVIF, at their size or smaller, with or without their metadata and location.
- **Converted images** go beside their originals under the same name, numbered when it is taken, and the originals are never touched.
  The size is the image's own, a longest side to fit within, a percentage or a custom width and height;
  no image is ever made larger.
  A transparent image saved as JPEG gets a white background, and an animation gives its first frame.
- Each of these can be stopped part way, and one Undo takes back what it made.

## Views

- **Icons** shows Quick Look previews of photos, PDFs and other documents, at the size you set.
  Settings → Previews turns the previews of each kind of file on or off, so code or text can show their icons instead.
- **List** has columns for date, size and kind, and optionally category, date created, date added, date last opened, date taken and permissions.
  Right-click a column heading, or choose View ▸ Columns, to show or hide columns, and drag a heading to move its column.
  Each column keeps the width you give it, in each pane apart.
- **Folder views**: a folder can keep its own view, order, columns and size, for itself or for every folder inside it.
  Changes you make there show at once but are kept only with Save (Layout ▸ Update Folder View), and a small symbol in the status bar shows whether a folder has a view of its own and opens its options.
- **Folder Views** (Layout ▸ Manage Folder Views…) lists every folder with a view of its own, opens it, and removes its view, with or without those of the folders inside it.
- **Compact List** packs a folder into columns of names.
- **Sizes**: a slider in the status bar, and View ▸ Make Bigger, Make Smaller and Default Size (⌘+, ⌘- and ⌘0), set the icon size, the Compact List's column width and the size of the previews.
  Each pane keeps its own.
<p align="center">
  <img src="screenshots/preview-grid.png" alt="A folder of photos in Preview Grid, each with its name and its shutter speed, aperture and ISO under it, one selected" width="900">
</p>

- **Preview Grid (⌘4) and Preview Rows (⌘5)** browse a folder's pictures at any size from 64 to 512 points, by the slider, the size keys or a pinch: Preview Grid puts each in a square of its own with its name below, to pick out files; Preview Rows keeps every picture in its own shape, uncropped, the rows filling the pane as in Photos, to look at the pictures themselves.
  Each keeps its own size, captions, background and sidecar choice, and View ▸ Switch Preview Grid and Rows goes from one to the other.
  Captions show the name, or the name and the exposure (a document's size and pages), under the picture or over it; the format shows where a folder mixes formats, and tags as dots.
  Each place shows its picture's color at once and the picture fades in over it.
  Photos and camera RAWs are read straight from the files, a RAW from the JPEG its camera put in it, and kept in a cache on disk, so a folder you saw before, after a relaunch too, shows its pictures at once; documents, movies and files in iCloud only show Quick Look's previews.
  Settings → General → Use more memory, disk and processor for speed reads further ahead, keeps more previews in memory and the last folders you left for Back, and up to 2 GB of previews on disk instead of 1 GB.
- **Background Behind Pictures** (View menu, the status bar's options, the toolbar's view menu): the window's own, a neutral 18% grey or black, chosen for Preview Grid and Preview Rows apart and kept with the pane; the viewer shows a picture on the background of the preview view the pane is in.
- **Sidecar Files** (View menu, and the status bar's options): in Preview Grid and Preview Rows, show a photo editor's XMP, AAE and other sidecar files as files, or fold them into their pictures, which then carry them when copied, moved, renamed or moved to the Trash, and show an XMP mark; each view keeps its own choice, with its size and captions.
- **Quick Look** on ⌘Y, in every view.
  Space opens the selected file in the viewer, as ⇧⌘E does;
  Settings → Shortcuts can give Space to Quick Look instead.
<p align="center">
  <img src="screenshots/markdown-pane.png" alt="A project folder with README.md selected, and the pane beside it showing the Markdown as it reads, with headings, a list, a table and numbered steps" width="900">
</p>

- **Open in Viewer (Space or ⇧⌘E)** shows a file's text in place of the folder, with colors for nearly 80 languages and formats, to read or to edit and save, in Read or Edit as you last chose;
  the code inside a web page, a Vue or Svelte file or a Markdown code block is colored as its own language;
  in Read the arrows glide the text as a web page's do.
  It's a step of Back and Forward, so Back returns to the folder with the file selected, and → and ← (or the viewer's bar) step to the next and previous file, whatever its kind.
- **A card for what the viewer has nothing to show of**: an app, an installer, a disk image, an archive, a web link or an alias shows its icon, name, kind, size and date, a line of its own (an app's version, a web link's address, where an alias leads) and one button: Open, Open with Installer, Mount, Extract, Open in your browser or Show Original.
  Stepping never skips a file, and Open, at the top of the viewer's right-click menu, and ⌘O open the file shown.
- **The viewer on several items**: select some files and press Space (or double-click one of them in Preview Grid or Rows) to step through just those, "3 of 12 selected", the list's selection kept for when you go back.
- **Double-click a picture in Preview Grid or Rows** to show it in the viewer; Settings → Files → Opening Files sets what a double-click and Return do in each view, and ⌥-double-click does the other once.
- **Open in Other Pane (⌥⌘↓ or ⌥⌘E)** on a file shows it in the other pane, which then follows the list as you move through it: text with colors, Markdown as it reads, pictures and other files as Quick Look shows them.
  It keeps following while you edit, and asks to save before it moves on.
  A tab view can keep it, and your tabs come back with it and the file it showed when File Trail opens again.
- **Markdown as it reads**: its links lead where they point, a file at the section the link names, a folder, or a web page in your browser, and Back returns;
  the arrows, Space and the page keys scroll it, Return starts editing at the line you were reading, and Esc goes back to the Preview at the same place.
- **Markdown's pictures**: a picture beside the file, or anywhere on your Mac, shows in the Preview, shrunk to fit the pane, written in Markdown or as an HTML picture at the size and centering it gives.
  A picture on the web is never fetched, so a README can't tell anyone you read it;
  it shows as its description.
- **The viewer's own bar and menu**: Read or Edit, Save, Follow, and a ⋯ menu with Find, the zoom, the language, light or dark whatever the app's appearance, one of three themes for each, the text size, wrapped lines and line numbers.
- **Right-click the file shown** for what the list's menu does to the file itself: Open With, Reveal in Folder, Copy, Copy Image, Copy Path, the tags, Rename, Duplicate, Move to Trash, Share and Get Info, and Rotate Left and Right for a picture, below text's and a PDF's own items; a file in the filmstrip has the list's whole menu.
- **PDFs, pictures and documents in the viewer** take the keyboard as they open, so the arrows, Space and the page and half-page keys move them at once, the arrows gliding as a web page's do;
  ↑ and ↓ step a presentation's slides, ⌥← and ⌥→ move a wide page sideways, and Go to Page (⌥⌘G) goes to a page by its number. ⌘+, ⌘- and ⌘0 zoom a PDF, a picture, a Word document or a spreadsheet, and make text bigger or smaller;
  A PDF or a Word document opens with its page as wide as the pane, and ⌘9 (View ▸ Zoom to Fit) takes it back there or fits a picture in the pane.
  The next file opens at the same zoom, and a picture can be shown at its actual size.
  ⌘F finds in a PDF, a Word, Excel, OpenDocument or RTF document and a Markdown preview, with every match marked, and an RTF document shows formatted.
  Text can be selected in a PDF, a Word document or a spreadsheet, and Copy copies it.
- **Movies and sounds play in the viewer**: Space plays and pauses, ⌥← and ⌥→ go five seconds back and forward.
<p align="center">
  <img src="screenshots/picture-viewer.png" alt="A photo of Milford Sound in the viewer on black, with its histogram at the top right, the camera, lens and exposure at the bottom left, and the folder's other photos in a filmstrip under it" width="900">
</p>

- **Pictures in the viewer, made for culling**: → and ← step through the folder's pictures at once, as the ones on either side are made ready ahead.
  A camera's RAW file shows its embedded JPEG the moment it is chosen, then the RAW rendered in its place (J shows either), and one from a camera macOS doesn't know still shows its JPEG.
  Plain keys show the tools: Z 100% and back to fit (or click where to zoom, and drag), H a histogram, E blown highlights in red and blocked shadows in blue, I the camera, lens, exposure and time over the picture, R and ⇧R turn it on screen, and C compares it side by side with the next ones, zoom and place together.
  Zoomed past the pane, a navigator at the top left shows the whole picture with the part on screen marked; drag the mark or click beside it to move there (the ⋯ menu turns it off).
  A filmstrip of the folder runs under the picture, ⌘⌫ moves a picture to the Trash and goes on to the next, HDR photos show with the display's extra brightness, and the background can be the window's, a neutral grey or black.
  Each pane keeps the tools it shows, with its tab, and a new pane starts with the ones chosen last.
  The keys can be changed in Settings → Shortcuts → Viewer.
- **Groups**: put a folder's items in groups by name, a date (Today, Yesterday, Previous 7 Days and on), size, kind (as the Kind column names it), category (Pictures, Source Code, Folders…) or tag, or photos by the day they were taken with a count for each day, in every view, under a title for each, with the sort ordering the items inside each group, and the groups' own order reversed when you want the oldest or largest first.
  Search results group by any of these or by folder, and sort by a date or size too, and a folder can keep its grouping in its own view.
- **Sorting** by name, date modified, date created, date last opened, date added, date taken, size, kind or tags, with folders kept first when you want them, and hidden files on a key (⇧⌘.).
- **Names sorted the way your language sorts them**, with numbers in order (`file2` before `file10`), and documents such as Keynote files shown as one item, not a folder.
- **Dates that read the way you would say them** ("24 min ago", "Yesterday, 6:03 PM").
- **Finder's tags** show as colored dots, and by name in a Tags column, a tooltip on the dots and the Info panel.
  The right-click menu and the File menu set the colors, and **Tags…** puts any tag in use on your Mac on the selected items or takes it off, with a check for a tag on all of them and a dash for one on some.
- **Tag keys**: Settings → Shortcuts → Tags gives up to five of your tags or colors a key (⌥ and a letter is enough), which puts the tag on the selected items that don't have it, never taking it off, one Undo a press, in every view and on the file the viewer shows; in the viewer, Show Next File After a Tag Key goes through a folder of pictures a key each.
  **Remove All Tags** (File menu) takes every tag off the same way, and takes a key of its own.
  Under Viewer, each tag key and Remove All Tags can have a key of their own for the viewer, a plain letter too, which the list leaves to its filter.

## Sizes and information

- **Folder sizes**: ask for a folder's size and it is measured with every folder inside it, in one pass.
  Sorted by Size, each row of the List gets a bar.
  Sizes you ask for are measured one after another, ahead of those measured by themselves and never stopping each other;
  a size measured in one window shows in all of them.
- **A size is of what could be measured**: folders that change while they are measured are left out, and folders File Trail has no permission to read count as empty, as in Finder.
  Changes made outside File Trail leave a size as it was until you measure again, with Calculate Size or the refresh button beside it.
  A size waiting for another to finish says "Waiting…".
- **Sizes only where you ask**: nothing is measured while you browse, so a large folder opens at once.
  With the Info panel or the Info Row open, the folder they show, or each of the folders selected, is measured by itself when it is in your home folder;
  Settings can turn that off.
- **Activity**: while something runs in the background, a ring at the end of the toolbar's title shows it, filling as a copy, move or delete goes on, with "+2" when more runs or waits;
  a click lists them, the file operation and the folder sizes being measured or waiting, each with Stop.
- **The Activity list keeps its rows in place** while it is open: one that ended stays where it was, dimmed, saying how it ended, so Stop is never under the wrong row.
- **The Info panel** shows everything an item has, in sections that fold: its kind, size, place and tags, its dates, what it is (a picture's size, camera, lens and exposure, a movie's length, a document's pages, an app's version and who signed it, a disk's format, a disk image's format and file system), who may read and write it, where a download came from, and more.
  A photo's camera, lens, focal length, exposure, compensation, mode, metering, white balance, flash, when and where it was taken, and the preview a camera RAW holds come right after its dates, and **All Metadata…** lists every field of its EXIF, TIFF, GPS and IPTC, each one to copy.
  A disk image shows its format, file system and capacity, or that it is encrypted, without being opened, and an alias or a link its original.
  Several items are summed up on one line each.
  Every value keeps to one line: point at it to see it whole, and Copy in its right-click menu copies it whole, the exact bytes or a download's full address;
  the button beside Where copies the item's path, and the sections you fold stay folded.
  **Edit…** beside Sharing & Permissions changes who may read, write and open the item or the selected items, its mode, Locked and the Hidden flag, written as you click, with one Undo for it all.
  ⌘I shows and hides it, and it can be a window of its own beside the app's windows, following the window in front.
  The **Info Row** along the bottom says what the selected item is in one line: its kind, the fact that matters for it, and when it changed.

## Keyboard and commands

<p align="center">
  <img src="screenshots/settings-shortcuts.png" alt="The Shortcuts section of Settings" width="560">
</p>

- **Select All, Deselect All (⌥⌘A) and Invert Selection** act on what the list shows: select the few to leave out, and Invert Selection selects the rest.
- **Everything from the keyboard**: Tab switches between the folder tree and the files, ⌘↑ goes up a folder and ⌘↓ opens what is selected, and Control-D and Control-U move half a page.
- **The command palette (⇧⌘P)** lists every command with where it is in the menus, its keys and a line on what it does.
  Type a few of its letters and press Return;
  the commands you ran last come first.
- **Your own shortcuts**: every command can have two, set in a list in Settings, with a warning before one is taken from another command.
  Only the keys every Mac app shares, like ⌘C, ⌘V, ⌘Z and ⌘Q, stay as they are.
- **Help** lists every shortcut as it is now, and finds one as you type.

## Looks and settings

<p align="center">
  <img src="screenshots/dark-mode.png" alt="File Trail in Dark, showing a project folder sorted by size" width="900">
</p>

- **Light and Dark**, following macOS or staying in the one you pick, with the accent color of System Settings or one you choose.
- **The toolbar** is customized the way Finder's is: choose View ▸ Customize Toolbar, or right-click it, and drag buttons in, along or out.
- **A long name in a menu** loses its middle, as in Finder's menus, so the menu keeps its width.
- **Settings** cover the everyday choices: which app edits text files and which terminal opens, which apps come first in Open With, what a double-click and Return do in the file views and in the preview views (open, rename or show in the viewer), whether disk images and extracted archives open in a new window or a new tab, whether your tabs and last folder come back at launch, and File Trail's own text and icon sizes or Finder's.

## With the rest of the Mac

- **Open With** for the apps you choose, **Edit** in your text editor (⌘E) and **Open in Terminal** on a key, and **Copy Path**.
- **Share** the selected items by AirDrop, Mail, Messages and the rest, from the File menu, the right-click menu, the Info panel or the toolbar.
- **Disk images** open in File Trail instead of a Finder window, and disks eject from the sidebar.
- **Show in Finder** takes you to the same item there.
- **Finder aliases** open their originals, in File Trail for an alias of a folder, and look and sort as in Finder.
  File ▸ Make Alias (⌃⌘A) makes one beside the item, and Show Original selects the original in its folder.
  Symbolic links are called symbolic links.
- **The icons macOS itself draws** for each file and folder.
