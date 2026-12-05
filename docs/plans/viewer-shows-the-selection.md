# The Viewer shows the selection: no Survey, one Sync toggle

The Viewer view shows what is selected, all of it: one item large, several side by side, up to twelve places, with no mode to enter and none to leave. Survey goes, and so do Link Pictures Again and the ⌥-drag that moved one picture alone. In their place is **Sync Pictures**, one toggle per pane, shared with Compare, which says whether zooming and moving act on every picture shown or on one.
It follows [photo-culling.md](photo-culling.md), which built Survey (item 8), and replaces much of what `docs/decisions/views.md` says of Survey and of linked pictures (below, "What it replaces").
Nothing here is built yet.

## Why

Survey was a mode with pictures of its own inside a selection that could hold anything, and every rule kept the two in step at a cost:

- A run over pictures selected the files between them, which the strip ringed and the status bar counted beside Survey's pictures ("10 of 59 selected" over five pictures; the run was narrowed to its pictures on 2026-12-05, which mended that case alone).
- From the list, other kinds of files stayed selected and ringed, and more than six pictures showed six, "6 of 9".
- The keys stopped at six with a beep, while a ⇧-click from one picture went in with ten.
- The keys passed over files that aren't pictures, while a ⌘- or ⇧-click put them in.
- Return showed one picture with Survey waiting behind it, and a long list of rules said when that Survey was forgotten.
- Pictures moved together by default and alone with ⌥, and L linked them again, a state the screen showed only as "Unlinked".

Capture One shows the selection as it is, with no mode (the owner, 2026-12-05: "I love the simplicity of this - no special mode, nothing"): several images selected are several on screen, and past its most, a last place says how many more. Its gestures act on one image, and with ⇧ on all. This plan takes that, with one toggle where Capture One has a modifier alone.

## Decided (the owner, 2026-12-05)

- **The Viewer shows the selection.** One item shows alone; two to twelve show together; thirteen or more show eleven and a twelfth place, "and N more…". There is no Survey: no ⇧⌘Y, no N, no Survey title, no Esc out of it.
- **Twelve places at most.** Twelve selected show all twelve: a last place saying "1 more" in place of a picture would be silly.
- **Commands act on every selected item, in the Viewer as in a list**: the tag keys, ⌘⌫, the menus. No command in the Viewer acts on one picture of several. (This replaces "in Compare and Survey on the active picture".)
- **The lead stays, as the keyboard's place** (the selection's `leadPath`, the row a list's arrows move from): a thin ring, ← and → move it among the items shown, and the status bar and the keys that act on one picture with Sync off are about it. It no longer chooses what commands act on.
- **A click zooms, as on one picture today**, and moves the lead to the picture clicked. The click and the drag act on the picture under the pointer, or on all with Sync on.
- **The layout is balanced rows** (below, "The layout"), with no setting for a grid.
- **Sync Pictures, one toggle per pane** (the owner, 2026-12-05):
  - It covers how pictures are viewed: the zoom, the place zoomed to, faces (⇧Z, ⌥⇧Z) and the turn (R, ⇧R, on screen only). Commands that change files are not its business: they act on the selection whichever way it is.
  - **On at first**, so Compare starts as it works today and several pictures zoom together for checking focus; anyone who works per picture turns it off once and the pane keeps it.
  - **The keys follow it**: with Sync on, Z zooms every picture, ⇧Z walks faces in every picture, R turns them all; off, the lead alone.
  - **⌥ with the mouse does the other way, for that gesture**: ⌥-click and ⌥-drag act on the one picture with Sync on, and on all with it off. ⌥ is read when the gesture starts. The keys take no modifier (⌥⇧Z is Zoom to Previous Face already).
  - **Turning it on moves nothing**: the next zoom or drag is synced.
  - **Compare has the same toggle and the same state**: Compare's two are linked today, ⌥ moving one alone, which is Sync on; Link Pictures Again goes.
  - **Its key is L**, set in Settings → Shortcuts' Viewer group as the viewer's other single keys are.
  - **It is a Picture menu item with a checkmark**, kept per pane as the picture tools are (Histogram, Focus Peaking, Exposure Warnings), and in the palette, Help and Settings → Shortcuts as `docs/process/commands.md` asks.
  - **Its button sits on the Viewer's bar beside the picture tools**, not floating over the pictures, and shows only while two pictures or more are shown. It is in Show in Toolbar, ticked at first, and can be unticked there as every button of the bar can; L and the menu keep working without it.

