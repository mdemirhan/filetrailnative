# Quick filters and tag keys

One bar at the top of a pane, for the typed name filter and filters chosen from menus (Tags, Kind, Date, Extension), and keys that put the user's own tags on and off.
It replaces the filter bar at the foot of the list and Pin Filter.
The mocks are on the page "File Trail Quick Filters" (revision 4), `docs/mocks/quick-filters.html`; this plan follows them.
It came out of making File Trail a good picture browser without a mode for it: culling is tag keys plus these filters, and both serve any folder.

## What it is

### The bar

- **One bar across the top of the pane's list.**
  From the left: the name typed (a field with no caret), its count, how it matches (a menu of Fuzzy and Contains) and Add to Filters while a name is typed.
  From the right: a ✕ that hides the bar, Clear (a link, always there, dimmed with nothing to clear), then a button for the names added and one each for Tags, Kind, Date and Ext.
- **Every button that opens something looks the same**: a symbol, a title while there is room, no arrow; highlighted while something is chosen in it.
- **Tags, Kind, Date and Ext open popovers that stay open** while values are chosen (`FilterChoicesPopover`), with a field for a long list and a Clear link of their own.
  While one is open the bar's buttons keep their titles and places, catching up as it closes.
- **One line, giving way a step at a time** where the pane is narrow: the titles of the menus with nothing chosen, the count of items, values as counts, then the names and menus one at a time from the right end into a » menu, and how a name matches last.
- **View ▸ Show Filters, ⇧⌘F**, and a funnel in the toolbar with no text.
  Show Last Search Results gives up ⇧⌘F and has no default key; it stays in the Go menu, the palette and Settings → Shortcuts.
- **It is the pane's**: each pane has its own bar, shown or not, and its own choices, carried with the pane as its view is, saved with it at quit, and kept by a tab view (Filters, in a pane's Folder part of Tab View Options).
- **The bar at the foot of the list goes**, with its pin and ✕.

### The typed name

- **Typing in the list fills the name field**, as it fills the bar at the foot today: no caret, the arrows move the selection, ⌥⌫ takes a word back, ⇧Space types a space, Space keeps its command.
  Matching is the same `ListFilter` and `NameMatcher`, Fuzzy or Contains, and it matches folders too, so typing "doc" and Return goes into Documents.
- **It is for this folder only**: leaving the folder ends it, by any route, and Esc clears it.
  It can't be kept by default, as typing to find a folder and go into it would then filter that folder by what was typed.
- **Esc clears only the typed name**, never the chosen filters; with a menu open it closes the menu first.
- **Typing opens the whole bar when it is hidden.**
  The bar closes again when the name ends (Esc, Backspace to empty, leaving the folder) if typing is all that opened it and nothing is chosen in it.
  Opened by ⇧⌘F or the toolbar, or with something chosen (including choices it brings back), it stays until hidden.

### Add to Filters and name filters

- **Add to Filters** (a funnel with a plus, beside the field while a name is typed) moves the typed text into a chip, "Name is “img”", with its mode.
  It replaces Pin Filter: the command keeps its place in the shortcut table under the new name, so a key set for it keeps working, and View ▸ Pin Filter becomes View ▸ Add Name to Filters.
- **A name chip filters exactly as the typed name did**, folders included, so adding it changes nothing on screen.
  This replaces the pinned filter's "folders always show" and its locked typing (typing selected by first letters while pinned): the typed name is free again, and narrows within what the chips leave.
- **Clicking a chip edits it** in a popover: its text, Fuzzy or Contains, Matches or Doesn't match, and Remove.
  Doesn't match is new: it hides names with "copy", or `._` files.
- **Several chips may be added**; all must hold.
  One shows as its chip; two or more become one menu, "Names · 3", listing each to edit or remove.

### Room

- **The bar is always one line**, giving way as "The bar" says; Clear and the ✕ always stay.
- `PinnedListFilter` became a list of name filters with a mode and a negation (`PaneFilters`).

### The menus

