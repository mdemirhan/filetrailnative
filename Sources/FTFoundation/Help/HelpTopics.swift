// The Help window's topics, in the order its sidebar lists them, as the guide on the web orders its guides: a short
// line for each thing, the keys it has now, and each section's place in the guide (`guide`).

extension HelpContent {
    public static let topics: [HelpTopic] = [
        HelpTopic(
            id: .navigation, title: "Getting around",
            intro: "Move between folders with the folder tree, the list and the path bar under it.",
            sections: [
                HelpSection(
                    title: "Folders", guide: "getting-started.html#the-window-at-a-glance",
                    rows: [
                        HelpRow(
                            label: "Folder tree",
                            description:
                                "Click a folder to open it. Its arrow shows its subfolders without leaving the folder you are in, and a double-click opens the folder and shows them, or hides them if they are showing."
                        ),
                        HelpRow(
                            label: "File list",
                            description:
                                "Double-click a folder to open it. Back and Forward retrace your steps: hold either button for the folders it leads to."
                        ),
                        HelpRow(
                            label: "Go to Folder",
                            description:
                                "{openLocationSheet} finds a folder you have opened, or a favorite, from a few letters of its name. Start with `/` or `~` to type a path; Tab completes it."
                        ),
                        HelpRow(
                            label: "Path bar",
                            description:
                                "Click a folder in it to go there, click a › for the folders beside it, or double-click the bar to type a path."
                        ),
                        HelpRow(
                            label: "Favorites",
                            description:
                                "Right-click a folder and choose Add to Favorites, or use {toggleFavorite}. Drag favorites to reorder them; right-click one for Change Icon…."
                        ),
                        HelpRow(
                            label: "Disks",
                            description:
                                "Disks, disk images and servers appear under Locations. Click ⏏ beside one, or use {ejectVolume}, before you disconnect it."
                        ),
                        HelpRow(
                            label: "Tree root",
                            description:
                                "{rootTreeAtSelection} makes a folder the top of the tree; {goHomeRootTree} goes home and puts the tree back."
                        ),
                    ]
                ),
                HelpSection(
                    title: "The folder tree’s options", guide: "views.html#the-folder-tree",
                    rows: [
                        HelpRow(
                            label: "Fold Folders You’ve Left",
                            description:
                                "An open folder you haven’t been in for two moves folds into one row, with a trail back to where you were inside it."
                        ),
                        HelpRow(
                            label: "Shorten Long Folders",
                            description:
                                "A folder with many subfolders on your way shows the two on each side of your path; the rest wait behind a “14 more” row."
                        ),
                        HelpRow(
                            label: "Show where you are",
                            description:
                                "Pin Parent Folders While Scrolling keeps the folders above at the top; Button Back to Your Folder points back when your folder scrolls away."
                        ),
                        HelpRow(
                            label: "Nothing moves under the pointer",
                            description:
                                "The tree folds and shortens nothing while the pointer is on it, and tidies once you leave it."
                        ),
                        HelpRow(
                            label: "Where they are",
                            description:
                                "The bar under the folder tree, View ▸ Folder Tree, or the toolbar’s Folder Tree Options button."
                        ),
                    ]
                ),
                HelpSection(
                    title: "Keyboard", guide: "getting-started.html#the-keys-worth-learning-first",
                    rows: [
                        HelpRow(
                            label: "Arrow keys",
                            description: "Move the selection. In the tree, ← and → close and open folders."),
                        HelpRow(
                            label: "Type in the list",
                            description:
                                "Narrows the folder to the names with those letters in order; choose Contains in the filter bar for letters side by side. Esc shows everything again, and {focusFileSearch} searches the subfolders for it."
                        ),
                        HelpRow(
                            label: "Type in the folder tree",
                            description:
                                "Narrows the tree the same way. Space opens the folder and keeps the filter, Return goes there and ends it."
                        ),
                        HelpRow(label: "Tab", description: "Moves the keyboard between the folder tree and the panes."),
                        HelpRow(
                            label: "Command palette",
                            description:
                                "{showCommandPalette} finds any command by name, with its keys and its place in the menus."
                        ),
                    ]
                ),
            ]),
        HelpTopic(
            id: .search, title: "Finding files",
            intro:
                "Search the folder you are in and every folder inside it as you type, or narrow what is on screen. Return or ↓ moves into the results, and Esc shows the folder again.",
            sections: [
                HelpSection(
                    title: "Plain Text", guide: "finding-files.html#search",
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
                    title: "Glob patterns", guide: "finding-files.html#search",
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
                    title: "Regex patterns", guide: "finding-files.html#search",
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
                    title: "Upper and lower case, and accents", guide: "finding-files.html#search",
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
                    title: "Conditions", guide: "finding-files.html#conditions",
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
                    title: "Matching the full path", guide: "finding-files.html#search",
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
                    title: "Options", guide: "finding-files.html#search",
                    rows: [
                        HelpRow(label: "Match", description: "Name, or Full Path from the top of the disk."),
                        HelpRow(
                            label: "Match As",
                            description: "Plain Text, a Glob or a Regex pattern. Conditions read the same in all three."
                        ),
                        HelpRow(label: "Search Subfolders", description: "Also look in the folders below this one."),
                        HelpRow(
                            label: "Hidden files", description: "Found when the list shows them ({toggleHiddenFiles})."),
                        HelpRow(label: "Skip .git Folders", description: "Keeps Git’s own files out of the results."),
                    ]
                ),
                HelpSection(
                    title: "Results", guide: "finding-files.html#search",
                    rows: [
                        HelpRow(
                            label: "Search elsewhere",
                            description:
                                "The bar above the results switches to Home, the disk the folder is on, or the startup disk."
                        ),
                        HelpRow(
                            label: "Filter",
                            description:
                                "The Filter field narrows the results by name or folder without searching again."),
                        HelpRow(
                            label: "Open",
                            description:
                                "Opening a folder in the results goes there and ends the search; {showLastSearchResults} brings them back."
                        ),
                        HelpRow(
                            label: "After changes",
                            description:
                                "Results hold still: what you move or delete leaves, and what you rename stays. Search Again in the note, or {refreshOrApplySearchSort}, searches again."
                        ),
                        HelpRow(
                            label: "Limits",
                            description:
                                "Search stops at \(FormatLocale.count(SearchLimits.resultLimit)) results. What you have no permission to read is passed over."
                        ),
                    ]
                ),
                HelpSection(
                    title: "Narrowing the folder", guide: "finding-files.html#the-filter-bar",
                    rows: [
                        HelpRow(
                            label: "Filter Bar",
                            description:
                                "{toggleFilterBar} narrows the folder by tags, rating, category, date or extension; its choices follow you from folder to folder."
                        ),
                        HelpRow(
                            label: "Keep a name",
                            description:
                                "{togglePinFilter}, the + beside a name you typed, keeps it as a filter in every folder."
                        ),
                    ]
                ),
            ]),
        HelpTopic(
            id: .files, title: "Copying and moving",
            intro: "Copy, cut and paste files, gather them from several folders, and undo any of it.",
            sections: [
                HelpSection(
                    title: "Copy, cut and paste", guide: "copy-and-move.html#cut-copy-and-paste",
                    rows: [
                        HelpRow(
                            label: "Copy, cut, paste",
                            description:
                                "Paste and New Folder go into the folder on screen; right-click another folder to paste into it. The clipboard for files is File Trail’s own: drag files to other apps."
                        ),
                        HelpRow(
                            label: "Gather from several folders",
                            description:
                                "{addToCopied} and {addToCut} add to the clipboard instead of starting over. One paste then copies and moves everything, and one Undo takes it back."
                        ),
                        HelpRow(
                            label: "Move instead of copy",
                            description: "{moveItemsHere} moves everything on the clipboard here, copied items too."),
                        HelpRow(
                            label: "What was copied",
                            description:
                                "Copied and cut items keep a mark. The toolbar’s Clipboard button, or {showClipboard}, lists them to switch, take off or clear."
                        ),
                        HelpRow(
                            label: "From the folder tree",
                            description:
                                "With the tree active, Copy and Cut take the folder it is on, never the list’s selection."
                        ),
                    ]
                ),
                HelpSection(
                    title: "Moving", guide: "copy-and-move.html#between-two-panes",
                    rows: [
                        HelpRow(
                            label: "Two panes",
                            description:
                                "{copyToOtherPane} copies the selection into the other pane’s folder, and {moveToOtherPane} moves it there."
                        ),
                        HelpRow(
                            label: "Move to a folder",
                            description:
                                "{moveSelection} asks where: type a few letters of a folder’s name. A folder that doesn’t exist yet is made on the way."
                        ),
                        HelpRow(
                            label: "Drag",
                            description:
                                "Drag onto a folder to move items there, or to copy them to another disk. Option copies and Command moves; rest on a folder to open it."
                        ),
                        HelpRow(
                            label: "With other apps",
                            description:
                                "Drag in from Finder, and out to Finder, the Dock, an email or the desktop, by Finder’s rules."
                        ),
                    ]
                ),
                HelpSection(
                    title: "To and from other apps", guide: "copy-and-move.html#with-other-apps",
                    rows: [
                        HelpRow(
                            label: "Image or text as a file",
                            description:
                                "{pasteAsFile} saves an image or text copied in another app as a new file in the folder on screen."
                        ),
                        HelpRow(
                            label: "A file’s image or text",
                            description:
                                "{copyContents} puts the selected file’s picture or text on the Mac’s clipboard, to paste in another app."
                        ),
                        HelpRow(label: "Paths", description: "{copyPath} copies the selected items’ paths as text."),
                        HelpRow(
                            label: "Sharing",
                            description: "{shareSelection} opens the share menu: AirDrop, Mail, Messages and more."),
                    ]
                ),
                HelpSection(
                    title: "Same name", guide: "copy-and-move.html#when-names-collide",
                    rows: [
                        HelpRow(
                            label: "Same name",
                            description:
                                "For each item already there choose Skip, Keep Both or Replace, and Merge for a folder; or for all of them, Skip, Keep All, Replace or Add Missing."
                        ),
                        HelpRow(
                            label: "Replace Older",
                            description:
                                "Merges folders and replaces only the files that are newer, to bring a copy up to date. Not offered on FAT disks such as most USB sticks."
                        ),
                        HelpRow(label: "Nothing is lost", description: "Replaced items go to the Trash."),
                    ]
                ),
                HelpSection(
                    title: "Undo and Redo", guide: "copy-and-move.html#undo-and-what-keeps-your-files-safe",
                    rows: [
                        HelpRow(
                            label: "Undo",
                            description:
                                "{undo} takes back the last change to your files, then the one before, and Edit ▸ Undo names it. {redo} does it again."
                        ),
                        HelpRow(
                            label: "What you can undo",
                            description:
                                "Renames, moves on one disk, Move to Trash, New Folder, copies, Duplicate, Paste as File, Convert Images, Compress, Extract, Replace and Merge, tags, and permissions."
                        ),
                        HelpRow(
                            label: "Nothing is deleted",
                            description: "What Undo takes away goes to the Trash, so Redo or the Trash brings it back."),
                        HelpRow(
                            label: "What can’t be undone",
                            description:
                                "Moves to another disk, Delete Immediately and Empty Trash. Undo says so, and goes on to what you did before."
                        ),
                        HelpRow(
                            label: "If something changed",
                            description:
                                "Undo checks first, asks before moving an item you edited to the Trash, and never puts anything in another item’s place."
                        ),
                        HelpRow(
                            label: "When you quit",
                            description:
                                "File Trail remembers what you did while it is open; after a relaunch there is nothing to undo."
                        ),
                    ]
                ),
                HelpSection(
                    title: "Trash, aliases and tags", guide: "copy-and-move.html#everyday-file-commands",
                    rows: [
                        HelpRow(
                            label: "Move to Trash",
                            description:
                                "{trashSelection} moves the selection to the Trash, and {undo} puts it back. To bring back something older, drag it out of the Trash."
                        ),
                        HelpRow(
                            label: "The Trash",
                            description:
                                "The Empty button at its top empties it, after asking; {deleteImmediately} deletes items there for good."
                        ),
                        HelpRow(
                            label: "Aliases",
                            description:
                                "{makeAlias} makes an alias beside each item; {showOriginal} selects its original."),
                        HelpRow(
                            label: "Tags",
                            description:
                                "Right-click for Finder’s colors, or choose Tags… ({editTags}) for any tag. The tag keys, {tagKey1} to {tagKey5}, put a tag on with one key; Settings → Shortcuts → Tags changes them."
                        ),
                    ]
                ),
            ]),
        HelpTopic(
            id: .tabs, title: "Tabs and panes",
            intro: "Work in several folders at once, and bring back a layout with a key.",
            sections: [
                HelpSection(
                    title: "Tabs", guide: "tabs.html#tabs",
                    rows: [
                        HelpRow(
                            label: "New tab",
                            description:
                                "{newTab} opens a tab on the folder you are in, up to \(AppPreferenceLimits.openTabsLimit) in a window."
                        ),
                        HelpRow(label: "Open in New Tab", description: "Right-click a folder, or ⌘-double-click it."),
                        HelpRow(
                            label: "Each tab",
                            description:
                                "Keeps its own folder, history, folder tree, view, order and search; a search keeps running in the background."
                        ),
                        HelpRow(
                            label: "Moving between tabs",
                            description:
                                "{selectNextTab} and {selectPreviousTab}. Drag a tab out of the window for a window of its own."
                        ),
                        HelpRow(
                            label: "Closing",
                            description:
                                "{closePane} closes the tab, or the pane you are in when it has two; {closeTab} closes both. {reopenClosedTab} brings it back as it was."
                        ),
                    ]
                ),
                HelpSection(
                    title: "Two panes", guide: "tabs.html#two-panes",
                    rows: [
                        HelpRow(
                            label: "Two Panes",
                            description:
                                "{toggleTwoPanes} shows a second pane, with its own folder, history, view and search; {duplicatePane} opens a copy of yours."
                        ),
                        HelpRow(
                            label: "Moving between panes",
                            description:
                                "Tab goes from the tree to the left pane and the right one. {swapPanes} swaps them."),
                        HelpRow(
                            label: "Open in the other pane",
                            description:
                                "{openSelectionInOtherPane} opens the selected folder there, as Option-click on a folder in the tree does, or shows the selected file in its Viewer."
                        ),
                    ]
                ),
                HelpSection(
                    title: "Windows", guide: "tabs.html#tabs",
                    rows: [
                        HelpRow(
                            label: "New window", description: "{newWindow} opens a window on the folder you are in."),
                        HelpRow(
                            label: "Moving tabs",
                            description:
                                "Window ▸ Move Tab to New Window gives a tab a window of its own; Window ▸ Merge All Windows brings them back together."
                        ),
                        HelpRow(
                            label: "Closing",
                            description: "{closeWindow} closes the window; File Trail stays open, as Finder does."),
                        HelpRow(
                            label: "Next launch",
                            description:
                                "File Trail reopens your windows, tabs and panes; Settings → General → Reopen the last folder and tabs turns that off."
                        ),
                    ],
                    note:
                        "Only one copy, move or delete runs at a time, in all the windows together; the rest of File Trail stays free to use."
                ),
                HelpSection(
                    title: "Saved views", guide: "tabs.html#save-a-layout-bring-it-back-with-a-key",
                    rows: [
                        HelpRow(
                            label: "Tab views",
                            description:
                                "Layout ▸ Save Tab View… keeps what you tick of this tab by name. Apply it from Layout, or with {applyTabView1} to {applyTabView5}."
                        ),
                        HelpRow(
                            label: "Window views",
                            description:
                                "Layout ▸ Save Window View… keeps a window of tabs. Layout opens it in a new window, or with Option in place of this one."
                        ),
                        HelpRow(
                            label: "The Views window",
                            description:
                                "Layout ▸ Manage Tab Views… lists folder, tab and window views, to reorder, rename, edit or remove them."
                        ),
                    ]
                ),
            ]),
        HelpTopic(
            id: .views, title: "Views",
            intro: "Choose how a folder looks, and give a folder a view of its own.",
            sections: [
                HelpSection(
                    title: "The six views", guide: "views.html#five-views",
                    rows: [
                        HelpRow(
                            label: "The views",
                            description:
                                "{viewAsIcons} Icons, {viewAsDetails} List, {viewAsList} Compact List, {viewAsPreviewGrid} Preview Grid, {viewAsPreviewRows} Preview Rows and {viewAsViewer} Viewer, the selected file large over a strip of the folder. The first five each keep their own size and captions."
                        ),
                        HelpRow(
                            label: "Size",
                            description:
                                "The slider in the status bar, {increaseSize} and {decreaseSize}, or a pinch; {resetSize} goes back to the default. Each pane keeps its own."
                        ),
                        HelpRow(
                            label: "Columns in List view",
                            description:
                                "Right-click a column heading to choose the columns, and drag a heading to move its column."
                        ),
                        HelpRow(
                            label: "Sort",
                            description:
                                "The sort button, View ▸ Sort By, or a click on a column heading; the same order again reverses it."
                        ),
                        HelpRow(
                            label: "Groups",
                            description:
                                "View ▸ Group By groups by name, a date, size, kind, category or tag; Date Taken by the day each photo was taken."
                        ),
                        HelpRow(
                            label: "Hidden files",
                            description: "{toggleHiddenFiles} shows them, faded, in the tab on screen."),
                    ]
                ),
                HelpSection(
                    title: "Pictures", guide: "views.html#captions-on-pictures",
                    rows: [
                        HelpRow(
                            label: "Captions",
                            description:
                                "In Preview Grid and Preview Rows, View ▸ Captions shows nothing, the name, or the name and the exposure, below each picture or on it."
                        ),
                        HelpRow(
                            label: "Background",
                            description:
                                "View ▸ Background Behind Pictures: the window’s, a neutral grey, or black. The Viewer has its "
                                + "own, a look with Space too."
                        ),
                        HelpRow(
                            label: "Marks",
                            description:
                                "Tags show as dots, and stars from Lightroom and other apps at a picture’s bottom left. Settings → Previews can show its format."
                        ),
                        HelpRow(
                            label: "Sidecar files",
                            description:
                                "View ▸ Sidecar Files ▸ Fold into Pictures hides XMP and other sidecars and marks their pictures; they go wherever the picture goes."
                        ),
                    ]
                ),
                HelpSection(
                    title: "Folder views", guide: "views.html#a-view-for-each-folder",
                    rows: [
                        HelpRow(
                            label: "A view of its own",
                            description:
                                "{folderViewOptions} gives a folder its own view, order, columns, size and Viewer look; Apply to "
                                + "Subfolders, the folders inside too."
                        ),
                        HelpRow(
                            label: "Save and Revert",
                            description:
                                "A change shows at once and is kept with Save ({updateFolderView}); Revert ({revertFolderView}) drops it."
                        ),
                        HelpRow(
                            label: "Manage",
                            description: "Layout ▸ Manage Folder Views… lists every folder with a view of its own."),
                    ]
                ),
                HelpSection(
                    title: "Look", guide: "keys.html#look-and-feel",
                    rows: [
                        HelpRow(label: "Full screen", description: "⌃⌘F, or the window’s green button."),
                        HelpRow(
                            label: "Light, Dark, accent",
                            description: "Settings → General → Appearance. Auto follows macOS, and Help follows it too."
                        ),
                        HelpRow(
                            label: "Toolbar",
                            description:
                                "View ▸ Customize Toolbar…, or right-click the toolbar, and drag buttons in, out and along it."
                        ),
                        HelpRow(
                            label: "Dates",
                            description:
                                "Recent dates read as you would say them; rest the pointer on one for the full date and time."
                        ),
                        HelpRow(
                            label: "Permissions",
                            description: "The Permissions column shows `644`; rest the pointer on it for `rw-r--r--`."),
                    ]
                ),
            ]),
        HelpTopic(
            id: .photos, title: "Photos",
            intro: "Look through photos and RAW files at full speed, check them with one key, and choose the best.",
            sections: [
                HelpSection(
                    title: "Looking", guide: "photos.html#open-a-photo",
                    rows: [
                        HelpRow(
                            label: "Open",
                            description:
                                "{viewFile} shows the selected photo in the Viewer, a view of the folder; ← and → select the next or the previous one, and Esc goes back to the view before."
                        ),
                        HelpRow(
                            label: "RAW files",
                            description:
                                "The camera’s JPEG shows at once, then the RAW; {viewerRawPreview} switches between them."
                        ),
                        HelpRow(
                            label: "RAW edits",
                            description:
                                "Use Saved Edits shows a RAW with its Lightroom or Capture One edits; Auto-Adjust adjusts the rest. In the Picture menu."
                        ),
                        HelpRow(
                            label: "Filmstrip",
                            description: "{viewerFilmstrip} shows the folder’s files in a strip under the picture."),
                    ]
                ),
                HelpSection(
                    title: "Checking", guide: "photos.html#check-a-shot-with-one-key",
                    rows: [
                        HelpRow(
                            label: "Zoom the picture",
                            description:
                                "{viewerZoom} zooms the picture to the zoom you last chose, where you last zoomed, or to the area you drew, and back to fit. A double-click zooms there, Shift-double-click to 100%; hold the mouse down for a loupe. {viewerZoomActual} goes to 100%."
                        ),
                        HelpRow(
                            label: "Faces",
                            description:
                                "{viewerZoomToFace} zooms the picture to the next face’s eyes, and {viewerZoomToPreviousFace} to the one before; a picture with no face, to its subjects."
                        ),
                        HelpRow(
                            label: "Histogram and exposure",
                            description:
                                "{viewerHistogram} shows the histogram; {viewerExposureWarnings} marks blown highlights in red and blocked shadows in blue."
                        ),
                        HelpRow(label: "Focus", description: "{viewerFocusPeaking} marks the edges in focus in green."),
                        HelpRow(
                            label: "Focus point",
                            description:
                                "{viewerFocusPoint} marks where the camera focused, as Sony ARW and JPEG, Canon CR2 and JPEG, and iPhone files record it; {viewerZoomToFocusPoint} zooms there."
                        ),
                        HelpRow(
                            label: "Scores",
                            description:
                                "{viewerScores} scores the pictures shown: how sharp each is where it matters, its faces with closed eyes in orange, and its quality."
                        ),
                        HelpRow(
                            label: "Info",
                            description: "{viewerInfo} shows the camera, lens, exposure and time over the picture."),
                        HelpRow(
                            label: "Pointer tools",
                            description:
                                "One at a time: {viewerZoomTool} zooms with a click, {viewerSelectArea} draws an area that Copy copies at the picture’s own pixels ({selectAll} draws it over the whole picture; a double-click inside it zooms to it), and {viewerLiveText} selects the text in the picture."
                        ),
                        HelpRow(
                            label: "Live Text",
                            description:
                                "{viewerLiveText} finds the text in the picture, to select, all of it with {selectAll}, and copy, and its dates, addresses, numbers and links to click."
                        ),
                        HelpRow(
                            label: "Turn",
                            description: "{viewerRotateRight} and {viewerRotateLeft} turn it on screen only."),
                        HelpRow(
                            label: "Navigator",
                            description:
                                "Zoomed into a picture, the small view at its top left shows where you are: drag its mark to move."
                        ),
                    ]
                ),
                HelpSection(
                    title: "Comparing", guide: "photos.html#compare-two-shots",
                    rows: [
                        HelpRow(
                            label: "Compare",
                            description:
                                "{viewerCompare} keeps this picture as the select on the left and steps through candidates on the right, zoomed and moved together. From any other view, {compare} shows the Viewer in Compare."
                        ),
                        HelpRow(
                            label: "Choose the better one",
                            description:
                                "{viewerMakeSelect} makes the candidate the select and moves on; {viewerSwapCompare} swaps the two."
                        ),
                        HelpRow(
                            label: "Sync Pictures",
                            description:
                                "With {viewerSyncPictures} on, zooming or moving one picture shown together moves the others too; Option does the other way for one click or drag."
                        ),
                        HelpRow(
                            label: "Several at once",
                            description:
                                "The Viewer shows everything selected side by side, up to twelve. A click or the arrows choose one, and Delete takes it out of the selection; {viewerExtendSelectionRight} adds the next file."
                        ),
                    ]
                ),
                HelpSection(
                    title: "Culling", guide: "photos.html#culling",
                    rows: [
                        HelpRow(
                            label: "Tag keys",
                            description:
                                "{tagKey1} to {tagKey5} put a tag on with one press. Settings → Shortcuts → Tags changes them, and gives each a key for the viewer alone."
                        ),
                        HelpRow(
                            label: "On to the next",
                            description:
                                "Turn on Show Next File After a Tag Key in the viewer’s ⋯ menu to go through a shoot one key a photo."
                        ),
                        HelpRow(
                            label: "Ratings",
                            description:
                                "Stars and rejections from Lightroom and other apps show on the pictures, and the Filter Bar’s Rating narrows by them. File Trail never changes them."
                        ),
                        HelpRow(
                            label: "Rejects",
                            description:
                                "{trashSelection} moves the picture shown to the Trash, and the next one shows."),
                        HelpRow(
                            label: "Your keys",
                            description:
                                "The viewer’s keys work while it has the keyboard; Settings → Shortcuts → Viewer changes them."
                        ),
                    ]
                ),
            ]),
        HelpTopic(
            id: .reading, title: "Reading files",
            intro: "Read code, Markdown, PDFs, documents and media right in the pane.",
            sections: [
                HelpSection(
                    title: "The viewer", guide: "reading.html#open-a-file-in-the-pane",
                    rows: [
                        HelpRow(
                            label: "Open in Viewer",
                            description:
                                "{viewFile} shows the selected file in the Viewer, a view of the folder; ← and → select the next or the previous one, and Esc goes back to the view before. Settings → Shortcuts can give Space to Quick Look."
                        ),
                        HelpRow(
                            label: "Quick Look",
                            description: "{quickLookSelection} previews the selected item without opening it."),
                        HelpRow(
                            label: "Several selected",
                            description:
                                "The viewer shows them together, the arrows moving through them, “3 of 12 selected”."),
                        HelpRow(
                            label: "The bar",
                            description:
                                "Read or Edit, Save, Follow and its ⋯ menu; right-click the bar to choose its buttons."),
                        HelpRow(
                            label: "Cards",
                            description:
                                "An app, installer, disk image, archive or link shows a card with one button: Open, Mount, Extract or Show Original."
                        ),
                        HelpRow(
                            label: "The file’s commands",
                            description:
                                "In the Viewer, Rename, Duplicate, tags, Copy Path, Share and Move to Trash act on what is selected, as in a list, however many show."
                        ),
                    ]
                ),
                HelpSection(
                    title: "Text and code", guide: "reading.html#code-and-text",
                    rows: [
                        HelpRow(
                            label: "Edit",
                            description:
                                "Switch to Edit in the bar; {saveViewerFile} saves, and File Trail asks before leaving unsaved changes."
                        ),
                        HelpRow(label: "Find", description: "{focusFileSearch} finds text in the file shown."),
                        HelpRow(
                            label: "In your editor",
                            description: "{editSelection} opens it in your text editor, chosen in Settings → Files."),
                        HelpRow(
                            label: "Follow",
                            description:
                                "{openSelectionInOtherPane} shows the file in the other pane’s Viewer; with Follow on in its bar, it shows what this pane selects."
                        ),
                        HelpRow(
                            label: "Markdown",
                            description:
                                "Shows rendered, its links working. Return edits at the line you are reading, and Esc goes back; pictures on the web aren’t fetched."
                        ),
                    ]
                ),
                HelpSection(
                    title: "PDFs, documents and media", guide: "reading.html#pdfs-office-files-and-media",
                    rows: [
                        HelpRow(
                            label: "Pages",
                            description:
                                "The page keys and ↑ and ↓ go through the pages or slides; {goToPage} goes to one by its number."
                        ),
                        HelpRow(
                            label: "Zoom a document",
                            description:
                                "{increaseSize}, {decreaseSize} and {resetSize}; {zoomToFit} makes a page as wide as the pane. The next file opens at the same zoom."
                        ),
                        HelpRow(
                            label: "Select and copy",
                            description: "Text can be selected and copied from PDFs, Word files and spreadsheets."),
                        HelpRow(
                            label: "Movies and sounds",
                            description:
                                "Space plays and pauses; Option-← and Option-→ go five seconds back and forward."),
                    ]
                ),
                HelpSection(
                    title: "Opening", guide: "reading.html#everything-else",
                    rows: [
                        HelpRow(
                            label: "Double-click a file",
                            description:
                                "Opens it in its app or in the viewer, as Settings → Files → Opening Files chooses; Option-double-click does the other once."
                        ),
                        HelpRow(
                            label: "Open With",
                            description:
                                "Right-click an item for the apps that can open it; hold Option for Always Open With."),
                        HelpRow(
                            label: "Open in Terminal",
                            description:
                                "{openInTerminal} opens a terminal in the selected folder, or the one you are in."),
                    ]
                ),
            ]),
        HelpTopic(
            id: .renaming, title: "Rename and convert",
            intro: "Rename one file or many, convert images, and make and open archives.",
            sections: [
                HelpSection(
                    title: "Renaming", guide: "renaming.html#rename-one-item",
                    rows: [
                        HelpRow(
                            label: "Rename",
                            description:
                                "{renameSelection} renames the selected item. Settings → Files can make Return rename."),
                        HelpRow(
                            label: "Several at once",
                            description:
                                "With several selected, the Rename sheet replaces or adds text, numbers or dates them, or changes their case, showing every new name first. Settings can be saved as presets."
                        ),
                    ]
                ),
                HelpSection(
                    title: "Converting images", guide: "renaming.html#convert-images",
                    rows: [
                        HelpRow(
                            label: "Convert Images",
                            description:
                                "{convertImages} makes copies in JPEG, HEIC, PNG, TIFF or AVIF, beside the originals or in a folder you choose. The originals stay as they are."
                        ),
                        HelpRow(
                            label: "Size and metadata",
                            description:
                                "Fit a longest side, a percentage or a size of your own, never larger; keep the camera’s details, with or without the place."
                        ),
                    ]
                ),
                HelpSection(
                    title: "Archives", guide: "renaming.html#compress-and-extract",
                    rows: [
                        HelpRow(
                            label: "Compress",
                            description: "{compressSelection} makes a zip beside the selection, as Finder does."),
                        HelpRow(
                            label: "Extract",
                            description:
                                "Double-click an archive, or {extractSelection}: zip, tar, 7z, RAR, xar and more come apart beside it, and nothing is replaced."
                        ),
                        HelpRow(
                            label: "Extract To",
                            description: "{extractSelectionTo} takes it apart in a folder you choose."),
                        HelpRow(
                            label: "Passwords",
                            description: "An archive with a password opens in Archive Utility instead."),
                    ],
                    note: "Undo moves what was made to the Trash."
                ),
                HelpSection(
                    title: "New files", guide: "renaming.html#new-files-and-templates",
                    rows: [
                        HelpRow(
                            label: "New File",
                            description:
                                "{newTextFile} makes an empty text file; File ▸ New File also lists your templates."),
                        HelpRow(
                            label: "Templates",
                            description:
                                "{saveAsTemplate} adds the selected files to them, and {openTemplatesFolder} shows them."
                        ),
                        HelpRow(
                            label: "New Folder",
                            description:
                                "{newFolder} makes a folder; {newFolderWithSelection} puts the selection in one."),
                    ]
                ),
            ]),
        HelpTopic(
            id: .sizes, title: "Sizes and info",
            intro: "Measure folders, see where the space went, and read everything a file can tell you.",
            sections: [
                HelpSection(
                    title: "Folder sizes", guide: "sizes.html#folder-sizes",
                    rows: [
                        HelpRow(
                            label: "Calculate",
                            description:
                                "{calculateSize}, or Calculate size in the status bar, measures the selected folders and every folder inside them."
                        ),
                        HelpRow(
                            label: "By themselves",
                            description:
                                "With the Info panel open, folders in your home folder are measured when you select them; Settings → General turns that off."
                        ),
                        HelpRow(
                            label: "Measure again",
                            description:
                                "A measured size has a refresh button, and Stop stops a measurement. The size stays until the new one is ready."
                        ),
                        HelpRow(
                            label: "Free space",
                            description:
                                "The status bar says the room left at a disk’s top folder, or everywhere with Show available space in every folder."
                        ),
                        HelpRow(
                            label: "What takes the space",
                            description: "Sort List view by Size: each row gets a bar for its share."),
                        HelpRow(
                            label: "What’s running",
                            description:
                                "The ring at the end of the toolbar’s title fills while files are copied, moved, deleted or measured; click it for each task and Stop."
                        ),
                    ]
                ),
                HelpSection(
                    title: "The Info panel", guide: "sizes.html#the-info-panel",
                    rows: [
                        HelpRow(
                            label: "Info panel",
                            description: "{toggleInfoPanel} shows everything the selection has, in sections that fold."),
                        HelpRow(
                            label: "Photos",
                            description:
                                "Camera, lens, exposure and place; Rating & Keywords from Lightroom and others; All Metadata… lists every field."
                        ),
                        HelpRow(
                            label: "Copy a value", description: "Right-click a row’s title to copy its value whole."),
                        HelpRow(
                            label: "A window of its own",
                            description: "The button beside its close button puts the panel in a window of its own."),
                    ]
                ),
                HelpSection(
                    title: "Permissions", guide: "sizes.html#permissions-locked-and-hidden",
                    rows: [
                        HelpRow(
                            label: "Edit permissions",
                            description:
                                "Edit… beside Sharing & Permissions changes Read, Write and Run, the mode, Locked and Hidden, for one item or many; one Undo puts it back."
                        )
                    ]
                ),
            ]),
        HelpTopic(
            id: .shortcuts, title: "Keyboard shortcuts",
            intro:
                "Every shortcut, grouped by what it is for, with the keys you gave. View ▸ Command Palette… runs any command by name, and Settings → Shortcuts changes the keys.",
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
            group: .reading, .command(.goToPage), "Go to a page of the PDF, or a slide, a pane shows, by its number"),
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
        HelpShortcutItem(group: .tabs, .command(.newWindow), "Open a new window on the folder you are in"),
        HelpShortcutItem(group: .tabs, .command(.newTab), "Open a new tab on the folder you are in"),
        HelpShortcutItem(group: .tabs, .command(.openSelectionInNewTab), "Open the selected folder in a new tab"),
        HelpShortcutItem(
            group: .tabs, .command(.openSelectionInNewWindow), "Open the selected folder in a new window"),
        HelpShortcutItem(group: .tabs, .command(.moveTabToNewWindow), "Move the tab to a window of its own"),
        HelpShortcutItem(group: .tabs, .command(.mergeAllWindows), "Bring every window’s tabs into this window"),
        HelpShortcutItem(
            group: .tabs, .command(.saveTabView), "Save what you check of this tab by name, to apply to a tab"),
        HelpShortcutItem(group: .tabs, .command(.applyTabView1), "Apply the first tab view to this tab"),
        HelpShortcutItem(group: .tabs, .command(.applyTabView2), "Apply the second tab view to this tab"),
        HelpShortcutItem(group: .tabs, .command(.applyTabView3), "Apply the third tab view to this tab"),
        HelpShortcutItem(group: .tabs, .command(.applyTabView4), "Apply the fourth tab view to this tab"),
        HelpShortcutItem(group: .tabs, .command(.applyTabView5), "Apply the fifth tab view to this tab"),
        HelpShortcutItem(
            group: .tabs, .command(.saveWindowView), "Save this window’s tabs, by their tab views, by name"),
        HelpShortcutItem(group: .tabs, .command(.openWindowView1), "Open the first window view in a new window"),
        HelpShortcutItem(group: .tabs, .command(.openWindowView2), "Open the second window view in a new window"),
        HelpShortcutItem(group: .tabs, .command(.openWindowView3), "Open the third window view in a new window"),
        HelpShortcutItem(group: .tabs, .command(.openWindowView4), "Open the fourth window view in a new window"),
        HelpShortcutItem(group: .tabs, .command(.openWindowView5), "Open the fifth window view in a new window"),
        HelpShortcutItem(
            group: .tabs, .command(.openWindowView1InThisWindow), "Open the first window view in this window"),
        HelpShortcutItem(
            group: .tabs, .command(.openWindowView2InThisWindow), "Open the second window view in this window"),
        HelpShortcutItem(
            group: .tabs, .command(.openWindowView3InThisWindow), "Open the third window view in this window"),
        HelpShortcutItem(
            group: .tabs, .command(.openWindowView4InThisWindow), "Open the fourth window view in this window"),
        HelpShortcutItem(
            group: .tabs, .command(.openWindowView5InThisWindow), "Open the fifth window view in this window"),
        HelpShortcutItem(
            group: .tabs, .command(.toggleTwoPanes),
            "Show a second pane beside this one, or close the pane you aren’t in"),
        HelpShortcutItem(
            group: .tabs, .command(.duplicatePane),
            "Show a copy of this pane beside it, in place of the other pane if there is one"),
        HelpShortcutItem(group: .tabs, .command(.switchToOtherPane), "Move the keyboard to the other pane"),
        HelpShortcutItem(
            group: .tabs, .command(.openSelectionInOtherPane),
            "Open the selected folder, or show the selected file, in the other pane"),
        HelpShortcutItem(
            group: .files, .command(.copyToOtherPane), "Copy the selected items into the other pane’s folder"),
        HelpShortcutItem(
            group: .files, .command(.moveToOtherPane), "Move the selected items into the other pane’s folder"),
        HelpShortcutItem(group: .tabs, .command(.swapPanes), "Swap the two panes, left for right"),
        HelpShortcutItem(
            group: .tabs, .command(.closeOtherPane), "Close the pane you aren't in, keeping the one you are in"),
        HelpShortcutItem(
            group: .tabs, .command(.showFolderInOtherPane), "Show this pane’s folder in the other pane"),
        HelpShortcutItem(
            group: .tabs, .command(.goToOtherPaneFolder), "Open the other pane’s folder in this pane too"),
        HelpShortcutItem(group: .tabs, .command(.equalizePanes), "Make the two panes equally wide"),
        HelpShortcutItem(
            group: .tabs, .command(.closePane),
            "Close the pane you are in, or this tab when it shows only one"),
        HelpShortcutItem(
            group: .tabs, .command(.closeTab),
            "Close this tab with both its panes, or the window when it is the last tab"),
        HelpShortcutItem(group: .tabs, .command(.selectNextTab), "Show the tab to the right of this one"),
        HelpShortcutItem(group: .tabs, .command(.selectPreviousTab), "Show the tab to the left of this one"),
        HelpShortcutItem(group: .tabs, .command(.reopenClosedTab), "Reopen the tab you closed last"),
        HelpShortcutItem(
            group: .tabs, .command(.duplicateTab), "Open another tab like this one, on the same folder"),
        HelpShortcutItem(group: .tabs, .command(.closeWindow), "Close this window and all of its tabs"),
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
            group: .reading, .command(.openSelection), "Open the selected items: a folder here, a file in its app"),
        HelpShortcutItem(
            group: .reading, .command(.editSelection), "Open the selected files in the text editor chosen in Settings"),
        HelpShortcutItem(
            group: .reading, .command(.quickLookSelection), "Preview the selected item without opening it"),
        HelpShortcutItem(
            group: .reading, .command(.viewFile),
            "Show the selected file in the Viewer, over a strip of the folder"),
        HelpShortcutItem(group: .reading, .command(.saveViewerFile), "Save the file the viewer shows, in its pane"),
        HelpShortcutItem(
            group: .reading, .command(.nextViewerFile), "Select the next item of the folder, in the Viewer"),
        HelpShortcutItem(
            group: .reading, .command(.previousViewerFile),
            "Select the previous item of the folder, in the Viewer"),
        HelpShortcutItem(
            group: .reading, .command(.firstViewerFile), "Select the first item of the folder, in the Viewer"),
        HelpShortcutItem(
            group: .reading, .command(.lastViewerFile), "Select the last item of the folder, in the Viewer"),
        HelpShortcutItem(
            group: .reading, .command(.closeViewer), "Leave the Viewer for the view the pane was in before"),
        HelpShortcutItem(
            group: .reading, .command(.viewerEditing), "Switch the text the viewer shows between Read and Edit"),
        HelpShortcutItem(
            group: .reading, .command(.viewerFollow),
            "Turn Follow on or off: the Viewer view shows what the other pane selects"),
        HelpShortcutItem(
            group: .photos, .command(.viewerZoom),
            "Zoom the picture to the zoom last chosen or the area drawn, or fit it again"),
        HelpShortcutItem(
            group: .photos, .command(.viewerZoomActual), "Show the picture in the viewer at 100%, or fit it again"),
        HelpShortcutItem(
            group: .photos, .command(.viewerZoom25), "Show the picture or PDF in the viewer at 25%"),
        HelpShortcutItem(
            group: .photos, .command(.viewerZoom50), "Show the picture, PDF or document in the viewer at 50%"),
        HelpShortcutItem(
            group: .photos, .command(.viewerZoom200), "Show the picture, PDF or document in the viewer at 200%"),
        HelpShortcutItem(
            group: .photos, .command(.viewerZoomToFace),
            "Zoom the picture to its next face’s eyes, or its next subject where it has none"),
        HelpShortcutItem(
            group: .photos, .command(.viewerZoomToPreviousFace),
            "Zoom the picture to its previous face’s eyes, or its previous subject"),
        HelpShortcutItem(
            group: .photos, .command(.viewerZoomToFocusPoint),
            "Zoom the picture in a file shown to where its camera focused, at the zoom Z uses"),
        HelpShortcutItem(
            group: .photos, .command(.viewerRawPreview),
            "Show a RAW’s embedded JPEG or the RAW rendered, in the viewer"),
        HelpShortcutItem(
            group: .photos, .command(.viewerUseSavedEdits),
            "Show RAWs with the edits Lightroom or Capture One saved for them, in this pane"),
        HelpShortcutItem(
            group: .photos, .command(.viewerAutoAdjust),
            "Adjust the RAWs that have no saved edits automatically, in this pane"),
        HelpShortcutItem(
            group: .photos, .command(.viewerHistogram), "Show or hide the histogram over the picture in the viewer"),
        HelpShortcutItem(
            group: .photos, .command(.viewerExposureWarnings),
            "Mark the picture’s blown highlights in red and blocked shadows in blue"),
        HelpShortcutItem(
            group: .photos, .command(.viewerFocusPeaking), "Mark the edges in focus over the picture in green"),
        HelpShortcutItem(
            group: .photos, .command(.viewerFocusPoint), "Show or hide where the camera focused, over the picture"),
        HelpShortcutItem(
            group: .photos, .command(.viewerScores),
            "Show or hide the sharpness, faces, closed eyes and quality of the pictures shown"),
        HelpShortcutItem(
            group: .photos, .command(.viewerInfo),
            "Show or hide the camera, lens, exposure and time over the picture in the viewer"),
        HelpShortcutItem(
            group: .photos, .command(.viewerZoomTool),
            "Zoom the picture with a single click, as Z does, until turned off"),
        HelpShortcutItem(
            group: .photos, .command(.viewerSelectArea),
            "Draw an area on the picture to copy it at the picture’s own pixels"),
        HelpShortcutItem(
            group: .photos, .command(.viewerLiveText),
            "Select and copy the text in the picture shown, and open its links"),
        HelpShortcutItem(
            group: .photos, .command(.viewerNavigator),
            "Show or hide the overview of the picture in the viewer, to move the part shown"),
        HelpShortcutItem(
            group: .photos, .command(.viewerCompare),
            "Compare the picture shown with the folder’s others, side by side in the viewer"),
        HelpShortcutItem(
            group: .photos, .command(.viewerMakeSelect),
            "Make Compare’s candidate the select, and the picture after it the candidate"),
        HelpShortcutItem(
            group: .photos, .command(.viewerSwapCompare), "Swap Compare’s select and candidate, left and right"),
        HelpShortcutItem(
            group: .photos, .command(.viewerSyncPictures),
            "Zoom and move the pictures shown together as one, or each on its own"),
        HelpShortcutItem(
            group: .photos, .command(.viewerExtendSelectionRight),
            "Extend the selection to the next file, or take back one added to the left"),
        HelpShortcutItem(
            group: .photos, .command(.viewerExtendSelectionLeft),
            "Extend the selection to the file before, or take back one added to the right"),
        HelpShortcutItem(
            group: .photos, .command(.viewerFilmstrip),
            "Show or hide the folder’s files in a strip under the file shown in the viewer"),
        HelpShortcutItem(
            group: .photos, .command(.viewerRotateRight),
            "Turn the picture in the viewer a quarter right, on screen only"),
        HelpShortcutItem(
            group: .photos, .command(.viewerRotateLeft),
            "Turn the picture in the viewer a quarter left, on screen only"),
        HelpShortcutItem(
            group: .photos, .command(.viewerTagKey1),
            "Add the first tag key’s tag to what the Viewer’s keys act on"),
        HelpShortcutItem(
            group: .photos, .command(.viewerTagKey2),
            "Add the second tag key’s tag to what the Viewer’s keys act on"),
        HelpShortcutItem(
            group: .photos, .command(.viewerTagKey3),
            "Add the third tag key’s tag to what the Viewer’s keys act on"),
        HelpShortcutItem(
            group: .photos, .command(.viewerTagKey4),
            "Add the fourth tag key’s tag to what the Viewer’s keys act on"),
        HelpShortcutItem(
            group: .photos, .command(.viewerTagKey5),
            "Add the fifth tag key’s tag to what the Viewer’s keys act on"),
        HelpShortcutItem(
            group: .photos, .command(.viewerRemoveAllTags), "Take every tag off what the Viewer’s keys act on"),
        HelpShortcutItem(
            group: .sizes, .command(.calculateSize),
            "Calculate the size of the selected folders, or of the folder on screen"),
        HelpShortcutItem(
            group: .renaming, .command(.renameSelection),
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
            group: .renaming, .command(.convertImages), "Convert the selected images to another format or size"),
        HelpShortcutItem(group: .renaming, .command(.compressSelection), "Compress the selected items into a zip"),
        HelpShortcutItem(
            group: .renaming, .command(.extractSelection), "Extract each selected archive into the folder it is in"),
        HelpShortcutItem(
            group: .renaming, .command(.extractSelectionTo), "Extract the selected archives to another folder"),
        HelpShortcutItem(
            group: .files, .command(.moveSelection), "Move the selected items to a folder chosen by name or path"),
        HelpShortcutItem(
            group: .files, .command(.newFolder), "Make a new folder in the folder you are in, and name it"),
        HelpShortcutItem(
            group: .renaming, .command(.newTextFile), "Make an empty text file in the folder you are in, and name it"),
        HelpShortcutItem(
            group: .renaming, .command(.openTemplatesFolder),
            "Open the folder of templates, the files New File makes new files from"),
        HelpShortcutItem(
            group: .renaming, .command(.saveAsTemplate),
            "Copy the selected files to the templates New File makes files from"),
        HelpShortcutItem(
            group: .files, .command(.newFolderWithSelection),
            "Put the selected items in a new folder beside them, and name it"),
        HelpShortcutItem(group: .files, .command(.trashSelection), "Move the selected items to the Trash"),
        HelpShortcutItem(
            group: .files, .command(.deleteImmediately), "Delete the items selected in the Trash for good, asking first"
        ),
        HelpShortcutItem(group: .files, .command(.emptyTrash), "Empty the Trash (asks first)"),
        HelpShortcutItem(group: .navigation, .command(.ejectVolume), "Eject the disk selected in the folder tree"),
        HelpShortcutItem(
            group: .files, .command(.selectAll), "Select everything in the list; in the Viewer, what is in front"),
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
            group: .reading, .command(.openInTerminal),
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
            "Take every tag off the selected items"),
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
        HelpShortcutItem(group: .navigation, .command(.toggleFolderTree), "Show or hide the folder tree"),
        HelpShortcutItem(
            group: .navigation, .command(.toggleTreeFolding),
            "Fold the open folders of the tree that you haven’t used for two moves"),
        HelpShortcutItem(
            group: .navigation, .command(.toggleTreeShortening),
            "Show only the subfolders near your path in long folders of the tree"),
        HelpShortcutItem(
            group: .navigation, .command(.toggleTreePinnedParents),
            "Keep the tree’s parent folders at its top while you scroll it"),
        HelpShortcutItem(
            group: .navigation, .command(.toggleTreeBackButton),
            "Show a button back to your folder when the tree is scrolled away from it"),
        HelpShortcutItem(
            group: .navigation, .command(.toggleTreeSingleClickExpand),
            "Open or close a folder’s branch in the tree with the click that opens it"),
        HelpShortcutItem(
            group: .navigation, .command(.toggleTreeFavoritesApart),
            "Show Favorites and Locations in their own list above the tree, or at its top"),
        HelpShortcutItem(
            group: .sizes, .command(.toggleInfoPanel), "Show or hide the details of the selected item, at the right"),
        HelpShortcutItem(
            group: .views, .command(.toggleHiddenFiles),
            "Show or hide files whose names start with a dot, and other hidden items"),
        HelpShortcutItem(
            group: .views, .command(.sidecarsAsFiles), "Show a picture’s sidecar files, such as its XMP, as items"),
        HelpShortcutItem(
            group: .views, .command(.sidecarsFolded),
            "In previews and the Viewer, fold sidecars into pictures, which go with them"),
        HelpShortcutItem(
            group: .search, .command(.toggleFilterBar),
            "Show or hide the filter bar: names, tags, category, date, extension"),
        HelpShortcutItem(
            group: .search, .command(.togglePinFilter), "Keep the typed name as a filter in every folder"),
        HelpShortcutItem(group: .search, .command(.clearFilters), "Take every name and value off the filter bar"),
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
            group: .views, .command(.viewAsViewer), "View the selected file large, over a filmstrip of the folder"),
        HelpShortcutItem(
            group: .views, .command(.togglePreviewLayout), "Switch between Preview Grid and Preview Rows"),
        HelpShortcutItem(
            group: .photos, .command(.compare), "Compare the two pictures selected side by side, or one with the next"),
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
            group: .reading, .command(.zoomToFit), "Make the page a pane shows as wide as the pane, or fit its picture"),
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
        HelpShortcutItem(group: .navigation, .command(.fullScreen), "Enter or leave full screen"),
        HelpShortcutItem(group: .navigation, .command(.minimize), "Minimize the window into the Dock"),
        HelpShortcutItem(group: .navigation, .command(.hide), "Hide File Trail’s windows until you come back to it"),
        HelpShortcutItem(group: .navigation, .command(.hideOthers), "Hide other apps"),
        HelpShortcutItem(group: .navigation, .command(.customizeToolbar), "Add, remove or move the toolbar’s buttons"),
        HelpShortcutItem(
            group: .navigation, .command(.showCommandPalette), "Find any command by its name, and run it"),
        HelpShortcutItem(
            group: .navigation, .command(.settings), "Change File Trail’s settings and keyboard shortcuts"),
        HelpShortcutItem(group: .navigation, .command(.openHelp), "Open File Trail’s guide on the web, with pictures"),
        HelpShortcutItem(
            group: .navigation, .command(.openKeyboardShortcuts),
            "Open the Quick Reference, with every key you have, in the app"),
        HelpShortcutItem(group: .navigation, .command(.quit), "Close every window and quit File Trail"),
        HelpShortcutItem(group: .navigation, .fixed("Esc"), "Clear the search in Help"),
    ]
}