## What Sync does to a gesture

With Sync on (or a gesture with ⌥ while it is off):

- **A click zooms every picture to the clicked picture's zoom, at the same place of each**: the same share of each picture's width and height, after its turn, as Z places pictures today. Each picture's own place and zoom before are let go: the click lines them all up.
- **The zoom is the same percentage**, 100% at 100%, so a picture's pixels are judged alike in each: a 24 MP RAW beside a 12 MP JPEG shows less of its scene at the same zoom. The same share of each picture was weighed and left, as it shows each picture's pixels at another size.
- **A drag moves every picture by the same amount, each keeping its own place against the others**, as Compare's pictures move after an ⌥-drag today. The click lines them up; the drag only moves.
- **Z zooms every picture**, at the lead's place; ⇧Z walks the lead's faces and each other picture goes to its own face nearest the lead's (`PictureFaces.match`, as today); R and ⇧R turn every picture.
- **A picture not yet drawn takes the zoom and the place once it is**, and holds no other back.
- **What isn't a picture** (a PDF's place, a document's) takes no part.

With Sync off (or a gesture with ⌥ while it is on), each acts on the picture under the pointer, and the keys on the lead.

## The layout

Today's layout (`SurveyLayout`) makes every row as tall as the others and every place in a row as wide as the others, fits each picture whole in its place, and takes the way whose smallest picture is largest, ties to the fewest rows and then to the first split in order. Two faults show in the owner's screenshots (2026-12-05):

- **Ties go to the wrong split.** Four pictures, a portrait, a landscape and two portraits: the portraits are as tall as their rows in [1, 3] and in [2, 2] alike, so the smallest picture ties, and [1, 3] is taken for coming first, which leaves the most room empty.
- **Equal places waste room** where portraits and landscapes share a row: a portrait in half the width, a landscape in a third.

**Balanced rows**: each picture as wide as its shape at its row's height, each row its own height, the heights set so the smallest picture is as large as it can be and what height is left going to the rows not yet the room's width; the split whose smallest picture is largest is taken, then the one covering most of the room, then the fewest rows, then the rows most even in count. The pictures stay in the list's order. [mocks/viewer-layout.html](../mocks/viewer-layout.html) draws each case.

