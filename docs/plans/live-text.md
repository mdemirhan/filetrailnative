# Live Text in the Viewer: select and copy the text in a picture

Live Text finds the text in the picture the Viewer shows, on the Mac itself, so it can be selected and copied as text, and makes its dates, addresses, phone numbers, links and QR codes something to click.
It is VisionKit's own overlay (`ImageAnalyzer`, `ImageAnalysisOverlayView`), the one Preview and Photos use, turned on by a picture tool of the Viewer's.
The mock it was decided from is [Live Text Viewer Mock](https://claude.ai/artifact/18Wcd319cKQXbtXJqDR4gc). Its corner buttons, Look Up and Copy Subject were dropped afterwards (below).
Built 2026-12-06; what the spike found and what changed while building are at the end.

## Decided (the owner, 2026-12-05)

- **What it does**: text selected by a drag and copied; every line it found outlined while it is on; dates, addresses, phone numbers and links underlined, a click giving the system's actions for each (a new calendar event, the address in Maps, a call, the link opened); QR codes and barcodes found, a click opening the link one holds.
- **No network, so no Look Up.** File Trail makes no network connections ("No network connections" in [privacy.md](../privacy.md)), and that promise isn't broken for this. The results of Visual Look Up come from Apple's servers, so it is never asked for: the analysis is `.text` and `.machineReadableCode` only, never `.visualLookUp` (built: `.text` only, as macOS gives no codes; "What changed while building"). Copy Subject goes with it, as it needs the same analysis. The overlay's own text menu loses Look Up and Translate too, since both may ask Apple's servers (below, "The right-click over text").
- **No floating controls over the picture.** Nothing else in File Trail floats over a picture as a bar of buttons, so the overlay's corner buttons aren't shown. **Live Text is a button on the Viewer's bar and an item in its Picture menu**, as Histogram and Focus Peaking are.
- **One picture shown alone, in the Viewer view only.** With several pictures shown or in Compare, Live Text is off: **its bar button is hidden**, as the bar hides the Histogram's and the Info's there ("Several shown have the buttons that act over them" in [decisions/views.md](../decisions/views.md)); **its Picture menu item is dimmed**, as a tool that doesn't apply is ("Within a picture, a tool that doesn't apply to it … is dimmed"); its key beeps. Back on one picture, it shows again as the pane has it. It isn't in Preview Grid, Preview Rows, the Info panel's picture, the Navigator or Quick Look. A passing look (Space) is the Viewer view, so Live Text works there too.
- **It does work only while it is on.** Nothing is analyzed while it is off. When it is on, only the picture shown is analyzed, once per file, and nothing ahead of it. A file left before its analysis ends has it cancelled.
- **This replaces a decision**: "copying an image or its text" is among the ideas dropped from the Previews plan ([decisions/views.md](../decisions/views.md), the Previews view's "Dropped" list). Live Text brings copying a picture's text back, in the Viewer. The line is changed to say so.

## Decided while planning (the owner may overrule)

- **A picture tool kept per pane, off at first**, as Focus Peaking is: `PictureToolsShown.liveText`, the pane's and then the app's when turned, kept in a saved tab, at quit, in a tab view and in a folder's own view, with a row in Tab View Options' and Folder View Options' Picture Tools. Off at first, so a Mac that never turns it on never analyzes a picture.
- **While on, the text found is highlighted**: the picture dimmed a little, each line outlined, the detected items underlined (`selectableItemsHighlighted`). That is the sign that it is on and of what it found. A picture with no text shows nothing more, and Copy Text in Picture is dimmed. There's no message.
- **A press on text selects; anywhere else the picture behaves as today.** Over text the pointer is an I-beam and a drag selects, a double-click a word and a triple-click a line. Elsewhere, a click zooms and a drag moves the picture as now. A click on an underline or a code gives its actions.
- **Esc clears a text selection first**, then goes back one level as today (the find bar, Edit, Compare, out of the Viewer view). It doesn't turn Live Text off, as it doesn't turn off the Histogram.
- **⌘C copies the selected text** while text in the picture is selected; with none selected, it does what it does today. ⌘A stays the strip's: it selects every file, as now. Copy Text in Picture copies all the text.
- **The zoom, the place and the turn** move the outlines and the selection with the picture. The selection is cleared when another file shows.

## The commands, buttons and keys

Every new command is a row of `ShortcutCommands.all` and follows [process/commands.md](../process/commands.md). There are two new commands and no new menu bar items.

### Live Text (new)

| | |
|---|---|
| Table row | `viewerLiveText`, label "Live Text", group Viewer |
| Key at first | **T**, a viewer key as H and E are: the Viewer's only while it has the keyboard, typed by text being edited and by the find bar. No viewer command has T today. ⌘T (New Tab) is untouched. |
| Settings → Shortcuts | A row in the Viewer group, so T can be changed or cleared there. Not `keyless`. |
| Picture menu (the Viewer bar's) | "Live Text", with its checkmark and T, in the tools group after Info over Picture. Dimmed with several shown, in Compare, and before the picture is drawn. |
| Viewer bar | A button with `text.viewfinder`, tooltip "Live Text (T)", in the picture's tools group after Info. Blue while on, as the other tools are. Hidden with several shown or in Compare. Left out for room with "each picture tool" in the order the bar already has. |
| Show in Toolbar | `ViewerToolbarItem.liveText` under the Picture Tools heading, **ticked at first**, so it is found. Restore Default Toolbar ticks it. |
| Command palette | Listed by the table. It runs as a window key, so it is named in `CommandPalette.run(of:)`'s `.windowKey` case, and given `text.viewfinder` in `CommandPalette.icon`. |
| Help | A `HelpContent.shortcutItems` line under Photos: "Select and copy the text in the picture shown, and open its links and codes" (built: "…and open its links", with no codes) (under 80 characters, no period). A row in the Photos topic's picture tools: "{viewerLiveText} finds the text in the picture, to select and copy it." |
| Availability | `ViewerPictures.applies` gives it with one picture drawn and shown alone; never with several shown or in Compare. |

### Copy Text in Picture (new)

| | |
|---|---|
| Table row | `viewerCopyPictureText`, label "Copy Text in Picture", group Viewer |
| Key at first | None, as none was asked for. It can be given one in Settings → Shortcuts (not `keyless`). |
| Picture menu | Right after Live Text. Dimmed while Live Text is off, while the picture is being analyzed, when it found no text, with several shown and in Compare. |
| Viewer bar | A button with `doc.on.doc`, tooltip "Copy Text in Picture", right after Live Text's, shown only where Show in Toolbar has it ticked. Hidden with several shown or in Compare, as Live Text's is. Dimmed where its menu item is, as the bar dims Next File at the last file. |
| Show in Toolbar | `ViewerToolbarItem.copyPictureText` under the Picture Tools heading, **unticked at first** (the owner, 2026-12-05). Restore Default Toolbar unticks it. |
| Command palette | Listed by the table, named in the `.windowKey` case. No symbol, as the palette gives Copy none. |
| Help | A `HelpContent.shortcutItems` line under Photos: "Copy all the text Live Text found in the picture shown, line by line". |
| What it copies | The analysis's `transcript`, as plain text, lines kept. A note says "Copied N lines", as a copy says what it took (built: the "Copied text" toast with the count of lines). |

### The Viewer's Picture menu

Both commands are items of the Viewer bar's Picture menu (`camera.aperture`), in its tools group:

| Item | Where | Key | Checked or dimmed |
|---|---|---|---|
| Live Text | after Info over Picture | T | checked while on; dimmed with several shown, in Compare, before the picture is drawn |
| Copy Text in Picture | right after Live Text | none at first | dimmed while Live Text is off, while analyzing, with no text found, with several shown, in Compare |

### Right-click menus

- **On selected text, a menu shows**: the overlay's own, as in Preview. It holds Copy, Share… and the system's web search (which opens the browser, the browser's own connection, as a link opened from a file is). Look Up and Translate are taken out of it in the overlay delegate's menu call. Nothing of File Trail's is added.
- **On a QR code, a barcode or an underlined item, a menu shows too**, as a plain click does: the system's actions for what it holds. For a link or a code these are open the link, copy it and share it. For a date, a new event or the day in Calendar. For an address, Maps. For a number, a call or a message. The mock drew these as panels; macOS shows them as a menu. Which items it has on macOS is checked in step 1, and any that would ask Apple's servers is taken out.
- **Anywhere else on the picture**, the right-click is the list's item menu, as today, with nothing new: the Viewer's right-click is the list's, and a picture's text isn't an item.

### What doesn't get a new command

- **A Copy item for the selected text alone**: none (the owner, 2026-12-05). ⌘C and the right-click menu over the selection copy it.
- **The app's menu bar at the top of the screen**: no new items. The Viewer keeps what it does in its own bar and menus ([decisions/views.md](../decisions/views.md), "Chosen over … a Viewer and a Picture menu in the menu bar"). **Edit ▸ Copy (⌘C)** copies the selected text while there is some in the picture: the same command acting on what is selected, so no new row. Its title stays "Copy".

### The tables and goldens they touch

- `PictureTool` and `PictureToolsShown` (`liveText`: Codable with a default for settings saved before it, `rows`, `summary`, `changes(from:appliedTo:)`), and `ViewerToolbarItem` (`liveText` and `copyPictureText` under the Picture Tools heading; only `liveText` among the default ticks).
- `ShortcutCommandTable` (two rows), `ShortcutSettingsModel` where the viewer's rows are listed, `CommandPalette` (`.windowKey`, `icon`), `HelpTopics` (two lines, one row).
- Goldens, by hand: `shortcut-resolution.json` (two bindings, T in `commandByShortcut`) and `help-content.json` (the lines). `command-availability.json` and `toolbar-sanitize.json` name no Viewer command or button, so they didn't change, nor did any search case of `help-content.json`.
- The lists kept by hand in `ShortcutsTests` and `ApplicationMenuLayoutTests` where they name the viewer's commands.

## How it is built

- **One `ImageAnalyzer` for the app**, as Apple advises, with `ImageAnalyzer.isSupported` checked once; on a Mac where it isn't, the button and the menu items don't show.
- **What is analyzed**: the picture as shown (the embedded JPEG or the RAW rendered, whichever shows; J changing it is a new analysis), upright, decoded at a size large enough for small print. The size is measured in step 1: the picture drawn at the screen's size reads headlines but may miss a receipt's small print, and a 45 MP RAW at its own pixels is costly. The result is kept with the file, as its faces are, and forgotten when the file changes on disk.
- **The overlay**: an `ImageAnalysisOverlayView` in the `PicturePanel`, following the image view's zoom, place and turn, with `preferredInteractionTypes` `.textSelection` and `.dataDetectors`, highlighted while on, without corner buttons. Step 1 decides between two ways of placing it: inside the canvas the scroll view zooms and turns (which would follow for free), or over the image view with `contentsRect(for:)` from `pictureFrame` and the turn.
- **Events**: the overlay takes presses over text, codes and detected items; anywhere else the image view's own click-to-zoom, drag and hold go on as today.
- **Battery**: no work while off; one analysis per file while on; none ahead; cancelled on leaving. A line goes in [state/battery.md](../state/battery.md), as Zoom to Next Face's does.

## Steps

1. **A spike, kept out of the branch**, answering in this plan before anything is built:
   - whether the overlay follows the scroll view's magnification and the canvas's turn, or needs `contentsRect` and an orientation of its own;
   - whether presses away from text reach the image view (zoom and drag kept);
   - whether QR codes and barcodes are clickable on macOS, and what a click does;
   - which items the overlay's menu has, and that taking out Look Up and Translate works;
   - whether ⌘C reaches the overlay with text selected, and how the Edit menu's Copy routes to it;
   - the time to analyze at the screen's size, at 2,048, 4,096 px and at full size, for a 24 MP JPEG and a 45 MP RAW;
   - **that no network connection is made**: with Live Text on, while analyzing, selecting, copying and clicking a date, a link and a code (`nettop -p` on the app, and the menu items checked one by one).
2. **The model and the commands**: `PictureToolsShown.liveText`, `PictureTool.liveText`, the two table rows, the palette, Help and the goldens, with their tests passing (`scripts/ci.sh --scope 'CommandPalette|Shortcut|CommandAvailability|ApplicationMenu|Toolbar|HelpContent|PictureTools'`).
3. **The analysis and the overlay**: the shared analyzer, the analysis per file with its cancelling, the overlay in the panel following the zoom, the place and the turn.
4. **The Viewer's parts**: the two bar buttons (Copy Text in Picture's unticked at first) and their hiding over several and in Compare, the Picture menu items and their dimming, T, Esc, ⌘C, Copy Text in Picture, and the overlay's menu without Look Up and Translate.
5. **Tests**: `PictureToolsShown` read back from settings saved without `liveText`; availability alone, with several shown and in Compare; the bar's `applies` hiding it over several; Copy Text in Picture's text from a transcript. The hand check goes through a scratch `--automation` scenario ([tools/capture/README.md](../../tools/capture/README.md)) on a picture with text, a QR code and a date, never with real keys or windows taking the keyboard.
6. **The docs**: [decisions/views.md](../decisions/views.md) (Live Text among the picture tools, the bar's groups and Show in Toolbar's defaults, the Picture menu's list, T among the viewer's keys, Esc's levels, and the dropped line changed); [features.md](../features.md) and the guide's Photos page; Help as above; [state/battery.md](../state/battery.md).

## Left for later

- The text viewer's own right-click menu is the system's text menu, which may have Look Up and Translate too. It is checked on its own after this, under the same promise.

## The spike's answers (2026-12-06, macOS 26.2)

- **Placing the overlay**: over the image view, its contents rect the picture's place as drawn (`PictureTextView.contentsRect`), told again at every zoom, move and layout. VisionKit can't turn its overlay: the picture is analyzed with the orientation it shows at (`.right` turned right), which places the text on the turned picture and reads it upright. Inside the canvas the scroll view zooms was not needed.
- **Presses**: the overlay takes every press over it, so the view around it lets through only those over text or a detected item (`hasText`, `hasInteractiveItem`); the rest reach the picture, its click to zoom, its drag and its hold as before. VisionKit's `hasText(at:)` takes a point measured from the overlay's top left, as UIKit measures, though the overlay runs up from its foot: given in the overlay's own points, a press on a line asked of the line mirrored about the middle.
- **QR codes and barcodes**: VisionKit on macOS returns none, with `.machineReadableCode` alone or with `.text`, for a generated QR code 580 pixels wide that Vision's `VNDetectBarcodesRequest` reads. Left out (below).
- **The menus** (macOS 26.2, each item's action read in the hand check): over any text, Look Up and Translate (both `_rvMenuItemAction`), Search With Google, Copy Text, Share Text…, Copy Image and Share Image…; above those, over a date, Create Event, Create Reminder and Show This Date in Calendar…; over an address, Add To Contacts…, Show Address and Copy Map URL; over a link, Quick Look Link (`_openPreview`) and Open Link; over a phone number, Add To Contacts…, a call with the iPhone, FaceTime, FaceTime Audio, a message and Large Type. `PictureTextMenu` takes out Look Up, Translate and Quick Look Link, which loads the page in the app; seen taken out in the hand check, by their actions, so in any language.
- **⌘C**: Edit ▸ Copy over a picture copies the file (Viewer's rule); with text selected in the picture it is the Viewer's to act on (`copiesWhatIsSelected`), and the selection's own Copy takes it.
- **Timings** (Apple M4 Max, a 6000 × 4000 JPEG of text, three runs, the first slower): about 200 ms at 2,048, 3,456 (the screen), 4,096 pixels and full size alike, and the same lines of 34-pixel small print read at each: VisionKit makes the picture smaller itself. A 50 MP RAW's own pixels (8,640) are refused ("Max supported dimension is 8192"). So the picture drawn, at the screen's size, is what is analyzed, and nothing is decoded for it.
- **No network**: `lsof -i` on the process and `nettop` while analyzing showed no connection, nor `lsof -i` on the app, polled every 0.3 s, through the hand checks: selecting, copying, the menus over a date, an address, a link and a number, and clicks on each. A force click or a three-finger tap over the text (Look Up) is kept from the overlay at the window (`PictureTextView.takesLookUp`); that couldn't be tried without a hand on a Force Touch trackpad.
- **The floating controls**: `setSupplementaryInterfaceHidden(true)` before the overlay has made its bar of quick actions is lost, and the bar shows; hidden as the overlay says its button became visible (its delegate call), it never draws.

## What changed while building

- **Show Address is kept** (left for the owner to confirm): over an address it shows macOS's own map card, a remote view of a system service, in a popover; no connection was seen from the app's process while it showed, though the card's map comes from Apple's servers through that service. It can't be told from Add To Contacts but by its English title (the same action, tag and kind of private object), so taking it out would hold in English only.
- **No QR codes or barcodes**, as macOS's VisionKit gives none (above). Building them from Vision's barcode reader would be a second overlay of our own, with its own clicks and menus: left for the owner to decide.
- **A turn analyzes again** (about 0.2 s), each turn's kept while the picture stays drawn, rather than once per file, as VisionKit places the text by the orientation it was analyzed at.
- **The command palette gives Live Text no symbol**: no Viewer tool has one there (`CommandPalette.icon`), so it follows them.
- **Copy Text in Picture's note is a toast**, "Copied text" with the count of lines, as Copy Contents says its copy.
- **A picture drawn anew is analyzed anew**: coming back to one picture from several, the picture is drawn again and its text found again, rather than kept by file. A read again of the same file (its sidecar changed) keeps the text shown and found, its selection too, as faces and scores are kept (`takeBackFindings`); a RAW's embedded JPEG's text stays over it while the RAW rendered is analyzed, the two the same shape.
- **No Live Text for an animation**: its text would be its first frame's over every frame; T beeps and the item is dimmed.
- **The overlay is made the first time text shows** (round 1 of the reviews), so panels whose picture never shows any hold none of VisionKit's views; a scroll or a pinch over the text is passed to the picture, and the keyboard, where a press left it in the text, goes back to the picture as the text goes. Space and ⇧Space page the picture with the keyboard in the text.
- **The overlay is kept about the picture's middle** (found by the owner after landing): VisionKit draws a selection as though the picture were in the middle of its overlay, whatever its contents rect says (its highlight layer takes the contents rect as its bounds about the picture's middle), so with the picture moved while zoomed, or zoomed at a point, a selection followed the pointer and copied right but was drawn off the text, by more the further off the middle. The outlines and presses were right. The overlay is now the smallest box about the picture's middle covering the view (`PictureTextView.overlayFrame`), clipped to the view, so its contents rect is always in its middle; fitted it is the view, as before. At most it is about the picture's size as drawn, which VisionKit's own layers already are: at 1600% in a corner of a 5167 × 6000 picture it was 78,658 pt wide, with no layer given a backing store but VisionKit's small icons and the app's memory unchanged (552.4 MB before, 552.8 MB after), and no layer animating after a move, so nothing trails a scroll. Placed again at every move, it is laid out at once so a press finds the text at the size it is now; while Live Text shows over a zoomed picture, a move costs about 0.1 ms more.
