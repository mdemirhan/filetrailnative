# The viewer as a view

The viewer shown in place of the folder becomes a way of showing the folder, as Icons and List are: one file large, the folder's files in the filmstrip under it, and one selection, the pane's, with no list hidden under it.
It replaces the viewer that covers a live list, which is why commands have to choose between the file shown and the list's selection out of sight (`CommandAvailability.waitsWhileAFileShows`, `actsOnFileShown`, the clipboard's own rules, Paste going into the hidden folder) and why Space on several items, Compare and Survey each keep their pictures their own way.
Built, all five phases, on the branch `claude/viewer-as-a-view` (2026-12-04 and 2026-12-05); the decisions it made are in `docs/decisions/views.md` ("The Viewer is a sixth view of the folder" and those after it). The owner took every recommendation on 2026-12-04 (the questions marked **Q**, gathered at the end with what was decided).

Precedents: Finder's Gallery view (⌘4 there), a view of the folder with a large preview over a strip, the strip the folder's list and its selection the folder's; Lightroom's Loupe (E) over its filmstrip, where Compare (C) and Survey (N) show the selection.

## The model

1. **A view.** "Viewer" is a sixth way to show a folder (or search results), beside Icons, List, Compact List, Preview Grid and Preview Rows. It shows the folder's items in the filmstrip and the selection's lead item large.
2. **One selection.** The pane has one selection in every view. Switching views keeps it, as it does today. The file shown is the selection's lead (the item last clicked, or moved to with the arrows). Other selected items are ringed in the strip.
3. **The strip is the list.** It shows what the list would: the same items, order, filters, hidden files, folded sidecars. Clicks select as in any list.
4. **Layouts of the selection.** One file, Compare and Survey are three ways the Viewer lays out what is selected, chosen by a command. They hold no pictures of their own.
5. **Commands act on what the view points at**, as in the list; the file's kind changes only what the large area does (a picture's tools, a PDF's pages, text read or edited, a document, a player, a card).

## What changes for someone using the app

