// The Help window's topics, in the order its sidebar lists them.

extension HelpContent {
    public static let topics: [HelpTopic] = [
        HelpTopic(
            id: .navigation, title: "Getting around",
            intro: "Move between folders with the folder tree, the file list, and the path bar under the list.",
            sections: [
                HelpSection(
                    title: "Folders",
                    rows: [
                        HelpRow(
                            label: "Folder tree",
                            description:
                                "Click a favorite or a folder to open it. The arrow beside a folder shows its subfolders without leaving the folder you are in, and a double-click opens the folder and shows them, or hides them if they are showing. Expand Folders with a Single Click, among the tree’s options, does that on every click."
                        ),
                        HelpRow(
                            label: "File list",
                            description:
                                "Double-click a folder to open it. Back and Forward retrace your steps; hold either button, or right-click it, to pick from the folders it leads to."
                        ),
                        HelpRow(
                            label: "Go to Folder",
                            description:
                                "{openLocationSheet} finds a folder you have opened before, or a favorite, from a few letters of its name; the folders you use most come first, then the folders in the folder you are in. Start with `/` or `~` to type a path instead, or `./` and `../` for one from the folder you are in. ↑ and ↓ put a folder’s path in the field, and what you type next goes on from it; Esc puts back what you typed. Tab completes the folder selected, and the list moves on to the folders inside it. ⌘⌫ removes the selected folder from the list, if it is one you opened."
                        ),
                        HelpRow(
                            label: "Favorites",
                            description:
                                "Right-click a folder and choose Add to Favorites to pin it at the top of the folder tree. File > Add to Favorites does the same for the selected folder, or for the folder you are in when nothing is selected. Drag a favorite up or down to reorder it, and right-click it for Remove from Favorites, or for Change Icon… to give it another of the system’s symbols, found by typing a word for it. Favorites in Their Own Section, among the tree’s options, gives Favorites and Locations a list of their own above the tree."
                        ),
                        HelpRow(
                            label: "Disks",
                            description:
                                "Disks you connect, disk images and servers appear under Locations. Opening a disk image opens its disk in a new window, or a new tab if you choose that in Settings → Files; macOS opens one that asks for a password or a license, as it does from Finder. Click ⏏ beside one, right-click it and choose Eject, or select it and choose File ▸ Eject, before you disconnect it. When a program is still using the disk, File Trail asks whether to try again or force it."
                        ),
                        HelpRow(
                            label: "Tree root",
                            description:
                                "The folder tree starts at your home folder, or at the top of the disk when you open a folder outside your home folder. {rootTreeAtSelection}, or Use as Tree Root in a folder’s right-click menu, makes that folder the top of the tree, until you open a folder outside it. Go > Home, or your home folder under Locations, returns the tree to your home folder."
                        ),
                    ]),
                HelpSection(
                    title: "The folder tree’s options",
                    rows: [
                        HelpRow(
                            label: "Options bar",
                            description:
                                "The bar under the folder tree shows where the tree starts. Click it for the places under Locations, which open just as they do there, or to make the folder you are in the top of the tree. The two buttons beside it turn Fold Folders You’ve Left and Shorten Long Folders on and off. The sliders button at its right lists all the tree’s options, each with what it does; View > Folder Tree has them too, and so does the toolbar’s Folder Tree Options button, which Customize Toolbar adds."
                        ),
                        HelpRow(
                            label: "Fold Folders You’ve Left",
                            description:
                                "An open folder you haven’t been in for two moves (two folders opened elsewhere) folds into one row. Going through the tree with the arrow keys, {pageUp} and {pageDown} or {goEnclosingFolder} isn’t a move: nothing folds while you go up and down it. Folded isn’t closed: open the row and every folder that was open inside it comes back. The grey trail after its name, such as › infra › k8s, is where you last were inside it; click it, or press {openSelectedItem} on the row, to go straight there. Opening a folder never opens or closes its own row: only its arrow, a double-click or → does, and a folded row keeps its trail when you open its folder. Folders above the one you are in, and the other pane’s, never fold. Typing in the tree finds a folded row by its name, but doesn’t look inside it."
                        ),
                        HelpRow(
                            label: "Shorten Long Folders",
                            description:
                                "In a folder with more than nine subfolders that you are passing through, the tree shows the two on each side of your way; the rest wait behind a “14 more” row above them and one below. Click one, or reach it with the arrow keys and press → or Return, to show what it stands for, until you close that folder. The folders shown stay put while you go among them with the keys. A click shows the two on each side of the folder clicked, once the pointer leaves the tree, and so does a folder that wasn’t among them, however you reach it. Folders open inside it always show. The top of the tree and your home folder always show all of their subfolders, and so does the folder you are in, unless it was shortened when you opened it. Typing in the tree looks through the folders hidden this way too, which then stay shown until the tree next tidies."
                        ),
                        HelpRow(
                            label: "Show where you are",
                            description:
                                "Pin Parent Folders While Scrolling keeps the folders that hold the rows at the top pinned there as you scroll; click one to open it. Button Back to Your Folder shows a button pointing to the folder you are in when it is scrolled out of sight."
                        ),
                        HelpRow(
                            label: "The tree tidies once you leave it",
                            description:
                                "When you click folders in the tree, they open at once, but the tree folds and shortens nothing while the pointer is on it, so nothing moves under the pointer. Once the pointer leaves the tree, or you move on with the keyboard, it tidies, keeping the selected folder where it is."
                        ),
                    ]),
                HelpSection(
                    title: "Tabs",
                    rows: [
                        HelpRow(
                            label: "New tab",
                            description:
                                "{newTab} opens a tab on the folder you are in. The row of tabs appears with the second tab. A window holds up to \(AppPreferenceLimits.openTabsLimit) tabs."
                        ),
                        HelpRow(
                            label: "Open in New Tab",
                            description:
                                "Right-click a folder, or ⌘-double-click it. ⌘-click works on a folder in the folder tree or the path bar, and File > Open in New Tab on the selected folder."
                        ),
                        HelpRow(
                            label: "Each tab",
                            description:
                                "Keeps its own folder, history, folder tree, selection, view, sort order, hidden files, Folders First and search. A new tab starts on the same folder, with the same folder tree, view, sort order, hidden files and Folders First as the tab it was opened from; its history starts there, with nothing selected and no search. A search keeps running while its tab is in the background."
                        ),
                        HelpRow(
                            label: "Moving between tabs",
                            description:
                                "Click a tab, or use {selectNextTab} and {selectPreviousTab}. Drag a tab to move it along the row, out of the window to give it a window of its own, or onto another window’s tabs to move it there."
                        ),
                        HelpRow(
                            label: "Closing",
                            description:
                                "{closePane} closes the tab, and the window when it is the last tab; in a tab with two panes it closes the pane you are in first. {closeTab} closes a tab with both its panes at once: in the File menu, hold Option. {reopenClosedTab} brings back the tab closed last, where it was, with its Back and Forward, selection and filters. Right-click a tab for Close Other Tabs and Move Tab to New Window. Duplicate Tab is in the File menu, and Merge All Windows in the Window menu."
                        ),
                        HelpRow(
                            label: "Between tabs",
                            description:
                                "Copy or cut in one tab and paste in another; the clipboard button in the toolbar shows what is waiting to be pasted."
                        ),
                        HelpRow(
                            label: "Next launch",
                            description:
                                "File Trail reopens the tabs you had, each in its own folder. Settings → General → Reopen the last folder and tabs turns that off: it then opens one tab in your home folder."
                        ),
                    ],
                    note:
                        "Only one copy, move or delete runs at a time, whichever tab it was started from. While it runs, the other tabs can browse, search, copy and cut."
                ),
                HelpSection(
                    title: "Two panes",
                    rows: [
                        HelpRow(
                            label: "Two Panes",
                            description:
                                "{toggleTwoPanes} shows a second pane beside the first, each with its own folder, history, view, filter and search. If you closed a pane in this tab, it comes back as you left it; otherwise the new pane is a copy of yours, with the same folder, view and history. {duplicatePane} opens a copy of your pane every time, side by side at half the width, or in place of the other pane when two are open; beside a file you are viewing, it copies the list in the file’s place. The toolbar, the folder tree and the Info panel follow the active pane, the one with the blue selection. The same key closes the pane that isn’t active, and {closePane} closes the one you are in."
                        ),
                        HelpRow(
                            label: "Moving between panes",
                            description:
                                "Tab goes from the folder tree to the left pane and on to the right pane, and Shift-Tab back; a click in a pane makes it the active one. {swapPanes} swaps the two, and View > Make Panes Equal Width puts the divider in the middle."
                        ),
                        HelpRow(
                            label: "Copy and move across",
                            description:
                                "{copyToOtherPane} copies the selected items into the folder the other pane shows, and {moveToOtherPane} moves them there. A drag from one pane onto the other does the same, and so does Other Pane in the right-click menu."
                        ),
                        HelpRow(
                            label: "Open in the other pane",
                            description:
                                "{openSelectionInOtherPane} opens the selected folder in the other pane, as Option-click on a folder in the tree does. Go > Show This Folder in Other Pane and Go > Go to Other Pane’s Folder bring both panes to one folder."
                        ),
                        HelpRow(
                            label: "Next launch",
                            description:
                                "A tab keeps both its panes, which one is active and where the divider sits. A new tab or window starts with one pane."
                        ),
                    ]),
                HelpSection(
                    title: "Windows",
                    rows: [
                        HelpRow(
                            label: "New window",
                            description:
                                "{newWindow} opens a window on the folder you are in, the size of this one and a step down and to the right of it. File > Open in New Window, or Open in New Window in a folder’s right-click menu, opens that folder in one."
                        ),
                        HelpRow(
                            label: "Each window",
                            description:
                                "Has its own tabs and Info panel, and whether the folder tree shows and how wide it is. A new window opens with one tab, on the folder you were in, and takes the rest from the window it was opened from. Settings, favorites, the columns shown and the folders’ views are the same in every window."
                        ),
                        HelpRow(
                            label: "Moving tabs",
                            description:
                                "Window > Move Tab to New Window, or the same item in a tab’s right-click menu, gives the tab a window of its own; it keeps its folder and view, but not its Back and Forward history. Window > Merge All Windows brings the tabs of every other window into this one and closes the others; a window whose tabs would take this one past \(AppPreferenceLimits.openTabsLimit) stays open."
                        ),
                        HelpRow(
                            label: "Tab views",
                            description:
                                "Layout > Save Tab View… keeps what you check of this tab by name: one or two panes, the divider, hidden files, and for each pane its folder, the view it starts in, its grouping, order and Folders First, each view’s own options (the List’s columns, the icon size, the Compact List’s column width, the Previews view’s size, layout and captions), its viewer’s Read or Edit and Follow, and its Search View, how it shows search results (all of it, with one checkbox). What isn’t checked comes from the tab you apply it to, its folders included. With one pane, Forget the Second Pane has the tab forget the second pane it had, the divider’s place included, so Two Panes then opens a new one at half the width. Any pane can open the viewer over its own list, which keeps the rest: with Follow on and a list in the other pane it shows the file that list selects as the selection moves, and otherwise the file selected in its own list; Read or Edit says how it opens. Choose the tab view in Layout to apply it to this tab; the first five can have keys, {applyTabView1} to {applyTabView5} to begin with, and the rest are in More Tab Views. Up to 20 are kept. A folder with a view of its own still shows it, as in any pane. The Views window can set a tab view that every new tab and window opens with."
                        ),
                        HelpRow(
                            label: "Window views",
                            description:
                                "Layout > Save Window View… keeps a window by name: how many tabs it opens, the tab view each one opens with, which tab is in front, and, if checked, its size, folder tree and Info panel. Choose it in Layout to open it in a new window, or hold Option to open it in place of this one; the first five can be given keys in Settings → Shortcuts, and the rest are in More Window Views. Up to 20 are kept. Each tab starts as a new tab from the folder you are in, then takes its tab view, so a change to a tab view shows in every window view that uses it."
                        ),
                        HelpRow(
                            label: "The Views window",
                            description:
                                "Layout > Manage Folder Views…, Manage Tab Views… and Manage Window Views… open one window with a pane for each. Tab Views and Window Views list each by name with what it keeps: drag to reorder (the first five can be given keys in Settings > Shortcuts), double-click a name to rename it, and Edit, Duplicate, Remove or apply one. Select several rows to duplicate, drag or remove them together."
                        ),
                        HelpRow(
                            label: "Between windows",
                            description:
                                "Copy or cut in one window and paste in another. Drag items from one window into another to move or copy them there: they go where a drop from Finder would. Edit > Undo undoes the last change to files, whichever window it was made in."
                        ),
                        HelpRow(
                            label: "Command palette",
                            description:
                                "{showCommandPalette}, or View > Command Palette…, lists every command with its keys and its place in the menus, including those that have keys but no menu item. Type some letters of a command’s name, in order, and press Return or click it to run it; Esc closes the list. A command that can’t run now is dimmed and listed last. With nothing typed, the commands you ran from it lately come first."
                        ),
                        HelpRow(
                            label: "Closing",
                            description:
                                "{closeWindow} closes the window. File Trail stays open with no window, as Finder does: click its icon in the Dock, or use {newWindow} or the Go menu, and a window opens where the last one you closed was. While a copy, move, delete or rename of several items runs, closing the last window asks first, since it would stop it."
                        ),
                        HelpRow(
                            label: "Next launch",
                            description:
                                "File Trail reopens every window you had open when it quit, with its tabs, in the same place; if none was open, it opens one where the last one you closed was. With Settings → General → Reopen the last folder and tabs off, it opens one window."
                        ),
                    ],
                    note:
                        "Only one copy, move or delete runs at a time in all the windows together. Its progress shows in the window it was started from; close that window and it carries on in another."
                ),
                HelpSection(
                    title: "Path bar",
                    rows: [
                        HelpRow(
                            label: "Click a folder",
                            description: "Jumps straight to that folder."),
                        HelpRow(
                            label: "Click a ›",
                            description:
                                "Lists the folders at that level, with the one on your path ticked, so a neighbouring folder is one click away."
                        ),
                        HelpRow(
                            label: "Double-click the bar",
                            description:
                                "Edit the path as text. Suggestions come from the folder you are typing in, and Esc cancels."
                        ),
                    ]),
                HelpSection(
                    title: "Keyboard",
                    rows: [
                        HelpRow(
                            label: "Arrow keys",
                            description: "Move the selection. In the tree, left and right collapse and expand."),
                        HelpRow(
                            label: "Type in the list",
                            description:
                                "Narrows the folder to the names with the letters you type in that order, marks them and selects the best match; a plain letter also finds its accented forms. The filter bar over the list shows what you typed and how it matches: choose Contains there to keep only the names with the letters side by side. Your choice stays for the next filters typed in this list, and panes and windows opened later start with it; those already open keep their own. Backspace takes a character back, and Option-Backspace a word. While there is a filter Space still opens the selected file in the viewer (it is Quick Look instead if Settings → Shortcuts gave it Space), and Shift-Space types a space, as the filter bar says; with Space given to neither, Space types the space. Esc shows everything again and keeps the selection. The name typed is for this folder: going to another ends it. {focusFileSearch} looks for the same text in the subfolders."
                        ),
                        HelpRow(
                            label: "Type in the folder tree",
                            description:
                                "Narrows the tree to the folders with the letters you type in that order, each with the folders above it, dimmed, and the way to the folder you are in; the letters are marked. The bar over the tree shows what you typed and how it matches: choose Contains there to keep only the folders with the letters side by side. Each tab keeps its choice, and new tabs start with the one chosen last. Nothing opens as you type: ↑ and ↓ go through the rows shown, Space opens the selected folder and keeps the filter, and Return goes there and ends it; → does too, and opens the folder's subfolders. Backspace takes a character back, Option-Backspace a word, and Shift-Space types a space. Esc ends the filter on the folder you are in. It looks in the folders the tree has listed, those behind “14 more” too, but not inside folded rows or closed folders: {openLocationSheet} finds any folder."
                        ),
                    ]),
            ]),
        HelpTopic(
            id: .files, title: "Working with files",
            intro:
                "Select items in the list, then use the keyboard, the File and Edit menus, or right-click for the full set of actions.",
            sections: [
                HelpSection(
                    title: "Opening",
                    rows: [
                        HelpRow(
                            label: "Double-click a file",
                            description:
                                "Opens it in its app, or shows it in the viewer: Settings → Files → Opening Files chooses, for Icons, List and Compact List and for Preview Grid and Rows, where it shows in the viewer at first. Apps, folders, installers, disk images and scripts always open: a disk image is mounted and an archive is extracted, here in File Trail. Option-double-click does the other once. Double-click one of several selected items to open them all, or to step through them in the viewer. To open a text file in your text editor, use {editSelection}, also in the file’s right-click menu."
                        ),
                        HelpRow(
                            label: "Open With",
                            description:
                                "Right-click an item for the apps that can open it: the one it opens in, then the apps you keep first (Settings → Files), then every other app macOS offers. Hold Option for Always Open With: every file of that kind then opens in the app you choose, in Finder too. In the Info panel, the Open button names the app the file opens in, and choosing another app beside Opens with does the same as Always Open With."
                        ),
                        HelpRow(
                            label: "Quick Look",
                            description: "{quickLookSelection} previews the selected item without opening it."),
                        HelpRow(
                            label: "Open in Viewer",
                            description:
                                "Open in Viewer, Space, shows the selected file in its pane: text with colors for code, to read or to edit and save, as you last chose in that pane; Back goes back to the list. Settings → Shortcuts can give Space to Quick Look instead. Open in Other Pane shows it in the other pane instead, which then follows the list’s selection unless Follow was turned off there, and asks to save edits before it moves on. What else it does is in its bar: Read or Edit, Save, Follow, buttons for what the file shown can do, a Picture menu over a picture, and its ⋯ menu, which names its keys. Right-click the bar, or choose Toolbar in the ⋯ menu, to tick the buttons it shows for that kind of file; Restore Default Toolbar puts them back. The ✕ at the bar’s right end closes the viewer, as Esc does, and the pane shows its folder again. ← and → step through every file of the folder; one the viewer has nothing to show of (an app, an installer, a disk image, an archive, a web link) shows as a card with its icon, kind, size and date, and one button: Open, Extract, Mount, Show Original for an alias, or Open with its app. Open, at the top of the viewer’s right-click menu, and {openSelection} open the file shown, and Copy, Cut, Add to Copied Items, Move to Trash and the tag keys act on it rather than on the list’s selection. With several items selected, the viewer steps through the selected files alone: the bar says “3 of 12 selected”, the list keeps its selection, and Esc goes back to it with the last file shown leading."
                        ),
                        HelpRow(
                            label: "PDFs, pictures and documents in the viewer",
                            description:
                                "A PDF, a picture, a Word document, a presentation or a spreadsheet takes the keyboard as it opens: the arrows, Space, {pageDown} and {halfPageDown} move it, ← and → go to the next or previous page or slide, and {goToPage} goes to one by its number. {increaseSize} and {decreaseSize} zoom in and out (a presentation’s slides stay at the pane’s size), {resetSize} shows it at its actual size, and {zoomToFit} makes a page as wide as the pane again, as a PDF or a Word document opens, or fits a picture in it; the next file of its kind opens at the same zoom, and a picture zoomed in opens on the same part, so two shots of one scene can be compared in the same place. In text they make the text bigger and smaller. {focusFileSearch} finds text in a PDF. Text can be selected in a PDF, a Word document or a spreadsheet, and Copy copies it. A movie or a sound plays in the pane: Space plays and pauses, and ← and → go five seconds back and forward."
                        ),
                        HelpRow(
                            label: "Pictures in the viewer",
                            description:
                                "A picture shows on the background the preview views use, fitted to the pane; {viewerZoom} shows it at the zoom last chosen in the pane, at first 100%, where the pane last zoomed to, at first the middle, and fits it again; a click zooms at the point clicked, and the mouse held on the picture shows that zoom only while held, following the pointer. The zoom last chosen is the one set by zooming in or out, a pinch, or Zoom to 25%, 50%, 100% or 200%, kept until the app quits; {viewerZoomActual} shows the picture at 100%. A RAW shows the JPEG the camera put in it at once, then the RAW itself, and {viewerRawPreview} switches between them; a RAW from a camera macOS can’t read yet shows its JPEG; one whose sidecar turns it shows turned. The stars its XMP gives it follow its name in the bar. {viewerHistogram} shows the histogram, {viewerExposureWarnings} marks blown highlights in red and blocked shadows in blue, {viewerInfo} shows the camera, lens, exposure and time over the picture, and {viewerRotateRight} and {viewerRotateLeft} turn it on screen only. Zoomed past the pane, a small view of the whole picture at its top left marks the part on screen: drag the mark to move it, or turn it off with Navigator in the Picture menu. {viewerFilmstrip} shows the folder’s files in a strip under the picture, with the list’s right-click menu. {viewerCompare} keeps the picture shown at the left and steps through the others at the right, zoomed, moved and turned together, to choose between them. {viewerMakeSelect} makes the one at the right the select and goes on to the next, and {viewerSwapCompare} swaps the two. {viewerExtendSurveyRight} shows the next picture beside the one shown, in Survey, and {viewerExtendSurveyLeft} the one before, up to six, files of other kinds passed over; back the other way they take the last one added out again, as Shift and an arrow extend a list’s selection. In the filmstrip, Command-click puts a picture in Survey or takes it out, and Shift-click extends Survey to it; Esc shows the active picture alone again. {viewerZoomToFace} or the face button in the bar zooms to the next face, on its eyes, found on the Mac and sent nowhere, and {viewerZoomToPreviousFace} or an Option-click on the button to the one before, going round; the picture keeps its zoom, and a picture fitted takes the zoom last chosen. In Compare and Survey the picture on the left, or the active one, leads, and each other picture goes to its own face nearest, so a subject that moved lines up; one with no face there follows. {viewerFocusPeaking} marks in green the edges sharp enough to be in focus. In Compare and Survey, dragging a picture with Option held moves it on its own, the captions saying Unlinked, and {viewerLinkAgain} moves them together again. These keys act while the viewer has the keyboard, and Settings → Shortcuts changes them. Each pane keeps its tools on or off, and a tab view can keep them too."
                        ),
                        HelpRow(
                            label: "Open in Terminal",
                            description:
                                "{openInTerminal} opens a terminal window in the selected folder, or the folder you are in when nothing is selected. Settings → Files chooses the terminal app."
                        ),
                    ]),
                HelpSection(
                    title: "Copying and moving",
                    rows: [
                        HelpRow(
                            label: "Copy, cut, paste",
                            description:
                                "Paste and New Folder go into the folder you are browsing, whatever is selected. To paste into another folder, or make a folder inside it, right-click that folder. Files you copy or cut here paste only in File Trail, not in Finder or other apps, and files copied in Finder don’t paste here: drag them between apps instead."
                        ),
                        HelpRow(
                            label: "Gathering from several folders",
                            description:
                                "{addToCopied} and {addToCut} add the selected items to what is on the clipboard, where Copy and Cut start over. Go from folder to folder adding what you need, then paste once: each item is copied or moved as you added it, in one paste you can undo in one step. A paste that moves anything uses the clipboard up, but for what it couldn’t paste; a list of copies only stays, to be pasted again. The clipboard’s list (the toolbar’s button, or {showClipboard}) shows the items to move apart from those to copy; click an item’s icon there to switch it, or right-click it. When an item you add has the name of one already on the clipboard, you choose to keep both (the one added is pasted under a name of its own), to use the new one instead, or not to add it. If Copy or Cut replaces a clipboard you built this way, Put Back brings it back."
                        ),
                        HelpRow(
                            label: "Move instead of copy",
                            description:
                                "{moveItemsHere} moves everything on the clipboard into the folder you are browsing, copied items too, as Option-Command-V does after Copy in Finder."
                        ),
                        HelpRow(
                            label: "Move to a folder",
                            description:
                                "{moveSelection} asks where to move the selected items. It opens on the folder you are in, its path selected: type a few letters to find another folder instead, or change the path. The other pane’s folder comes first, then the folders you move or extract into most and the folders you open. A click puts a folder in the field, and a double-click or Return moves the items there. A folder that doesn’t exist yet can be made on the way: the button becomes Create and Move."
                        ),
                        HelpRow(
                            label: "Image or text as a file",
                            description:
                                "{pasteAsFile} saves an image or text copied in another app, a screenshot or a few paragraphs, as a new file in the folder you are browsing, and selects its name for you to change; a folder\u{2019}s right-click menu saves it in that folder instead, and a message says where it went. An image keeps the format it was copied in; one copied only as TIFF is saved as PNG. Text is saved as plain text (.txt). The Edit menu and the right-click menu of the folder’s empty space say which it will be. Undo moves the file to the Trash."
                        ),
                        HelpRow(
                            label: "A file’s image or text",
                            description:
                                "{copyContents} puts the image or text of the selected file on the clipboard, to paste in another app: a photo into a message, a file’s text into a document. An image keeps its format, with a PNG copy for the apps that read only PNG. Text is copied as it is, and an RTF file keeps its styles. The Edit menu and the file’s right-click menu say which it will be. Before copying a file that usually holds a password or a key, such as .env or id_rsa, it asks, and marks the text as private on the clipboard."
                        ),
                        HelpRow(
                            label: "Sharing",
                            description:
                                "{shareSelection} opens the share menu Finder has for the selected items: AirDrop, Mail, Messages, Notes and the share extensions you have added. It is in the right-click menu and the Info panel too, and a Share button can be added to the toolbar. Items in the Trash can’t be shared."
                        ),
                        HelpRow(
                            label: "Converting images",
                            description:
                                "Choose Convert Images from the right-click menu, the Info panel or {convertImages} to make a copy of the selected images in another format (JPEG, HEIC, PNG, TIFF or AVIF), or smaller, beside each original or in another folder you choose: Photo.HEIC as JPEG becomes Photo.jpg, numbered when that name is taken. It is offered only when every selected item is an image. The size can fit within a longest side, be a percentage or be a width and height of your own, and no image is ever made larger. Keep metadata keeps the camera’s details, and Remove location takes out where the photo was taken. The originals stay as they are, and Undo moves the new files to the Trash."
                        ),
                        HelpRow(
                            label: "From the folder tree",
                            description:
                                "With the folder tree active, Copy and Cut take the folder the tree is on, with everything in it, and never what is selected in the list."
                        ),
                        HelpRow(
                            label: "What was copied",
                            description:
                                "Copied and cut items flash, then keep a copy or cut icon after their name, and cut items are dimmed. Cut items lose the mark once they are pasted, and so do copied items pasted along with them; copied items pasted on their own keep it, to be pasted again, until you copy or cut something else. An item renamed or moved in File Trail stays on the clipboard where it went; one moved to the Trash comes off, and the rest stay as they were. A button with their count appears in the toolbar: click it to list them, show one in its folder, take one off, or choose Clear Clipboard. Turn off Mark copied and cut items in Settings → General to hide the marks."
                        ),
                        HelpRow(
                            label: "Drag",
                            description:
                                "Drag items onto a folder to move them there. Dragged to another disk (a USB drive, a network share) they are copied instead, as in Finder. Hold Option to copy, or Command to move. Rest the drag on a folder to open it: its icon wiggles first, and moving the pointer stops it. Keep going into folders inside; drop anywhere in the folder that opened to put the items there, or press Esc to go back to where you started. In search results, drop onto a folder found; a drag doesn’t open folders there."
                        ),
                        HelpRow(
                            label: "To other apps",
                            description:
                                "Drag items out of File Trail as you would from Finder: into a Finder window or the desktop, onto an app in the Dock to open them, into an email or a message to attach them, or onto the Trash in the Dock. Finder moves or copies them by the same rules; holding Option and Command makes an alias."
                        ),
                        HelpRow(
                            label: "From other apps",
                            description:
                                "Drag files and folders in from Finder or another app: drop them anywhere in the folder on screen, or on a folder in the list, the tree or search results. They move or copy by the same rules as a drag inside File Trail, and Option copies; an app that only lets its items be copied gets a copy. Command doesn’t work for these drags: let go of it before you drop. Mail attachments, photos from Photos, text and links can’t be dropped. Undo takes a drop back like any other move or copy."
                        ),
                        HelpRow(
                            label: "Same name",
                            description:
                                "If an item already exists, you choose for each one: Skip, Keep Both or Replace, and for a folder, Merge, which puts what you paste into the folder already there. Or choose for all of them at once: Skip, Keep All, Replace, and when copying folders, Add Missing, which merges them but adds only what the folder there lacks. Replace Older merges folders and replaces only the files that are newer than the ones there, to bring a copy up to date; it is offered when both disks keep exact dates, so not on FAT (most USB sticks and memory cards) or on network shares other than SMB. A package, such as an app or a photo library, that clashes with one already there is left as it is and marked “Package · not compared”. Replaced items go to the Trash."
                        ),
                    ]),
                HelpSection(
                    title: "Changing",
                    rows: [
                        HelpRow(
                            label: "New File",
                            description:
                                "File ▸ New File makes an empty text file, or a copy of one of your templates, in the folder you are in, and opens its name for typing. A template is any file you keep in the Templates folder, a letter or a note with your headings, say: right-click a file and choose Save as Template to add it (it is dimmed for a file whose name starts with a dot, which New File doesn’t list), or choose Open Templates Folder at the end of New File’s menu to add, rename or remove them. Each one is listed by its name, and its copy is dated now. New File is also on the folder’s right-click menu."
                        ),
                        HelpRow(
                            label: "Rename",
                            description:
                                "{renameSelection} renames the selected item. With several selected it opens the Rename sheet: replace or add text, number or date them, or change their case, with every new name shown before anything is renamed, and settings saved as presets. Settings → Files chooses whether Return renames or shows the file in the viewer, for Icons, List and Compact List and for Preview Grid and Rows."
                        ),
                        HelpRow(
                            label: "Aliases and symbolic links",
                            description:
                                "{makeAlias} makes an alias of each selected item beside it, named as Finder names one (“Report.pdf alias”), and {undo} moves them to the Trash. Opening an alias or a symbolic link opens its original, and so do Open With, Open in Viewer, Quick Look and Copy Contents; Rename, Copy, Compress, Move to Trash and Get Info act on the alias or the link itself. File ▸ Show Original selects the original in its folder, and Get Info says where it is."
                        ),
                        HelpRow(
                            label: "Move to Trash",
                            description:
                                "{trashSelection} moves the selected items to the Trash, and {undo} puts them back. File Trail has no Put Back: to bring back something older, drag it out of the Trash."
                        ),
                        HelpRow(
                            label: "The Trash",
                            description:
                                "The Empty button at the top of the Trash empties it, after asking. Right-click an item there to delete it immediately."
                        ),
                        HelpRow(
                            label: "Tags",
                            description:
                                "Tagged items show colored dots by their name, before it in Icons view and after it in the lists, and a tagged folder takes the tag’s color; the pointer on the dots names the tags. Right-click items for Finder’s tag colors: a color goes on the items that don’t have it, or comes off when they all do. Tags…, under the colors and in the File menu, lists every tag in use on this Mac: click one, or type to narrow the list and press Return, to put it on the selected items, or take it off when they all have it. A check marks a tag on all of them, a dash one on some, with how many. The List’s Tags column, View > Sort By > Tags and the Info panel’s Tags row show them by name. The tags are Finder’s own, so Finder shows them too. Undo takes back a color chosen, or everything you chose while Tags… was open; while a copy or another file operation runs, tags can’t be changed until it ends."
                        ),
                        HelpRow(
                            label: "Tag keys",
                            description:
                                "Settings → Shortcuts → Tags has five tag keys: they start as Red, Orange, Yellow, Green and Blue on Option-1 to Option-5, and Remove All Tags on Option-0; give each a tag of yours or another color, or None, and a key with Option, Control or Command (plain letters filter the list). The key puts its tag on the selected items that don’t have it, never taking it off (Remove All Tags does), in every view and on the file a viewer shows, and each press is one Undo. Each tag key and Remove All Tags can also have a key of its own for the file the viewer shows, on the same row after Viewer, a plain letter too, which acts only while the viewer has the keyboard. In the viewer, turn on Show Next File After a Tag Key in its ⋯ menu to go through a folder of pictures a key each. An item the filters then hide is left, and the next one selected. The Tags menus show each tag’s key. A tag no item has any more says Not in use, and its key still puts it on, in the color it was chosen in."
                        ),
                    ]),
                HelpSection(
                    title: "Archives",
                    rows: [
                        HelpRow(
                            label: "Compress",
                            description:
                                "File › Compress, or right-click, makes a zip of the selected items next to them, as Finder’s Compress does: “Photos.zip” for one item, “Archive.zip” for several. Extended attributes and resource forks go into the zip’s __MACOSX folder, so a Mac that opens it gets them back. Undo moves the zip to the Trash."
                        ),
                        HelpRow(
                            label: "Extract",
                            description:
                                "Double-click an archive, or choose File › Extract, to take it apart next to itself: zip, tar (also .tar.gz, .tgz, .tar.bz2 and .tar.xz), 7z, RAR and xar, and single files compressed with gzip, bzip2 or xz. An archive holding one item gives that item; one holding several gives a folder named after the archive. A name already taken gets the next number, so nothing is replaced. A zip made on Windows with names in Japanese, Chinese, Korean or Western European letters comes out with those names read as they were written. What comes out of a downloaded archive is checked by macOS as the archive would be. Undo moves what was made to the Trash. To open an archive in Archive Utility or another app instead, right-click it and choose Open With."
                        ),
                        HelpRow(
                            label: "Extract To",
                            description:
                                "File › Extract To… takes the archives apart in a folder you choose, picked as in Move to…: it opens on the folder you are in, and a folder that doesn’t exist yet can be made on the way. When no pane shows that folder, what comes out opens in a new window or tab, as Settings → Files sets for disk images and archives."
                        ),
                        HelpRow(
                            label: "What isn’t extracted",
                            description:
                                "An archive protected with a password can’t be opened yet; Archive Utility can. Items whose names would reach outside the folder are left out, and File Trail says how many."
                        ),
                    ]),
                HelpSection(
                    title: "Undo and Redo",
                    rows: [
                        HelpRow(
                            label: "Undo",
                            description:
                                "{undo} takes back the last thing you did to your files. Press it again to take back the one before, and so on, back to when you opened File Trail (once the list holds about a million items, the oldest drop off it). Edit › Undo shows what it will take back, such as “Undo Rename”."
                        ),
                        HelpRow(
                            label: "Redo",
                            description:
                                "{redo} does again what you just took back. Once you do something new, there is nothing left to redo."
                        ),
                        HelpRow(
                            label: "In the toolbar",
                            description:
                                "View > Customize Toolbar… has Undo, Redo and Undo History buttons to drag in. Undo History lists what Undo and Redo would do, in order, and marks with a lock what can’t be undone."
                        ),
                        HelpRow(
                            label: "What you can undo",
                            description:
                                "Renaming (one item or several at once), moving items to another folder on the same disk, Move to Trash, New Folder, Copy, Duplicate, Paste as File, Convert Images, Compress, Extract, replacing an item or merging a folder into one of its name when you paste (a folder a move emptied is made again, its items put back in it), tags and colors, and the permissions changed from the Info panel."
                        ),
                        HelpRow(
                            label: "Nothing is deleted",
                            description:
                                "When Undo takes away something that was made, such as a copy or a new folder, it moves it to the Trash. So Redo, or the Trash, can always bring it back."
                        ),
                        HelpRow(
                            label: "While typing",
                            description:
                                "While you type a name or a search, {undo} and {redo} work on your typing, not on your files."
                        ),
                        HelpRow(
                            label: "What can’t be undone",
                            description:
                                "Moving items to another disk, and deleting for good: Delete Immediately and Empty Trash. On a disk without a Trash (such as a network share), Move to Trash and Replace delete for good too, and nothing made there can be undone: a copy, a new folder, a pasted or converted file, a zip or what is extracted. File Trail tells you before it deletes anything for good. Afterwards Edit › Undo shows “Can’t Undo”: choose it, or press its key, and File Trail says what can’t be undone and why, and changes nothing. Undo again goes on to what you did before it, which can still be undone; an item that has since been merged, moved away, deleted or replaced by another of its name is left as it is, and File Trail says so."
                        ),
                    ]),
                HelpSection(
                    title: "Undo and Redo: if something has changed since",
                    rows: [
                        HelpRow(
                            label: "It checks first",
                            description:
                                "Before Undo changes anything, it checks that each item is still where you left it. It never puts anything in place of another item, and never deletes anything."
                        ),
                        HelpRow(
                            label: "You edited an item",
                            description:
                                "If you changed something since, such as a copy you edited or a new folder you put files in, Undo tells you and asks before moving it to the Trash. Choose Cancel and everything stays as it is."
                        ),
                        HelpRow(
                            label: "The name is taken",
                            description:
                                "If another item now has the old name, Undo asks, then puts the item back with a number added, such as “Report 2.pdf”. Choose Cancel and everything stays as it is."
                        ),
                        HelpRow(
                            label: "An item is gone",
                            description:
                                "If an item was deleted, emptied from the Trash, renamed or moved in another app, or its folder is gone, Undo can’t take it back. It does everything else and tells you what it left and why. If you’d rather not have it half done, {redo} puts back what this Undo changed."
                        ),
                        HelpRow(
                            label: "It couldn’t be done",
                            description:
                                "If Undo couldn’t move an item, for example because you don’t have permission or the Trash refused it, the item stays on the Undo list. Fix what stopped it, and pressing {undo} again tries it again."
                        ),
                        HelpRow(
                            label: "A disk was ejected",
                            description: "Items on a disk that isn’t connected are left as they are."),
                        HelpRow(
                            label: "Stopping",
                            description:
                                "A long Undo shows its progress, and you can stop it. What it has done stays done, and pressing {undo} again carries on from there."
                        ),
                        HelpRow(
                            label: "When you quit",
                            description:
                                "File Trail remembers what you did only while it’s open. After you quit and open it again, there is nothing to undo."
                        ),
                    ]),
            ]),
        HelpTopic(
            id: .search, title: "Searching",
            intro:
                "Search looks for files and folders in the folder you are browsing, as you type in the search field. Return or ↓ moves into the results and Esc shows the folder again. The magnifier in the field, and Options over the results, open the options; a dot on either means an option differs from its default. Each pane keeps its own options, and its own view, order and columns for results; a pane opened from another starts with that pane’s.",
            sections: [
                HelpSection(
                    title: "Plain Text",
                    rows: [
                        HelpRow(
                            label: "draft", code: true,
                            description: "Names containing “draft”"),
                        HelpRow(
                            label: "annual report", code: true,
                            description: "Names containing both words, in any order: Report, annual.pdf too"),
                        HelpRow(
                            label: "\"annual report\"", code: true,
                            description: "Words in double quotes are found together, spaces and all"),
                        HelpRow(
                            label: "!draft", code: true,
                            description: "Names without “draft”: `report !draft` finds report.pdf, not report-draft.pdf"
                        ),
                        HelpRow(
                            label: "\"report (1).pdf\"", code: true,
                            description: "Found exactly as typed: brackets, dots and `+` have no special meaning"),
                    ],
                    note:
                        "Plain text is how a new search matches. Choose Glob or Regex under Match As in the options to search with a pattern instead: a pattern is taken as typed, spaces and quotes and all."
                ),
                HelpSection(
                    title: "Glob patterns",
                    rows: [
                        HelpRow(
                            label: "*.pdf", code: true,
                            description: "Names ending in .pdf"),
                        HelpRow(
                            label: "report*", code: true,
                            description: "Names starting with “report”"),
                        HelpRow(
                            label: "*draft*", code: true,
                            description: "Names containing “draft”"),
                        HelpRow(
                            label: "photo-??.jpg", code: true,
                            description: "Each `?` is exactly one character: photo-01.jpg, not photo-123.jpg"),
                        HelpRow(
                            label: "*.{jpg,png,gif}", code: true,
                            description: "Any of several endings"),
                        HelpRow(
                            label: "[a-c]*.txt", code: true,
                            description: "Starts with a, b or c. `[!a-c]` means any other character."),
                    ],
                    note:
                        "A glob must match the whole name: `report` only finds a file called exactly “report”, so add `*` where more text may follow."
                ),
                HelpSection(
                    title: "Regex patterns",
                    rows: [
                        HelpRow(
                            label: "draft", code: true,
                            description: "Names containing “draft”"),
                        HelpRow(
                            label: "^report", code: true,
                            description: "Names starting with “report”"),
                        HelpRow(
                            label: "\\.pdf$", code: true,
                            description: "Names ending in .pdf"),
                        HelpRow(
                            label: "\\.(jpg|png)$", code: true,
                            description: "Names ending in .jpg or .png"),
                        HelpRow(
                            label: "^photo-\\d{2}\\.jpg$", code: true,
                            description: "“photo-”, two digits, “.jpg”"),
                    ], note: "A regex matches anywhere in the name unless you anchor it with `^` (start) or `$` (end)."),
                HelpSection(
                    title: "Upper and lower case, and accents",
                    rows: [
                        HelpRow(
                            label: "report", code: true,
                            description: "Plain text ignores case: finds report.pdf and Report-final.pdf"),
                        HelpRow(
                            label: "resume", code: true,
                            description: "A plain letter finds its accented forms: résumé.pdf and Resume.txt"),
                        HelpRow(
                            label: "résumé", code: true,
                            description: "A letter typed with its accent finds only that letter: résumé.pdf"),
                        HelpRow(
                            label: "Report", code: true,
                            description:
                                "In a glob or a regex, a capital letter makes the search case-sensitive: only Report-final.pdf"
                        ),
                    ]),
                HelpSection(
                    title: "Conditions",
                    rows: [
                        HelpRow(
                            label: "Typing one",
                            description:
                                "A word and a colon in the search field starts a condition, and the list under the field offers its values. The rest of the text is the name to find. Syntax Help at the foot of the list opens this page."
                        ),
                        HelpRow(
                            label: "kind:image", code: true,
                            description:
                                "Kind, as the Kind column shows it: any word of it, from the start of the word, capitals and accents aside. `kind:image` finds JPEG image, PNG image and Disk Image, `kind:jpeg` only the first, `kind:pdf` PDF document, `kind:folder` folders. A kind of several words is typed in quotes: `kind:\"plain text\"`."
                        ),
                        HelpRow(
                            label: "category:code", code: true,
                            description:
                                "Category, as the Category column shows it: picture, movie, music, presentation, pdf, document, font, spreadsheet, text, code, archive, diskimage, application, folder or other. Other words read the same: `image` or `photo` for picture, `video` for movie, `audio` or `sound` for music, `doc` for document, `sheet` for spreadsheet, `slides` for presentation, `zip` for archive, `source` for code, `app` for application, and most plurals (`pdfs`, `photos`, `folders`)."
                        ),
                        HelpRow(
                            label: "ext:docx", code: true,
                            description:
                                "The name’s extension, typed without its dot; `ext:none` for names without one, `ext:.none` for the extension “none”"
                        ),
                        HelpRow(
                            label: "size:>10mb", code: true,
                            description:
                                "Larger than 10 MB; `<500kb` smaller; `>=1mb` and `<=1mb` take 1 MB itself in; `1mb..10mb` between. Units are `b`, `kb`, `mb` and `gb`, or `k`, `m` and `g`."
                        ),
                        HelpRow(
                            label: "size:1.5mb", code: true,
                            description:
                                "A size alone is that size to its last digit: 1.5 MB up to 1.6 MB; `size:1mb` is 1 MB up to 2 MB, and `size:1000b` exactly 1,000 bytes"
                        ),
                        HelpRow(
                            label: "Dates",
                            description:
                                "`modified:`, `created:`, `added:` and `opened:` take today, yesterday, week, month or year; `7d` within the last 7 days, with `d`, `w`, `m` or `y` for days, weeks, months or years (`2w`, `3m`), `>1y` more than a year ago; a day `2026-03-15` or a month `2026-03`, with `<` before or `>` after it, `>=` from it on or `<=` to its end; or `2026-01..2026-03` between, the days in either order. Never opened counts as long ago."
                        ),
                        HelpRow(
                            label: "tag:red", code: true,
                            description: "Finder’s tags, by name, in quotes when the name has a space: `tag:\"To Do\"`"),
                        HelpRow(
                            label: "color:red", code: true,
                            description:
                                "A tag of that color, whatever its name: red, orange, yellow, green, blue, purple or gray (`grey` too)"
                        ),
                        HelpRow(
                            label: "is:locked", code: true,
                            description:
                                "File, folder, alias, link, hidden, locked, readonly, executable, empty, tagged, cloud, downloaded or broken; a comma for either (`is:link,alias`), `not:` for the other side (`not:hidden,locked` is neither). `symlink` reads as `link`, `runnable` as `executable` and `read-only` as `readonly`. `is:file` takes in apps and other packages, and aliases. `is:cloud` is a file kept only in iCloud or another cloud, not on this Mac, and finding it doesn’t download it. `is:downloaded` has the mark macOS gives what a browser or Mail downloads. `is:broken` is a link or an alias whose original is gone; one whose original is on a disk not connected, or in a folder that can’t be opened, isn’t counted, nor is an alias kept only in a cloud."
                        ),
                        HelpRow(
                            label: "owner:me", code: true,
                            description: "Who owns an item: `me`, a user’s name such as `root`, or a user’s number"),
                        HelpRow(
                            label: "perm:755", code: true,
                            description:
                                "Permissions exactly: three or four digits (`644`, `4755`) or the letters `ls` shows (`rwxr-xr-x`). `?` is any digit or letter: `?5?` is a group of 5, whatever else; `???r-x???` a group of r-x."
                        ),
                        HelpRow(
                            label: "from:github.com", code: true,
                            description:
                                "Downloaded from an address that holds those letters, whatever their capitals, as Get Info shows under Where from; quotes for letters with a space or a comma: `from:\"my site\"`"
                        ),
                        HelpRow(
                            label: "skip:node_modules", code: true,
                            description:
                                "Leaves out every folder of that name, and what is in it, whatever its capitals; quotes for a name with a space: `skip:\"My Builds\"`"
                        ),
                        HelpRow(
                            label: "All or either",
                            description:
                                "Every word must match: `tag:red tag:blue` finds items with both tags, and `size:>1mb size:<10mb` those between 1 and 10 MB. A comma gives a choice: `tag:red,blue` finds items with either tag, and `category:pdf,picture` PDFs and pictures. Kinds, categories, extensions, tags, colors, attributes, owners, permissions, places downloaded from and folders skipped take a comma: `is:link,alias` is either, `is:hidden is:locked` both."
                        ),
                        HelpRow(
                            label: "Not",
                            description:
                                "`!` before a value asks for anything else: `kind:!pdf`, `tag:!red`, `ext:!tmp`, `perm:!777`, `size:!1mb`, `modified:!today`, `is:!locked`, `color:!red`, `owner:!root`, `from:!github.com`; `category:!pdf,picture` is neither. Before the whole word it is the same: `!tag:red` is `tag:!red`. `skip:` takes no `!`, as a folder skipped is already left out. A name without a word: `!draft`."
                        ),
                        HelpRow(
                            label: "No text needed",
                            description:
                                "A condition alone is a search: `kind:pdf size:>100mb` finds every PDF over 100 MB in the place searched."
                        ),
                        HelpRow(
                            label: "From the menu",
                            description:
                                "The magnifier’s menu lists each condition after the options: picking one types its word into the field. Edit ▸ Clear Search Conditions takes them out of the text."
                        ),
                        HelpRow(
                            label: "More room",
                            description:
                                "Edit ▸ Advanced Search…, or the button at the field’s end, opens the search in a larger box that wraps, says how the search reads, and lists every condition’s word to click. With the results closed and nothing typed, it opens with the last search made in this folder, and shows its results again. Search searches for it; Cancel leaves the search as it was."
                        ),
                    ]),
                HelpSection(
                    title: "Matching the full path",
                    rows: [
                        HelpRow(
                            label: "**/src/**/*.ts", code: true,
                            description: "Glob: .ts files anywhere under a folder named “src”"),
                        HelpRow(
                            label: "**/docs/*", code: true,
                            description: "Glob: items directly inside any folder named “docs”"),
                        HelpRow(
                            label: "/src/.*\\.ts$", code: true,
                            description: "Regex: the same .ts files under “src”"),
                    ],
                    note:
                        "With Match set to Full Path, the pattern is compared with the whole path from the top of the disk, including the folders above the one you search. Start a glob with `**/`. For names alone, use Match: Name."
                ),
                HelpSection(
                    title: "Options",
                    rows: [
                        HelpRow(
                            label: "Match",
                            description:
                                "Name compares what you type with each item’s name; Full Path with its whole path, as Matching the full path above shows."
                        ),
                        HelpRow(
                            label: "Match As",
                            description:
                                "How the text is read: Plain Text, a Glob pattern or a Regex pattern, each with its section above. Conditions are read the same in all three."
                        ),
                        HelpRow(
                            label: "Search Subfolders",
                            description: "Also look in the folders below the current one."),
                        HelpRow(
                            label: "Hidden files",
                            description:
                                "Found whenever the file list shows them. Showing or hiding them ({toggleHiddenFiles}) with results on screen searches again."
                        ),
                        HelpRow(
                            label: "Skip .git Folders",
                            description: "Keeps Git’s internal files out of the results."),
                        HelpRow(
                            label: "Defaults",
                            description:
                                "Options you choose in the search field’s menu stay with that search: other panes, tabs and windows keep theirs, and those you open later start with the ones you chose last."
                        ),
                    ]),
                HelpSection(
                    title: "Results",
                    rows: [
                        HelpRow(
                            label: "Search elsewhere",
                            description:
                                "The bar above the results switches between this folder, Home, the disk it is on, and the startup disk."
                        ),
                        HelpRow(
                            label: "Filter",
                            description:
                                "The Filter field narrows what was found, by name or by the folder a result is in, without searching again. The Fuzzy or Contains button at its start sets how names match, as in a folder; the folder a result is in always has to hold the text with its letters side by side. Typing in the results goes to the same filter, and Esc clears it."
                        ),
                        HelpRow(
                            label: "Keep typing",
                            description:
                                "Making plain text longer narrows the results at once. Other changes are searched for when you stop typing."
                        ),
                        HelpRow(
                            label: "Open",
                            description:
                                "Opening a folder in the results goes into it and closes the search. {showLastSearchResults} brings the results back."
                        ),
                        HelpRow(
                            label: "After changes",
                            description:
                                "Results stay as they are while you work with them: nothing is searched again on its own. What you move out of them, delete or move to the Trash leaves the list, and what you rename keeps its place under its new name. When you copy or move something into the folder searched, a note above the results says they may not list it: Search Again in the note, or {refreshOrApplySearchSort}, searches again. Changes made in Finder or other apps show once you search again."
                        ),
                        HelpRow(
                            label: "Limits",
                            description:
                                "Search stops at \(FormatLocale.count(SearchLimits.resultLimit)) results. Symbolic links are found only by `is:link`; aliases always are. What you have no permission to read is passed over."
                        ),
                    ]),
            ]),
        HelpTopic(
            id: .views, title: "Views and panels",
            intro: "Choose how the list looks and what information sits beside it.",
            sections: [
                HelpSection(
                    title: "The list",
                    rows: [
                        HelpRow(
                            label: "Icons, List, Compact List, Preview Grid and Preview Rows",
                            description:
                                "The five buttons in the toolbar, the View menu, or {viewAsIcons}, {viewAsDetails}, {viewAsList}, {viewAsPreviewGrid} and {viewAsPreviewRows} switch between large icons with previews of photos, PDFs and other files, a list with columns for date, size and kind, a compact list of names, large previews in square places of one size, and large previews in rows, each picture in its own shape. Each view keeps its own size and captions. A right-click on a column heading chooses the columns."
                        ),
                        HelpRow(
                            label: "Icon size and column width",
                            description:
                                "The slider at the right of the status bar sets the size of the icons in the Icons view and the width of the columns in the Compact List, and shows the size while it moves. The View menu, {increaseSize} and {decreaseSize} change them a step at a time, and {resetSize} brings back the default size. Each pane keeps its own sizes, search results’ apart from its folders’, and a tab view can bring them back; a pane opened from another starts with that pane’s."
                        ),
                        HelpRow(
                            label: "Preview Grid and Preview Rows",
                            description:
                                "Preview Grid and Preview Rows show the files as large previews, from 64 to 512 points: the slider in the status bar, {increaseSize} and {decreaseSize}, or a pinch on the trackpad choose the size. In Preview Grid each picture sits whole in a square place; in Preview Rows every picture is the row’s height and keeps its own shape, each row filling the pane, and each step of the size takes a picture out of a row or puts one in. The captions show nothing, the name, or the name and the exposure (a document’s size and pages), below each item or on top of a picture’s foot; a folder, a document or an icon keeps its caption below. The status bar and View → Captions choose them. Each of the two views keeps its own size, captions, background and sidecar files, and the pane keeps them as it keeps its sizes. A picture’s tags show as dots at its top right; Settings → Previews can show its format at its top left (RAW, JPG) where the folder has pictures of more than one. View → Background Behind Pictures puts the view’s pictures on the window’s background, a neutral grey or black; the viewer shows a file on the background of the preview view the pane is in, or Preview Grid’s from the other views. Everything else works as in the Icons view."
                        ),
                        HelpRow(
                            label: "Columns in List view",
                            description:
                                "Each column keeps the width you give it. Drag the divider at the right of a column’s heading to make it wider or narrower, or double-click the divider to fit the column to its widest value. Each pane keeps its own columns and widths, as it keeps its sizes, and search results have their own. When the columns are wider than the pane (a narrow window, or the Info panel open), the list scrolls sideways. Right-click a column heading, or use View → Columns, to show or hide columns; drag a heading sideways to move its column. The heading’s menu also moves the column clicked left or right, fits every column, and puts the columns back as they first were."
                        ),
                        HelpRow(
                            label: "Folder views",
                            description:
                                "A folder can keep its own view, order, Folders First, columns and size. Layout → Remember View for This Folder keeps what is on screen, and {folderViewOptions} chooses which of them the folder keeps; the rest follow the pane, as in any folder. With Apply to Subfolders, the folders inside use it too, unless they have one of their own. A symbol at the right end of the status bar opens them in any folder: in the accent color where the folder has its own view, gray where it uses one from a folder above, faint where it has none, with a dot while a change isn’t saved. Any change, there or in the folder, shows at once but is kept only with Save ({updateFolderView}); Revert ({revertFolderView}) or leaving the folder drops it. In a folder using a view from above, Save gives that folder a view of its own; the folder above is changed in it. Layout → Manage Folder Views… lists every folder with a view of its own, each under the one it is inside: Remove forgets a folder’s view, and Remove with Subfolders those of the folders inside it too. A folder renamed or moved outside File Trail loses its view and stays in that list as Not Found; one renamed or moved in File Trail keeps it."
                        ),
                        HelpRow(
                            label: "Sort",
                            description:
                                "The sort button, View > Sort By, or a click on a column heading in List view orders by name, kind, category, date or size. Choosing the same order again in View > Sort By, or clicking the same heading, reverses it; the sort button has Ascending and Descending. Search results order the same ways, and by the folder each is in (View > Sort By > Folder); Folders First is for folders only. Their dates, sizes and kinds are read only while they are ordered by them."
                        ),
                        HelpRow(
                            label: "Groups",
                            description:
                                "View > Group By puts the items in groups by name, a date, size, kind, category or tag, under a title for each: Today, Yesterday, Previous 7 Days, Previous 30 Days, the earlier months of this year, then each year before; or Zero bytes up to Over 10 GB. Date Taken puts photos in a group for each day they were taken, its title saying how many, and other files by the day they were made. Kind groups by what the Kind column shows (JPEG image, Folder); Category by the broad groups of the Category column (Pictures, Source Code, Folders). The groups keep their own order, the newest dates and the smallest sizes first and the rest A to Z, and the sort orders the items inside each group. Search results group by any of these, or by the folder each is in; their dates, sizes, kinds and tags are read only while they are grouped by them. A folder can keep its grouping in its own view."
                        ),
                        HelpRow(
                            label: "Hidden files",
                            description:
                                "Files whose names start with a dot, and items macOS marks as hidden, are hidden as in Finder. {toggleHiddenFiles} shows them in the tab on screen, with their icons faded; search follows this setting too."
                        ),
                        HelpRow(
                            label: "Sidecar files",
                            description:
                                "A photo editor keeps a small file beside each picture it edits: an XMP, an AAE from an iPhone, a THM. In Preview Grid or Preview Rows, View > Sidecar Files > Fold into Pictures leaves them out and marks each picture that has one with “XMP” after its name, or at its corner with no caption; a picture copied, moved, put on the clipboard, given a new name, duplicated, compressed or thrown away there takes them with it, and one Command-Z puts them all where they were. The Rename sheet lists each picture's sidecars under it with the names they take. One named after both a RAW and its JPEG is thrown away only with the last of them, and where only one of them is moved or given a new name, that one takes a copy, so each keeps one. The clipboard's list in the toolbar shows sidecars as items, so one taken off there stays off; a drag to another app takes the picture alone. Show as Files, as at first, lists them as items. The status bar's options button chooses the same. Each of the two views keeps its own choice, and search results have their own, Show as Files at first: folded, each picture found takes its sidecars, though the search didn't match them. The choice is kept with the view's size and captions, by a folder's view and a tab view too. The Icons view and the lists always list sidecars as items."
                        ),
                        HelpRow(
                            label: "Culling a shoot",
                            description:
                                "The stars and labels Lightroom, Capture One, Bridge, darktable or digiKam wrote in a picture’s XMP (its sidecar beside it, or the picture’s own) are shown here, never written: change them in the app that set them. Preview Grid and Preview Rows show a picture’s stars at its bottom left, “★4” where it is small or before the name of a caption on the picture, and a red ✕ on a picture rejected; the viewer’s bar, Compare and the info over a picture show them too, the Info panel the label and keywords as well. The filter bar’s Rating narrows a folder to the pictures of some stars. A RAW turned in Lightroom or Bridge, whose sidecar says the turn, shows turned everywhere; R and Shift-R turn it further for viewing only. Select a burst and {survey} shows up to six of it together: the arrows choose one, Delete takes it out of Survey, its file left as it is, and the rest grow to fill the room, Z zooms them all at once. Then step through the keepers in the viewer, compare two with {viewerCompare}, and mark them with the tag keys."
                        ),
                        HelpRow(
                            label: "Filters",
                            description:
                                "{toggleFilterBar} shows the filter bar over the list, and hides it. Tags, Rating, Category, Date and Ext list what the folder has, each with how many items choosing it would leave: choose as many as you like, and the list narrows to items with any of a menu's choices and all of the menus'. While the bar shows, its filters stay as the pane goes to other folders; hidden, nothing is filtered and they wait for it to show again. {togglePinFilter}, the + beside a name you typed, keeps that name as a filter in every folder; click it in the bar to match it otherwise or to keep the names it doesn't match. Clear takes every filter off. Folders are filtered as files are: by their tags, Category's Folders and their date; a folder has no extension, so a choice in Ext hides folders. Rating shows only where the folder has pictures: “★★★ or More” keeps the pictures of three stars and more, Unrated those with none, Rejected those another app rejected; while ratings are still being read, the list stays as it is and the status bar says Reading ratings…, then it narrows at once."
                        ),
                        HelpRow(
                            label: "Dates",
                            description:
                                "Recent dates read the way you would say them: “24 min ago”, “Today, 9:12 AM”, “Yesterday, 6:03 PM”, “Mon, 4:05 PM”. Earlier this year the year is left out; before that, the time. Rest the pointer on a date for the full date and time."
                        ),
                        HelpRow(
                            label: "Permissions",
                            description:
                                "The Permissions column shows the numeric code, such as `644`. Rest the pointer on it for the letters (`rw-r--r--`)."
                        ),
                    ]),
                HelpSection(
                    title: "Information",
                    rows: [
                        HelpRow(
                            label: "Info panel",
                            description:
                                "Everything the selected item has, at the right, in sections: General, Dates, then what it is (a picture’s size, camera, lens and exposure, a movie’s length, a document’s pages, an app’s version and who signed it, a disk image’s format and file system), Sharing & Permissions, where a download came from, and More. Click a section’s title to fold it; it stays folded for every item, also the next time you open File Trail. Right-click a row’s title to copy its value. All Metadata… under a picture lists every field its file keeps, EXIF, GPS and IPTC among them; right-click one to copy it. Click Edit… beside Sharing & Permissions to change Read, Write and Run (Open for a folder) for the owner, the group and everyone, type a mode such as 644, or set Locked and the Hidden flag, for the item or every selected item: each change is written as you make it, and one Undo puts back all you changed. Only items that are yours can be changed. The button beside its close button puts the panel in a window of its own, which follows the window in front; {toggleInfoPanel} then shows it there. A picture whose XMP says something has Rating & Keywords after Image: its rating, label, keywords, title, caption, creator and copyright, the app that edited it, the turn a sidecar gives a RAW, and where they came from. A RawTherapee profile beside it gives its rank and label where no XMP does, and a Photos, DxO, ON1, Capture One or Camera Raw file beside it says that app edited it. A drone’s movie shows where it began, from the flight log beside it."
                        ),
                        HelpRow(
                            label: "Folder sizes",
                            description:
                                "With the Info panel open, the folder it shows (the one you select, or with nothing selected the folder on screen) is measured by itself when it is your home folder, a folder in it, or an app; Calculate folder sizes automatically in Settings → General turns this off. Other folders show no size until you ask: click Calculate size at the right end of the path bar or Calculate in the Info panel, or choose Calculate Size from the right-click menu or {calculateSize}. This sizes the folders among the selected items, or, from a right-click on empty space, the folder on screen, and every folder inside them. Sizes you ask for are measured one at a time, the front window’s first and then in the order you asked, ahead of those measured by themselves; one waiting its turn says Waiting…. Once every size in it is known, the right end of the path bar shows the size of the selection, or of the folder on screen, with a button that measures it again; while it is measured again, the size stays and a turning ring with ✕ in it stops it. After it, the room left on the disk, at a disk’s top folder and for a disk selected, or in every folder with Show available space in every folder in Settings → General. A size leaves out what changes or can’t be read while it is measured. While something runs in the background, a ring at the end of the toolbar’s title shows it, filling as a copy, move or delete goes on, with a count when more than one runs or waits; click it for the list, each with Stop."
                        ),
                        HelpRow(
                            label: "What takes the space",
                            description:
                                "Sort List view by Size: each size gets a bar showing its share of the largest item, so the big ones stand out. Folders get a bar once their size is known."
                        ),
                    ]),
                HelpSection(
                    title: "Appearance",
                    rows: [
                        HelpRow(
                            label: "Full screen",
                            description: "⌃⌘F, or the green button of the window. The same key leaves it."),
                        HelpRow(
                            label: "Light, Dark, accent",
                            description:
                                "Settings → General → Appearance. Auto follows macOS, and the System accent follows the accent color of System Settings. Help follows them too."
                        ),
                        HelpRow(
                            label: "Toolbar",
                            description:
                                "View > Customize Toolbar…, or right-click the toolbar. Drag items in from the sheet, along the toolbar to move them, or out of it to remove them. Click Done when finished. Command-drag moves or removes items without the sheet."
                        ),
                    ]),
            ]),
        HelpTopic(
            id: .shortcuts, title: "Keyboard shortcuts",
            intro:
                "Every shortcut, grouped by what it is for. The menus show them beside each command, and Settings → Shortcuts changes them.",
            sections: []),
    ]