- **Each menu lists what the folder on screen has**, the whole folder whatever name is typed: the tags its items have and No Tags; the kinds present; the date groups that have items; the extensions present, in lowercase.
  Not every tag on the Mac. A name typed changes the counts, not the values.
- **Each value has a checkmark and a count**, counted with the other groups applied (and the typed name and chips), so a count is what choosing it would leave.
  A value that would leave nothing is shown in the secondary color.
- **A chosen value stays listed where nothing has it**, with 0, under "Not in this folder", so a filter carried from another folder can be seen and taken off.
  Its button has a dashed border while any of its chosen values is missing here.
- **Values in a menu are OR; menus, chips and the typed name are AND.**
- **Tags** lists one's own tags by name, then the colors in the color row's order, then No Tags, as Tags… orders them; each row shows its tag key, if it has one.
  **Kind** uses the kinds of Settings → Previews (Pictures, Movies, Music, Presentations, PDFs, Documents, Fonts and 3D models, Spreadsheets, Text, Source code, Everything else) and Folders.
  **Date** is Date Modified in Group By's date groups (Today, Yesterday, Previous 7 Days, Previous 30 Days, then months and years).
  **Extension** lists the extensions, and "No Extension".
- **A button shows what is chosen**: its group's name when nothing is, one value by name (with a tag's dot), several as "Tags · 2" with up to four dots.
- **Nothing opens a file.** Tags, dates, kinds and extensions come from the folder read and what the read-ahead decision reads for the folder on screen; tags are read for the whole folder while the bar is shown.
- **Camera and Lens are left for the EXIF work** (Date Taken, Info's Image section, RAW in the viewer).
  When they come they show only where the folder has pictures or one is chosen, are read when their menu first opens, and skip files kept only in iCloud ("Not downloaded").

### Folders

- **Only the name and Kind hide folders** (the owner, 2026-11-29).
  Tags, Date and Extension leave folders showing, so the tree can still be walked while culling.
  Kind chosen without Folders hides them;
  Kind ▸ Folders chosen filters folders by Tags and Date too, to find the green folders.

### Shown and hidden

- **Shown, the choices apply in every folder the pane goes to**, by any route (sidebar, path bar, Back and Forward, Go To, a link), and over the pane's search results.
- **Hidden, nothing filters, and the choices are kept**: showing the bar again (⇧⌘F, the toolbar, typing) brings them back, in sight in the bar.
  Only Clear empties them.
- **A folder where nothing matches** shows its folders that pass and, in the list's place, "Nothing in “Invoices 2026” matches the filters. 9 items are hidden." with Clear Filters.
  The status bar says "0 of 9 shown" and "filtered".
  The filters never switch themselves off.
- **The status bar** says "12 of 31 shown · filtered" while anything filters, in every view.

## Tag keys

- **Settings → Shortcuts → Tags has nine slots, Tag Key 1 to 9**, each a tag picker and a key recorder, as Tab View 1–5 are slots that point at what the user chose.
  Every slot is empty at first, as Finder has no tag keys (the owner, 2026-11-29).
- **Keys are set there only** (the owner, 2026-11-29: setting them from the main window is unexpected).
  The bar's Tags menu and the Tags… popover show each tag's key on its row (a line pointing to Settings was dropped: the owner found it made the menus large).
  They are rows of the shortcut table like those, so the palette, Help and Settings take them with what `docs/process/commands.md` asks for slots.
  The palette lists each set slot by its tag, "Toggle Tag: Green", as it lists tab views by name.
- **A slot's tag picker** lists the tags Spotlight knows on this Mac and the seven colors, as Tags… lists them.
- **A key needs ⌥, ⌃ or ⌘.**
  A bare letter or digit is refused while recording, saying why: plain letters start the filter.
  Only ⌥← and ⌥→ use ⌥ without ⌘ today, and they become free with the viewer's arrows (below), so every ⌥ letter and digit is free.
- **A key toggles by the color row's rule**: if every selected item has the tag it comes off them all, otherwise it goes on those without it, in its color.
  It is a change of tags like any other: one Undo, named in the Undo History, waiting its turn behind a running operation.
  It acts on the selection in the List, Icons, Compact List and Previews, and on the file a viewer shows.
- **"Show Next File After a Tag Key"**, in the viewer's ⋯ menu, off at first: on, culling is one key a picture (moved from Settings, viewer only, by the owner, 2026-11-29).
  "Next" is the next item shown, after the filters;
  an item the key made the filters hide is left, and the next one selected, whatever the setting.
- **A slot keeps its tag's name and color.**
  A tag lives on the files that have it: each file holds its tags' names and color numbers, any app may write a new name, and Finder shows it and adds it to its own list.
  Finder's list of tags isn't one other apps can read dependably, which is why Tags… lists what Spotlight knows.
  So a tag no item on this Mac has any more (renamed or removed in Finder) is still a tag a key may put on: its slot shows "Not in use", and its key puts it on in the color saved (the owner, 2026-11-29, an exception to "Tags aren't made here" for this case).

## Related, planned with the viewer

Agreed in the same talks, built with the viewer's work rather than here:

- Plain ← and → step through files in the viewer, for every kind; ↑ ↓ and the page keys move within a file (↑ ↓ step slides); ⌥← and ⌥→ are a file's sideways movement (a movie's five seconds, a wide or zoomed picture); text being edited keeps the caret.
- The Info panel puts the item's own section (Image, Movie, Sound, Document…) after Dates.