| Today | With this |
|---|---|
| Space, Return, double-click or Open in Viewer cover the folder with the viewer | The same keys switch the pane to the Viewer view on that item (**Q1**: also ⌘6 and the toolbar's view control) |
| Esc or ✕ closes the viewer, back to the list | Esc or ✕ goes back to the view the pane was in before (**Q2**) |
| Each file shown is a step of Back | Back and Forward go between folders, as in the other views; looking at files is selecting (**Q3**) |
| Going to another folder (tree, path bar, Go, a favorite) closes the viewer | The pane stays in the Viewer view in the new folder, on its first file or its remembered selection (**Q4**) |
| Space on several items shows them alone in the strip ("3 of 12 selected") | The strip shows the whole folder with the selection ringed; ← → step through the selection; the bar still says "3 of 12 selected" |
| Compare from the list shows only the chosen pictures in the strip; Compare by C shows the folder | One way: the folder in the strip, the two pictures ringed, the candidate stepping through the selection when 3 or more are selected, else through the folder |
| A click in the strip shows a file; ⌘- and ⇧-click change Survey | ⌘- and ⇧-click change the selection, in every layout |
| Right-click on a ringed picture in the strip acts on it alone, after making it active | As in a list: on a selected item, the menu is for the selection (**Q6** for Compare and Survey) |
| The viewer's right-click menu is a short list of its own | It is the list's item menu, the viewer's own items (Rotate, Compare's moves) and the content's own (text, PDF) above it |
| Sorting, Hidden Files, filters and Folder View commands are dimmed while a file shows | They work, reordering or narrowing the strip |
| ⌘V while a picture shows pastes into the hidden folder | ⌘V pastes into the folder shown, which is on screen (the strip) |
| The folder's view can't be the viewer | A folder view, a tab view and a window view can keep the Viewer view (a shoot's folder opens in it) |
| A name typed in the list narrows the viewer's filmstrip with nothing on screen saying so; ⇧⌘F is dimmed | The filter bar shows whenever the Viewer is filtered, the typed name in it as an item with an ✕; ⇧⌘F shows and hides the bar (below) |

What stays: the viewer's keys (Z, H, E, I, C, S, R, the arrows), the tools and their settings, the bar, Read and Edit, the card, the filmstrip setting (F), Compare's and Survey's ways of showing pictures, type-to-filter in the other views.

What the Viewer doesn't do that the other views do: type-to-filter. Its letters are the viewer's tools, as today ("the viewer never filters, so its letters are free"). Filtering otherwise works there, below.

## Filters in the Viewer

The owner, 2026-12-04: a filtered Viewer says so, and every filter but typing works there.

- **The filter bar shows whenever the Viewer is filtered.** Entering the Viewer view with a name typed in the list (Preview Grid, "dsc", ⌘6), the bar opens if it was hidden, and shows the typed name as an item of the bar, read-only, with an ✕, in the place the bar's own filters' items have. The part of the bar that shows the text being typed (the text, Fuzzy and Contains, "⇧Space types a space") is left out, as nothing is typed in the Viewer.
- **The typed name stays a typed name.** It is not added to the bar's filters: it keeps its life, ending with its folder (any way of leaving it), so a folder gone into from the Viewer isn't filtered by it, as the typed name's decision wants ("The name typed is for its folder", names-and-search.md). Back in the other views it is the text typed again, to go on typing or take back with ⌫.
- **Its ✕** clears the typed name, as Esc does in a list. **Clear** empties the bar's filters, as everywhere; **hiding the bar** (⇧⌘F, its ✕) stops them, kept, as everywhere. Esc in the Viewer doesn't clear filters: it leaves a find bar, Edit, a layout, then the view.
- **Add Name to Filters** (View menu, and the + beside the item) works in the Viewer: it moves the typed name into the bar's filters, to apply in every folder, as in the list.
- **A bar opened only to show the typed name** goes when the Viewer is left or the name ends, unless something was chosen in it, as a bar typing alone opened goes today.
- **⇧⌘F** shows and hides the bar in the Viewer as in any view: tags, kind, extension, rating, dates and saved names narrow the strip.
- **A filter that hides the file shown** (a tag key taking off the tag the bar keeps, an item chosen in the bar): the lead goes on to the next file the strip shows, as ⌘⌫ goes on.

## Getting in and out

**Recommended (Q1): a sixth view.** View ▸ as Viewer (⌘6), a sixth segment in the toolbar's view control, and the right-click's View As. ⌘6 is the next free key after the five views; Finder's own ⌘4 Gallery is the precedent, but ⌘4 is Preview Grid here and stays so.

- **Space** in the other views: the Viewer view on the selection. Folders alone selected: a beep, as today. In the Viewer view Space is the file's (scrolls, plays), as today.
- **Return and double-click** set to Show in Viewer (Settings → Files → Opening Files) do the same. Set to Open or Rename, they do that.
- **⌘6** with nothing selected: the first file. In an empty folder, or one of folders only: the Viewer view says "No files here", the strip shows the folders (**Q5**).
- **Esc** goes back one level at a time: a find bar, then Edit (to Read), then Compare or Survey (to one file, the selection kept), then out of the Viewer view to the view before. **✕** in the bar leaves the Viewer view at once, after asking about unsaved edits.
- **The view before (Q2):** the pane remembers the view it was in when it entered the Viewer view; ⌘6 chosen in a folder that opens in the Viewer view by its folder view has none, so Esc goes to the pane's last other view, or List with none.
- **Other views from the Viewer view:** ⌘1 to ⌘5 switch at once, the selection kept and the list scrolled to it.

The other way (not recommended): keep today's ways in only, no ⌘6, never a saved view, but build it as a view underneath. Cheaper in menus and settings, but a folder could never open in it, and Esc and ✕ are its only way out.

## The selection in the Viewer view

- **The file shown is the lead.** A click on an item of the strip selects it alone and shows it; ⌘-click adds or removes; ⇧-click selects the run from the anchor. The strip never takes the keyboard (as today): the large area keeps the keys.
- **← and →** move the selection to the next and previous file, as a list's arrows do, folders passed over (as today), stopping at the ends. With several selected, they move the lead within the selection and keep it ("3 of 12 selected"), as Space on several items does today.
- **⇧→ and ⇧←** extend and shrink the selection from the anchor, as a list's ⇧ and an arrow do. Today they grow Survey; in this model they grow the selection, and Survey shows it.
- **⌘A** selects every file the strip shows; Deselect All keeps the file shown alone (the Viewer always shows a file while there is one); Invert Selection inverts, keeping a lead.
- **Folders in the strip (Q5):** recommended shown, in the list's order, as their icons; selected, the large area shows a folder card (name, items, Open); Return or a double-click goes into it, staying in the Viewer view. The arrows pass over them, as today.
- **A selected file that goes** (Trash, another app, a filter that hides it): the lead goes to the next file, as ⌘⌫ goes on today; the others leave the selection.
- **The status bar** describes the file shown (its size, pixels, line count), as today; with several selected it adds "3 of 12 selected".

## Compare and Survey as layouts

**Compare (C, ⌃⌘Y):** the select on the left, pinned, and the candidate on the right, which is the lead.
- From several pictures selected: the first is the select, the second the candidate; ← → step the candidate through the selected pictures.
- From one picture: the next picture is the candidate, and the selection becomes the two; ← → step the candidate through the folder's pictures, the selection following (select and candidate).
- The strip rings the selection; the candidate has the accent ring, the select a mark of its own (**Q7**: a small "S" badge, or a second color).
- Make Select (S), Swap (⇧S), Link Again (L), the faces (⇧Z) as today.
- Esc: one file again, the candidate shown, the selection kept.

**Survey (⇧⌘Y, and N in the Viewer? Q8):** the selected pictures, up to six, the active one the lead. Selection changes are Survey's changes: ⌘-click, ⇧-click, ⇧← ⇧→ (today's rules, which already work this way). ⌫ takes the active picture out of Survey (deselects it), as today. More than six selected: the first six, "Showing 6 of 9", as today. Return shows the active picture alone and back, as today; Esc: one file, the selection kept.