    static let shortcutItems: [HelpShortcutItem] = [
        HelpShortcutItem(group: .navigation, .command(.goBack), "Go back to the folder you were in before"),
        HelpShortcutItem(
            group: .navigation, .command(.goForward), "Go forward again, to the folder you went back from"),
        HelpShortcutItem(
            group: .navigation, .command(.goEnclosingFolder), "Open the folder that holds the one you are in"),
        HelpShortcutItem(
            group: .navigation, .command(.openSelectedItem),
            "Open the selected item, or expand or collapse the folder in the tree"),
        HelpShortcutItem(
            group: .navigation, .command(.openLocationSheet),
            "Go to a folder by name or path, or pick one of those you use most"),
        HelpShortcutItem(
            group: .navigation, .command(.goToPage), "Go to a page of the PDF, or a slide, a pane shows, by its number"),
        HelpShortcutItem(
            group: .navigation, .command(.goHomeRootTree),
            "Open your home folder and make it the top of the folder tree"),
        HelpShortcutItem(group: .navigation, .command(.goDocuments), "Open your Documents folder"),
        HelpShortcutItem(group: .navigation, .command(.goDesktop), "Open your Desktop folder"),
        HelpShortcutItem(group: .navigation, .command(.goDownloads), "Open your Downloads folder"),
        HelpShortcutItem(group: .navigation, .command(.goLibrary), "Open the Library folder in your home folder"),
        HelpShortcutItem(group: .navigation, .command(.goMacintoshHD), "Open the startup disk"),
        HelpShortcutItem(group: .navigation, .command(.goApplications), "Open the Applications folder"),
        HelpShortcutItem(
            group: .navigation, .command(.goTrash), "Open the Trash, to see what is in it or drag something back out"),
        HelpShortcutItem(
            group: .navigation, .command(.rootTreeAtSelection),
            "Make the selected folder, or the one you are in, the top of the folder tree"),
        HelpShortcutItem(group: .navigation, .command(.newWindow), "Open a new window on the folder you are in"),
        HelpShortcutItem(group: .navigation, .command(.newTab), "Open a new tab on the folder you are in"),
        HelpShortcutItem(group: .navigation, .command(.openSelectionInNewTab), "Open the selected folder in a new tab"),
        HelpShortcutItem(
            group: .navigation, .command(.openSelectionInNewWindow), "Open the selected folder in a new window"),
        HelpShortcutItem(group: .navigation, .command(.moveTabToNewWindow), "Move the tab to a window of its own"),
        HelpShortcutItem(group: .navigation, .command(.mergeAllWindows), "Bring every window’s tabs into this window"),
        HelpShortcutItem(
            group: .navigation, .command(.saveTabView), "Save what you check of this tab by name, to apply to a tab"),
        HelpShortcutItem(group: .navigation, .command(.applyTabView1), "Apply the first tab view to this tab"),
        HelpShortcutItem(group: .navigation, .command(.applyTabView2), "Apply the second tab view to this tab"),
        HelpShortcutItem(group: .navigation, .command(.applyTabView3), "Apply the third tab view to this tab"),
        HelpShortcutItem(group: .navigation, .command(.applyTabView4), "Apply the fourth tab view to this tab"),
        HelpShortcutItem(group: .navigation, .command(.applyTabView5), "Apply the fifth tab view to this tab"),
        HelpShortcutItem(
            group: .navigation, .command(.saveWindowView), "Save this window’s tabs, by their tab views, by name"),
        HelpShortcutItem(group: .navigation, .command(.openWindowView1), "Open the first window view in a new window"),
        HelpShortcutItem(group: .navigation, .command(.openWindowView2), "Open the second window view in a new window"),
        HelpShortcutItem(group: .navigation, .command(.openWindowView3), "Open the third window view in a new window"),
        HelpShortcutItem(group: .navigation, .command(.openWindowView4), "Open the fourth window view in a new window"),
        HelpShortcutItem(group: .navigation, .command(.openWindowView5), "Open the fifth window view in a new window"),
        HelpShortcutItem(
            group: .navigation, .command(.openWindowView1InThisWindow), "Open the first window view in this window"),
        HelpShortcutItem(
            group: .navigation, .command(.openWindowView2InThisWindow), "Open the second window view in this window"),
        HelpShortcutItem(
            group: .navigation, .command(.openWindowView3InThisWindow), "Open the third window view in this window"),
        HelpShortcutItem(
            group: .navigation, .command(.openWindowView4InThisWindow), "Open the fourth window view in this window"),
        HelpShortcutItem(
            group: .navigation, .command(.openWindowView5InThisWindow), "Open the fifth window view in this window"),
        HelpShortcutItem(
            group: .navigation, .command(.toggleTwoPanes),
            "Show a second pane beside this one, or close the pane you aren’t in"),
        HelpShortcutItem(
            group: .navigation, .command(.duplicatePane),
            "Show a copy of this pane beside it, in place of the other pane if there is one"),
        HelpShortcutItem(group: .navigation, .command(.switchToOtherPane), "Move the keyboard to the other pane"),
        HelpShortcutItem(
            group: .navigation, .command(.openSelectionInOtherPane),
            "Open the selected folder, or show the selected file, in the other pane"),
        HelpShortcutItem(
            group: .navigation, .command(.copyToOtherPane), "Copy the selected items into the other pane’s folder"),
        HelpShortcutItem(
            group: .navigation, .command(.moveToOtherPane), "Move the selected items into the other pane’s folder"),
        HelpShortcutItem(group: .navigation, .command(.swapPanes), "Swap the two panes, left for right"),
        HelpShortcutItem(
            group: .navigation, .command(.closeOtherPane), "Close the pane you aren't in, keeping the one you are in"),
        HelpShortcutItem(
            group: .navigation, .command(.showFolderInOtherPane), "Show this pane’s folder in the other pane"),
        HelpShortcutItem(
            group: .navigation, .command(.goToOtherPaneFolder), "Open the other pane’s folder in this pane too"),
        HelpShortcutItem(group: .navigation, .command(.equalizePanes), "Make the two panes equally wide"),
        HelpShortcutItem(
            group: .navigation, .command(.closePane),
            "Close the pane you are in, or this tab when it shows only one"),
        HelpShortcutItem(
            group: .navigation, .command(.closeTab),
            "Close this tab with both its panes, or the window when it is the last tab"),
        HelpShortcutItem(group: .navigation, .command(.selectNextTab), "Show the tab to the right of this one"),
        HelpShortcutItem(group: .navigation, .command(.selectPreviousTab), "Show the tab to the left of this one"),
        HelpShortcutItem(group: .navigation, .command(.reopenClosedTab), "Reopen the tab you closed last"),
        HelpShortcutItem(
            group: .navigation, .command(.duplicateTab), "Open another tab like this one, on the same folder"),
        HelpShortcutItem(group: .navigation, .command(.closeWindow), "Close this window and all of its tabs"),
        HelpShortcutItem(group: .navigation, .command(.focusTreePane), "Move the keyboard to the folder tree"),
        HelpShortcutItem(group: .navigation, .command(.focusContentPane), "Move the keyboard to the file list"),
        HelpShortcutItem(
            group: .navigation, .fixed("Tab"),
            "Move between the tree and the list, or with two panes, the tree, the left pane and the right pane"),
        HelpShortcutItem(group: .navigation, .fixed("Shift+Down"), "Extend the selection (Shift+Up, the other way)"),
        HelpShortcutItem(group: .navigation, .fixed("Home"), "Select the first item (End, the last)"),
        HelpShortcutItem(group: .navigation, .command(.halfPageDown), "Move the selection half a page down the list"),
        HelpShortcutItem(group: .navigation, .command(.halfPageUp), "Move the selection half a page up the list"),
        HelpShortcutItem(group: .navigation, .command(.pageDown), "Move the selection one page down the list"),
        HelpShortcutItem(group: .navigation, .command(.pageUp), "Move the selection one page up the list"),
        HelpShortcutItem(
            group: .navigation, .fixed("Shift+PageDown"),
            "Extend the selection by a page (Shift with any of the page keys above)"),
        HelpShortcutItem(group: .navigation, .command(.refreshOrApplySearchSort), "Refresh the current folder"),
        HelpShortcutItem(
            group: .files, .command(.openSelection), "Open the selected items: a folder here, a file in its app"),
        HelpShortcutItem(
            group: .files, .command(.editSelection), "Open the selected files in the text editor chosen in Settings"),
        HelpShortcutItem(group: .files, .command(.quickLookSelection), "Preview the selected item without opening it"),
        HelpShortcutItem(
            group: .files, .command(.viewFile),
            "Show the selected file in this pane, or step through the selected files"),
        HelpShortcutItem(group: .files, .command(.saveViewerFile), "Save the file the viewer shows, in its pane"),
        HelpShortcutItem(
            group: .files, .command(.nextViewerFile), "Show the next file of the folder, in a file shown in place"),
        HelpShortcutItem(
            group: .files, .command(.previousViewerFile),
            "Show the previous file of the folder, in a file shown in place"),
        HelpShortcutItem(
            group: .files, .command(.firstViewerFile), "Show the first file of the folder, in a file shown in place"),
        HelpShortcutItem(
            group: .files, .command(.lastViewerFile), "Show the last file of the folder, in a file shown in place"),
        HelpShortcutItem(
            group: .files, .command(.closeViewer), "Close the viewer and show the pane’s folder again"),
        HelpShortcutItem(
            group: .files, .command(.viewerEditing), "Switch the text the viewer shows between Read and Edit"),
        HelpShortcutItem(
            group: .files, .command(.viewerFollow),
            "Turn Follow on or off, for a viewer beside the other pane’s list"),
        HelpShortcutItem(
            group: .files, .command(.viewerZoom),
            "Show the picture in a file shown at the zoom last chosen, or fit it again"),
        HelpShortcutItem(
            group: .files, .command(.viewerZoomActual), "Show the picture in the viewer at 100%, or fit it again"),
        HelpShortcutItem(
            group: .files, .command(.viewerZoom25), "Show the picture or PDF in the viewer at 25%"),
        HelpShortcutItem(
            group: .files, .command(.viewerZoom50), "Show the picture, PDF or document in the viewer at 50%"),
        HelpShortcutItem(
            group: .files, .command(.viewerZoom200), "Show the picture, PDF or document in the viewer at 200%"),
        HelpShortcutItem(
            group: .files, .command(.viewerZoomToFace),
            "Zoom the picture in a file shown to its next face’s eyes, keeping its zoom"),
        HelpShortcutItem(
            group: .files, .command(.viewerZoomToPreviousFace),
            "Zoom the picture in a file shown to its previous face’s eyes, keeping its zoom"),
        HelpShortcutItem(
            group: .files, .command(.viewerRawPreview),
            "Show a RAW’s embedded JPEG or the RAW rendered, in the viewer"),
        HelpShortcutItem(
            group: .files, .command(.viewerHistogram), "Show or hide the histogram over the picture in the viewer"),
        HelpShortcutItem(
            group: .files, .command(.viewerExposureWarnings),
            "Mark the picture’s blown highlights in red and blocked shadows in blue"),
        HelpShortcutItem(
            group: .files, .command(.viewerFocusPeaking), "Mark the edges in focus over the picture in green"),
        HelpShortcutItem(
            group: .files, .command(.viewerInfo),
            "Show or hide the camera, lens, exposure and time over the picture in the viewer"),
        HelpShortcutItem(
            group: .files, .command(.viewerNavigator),
            "Show or hide the overview of the picture in the viewer, to move the part shown"),
        HelpShortcutItem(
            group: .files, .command(.viewerCompare),
            "Compare the picture shown with the folder’s others, side by side in the viewer"),
        HelpShortcutItem(
            group: .files, .command(.viewerMakeSelect),
            "Make Compare’s candidate the select, and the picture after it the candidate"),
        HelpShortcutItem(
            group: .files, .command(.viewerSwapCompare), "Swap Compare’s select and candidate, left and right"),
        HelpShortcutItem(
            group: .files, .command(.viewerLinkAgain),
            "Move the pictures of Compare or Survey together again, after one was moved alone"),
        HelpShortcutItem(
            group: .files, .command(.viewerExtendSurveyRight),
            "Add the next picture to Survey, or take back one added to the left"),
        HelpShortcutItem(
            group: .files, .command(.viewerExtendSurveyLeft),
            "Add the picture before to Survey, or take back one added to the right"),
        HelpShortcutItem(
            group: .files, .command(.viewerFilmstrip),
            "Show or hide the folder’s files in a strip under the file shown in the viewer"),
        HelpShortcutItem(
            group: .files, .command(.viewerRotateRight),
            "Turn the picture in the viewer a quarter right, on screen only"),
        HelpShortcutItem(
            group: .files, .command(.viewerRotateLeft),
            "Turn the picture in the viewer a quarter left, on screen only"),
        HelpShortcutItem(
            group: .files, .command(.viewerTagKey1),
            "Add the first tag key’s tag to the file the viewer shows"),
        HelpShortcutItem(
            group: .files, .command(.viewerTagKey2),
            "Add the second tag key’s tag to the file the viewer shows"),
        HelpShortcutItem(
            group: .files, .command(.viewerTagKey3),
            "Add the third tag key’s tag to the file the viewer shows"),
        HelpShortcutItem(
            group: .files, .command(.viewerTagKey4),
            "Add the fourth tag key’s tag to the file the viewer shows"),
        HelpShortcutItem(
            group: .files, .command(.viewerTagKey5),
            "Add the fifth tag key’s tag to the file the viewer shows"),
        HelpShortcutItem(
            group: .files, .command(.viewerRemoveAllTags), "Take every tag off the file the viewer shows"),
        HelpShortcutItem(
            group: .files, .command(.calculateSize),
            "Calculate the size of the selected folders, or of the folder on screen"),
        HelpShortcutItem(
            group: .files, .command(.renameSelection),
            "Rename the selected item, or several at once in the Rename sheet"),
        HelpShortcutItem(group: .files, .command(.undo), "Undo the last change to files (in a text field, its typing)"),
        HelpShortcutItem(group: .files, .command(.redo), "Redo what was undone"),
        HelpShortcutItem(group: .files, .command(.copy), "Copy the selected items, to paste into another folder"),
        HelpShortcutItem(group: .files, .command(.cut), "Cut the selected items, to move them where you paste"),
        HelpShortcutItem(group: .files, .command(.paste), "Paste the items copied or cut into the folder you are in"),
        HelpShortcutItem(
            group: .files, .command(.pasteAsFile), "Save the image or text copied in another app as a file"),
        HelpShortcutItem(group: .files, .command(.duplicateSelection), "Make a copy of each selected item beside it"),
        HelpShortcutItem(group: .files, .command(.makeAlias), "Make an alias of each selected item beside it"),
        HelpShortcutItem(
            group: .files, .command(.showOriginal), "Select the original of the selected alias or symbolic link"),
        HelpShortcutItem(
            group: .files, .command(.convertImages), "Convert the selected images to another format or size"),
        HelpShortcutItem(group: .files, .command(.compressSelection), "Compress the selected items into a zip"),
        HelpShortcutItem(
            group: .files, .command(.extractSelection), "Extract each selected archive into the folder it is in"),
        HelpShortcutItem(
            group: .files, .command(.extractSelectionTo), "Extract the selected archives to another folder"),
        HelpShortcutItem(
            group: .files, .command(.moveSelection), "Move the selected items to a folder chosen by name or path"),
        HelpShortcutItem(
            group: .files, .command(.newFolder), "Make a new folder in the folder you are in, and name it"),
        HelpShortcutItem(
            group: .files, .command(.newTextFile), "Make an empty text file in the folder you are in, and name it"),
        HelpShortcutItem(
            group: .files, .command(.openTemplatesFolder),
            "Open the folder of templates, the files New File makes new files from"),
        HelpShortcutItem(
            group: .files, .command(.saveAsTemplate),
            "Copy the selected files to the templates New File makes files from"),
        HelpShortcutItem(
            group: .files, .command(.newFolderWithSelection),
            "Put the selected items in a new folder beside them, and name it"),
        HelpShortcutItem(group: .files, .command(.trashSelection), "Move the selected items to the Trash"),
        HelpShortcutItem(
            group: .files, .command(.deleteImmediately), "Delete the items selected in the Trash for good, asking first"
        ),
        HelpShortcutItem(group: .files, .command(.emptyTrash), "Empty the Trash (asks first)"),
        HelpShortcutItem(group: .files, .command(.ejectVolume), "Eject the disk selected in the folder tree"),
        HelpShortcutItem(group: .files, .command(.selectAll), "Select everything in the list"),
        HelpShortcutItem(group: .files, .command(.deselectAll), "Select nothing in the list"),
        HelpShortcutItem(
            group: .files, .command(.invertSelection), "Select what isn’t selected in the list, and only that"),
        HelpShortcutItem(group: .files, .command(.copyPath), "Copy the selected items’ paths as text"),
        HelpShortcutItem(
            group: .files, .command(.copyContents), "Copy the selected file’s image or text, to paste in another app"),
        HelpShortcutItem(
            group: .files, .command(.shareSelection),
            "Send the selected items by AirDrop, Mail, Messages or another way macOS offers"),
        HelpShortcutItem(
            group: .files, .command(.addToCopied), "Add the selected items to the clipboard, to be copied with the rest"
        ),
        HelpShortcutItem(
            group: .files, .command(.addToCut), "Add the selected items to the clipboard, to be moved with the rest"),
        HelpShortcutItem(
            group: .files, .command(.moveItemsHere), "Move everything on the clipboard here, copied items too"),
        HelpShortcutItem(
            group: .files, .command(.removeFromClipboard), "Take the selected items off the clipboard, keeping the rest"
        ),
        HelpShortcutItem(group: .files, .command(.showClipboard), "See what is waiting to be pasted"),
        HelpShortcutItem(group: .files, .command(.clearClipboard), "Forget the items waiting to be pasted"),
        HelpShortcutItem(
            group: .files, .command(.openInTerminal),
            "Open a terminal window in the selected folder, or the one you are in"),
        HelpShortcutItem(group: .files, .command(.showInFinder), "Show the selected items in a Finder window"),
        HelpShortcutItem(
            group: .files, .command(.toggleFavorite), "Add the folder to Favorites, or remove it when it is one already"
        ),
        HelpShortcutItem(
            group: .files, .command(.editTags), "Put tags on the selected items or take them off, from every tag in use"
        ),
        HelpShortcutItem(
            group: .files, .command(.removeAllTags),
            "Take every tag off the selected items, or off the file the viewer shows"),
        HelpShortcutItem(
            group: .files, .command(.tagKey1), "Add the first tag key’s tag to the selected items"),
        HelpShortcutItem(
            group: .files, .command(.tagKey2), "Add the second tag key’s tag to the selected items"),
        HelpShortcutItem(
            group: .files, .command(.tagKey3), "Add the third tag key’s tag to the selected items"),
        HelpShortcutItem(
            group: .files, .command(.tagKey4), "Add the fourth tag key’s tag to the selected items"),
        HelpShortcutItem(
            group: .files, .command(.tagKey5), "Add the fifth tag key’s tag to the selected items"),
        HelpShortcutItem(group: .files, .fixed("Esc"), "Cancel a dialog (Cmd+. also works)"),
        HelpShortcutItem(
            group: .search, .command(.focusFileSearch), "Search the folder you are in, and the folders inside it"),
        HelpShortcutItem(
            group: .search, .fixed("Down"), "Move from the search field into the results (Return also works)"),
        HelpShortcutItem(group: .search, .command(.showLastSearchResults), "Show the last results again"),
        HelpShortcutItem(
            group: .search, .command(.advancedSearch), "Open the search in a larger editor, with every condition's word"
        ),
        HelpShortcutItem(group: .search, .command(.clearSearchConditions), "Take every condition out of the search"),
        HelpShortcutItem(group: .search, .command(.revealInFolder), "Show the selected result in its folder"),
        HelpShortcutItem(group: .search, .command(.refreshOrApplySearchSort), "Run the search again"),
        HelpShortcutItem(group: .search, .fixed("Esc"), "Close the results"),
        HelpShortcutItem(group: .views, .command(.toggleFolderTree), "Show or hide the folder tree"),
        HelpShortcutItem(
            group: .views, .command(.toggleTreeFolding),
            "Fold the open folders of the tree that you haven’t used for two moves"),
        HelpShortcutItem(
            group: .views, .command(.toggleTreeShortening),
            "Show only the subfolders near your path in long folders of the tree"),
        HelpShortcutItem(
            group: .views, .command(.toggleTreePinnedParents),
            "Keep the tree’s parent folders at its top while you scroll it"),
        HelpShortcutItem(
            group: .views, .command(.toggleTreeBackButton),
            "Show a button back to your folder when the tree is scrolled away from it"),
        HelpShortcutItem(
            group: .views, .command(.toggleTreeSingleClickExpand),
            "Open or close a folder’s branch in the tree with the click that opens it"),
        HelpShortcutItem(
            group: .views, .command(.toggleTreeFavoritesApart),
            "Show Favorites and Locations in their own list above the tree, or at its top"),
        HelpShortcutItem(
            group: .views, .command(.toggleInfoPanel), "Show or hide the details of the selected item, at the right"),
        HelpShortcutItem(
            group: .views, .command(.toggleHiddenFiles),
            "Show or hide files whose names start with a dot, and other hidden items"),
        HelpShortcutItem(
            group: .views, .command(.sidecarsAsFiles), "Show a picture’s sidecar files, such as its XMP, as items"),
        HelpShortcutItem(
            group: .views, .command(.sidecarsFolded),
            "In the preview views, fold sidecar files into their pictures, which go with them"),
        HelpShortcutItem(
            group: .views, .command(.toggleFilterBar),
            "Show or hide the filter bar: names, tags, category, date, extension"),
        HelpShortcutItem(
            group: .views, .command(.togglePinFilter), "Keep the typed name as a filter in every folder"),
        HelpShortcutItem(group: .views, .command(.clearFilters), "Take every name and value off the filter bar"),
        HelpShortcutItem(
            group: .views, .command(.viewAsIcons), "View as large icons, with previews of photos and documents"),
        HelpShortcutItem(group: .views, .command(.viewAsDetails), "View as a list, with columns"),
        HelpShortcutItem(group: .views, .command(.viewAsList), "View as a compact list of names"),
        HelpShortcutItem(
            group: .views, .command(.viewAsPreviewGrid), "View as large previews in square places of one size"),
        HelpShortcutItem(
            group: .views, .command(.viewAsPreviewRows), "View as large previews in rows, each picture in its own shape"
        ),
        HelpShortcutItem(
            group: .views, .command(.togglePreviewLayout), "Switch between Preview Grid and Preview Rows"),
        HelpShortcutItem(
            group: .views, .command(.compare), "Compare the two pictures selected side by side, or one with the next"),
        HelpShortcutItem(
            group: .views, .command(.survey), "Show two to six pictures selected together, to choose among them"),
        HelpShortcutItem(group: .views, .command(.previewCaptionNone), "Show the previews without captions"),
        HelpShortcutItem(group: .views, .command(.previewCaptionName), "Show each preview’s name as its caption"),
        HelpShortcutItem(
            group: .views, .command(.previewCaptionDetails), "Show each preview’s name and its exposure or size"),
        HelpShortcutItem(group: .views, .command(.previewCaptionsUnder), "Put the previews’ captions below them"),
        HelpShortcutItem(
            group: .views, .command(.previewCaptionsOver),
            "Put the pictures’ captions on top of their foot, on a dark fade"),
        HelpShortcutItem(
            group: .views, .command(.pictureBackgroundWindow), "Show pictures on the window’s own background"),
        HelpShortcutItem(
            group: .views, .command(.pictureBackgroundNeutralGrey), "Show pictures on 18% grey, to judge them by"),
        HelpShortcutItem(group: .views, .command(.pictureBackgroundBlack), "Show pictures on black"),
        HelpShortcutItem(
            group: .views, .command(.increaseSize),
            "Bigger icons, wider columns, larger previews, or zoom in on a file shown"),
        HelpShortcutItem(
            group: .views, .command(.decreaseSize),
            "Smaller icons, narrower columns, smaller previews, or zoom out of a file"),
        HelpShortcutItem(
            group: .views, .command(.resetSize),
            "Icons, columns or previews at their default size, a file at actual size"),
        HelpShortcutItem(
            group: .views, .command(.zoomToFit), "Make the page a pane shows as wide as the pane, or fit its picture"),
        HelpShortcutItem(group: .views, .command(.groupByNone), "Show the list without groups"),
        HelpShortcutItem(group: .views, .command(.groupByName), "Group the list by the first letter of each name"),
        HelpShortcutItem(
            group: .views, .command(.groupByModified),
            "Group the list by when each item last changed: Today, Yesterday, earlier"),
        HelpShortcutItem(
            group: .views, .command(.groupByCreated),
            "Group the list by when each item was made: Today, Yesterday, earlier"),
        HelpShortcutItem(
            group: .views, .command(.groupByLastOpened), "Group the list by when each item was last opened"),
        HelpShortcutItem(
            group: .views, .command(.groupByAdded), "Group the list by when each item was put in the folder"),
        HelpShortcutItem(
            group: .views, .command(.groupByDateTaken), "Group the list by the day each photo was taken, with its count"
        ),
        HelpShortcutItem(
            group: .views, .command(.groupBySize), "Group the list by size, from Zero bytes to Over 10 GB"),
        HelpShortcutItem(
            group: .views, .command(.groupByKind), "Group the list by kind, as the Kind column names it: JPEG image…"),
        HelpShortcutItem(
            group: .views, .command(.groupByCategory), "Group the list by category: Folders, Pictures, Documents…"),
        HelpShortcutItem(group: .views, .command(.groupByTags), "Group the list by each item’s first tag"),
        HelpShortcutItem(group: .views, .command(.groupByFolder), "Group search results by the folder each one is in"),
        HelpShortcutItem(
            group: .views, .command(.reverseGroupOrder),
            "Put the groups in the reverse of their order, the sort inside unchanged"),
        HelpShortcutItem(group: .views, .command(.sortByName), "Order the list by name, numbers in counting order"),
        HelpShortcutItem(group: .views, .command(.sortByFolder), "Order search results by the folder each one is in"),
        HelpShortcutItem(group: .views, .command(.sortByModified), "Order the list by when each item last changed"),
        HelpShortcutItem(group: .views, .command(.sortByCreated), "Order the list by when each item was made"),
        HelpShortcutItem(
            group: .views, .command(.sortByLastOpened), "Order the list by when each item was last opened"),
        HelpShortcutItem(
            group: .views, .command(.sortByAdded), "Order the list by when each item was put in the folder"),
        HelpShortcutItem(
            group: .views, .command(.sortByDateTaken),
            "Order the list by when each photo was taken, other files by when they were made"),
        HelpShortcutItem(group: .views, .command(.sortBySize), "Order the list by size"),
        HelpShortcutItem(group: .views, .command(.sortByKind), "Order the list by kind, as the Kind column names it"),
        HelpShortcutItem(
            group: .views, .command(.sortByCategory), "Order the list by category: Pictures, Source Code and the rest"),
        HelpShortcutItem(group: .views, .command(.sortByTags), "Order the list by the names of each item’s tags"),
        HelpShortcutItem(
            group: .views, .command(.toggleFoldersFirst), "List the folders before the files, or among them"),
        HelpShortcutItem(
            group: .views, .command(.showFolderColumn), "Show or hide the Folder column of search results in List view"),
        HelpShortcutItem(
            group: .views, .command(.showModifiedColumn), "Show or hide the Date Modified column in List view"),
        HelpShortcutItem(
            group: .views, .command(.showCreatedColumn), "Show or hide the Date Created column in List view"),
        HelpShortcutItem(
            group: .views, .command(.showLastOpenedColumn), "Show or hide the Date Last Opened column in List view"),
        HelpShortcutItem(group: .views, .command(.showAddedColumn), "Show or hide the Date Added column in List view"),
        HelpShortcutItem(
            group: .views, .command(.showDateTakenColumn), "Show or hide the Date Taken column in List view"),
        HelpShortcutItem(group: .views, .command(.showSizeColumn), "Show or hide the Size column in List view"),
        HelpShortcutItem(group: .views, .command(.showKindColumn), "Show or hide the Kind column in List view"),
        HelpShortcutItem(
            group: .views, .command(.showCategoryColumn), "Show or hide the Category column in List view"),
        HelpShortcutItem(group: .views, .command(.showTagsColumn), "Show or hide the Tags column in List view"),
        HelpShortcutItem(
            group: .views, .command(.showPermissionsColumn), "Show or hide the Permissions column in List view"),
        HelpShortcutItem(
            group: .views, .command(.rememberFolderView), "Keep this folder’s view, order, columns and size as they are"
        ),
        HelpShortcutItem(
            group: .views, .command(.updateFolderView), "Save the changes made to the folder’s view on screen"),
        HelpShortcutItem(
            group: .views, .command(.revertFolderView), "Drop the unsaved changes and show the folder’s saved view"),
        HelpShortcutItem(
            group: .views, .command(.folderViewOptions), "Choose what the folder’s view keeps, and its folders inside"),
        HelpShortcutItem(
            group: .views, .command(.resetFolderView),
            "Forget this folder’s own view; it shows the one above or the pane’s"),
        HelpShortcutItem(
            group: .views, .command(.manageFolderViews),
            "List every folder with a view of its own in the Folder Views window"),
        HelpShortcutItem(group: .views, .command(.fullScreen), "Enter or leave full screen"),
        HelpShortcutItem(group: .views, .command(.minimize), "Minimize the window into the Dock"),
        HelpShortcutItem(group: .views, .command(.hide), "Hide File Trail’s windows until you come back to it"),
        HelpShortcutItem(group: .views, .command(.hideOthers), "Hide other apps"),
        HelpShortcutItem(group: .views, .command(.customizeToolbar), "Add, remove or move the toolbar’s buttons"),
        HelpShortcutItem(
            group: .views, .command(.showCommandPalette), "Find any command by its name, and run it"),
        HelpShortcutItem(group: .views, .command(.settings), "Change File Trail’s settings and keyboard shortcuts"),
        HelpShortcutItem(group: .views, .command(.openHelp), "Open File Trail’s guide on the web, with pictures"),
        HelpShortcutItem(group: .views, .command(.openKeyboardShortcuts), "List every keyboard shortcut, in Help"),
        HelpShortcutItem(group: .views, .command(.quit), "Close every window and quit File Trail"),
        HelpShortcutItem(group: .views, .fixed("Esc"), "Clear the search in Help"),
    ]
}