## Open questions for the owner

1. Do search results use this bar, their filter leaving the results bar (recommended: one filter that works the same over a folder and over results, and the menus narrow results without walking the disk again), or keep the results bar's field?
2. The bar replaces two dropped items, "kind chips in the filter" (Previews) and "no chip row" (Search): both are written up as replaced, with the reason that the bar is a control of its own and not the typed filter or the search field.

Settled on 2026-11-29: tag keys empty at first and set only in Settings; a key may put on a tag no item has any more; Kind ▸ Folders filters folders.

## Decisions to write

When it is built, in `docs/decisions/`:

- names-and-search.md: the filter bar's place (replacing "The filter is a bar across the foot of the list"), the typed name's lifetime, Add to Filters (replacing "A filter can be pinned to its pane"), name chips, the menus and counts, the folder rule, shown and hidden.
- windows-and-panes.md: ⇧⌘F for Show Filters and Show Last Search Results without a key; the funnel in the toolbar.
- file-operations.md, Tags: tag keys and their slots, the toggle rule, the next item, "Not in use".
- views.md, Previews: what replaces "Dropped: … kind chips in the filter".

## Order of work

1. **The model**: a pane's filter state (shown, chosen values per group, name chips, the typed name) in FTFoundation, with matching, counting and "Not in this folder", tested without a window. `PinnedListFilter` folds into it. Save and restore with the pane, tab views and at quit.
2. **The bar**: the top bar in place of `ListFilterBarView`, with the name field, Fuzzy/Contains, Add to Filters and chips, typing and Esc as above; the bar at the foot removed. Search results' field moves in only if question 3 says so.
3. **The menus**: Tags, Kind, Date, Extension with counts, read for the folder on screen; the folder rule; the empty state and the status bar.
4. **Commands**: Show Filters (⇧⌘F), Add Name to Filters (Pin Filter's row renamed), Clear Filters; Show Last Search Results without a default; menus, palette, Help and Settings as `docs/process/commands.md` says.
5. **Tag keys**: the nine slots in the table, Settings → Shortcuts → Tags, the line in Tags… and the Tags menu that opens it, the toggle with Undo, the next-item setting.
6. **Measure**: `scripts/stalls.sh` on a large folder with the bar shown and Tags chosen, going in and out and filtering, to see that reading every item's tags and counting stays off the main thread.
   Measured 2026-11-29 on 5,000 files, a third tagged Green, in the List (the optimized app, a scenario of the bar's steps beside one without the bar): a typed key with Green and an extension chosen holds the main thread as long as without the bar (64–79 ms, the list's own redraw), and a value chosen 61–76 ms.
   Working out only the groups something is chosen in took a choice from 85–110 ms and the bar's typed keys from 78–90 ms there.