Measured on a room of 995 × 670 points, gaps of 8, captions of 22 (the smallest picture and the pictures' cover, as shares of the room):

| Pictures | Today | Balanced rows |
|---|---|---|
| Four: portrait, landscape, two portraits | [1, 3]: smallest 9.5%, cover 39% | [2, 2]: smallest 9.5%, cover 50% |
| Five: as the first screenshot | [2, 3]: 9.5%, 61% | [2, 3]: 9.5%, 72% |
| Three: landscape, portrait, landscape | [3]: 10.6%, 45% | [1, 2]: 13.7%, 58% |
| Twelve, mixed | [4, 4, 4]: 3.8%, 63% | [4, 4, 4]: 3.5%, 84% |
| A burst of six, one shape | [3, 3]: 10.6%, 64% | the same |
| Two portraits | [2]: 42%, 84% | the same |

Pictures of one shape, a burst, come out as an even grid either way, so the difference is all in mixed sets, where balanced rows cover more and the smallest picture is never smaller, but for twelve mixed (3.5% against 3.8%, for 84% covered against 63%). A grid as a setting was weighed and left (the owner, 2026-12-05): its one gain is places that move less as pictures come and go, which the pictures sliding to their new places already makes easy to follow. "And N more…" takes the shape of the pictures shown, on average, and its place in the last row as any other.

## The places beyond twelve

- **The lead is always shown.** The items shown are a page of eleven from the selection, in the list's order; ← and → past the eleventh turn to the next page, and before the first to the one before, as the lead moves. The last page is filled from the end, so it holds eleven too (the owner, 2026-12-05: thirteen selected showed a page of two).
- **A click on "and N more…" turns to the next page**, the lead its first item.
- Commands act on the whole selection, the pages not shown too, as a list's act on rows scrolled out of sight; Undo brings back what ⌘⌫ took.

## Selecting

- **The Viewer's gestures select as a list's do**: ⇧→ and ⇧← extend to the next and previous item, ⌘-click puts one in or takes it out, ⇧-click selects the run, a plain click selects one alone. No count beeps, and no kind is passed over.
- **The strip chooses what is selected; the places choose the lead** (the owner, 2026-12-05):
  - **A plain click in the strip selects that item alone, selected already or not**, as a plain click on one of several selected items does in Icons and the lists (`ContentSelection.afterPress`, on the mouse coming up, so the whole selection can still be dragged out). It is the way to see one of several alone. This replaces Survey's and Compare's own strip clicks, which moved the active picture or the candidate and kept the selection.
  - **A click on an item's place moves the lead there, the selection kept**, and on a picture zooms as well (above, "What Sync does to a gesture").
  - ← and → move the lead too, the selection kept.
  - Capture One's way, a click on a selected item in the strip moving the lead, was weighed and left: the strip would differ from every list in the app, for selected items alone, and narrowing to one would take ⌘-clicks.
- **A picture's ✕ takes it out of the selection, and ⌫ the lead**, and so off the screen, nothing done to its file, the others sliding to their places: culling takes out the rejects and then tags what is left with one key. These change the selection, as a ⌘-click does, and are no command on files, so they don't break "every selected item".

## What it replaces in `docs/decisions/views.md`

- "One file, Compare and Survey are three layouts of the selection": Survey goes; Compare stays a layout with its select and candidate, and "Pictures alone take part: other kinds selected with them stay selected and ringed" goes with Survey.
- "Commands act on the selection, as in a list; in Compare and Survey on the active picture": in the Viewer as in a list, every selected item.
- "Survey shows two to six pictures together", "Survey grows and shrinks with the selection" and all under them: Survey's keys (⌫ stays, as taking out of the selection), Return and the Survey waiting behind, Esc ending Survey, six and the beep, the pictures-only run (2026-12-05), and Survey's own strip clicks.
- "An ⌥-drag moves one picture alone in Compare and Survey" and Link Pictures Again (L): Sync Pictures.
- "Survey (⇧⌘Y anywhere, N in the Viewer)", its Settings → Shortcuts row, and its palette entry.
- Compare's "← and → step the candidate through the selected pictures where three or more are selected" stays unless the owner says otherwise.

## Steps

1. **Balanced rows**, in `SurveyLayout` (to be renamed with Survey): the layout above and its tie-breaks, with tests of the cases in the table. It stands alone and improves today's Survey at once.
2. **Sync Pictures** in place of Link Pictures Again, for Compare and Survey as they are: the toggle, its menu item, key, button and Show in Toolbar row, ⌥ flipping a gesture, the click lining up and the drag keeping each picture's place.
3. **The Viewer shows the selection**: two to twelve places, "and N more…" and its pages, the lead ring; Survey's state, keys, commands and title removed; ⇧→, ⇧←, ⌘- and ⇧-clicks as a list's.
4. **Commands act on every selected item in the Viewer**: the tag keys, ⌘⌫, the menus.
5. **The words**: `docs/decisions/views.md` ("What it replaces"), `docs/features.md`, the guide's Photos and Viewer pages and their pictures, Help and its goldens (`Tests/Golden/help-content.json`), Settings → Shortcuts, the README's shared sections where they name Survey.

Each step ends with its own tests and a scoped `scripts/ci.sh`, and the last with a full run.

## Settled before building (the owner, 2026-12-05)

- **Every selected item has a place**, so the screen is always the selection, drawn as one of two sorts ([mocks/viewer-mixed-items.html](../mocks/viewer-mixed-items.html)):
  - **Previews**, anything whose content can be drawn (a PDF's first page, a document's, a slide, a movie's frame, as Quick Look makes them), take places by their own shape in the balanced rows, as pictures do, as large as a picture's would be: the content is worth seeing, and a contact sheet or a slide reads at that size.
  - **Icons**, what has nothing to draw but its icon (a folder, an archive, an app, a file Quick Look can't draw), are drawn at most 128 points, on their row's line, and the layout gives them no more room than that: a folder drawn as large as a picture says nothing more and takes the pictures' room. **128 points always**, icons alone too: one size, a second for a selection of folders alone weighed and left.
  - Zoom, drag and Sync are pictures' alone; a click on another kind's place makes it the lead, and to read a text or a PDF a plain click in the strip selects it alone.
  - Places for pictures alone, "and N more…" counting the rest, were weighed and left.
- **Space on several items from a list shows them side by side**, as it follows: today it shows one large, ← and → stepping through them.
- **The Info panel shows the lead's**, as today; the selection's, as Finder's Get Info on several, was weighed and left.
- **Esc with several shown goes back to the view before**, the selection kept, as with one: there is no level between.
- **Compare as a pinned picture** (C pins the lead to the first place while the selection moves on) was raised and not taken up: Compare stays as it is, on the shared toggle, its candidate still stepping through the selected pictures where three or more are selected.
- **Nothing selected shows an empty Viewer** (the owner, 2026-12-05: "this makes sense even more when you think about two panes and one is following the other"): the Viewer view with nothing selected says so ("No Selection", and that a click in the strip or → and ← choose a file), as every other view shows nothing selected.
  - **⌘6 (View ▸ as Viewer) selects nothing**, as no other view's key changes the selection; replaced "As Viewer with nothing selected selects the first file".
  - **A folder opened in the Viewer view starts with nothing selected**, as in every view; the folder's first file shown at once was weighed and left for this rule.
  - **Space with nothing selected opens the Viewer view on that empty state** (the owner, 2026-12-05), rather than doing nothing.
  - **Follow shows the empty state when the pane it follows has nothing selected**, rather than the last item it showed.
  - **→ and ← with nothing selected select the first and the last file**, as a list's arrows do.

- **The status bar is every view's** (the owner, 2026-12-05): its right side is the selection's summary as in every view, "X of Y selected · 2 MB" with Calculate for folders, the same control reused; its left side, in place of the path bar, says only what the item on screen is: a picture's pixels and zoom, a PDF's or a document's page and zoom, a text's line, length, language, encoding and line ending, with several shown the lead's. No size or count there: the right side has them. With nothing said of what shows (a folder's card, nothing selected) the path bar is back, as in every view. Narrow, the left side gives way first.

## Memory, RAWs and reading ahead (the owner, 2026-12-05)

- **What is on screen is outside the cache's budget where it is made for the screen**, as for one picture: the part of a zoomed picture made at its own pixels, in Compare and with several shown alike. Pictures shown together never make a whole, More too: zoomed to 100%, each makes only the part its place shows, so twelve 50 MP pictures cost about twelve places' worth, not twelve wholes.
- **Each picture shown with others is decoded at its place's size**, with some room to grow, not at the screen's (Survey's were made at the screen's so Return could show one alone at once, and Return is gone): made again larger if its place grows (fewer items, a window made larger), and at the screen's size once it shows alone. Twelve then cost about one screen's worth. These pictures are counted in the budget, as the file shown's are, and never let go while shown.
- **RAWs show their embedded JPEG among several**, the RAW rendered for a picture once it is zoomed in, only the part shown made at its own pixels.
- **Nothing is read ahead while several show**, More too: no next page, no files around them. Shown alone again, the usual reading ahead and, with More, the whole made in the background come back.
- **Items that leave the group stay in the cache** as any file stepped away from, the least recently used going first within the budget.
- **A new order keeps the selection in the Viewer view** (decided while building it, 2026-12-05): another order starts a list at the top with nothing selected, but the Viewer shows the selection, and nothing selected would leave "No Selection" on screen after a sort; what is on screen stays, in its new place in the strip.