**Non-pictures selected** with pictures: Compare and Survey show the pictures only (as today); the others stay selected, ringed in the strip.

## What commands act on

The rule (**Q6**): in the one-file layout, commands act on the selection, exactly as in a list. In Compare and Survey, where the selection is the group being looked at, the keys and the menu bar act on the active picture (Compare's candidate, Survey's active one), as Lightroom does and as culling wants (⌘⌫ throws away one, not the six). A right-click on a picture in the large area is for that picture; a right-click in the strip follows the list's rule in every layout (on a selected item, the selection; on another, that item, selected first).

Exceptions, by what has the keyboard: text in Edit takes typing and its editing keys (⌘X, ⌘C, ⌘V, ⌘A, ⌘⌫, Return); a text, a PDF or a movie with a selection of its own copies that with ⌘C, as today (Copy File copies the file).

### File menu

| Command | In the Viewer view |
|---|---|
| Open ⌘O, Open With | The selection in its apps (one file: the file shown, as today) |
| Open in Viewer (Space) | Dimmed: the view shows it already |
| Open in New Tab, New Window | For one folder selected (a folder card), as in the list |
| Open in Other Pane ⌥⌘↓ | A file: the other pane goes to its folder in the Viewer view on it (**Q9**); a folder: opens there |
| Quick Look ⌘Y, Get Info ⌘I | The selection |
| Rename (F2) | One item: the Rename dialog (no row to edit in place); several: the Rename sheet, as in the list |
| Duplicate, Make Alias, Compress, Extract, Convert Images, Move to…, Save as Template | The selection; what is made is selected and shown, as the list selects it |
| New Folder ⇧⌘N, New Folder with Selection | Made in the folder shown, named in the dialog Rename uses (no row); then selected (**Q10**) |
| New File ▸ | As New Folder |
| Tags…, the colors, tag keys ⌥1–⌥5, Remove All Tags | The selection (in Compare and Survey the active picture); Show Next File After a Tag Key moves on as today |
| Share…, Copy Path, Show in Finder, Reveal in Folder | The selection; Reveal in Folder switches to the view before, the item selected (**Q11**) |
| Move to Trash ⌘⌫, Delete Immediately | The selection (active picture in Compare and Survey); the lead goes on to the next file |
| Add to Favorites | A folder card selected, or the folder shown, as in the list |
| Eject, Empty Trash, Open in Terminal | As in the list |

### Edit menu

| Command | In the Viewer view |
|---|---|
| Cut ⌘X, Copy ⌘C | The selection's files; text, PDF or movie with its own selection: that (Copy only) |
| Paste ⌘V, Paste as File, Move Items Here | Into the folder shown; what comes in appears in the strip, selected |
| Add to Copied/Cut Items, Remove from Clipboard | The selection |
| Copy Contents (Copy Image, Copy Text) | One file selected; dimmed for several |
| Select All, Deselect All, Invert Selection | The strip; text or PDF with the keyboard: their own Select All |
| Undo, Redo | As in the list; text in Edit: its own |
| Find Files ⌘F | In the content where it has a find (text, PDF, Preview), as today; else Find Files |
| Copy to / Move to Other Pane | The selection |

### View menu

| Command | In the Viewer view |
|---|---|
| as Icons … as Preview Rows ⌘1–⌘5, as Viewer ⌘6 | Switch views, the selection kept |
| Switch Preview Grid and Rows, Captions | Dimmed (the preview views') |
| Background Behind Pictures | The Viewer's own (**Q12**: its own, or Preview Grid's as today) |
| Compare ⌃⌘Y, Survey ⇧⌘Y | Layouts, as above |
| Make Bigger, Smaller, Default Size (⌘+ ⌘- ⌘0), Zoom to Fit | Zoom the file, as today |
| Sort By, Folders First, Hidden Files, Sidecar Files | Reorder or change the strip |
| Group By | Dimmed (the strip has no groups) (**Q13**) |
| Columns | Dimmed (List only) |
| Filters ⇧⌘F, Add Name to Filters, Clear Filters | Show the bar and narrow the strip; Add Name to Filters with a name typed in the list (see Filters in the Viewer) |
| Remember View for This Folder, Folder View Options, Reset | Work: a folder can keep the Viewer view |
| Refresh, Folder Tree, Info Panel, Panes | As in the list |

### Go and window menus

- **Back, Forward, Enclosing Folder (⌘↑), the places, Go to Folder, the tree, the path bar:** the pane goes there and stays in the Viewer view (**Q4**), after asking about unsaved edits, as today. Back and Forward are folder steps (**Q3**).
- **Go to Page (⌥⌘G):** a PDF's or a presentation's page, as today.
- **New Tab, New Window, Duplicate Tab, panes:** as today; a tab duplicated in the Viewer view is in it.

### The viewer's own (Picture menu, ⋯, bar)

Unchanged: the picture's tools, Read or Edit, Save, the zooms, Next and Previous File (now: move the selection), First and Last File, Close Viewer (now: leave the Viewer view), Follow (**Q9**), Show in Toolbar.

## Right-click menus

- **On the large area:** the list's item menu for the item under the pointer: in the one-file layout that is the selection's lead, so the menu is for the selection when the lead is selected with others (**Q6**); in Compare and Survey, the picture clicked alone. Above it: Compare's moves; the content's own items for text, a PDF or Markdown's Preview (**Q15**: drop the ones a text being read can't do: Cut, Paste, Paste and Match Style, Font, Substitutions).
- **On the strip:** the list's rules: on a selected item, the selection; on another, that item, selected first (no longer made active without being selected).
- **On the strip's empty part:** the list's background menu (New Folder, Paste, View As, Sort By).
- **Keys shown** are those that act there and then, the same as the menu bar's (fixing Cut's and Paste's missing keys, ⌘C missing over Survey, documents and cards, and keys shown over Compare's select that act on the candidate).
- **Return** is shown beside Rename only where Return renames: not in the Viewer, where Return is the file's (Edit for text, Survey's alone).

## By the kind of file

| Kind | Large area | Space | Return | ⌘C (no selection of its own) | Compare / Survey | Own right-click items |
|---|---|---|---|---|---|---|
| Picture, RAW | The picture, its tools | Scrolls a picture larger than the pane | Survey: alone and back; else nothing (**Q16**) | The file | Yes | Compare's moves |
| PDF | Pages | Pages down | Nothing | The file; a text selection: the text | No | Look Up, Translate, Copy |
| Text, source | Read, or Edit | Scrolls (Read), types (Edit) | Read: to Edit; Edit: a new line | Read: the file, or the text selected | No | Read: Copy, Look Up; Edit: the editing items |
| Markdown | Preview, or the source | As text | As text | As text | No | As text |
| Word, Pages, Keynote, Excel, RTF (Quick Look) | The document | Scrolls | Nothing | The file; a text selection: the text | No | Their own, replaced by the file's, as today |
| Movie, sound | The player | Plays and pauses | Nothing | The file | No | The player's, replaced as today |
| Font, 3D model | Quick Look's preview | — | Nothing | The file | No | Replaced as today |
| App, archive, disk image, other (card) | The card | — | Nothing | The file | No | None |
| Folder (if shown, Q5) | A folder card | — | Goes into it | The folder | No | None |
| A file in the Trash | As its kind; Move to Trash, Rename, Duplicate, Tags and Share left out, as in the Trash's list | | | | | |

## Two panes and the viewer beside the list

Today a file can also show beside the other pane's list (Open in Other Pane on a file, Follow), a viewer that is the second pane.

**Recommended (Q9): the same view, linked.** The other pane in the Viewer view, with Follow on, shows what this pane's list selects; off, it is a pane in the Viewer view on its own. Open in Other Pane on a file opens the other pane in the Viewer view at that file, Follow as the pane's setting says. There is then one viewer, a view, with or without a link to the other pane, and no second kind with its own rules. Each pane keeps its own view and selection.

The other way: keep the viewer beside the list as it is, a pane that is only a viewer, its commands on the file shown. Less to change, but two kinds of viewer stay.

## Search results

The Viewer view works over search results as over a folder (they have their own view setting already): the strip is the results, Paste is dimmed (nothing is pasted into results), Reveal in Folder goes to the result's folder.

## Saved state

- **Panes, tabs and windows** keep the Viewer view as they keep any view, with the selection's lead, the layout one-file (Compare and Survey aren't restored), Read or Edit and the tools as today.
- **Folder views, tab views, window views** can name the Viewer view.
- **What an earlier version saved:** a pane saved with the viewer open (`opensViewer`) opens in the Viewer view on that file, the view before taken as the pane's view.
- **Settings:** Opening Files keeps "Show in Viewer"; no new setting is needed. The default view for new tabs can be the Viewer (it is a view).

## Edge cases

- **Unsaved text edits** when leaving the file in any way (an arrow, a click in the strip, a view switch, a folder change, a filter that hides it): Save, Don't Save, Cancel, as today for folder changes.
- **The file shown changes on disk, is renamed or moved:** followed as today; renamed out of the folder's filters: the lead moves on.
- **A filter typed in the other views,** then ⌘6: the bar shows it (Filters in the Viewer); it ends on a folder change.
- **Type-to-filter in the Viewer view:** none, as letters are the viewer's tools; every other filter works with ⇧⌘F.
- **A folder of 100,000 files:** the strip is drawn for what is on screen only (today's), the selection is the list's; ⌘A then Survey shows six.
- **A selection of thousands, then ⌘6:** "1 of 4,000 selected"; Compare and Survey take the first pictures.
- **Inline rename:** none in the Viewer; rename and naming go through the dialog.
- **Drag and drop:** dragging from the strip drags the selection, as from a list; dropping on the strip's empty part or the large area copies or moves into the folder shown (**Q17**); dropping on a folder card into that folder.
- **Quick Look's panel (⌘Y) in the Viewer:** shows the selection, as in a list; Space stays the file's.
- **Full screen:** as today, the bars hide.
- **The Trash folder in the Viewer:** as the Trash's list.
- **A disk ejected, a folder that can't be read:** as the list does (the pane goes to the folder above, or Home), staying in the Viewer view.
- **Survey's pictures and filters:** today's rules (a picture hidden by the filters leaves Survey) become the selection's, which a filter already narrows.
- **VoiceOver:** the strip is a list with a selection, read as a list is; the large area is the selected item's content.
- **Two windows on one folder:** each pane its own view and selection, as today.

## What it replaces

- "A file shown in place is a step of Back and Forward; what acts on the folder or its items is dimmed or waits" (views.md), and its additions of today (the menus and keys on the file shown).
- "The viewer on several items steps through them as a set; the filmstrip shows the selection alone" (2026-11-30).
- "The viewer gives way only to a command" where a folder change closes it (Q4).
- "Right-click menus over the file shown are the list's own … The file shown has the list's items for what is done to the file itself" (the short list, 2026-11-30), and the strip's right-click making a picture active.
- Survey's membership and its strip clicks as its own (they become the selection's).
- Compare from the list as Space then C (2026-12-04).
- "Back returns to the file a Markdown link was in" (views.md): Back and Forward go between folders only (Q3); a link to a file in the same folder selects it, and the selection is how to go back (the owner, 2026-12-05).
- In the code: `waitsWhileAFileShows` for most commands, `actsOnFileShown`, `fileShownToChange`, `fileInPlaceTo…`, `ViewerSelectionSet`, the clipboard's viewer exceptions, the routing in `performOnFileShown`.

## Phases

As built (2026-12-04), the layouts moved into the first phase: in Compare and Survey the selection is the group looked at, so one selection can't come without them.

1. **One selection, the strip as the list, the Viewer a view of the pane.** The Viewer view (`ExplorerViewMode.viewer`, `ViewerFolderPane`) is the pane's view of the folder, with no list under it; the viewer reads and sets the pane's selection in every layout (one file, Compare, Survey); the strip is the list's items, folders too, a folder selected a card. Commands act on the selection, or Compare's candidate and Survey's active picture; Paste goes into the folder shown; Back and Forward go between folders; edits not saved are asked about before the selection leaves them.
2. **Getting in and out, saved state.** The toolbar's segment and View As, Esc and ✕ to the view before, folder changes staying in it, saved state and migration, folder, tab and window views, the Viewer's own background and sidecar choice, filters in the Viewer.
3. **The layouts' marks and keys.** The strip's marks (the select's "S"), N for Survey, drag and drop from and onto the strip.
4. **Menus.** The item menu for the large area and the strip, the content's items trimmed, the keys shown.
5. **The other pane** (Q9).

Each phase ends with the full CI, the viewer's tests moved to the new model, and Help, the README, the feature list and the decisions brought along.

### Read from the plan while building it

- **⇧→ and ⇧← "grow the selection, and Survey shows it"**: the viewer's own gestures that grow or shrink the selection (⇧→ and ⇧←, a ⌘- or ⇧-click in the strip), over a picture, Compare's or Survey's, show Survey once two pictures are selected, as Survey grew from the picture shown before (the owner's decision of the same day); the run's far end moves, what was put in apart from it stays, and Survey stays at six. Elsewhere (Select All, a list's selection) the layout doesn't change.
- **Survey's active picture is the selection's lead**, so ⇧⌘Y over pictures selected by a ⇧-click from the first to the last opens on the last.
- **Survey follows the list's order**: a picture renamed moves to its new place, its zoom kept.
- **Undo of a Move to Trash in Survey** selects the picture again, and so puts it back into Survey, active, as before.
- **⌘W in the Viewer view** leaves it for the view before, as Close Viewer does, before it closes a pane or the tab.
- **A folder's own view wins** over the Viewer view when the pane goes to a folder that keeps one, as it wins over any view.

### Decided while building it

The owner, 2026-12-05, on what the reviews of the first phase asked:

- **Space, Return and double-click are a passing look.** Entering the Viewer view by them saves nothing: not the app's view for search results, not a folder's view. ⌘6, View ▸ as Viewer and the toolbar's segment choose the Viewer view as any view is chosen, and save it as one.
- **⌘↑ and ⌘↓ in a text being read scroll it** to its top and its end, as in any text, before Enclosing Folder and Open take them.
- **A Markdown link's file in the same folder is selected**, and Back stays a folder step (listed under "What it replaces").

## Decided

The owner, 2026-12-04, took every recommendation:

1. **A sixth view, View ▸ as Viewer (⌘6),** in the toolbar's view control and the right-click's View As, saved like any view; Space, Return and double-click still enter it.
2. **Esc's last step and ✕ go back to the view before**; with none, the pane's last other view, or List.
3. **Back and Forward are folder steps only**, as in every other view; looking at files is selecting.
4. **Going to another folder keeps the Viewer view.**
5. **Folders are in the strip**, as their icons; selected, a folder card; Return or a double-click goes in, staying in the Viewer; the arrows pass over them.
6. **The one-file layout acts on the selection, as a list; Compare and Survey on the active picture** (the keys and the menu bar); a right-click on a picture in the large area is for that picture; the strip follows the list's rules in every layout.
7. **Compare's select has a small "S" badge in the strip**, the candidate the accent ring.
8. **N is Survey inside the Viewer**, beside ⇧⌘Y.
9. **The viewer beside the list becomes the Viewer view of the other pane, which can follow this pane's selection**: one kind of viewer.
10. **New Folder and New File in the Viewer are named in the Rename dialog.**
11. **Reveal in Folder switches to the view before, the item selected.**
12. **The Viewer has its own Background Behind Pictures.**
13. **Group By is dimmed in the Viewer.**
14. **Add Name to Filters works in the Viewer** on a name typed in the list (Filters in the Viewer).
15. **A text's own right-click items are trimmed in Read** to what a text being read can do (Copy, Look Up, Translate, Search, Speech).
16. **Return over a picture does nothing** (Survey's Return stays).
17. **Files dropped on the Viewer go into the folder shown**; on a folder card, into that folder.
