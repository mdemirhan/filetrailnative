# Decisions: File operations and the clipboard

Copy, move and Replace, what protects files while they run, Undo, folder sizes, the clipboard, Paste as File, Copy Contents, Share, Convert Images, and aliases and symbolic links.
Part of the owner's decisions: [the index](../decisions.md) lists the other parts, and [principles.md](../principles.md) says how a decision is weighed and when to ask about one.
What in the write engine must not be taken out is in [must-stay.md](must-stay.md).

## Copies, moves and Replace

- **A full disk ends a paste.**
  The first "no space" error stops the run, the rest is "Not started", and a partly copied folder is not put in place.
  There is no free-space check before a paste starts yet: [plans/free-space-check.md](../plans/free-space-check.md).
- **A file moved to another disk goes even if the disk refused an extended attribute.**
  A refused attribute is skipped on purpose (most files carry `com.apple.provenance`, and FAT and exFAT refuse many);
  only a resource fork that can't be written fails the copy.
  An attribute that fails for lack of room or a disk error (`ENOSPC`, `EDQUOT`, `EIO`) fails the copy too (2026-11-20): on a full FAT or exFAT disk the "._name" file that holds the attributes can't be made, and skipping it lost a file's tags and comments with its original.
  A copy that fails over an attribute or the fork removes the file it had made (2026-11-21), so no empty file is left under the item's name.
- **A copy is checked for its source's whole resource fork** (`ft_check_resource_fork`).
  A copy that reports success with less of the fork than its source fails, with ENOSPC when the destination hasn't the room, EIO otherwise, and is removed as any failed copy. copyfile was once seen to report success with no fork at all on a full disk;
  one way to that was found and closed (2026-11-15), but whether it was the one seen wasn't shown, so the check stays.
- **A move to another disk is written out to that disk before the original is deleted** (2026-11-20).
  Copied, an item may be only in memory or in the drive's cache;
  deleted then, a power cut leaves it nowhere.
  Files moved one by one, and those of a folder merged into one that is there, are copied first and written out once at the end of the paste, however it ends, one flush for each disk they went to (`sync_volume_np`, some 30 ms);
  their originals go only then, each after the same checks, so a crash part way leaves files in both places and loses none.
  A folder is written out once, whole, when it is in place;
  a file put in place of another is flushed on its own (`F_FULLFSYNC`).
  A disk that can't be told to flush (some network disks) is left to itself, and a copy that fails to be written out keeps its original and says so.
  While this runs the progress card says "Finishing…" and the Activity list "Finishing", as Stop no longer stops it and a slow stick can take long;
  the paste says so once, before the first flush, and only when it has such originals to remove.
  Replaced a flush of each file as it was copied, 4 ms against the 0.07 ms a small one takes to copy.
- **A folder that goes whole or not at all stops at its first failed item** (2026-11-20).
  A folder moved to another disk, and a Replace's new folder, copy nothing more once an item failed;
  the hidden copy is cleared away and the result names that item.
  Whole or not at all stays, as a folder left half on each disk is harder to follow and to undo.
  A plain copy goes on and is put in place with its failures named.
  Replaced copying the rest and throwing it away, a 200 GB folder for one file too large for the disk.
- **The journal entry that guards a moved item's only copy is flushed to disk**, once per Replace;
  other journal entries aren't, for speed.
  A folder moved to another disk keeps its journal entry until the originals are gone, so after a crash in between recovery says what was left of the original and where.
  The gaps that remain are in known-issues.md.
- **A rename of several items is of one disk** (the owner, 2026-11-20).
  The journal entry that guards a rename records one disk, which after a crash tells an item whose disk is away from one that is done with;
  a disk for each item would change the journal's format, and such a rename only comes from search results that span disks.
  So the Rename sheet says "These items are on more than one disk.
  Rename them one disk at a time." as soon as it has checked the items, with Rename off and Return doing nothing, the new names still shown;
  the rename itself refuses with the same words whatever asked for it, before anything is moved aside, written down for recovery or kept for Undo.
  An item is on the disk of the folder it is in, a link to that folder followed;
  a folder that can't be read counts for no disk, and its items fail for their own reason.
  The sheet judges every item it was opened on, also those the settings would leave unchanged, as it says so before any setting is typed;
  the rename judges the items it is asked to rename.
  Several folders of one disk are renamed together as before.
  Recovery takes an entry written before this as it did: its items are kept only while another disk is where the first item's folder was.
  The journal's format is unchanged.
- **A disk mounted in a folder is never replaced** (2026-11-20).
  A folder on another disk than the folder holding it is where a disk is mounted (a share at `~/mnt/server`, a disk image at a mount point of its own).
  Replacing it would put the whole disk in the Trash, or, where there is no Trash and "delete for good" was agreed to, delete every file on it.
  The paste review doesn't offer Replace for it ("Can’t replace: It is a disk mounted here."), and the paste refuses it again when it gets there, before anything is moved aside, as the disk may have been mounted since;
  the pasted item stays where it was.
  It costs one look at the holding folder for each folder replaced, and nothing for a file.
  The review counts the folder a disk is mounted on as one item of the folder that holds it, and neither its counts nor the paste's look inside go into that disk;
  only a pasted folder of the same name is still compared with it, as merging into it needs.
  Merging into such a folder is as it was;
  a folder that holds one further in is still offered, as the Trash takes it with the disk inside.
  With no Trash, a folder with a disk mounted further in is refused with nothing deleted and a message naming the disk, found by the locked-item look every delete for good makes after its question.
- **What a later try of leftover work finds is told as at start.**
  A move found in place, a rename put back, a folder put in place: shown under "Work was cut short when File Trail last stopped", in a dialog of their own.
  Each message is told once, so an entry whose record can't be removed doesn't repeat itself every minute.

## Replace Older

- **Replace Older brings a copy up to date, and is offered only where dates can be trusted** (2026-11-19).
  A "For all conflicts" answer for copies and moves: folders merge, and a file replaces the one there only when its modification date is later by more than the disks can blur;
  every other file is left as it is.
  Copies keep their dates, so running it again replaces nothing.
  - **The tolerance is the coarsest of the disks involved**: APFS 1 ms, exFAT 10 ms (measured), HFS+ 1 s, SMB shares 2 s.
  - **It isn't offered at all on FAT**, which keeps local time with no time zone, so a daylight-saving change or a trip shifts every date by an hour, **nor on any other disk** (NFS, AFP, WebDAV, NTFS, unknown).
    The button is absent, and Help says why.
  - **Packages aren't compared** (2026-11-20).
    A package's date is its outer folder's, which stays as it was when something deeper inside changes, so a virtual machine or a Photos library changed in place looked "Not newer".
    Such a package is left as it is, with "Package · not compared", and a move leaves the source package where it was;
    Replace can still be chosen on its row.
  - **A clash of kinds is left as well**, and the result says Replace Older left it, as what Add Missing leaves says Add Missing left it, not "you chose Skip".
  - It decides per file, inside merged folders too, and goes through Replace's own checks;
    a choice made for one row wins.
    What it replaces inside merged folders is undone as any Replace is (2026-11-26).

## Undo

- **An operation that can't be undone stays in the Undo history, and what was done before it can still be undone** (2026-11-20).
  A move to another disk, a copy to a disk without a Trash, Empty Trash: each is kept where it happened, with what it was and why it can't be undone, and the Undo History list shows it there, dimmed, with a lock.
  Undo that meets one undoes nothing and says so in a toast, once;
  the next Undo takes the operation before it, as stepping past it silently would undo something not meant.
  Until then Edit ▸ Undo reads "Can't Undo" and stays on.
  Once passed, the entry is listed under its own heading, "Can't Be Undone", above the Undo heading, so the Undo heading sits over what Undo takes next.
  An operation undone past such an entry must find the very item it acted on, not another of the same name and kind, and is refused otherwise, as the operation in between may have put another item there.
  Operations after every such entry, and Redo, still take an item of the same kind under the same name, for a document another app saved by replacing its file;
  an item with no id (FAT, exFAT) goes by kind, as there is nothing else to go by.
  Replaced emptying the history, which made an ordinary move to a USB stick cost every earlier Undo.
- **A merge is undone item by item** (the owner, 2026-11-26).
  A folder pasted into one of its name already there is one Undo, named for the folder picked ("Move of “Photos”"), and each item it put in is undone on its own, as an item picked would be: a copy goes to the Trash, a moved item goes back, a Replace inside puts back what it replaced, and a folder merged inside is a merge of its own.
  One changed or gone since is left, and said, and the others are still undone.
  A folder a move took every item out of, and so removed, is made again where it was before its items go back, with its tags and Finder's information, its access rules, mode, flags and date;
  refused, with its items left where the merge put them, when another item has its name there now or the folder it was in is gone or another.
  It has a new file id, which every other Undo and Redo then knows it by.
  Redo merges again, and removes that folder once nothing is left in it but Finder's view settings.
  Left out: the folder's creation date and Finder's view settings for it, which a merge deletes with the folder;
  a merge onto another disk, which can't be undone as any move there can't.
  Replaced a merge that couldn't be undone at all, said in the review sheet and the paste's questions ("Merging can't be undone").

## Folder sizes

The plan, built, is [records/folder-sizes.md](../records/folder-sizes.md).

- **A folder's size always says its size on disk** (the owner, 2026-11-26), "2.7 MB (2.7 MB on disk)" too, in the Info panel and wherever a folder's size shows, as a file's Size in the Info panel always does.
  Before, it was left out when the two read the same, so it showed for some folders and not for others: one of many small files takes more room than it holds, one of a few large files about the same.
- **Calculating a folder's size is best effort** (2026-11-17).
  What can't be measured inside the folder (a sub-folder gone, replaced, renamed or unreadable, one reached through a folder swapped for a link, a listing broken part way) is left out, and the size of the rest is shown;
  a measurement fails only when the folder itself can't be measured.
  Folders without permission to read count as empty, as in Finder;
  hard links are counted each time they are met, and iCloud files not on the Mac as they are.
  The code keeps whether each size is complete and why, with nothing shown for now.
  Replaced failing, which gave no size at all in `~` and `~/Library`, where apps change files all the time.
- **A folder size asked for is never stopped by another request** (2026-11-16).
  Calculate Size on a second folder waits for the first: both were asked for, and Finder measures both.
  Only Stop, closing the window or quitting end it early.
  A write by the app under it lets it finish;
  the folders that hold the change are given their size but not kept, and are measured again when next asked for (2026-11-20: it used to run again from the start).
  Asking again for a folder being measured or waiting, Recalculate included, joins that measurement, whose answer is as fresh as a new one's.
  At most 10 asked requests wait for the whole app, a run of several folders counting as one;
  past that the oldest waiting one is dropped, never the one running, so a burst of requests doesn't keep the Mac walking long after they stopped mattering.
- **Calculate Size measures again, one folder or several** (2026-11-17), the cost of walking a large selection again accepted.
  A folder being measured or waiting is left to finish.
  The Info panel's Calculate, shown only while a size is missing, measures only what is missing;
  its refresh button measures all again.
- **The status bar measures folders only when asked, from the size's place** (the owner, 2026-12-03).
  Where a size isn't known, "Calculate size" in the accent stands where the size will be ("17 items · Calculate size"), so the line is no wider than once it is measured: it measures what is missing, the folder on screen with nothing selected, else the selected folders.
  A size with a measured folder in it has a small grey refresh button after it ("Calculate Size Again"), which measures them all again.
  **A measurement keeps the line still** (the owner, 2026-12-03: the size flashed out and in on a refresh, as the line, set against the bar's right end, moved with each change of width).
  While the same folder or selection is measured, its size stays as it was, updated in place when the new one comes, and only the 14-point control after it changes: once the measurement has run 0.3 s (`InfoMetrics.calculatingDelay`), the refresh button becomes the stop ring, a thin ring turning around a small ✕ that stands still, as large and as faint as the arrow, in the accent under the pointer, dimmed while it waits for another folder.
  So a quick measurement shows only its new size, and nothing else changes.
  Where there was no size (Calculate size, or other items), Calculate size stays as it was for that moment, then as plain text with the ring after it; there is no "Calculating…" or "Waiting…" in the status bar, search results' line included.
  A click on the control still standing there in that first moment joins the measurement under way, and starts nothing again.
  The ring is the Stop of every measurement, whoever started it, and ends it as any Stop does ("Stop means stop", below).
  The Info panel's size row does the same for the item it shows, and its Calculate stays through that first moment too; the item's last measurement is kept by the panel's model, so its subtitle, Contains and Size's Copy stay as they were until the new one comes, and another item starts from its own state, with nothing of the last one's.
  A folder's stored size is read for them at once (`WindowFolderSizes.entryNow`, in memory), not with the batch the lists ask in on their next turn: a subfolder of a folder just measured showed Calculate size for some 20 ms before its size on each click (the owner, 2026-12-03).
  Replaced: "Calculating…" or "Waiting…" with the search field's filled ⓧ as Stop, the line emptied for 0.3 s and then holding the size without its button (2026-12-03, the same day).
  A size that failed offers Calculate size again, why in its tooltip.
  A disk's top folder, and a disk selected, have neither Calculate size nor the refresh button: either would walk the whole disk, and the Info panel says how much of it is used.
  Search results and a Trash that lists other disks' items have no size, so nothing there.
  The status bar, always on screen, starts no measurement by itself; only the Info panel does.
  Replaced: nothing in the size's place until the size was known, Calculate being in the Info panel and the Info Row only.
- **Folder sizes the app measures by itself give way** (2026-11-16).
  An automatic walk (the Info panel's) of a window not in front stops for any size asked for and for the front window's automatic one, and waits again while its window still describes that folder;
  a tab behind another or a minimized window drops its walk, and a request whose view moved on or closed leaves the queue: a window not looked at shouldn't make the one that is wait.
- **With several folders selected, the app measures each by itself** (the owner, 2026-11-25).
  With Calculate folder sizes automatically on and the Info panel open, the selected folders in the home folder and the bundles anywhere are measured one after another, from the top of the list down, once the selection has stayed 0.5 s: the panel sums the selection, and a selection's size waiting on Calculate went against the setting.
  One automatic walk at a time, so the window still has one automatic request and the rules above hold for each folder.
  A folder being measured stays measured while it stays selected.
  Stop on any of the selected folders, one the app measures by itself or one asked for with Calculate Size or the refresh button, ends the rest until the selection changes, and what was stopped isn't started again: Stop means stop (the owner, 2026-11-25, after a review; it was Stop on the app's own measurement only, so a size asked for and stopped was measured again by itself a moment later, with one folder selected too).
  A selected folder whose size is forgotten after a change under it is measured again by itself, whoever measured it before (the owner, 2026-11-25; it was measured again only when the app hadn't measured it for this selection).
  Replaced: one item selected, or none, only.
- **Folder sizes changed outside the app stay as they were measured** (2026-11-16) until measured again;
  the app's own writes still adjust or forget them.
  Dropped: forgetting or marking the sizes of folders the watchers see change.
- **A folder size waiting for another says "Waiting…"** (2026-11-16), apart from one being measured, so a long wait doesn't look like a slow walk.
  In the Activity list a Calculate Size on several folders is one row, counting those done, with one Stop.
  Dropped: a row "3 more folders" beside the folder being measured, which ended as "No longer waiting" between rows that said "Done".
- **While the Activity list is open no row changes place** (2026-11-17).
  A row whose item ended stays where it was, dimmed, saying how it ended, with no Stop;
  what is new goes to the end;
  only a measurement the app started by itself is taken out, as the Info panel shows its state already.
  Opened again, the list shows only what runs.
  Rows moving up put the next row's Stop under a press aimed at the one that went.
  Dropped: ignoring Stop for a moment after a move (the list still jumped, and presses were dropped without a word).
  The list shows six rows and scrolls past that.
  The ring's count has no background at rest (the owner's choice).

## New items

- **New Folder with Selection (⌃⌘N, Finder's key) puts the selected items in a new folder beside them, and one Undo takes it all back** (2026-11-19), as Finder's does: the folder takes the next free "untitled folder" name and opens for naming;
  one Undo moves the items back out and puts the folder in the Trash, asking first only when something else was put in it since.
  For items of the folder on screen only.
  Each item is a rename into the folder, with no paste review;
  an item that can't be moved is told of, and when none could the empty folder is removed again.
- **New File makes a file from a template, with its own date** (2026-11-19).
  File ▸ New File offers an empty Text File and each plain, visible file of the Templates folder (`~/Library/Application Support/com.filetrail.native/Templates`);
  Save as Template copies the selected files there, and is offered only for files whose name doesn't start with a dot, as New File lists none of those.
  Only a template's contents are copied, so the new file is dated now and takes none of its tags, permissions or quarantine mark (2026-11-20: a copy that can't run can't get past Gatekeeper).
  The new file takes the template's name, numbered when taken, and opens for naming;
  Undo moves it to the Trash.
  New Text File has no key until one is set.

## The clipboard

- **Each item on the clipboard keeps what it was put there for, and the clipboard can be added to** (2026-11-20; [records/clipboard-shelf.md](../records/clipboard-shelf.md)). ⌘C and ⌘X replace what is there;
  Add to Copied Items (⌃⌘C) and Add to Cut Items (⌃⌘X) add the selection with that intent, so files are gathered from several folders and pasted together. ⌘V copies the copied ones and moves the cut ones in one paste, with one review, one progress card and one Undo.
  Dropped: one intent for the whole list (an Add of the other kind changed items added earlier);
  Finder's way alone, with Cut dimmed for files (it took ⌘X from the people who use it);
  asking at each paste of a mixed list.
  - **Move Items Here (⌥⌘V) moves them all whatever their mark**, Finder's key and meaning, so ⌘C then ⌥⌘V moves.
    On a clipboard of cut items it does what ⌘V does, and stays on so the habit never beeps.
    There is no key that copies everything.
  - **Nothing has to be remembered.**
    Paste's second line says what it will do ("Moves 4, copies 3"), the clipboard list is split by intent, Cut above Copied, and the toolbar button shows both counts.
    One file has one intent: put on again with the other, it switches.
  - **Each cut item follows its own rule.**
    One renamed or moved in File Trail is followed;
    one put in the Trash, deleted or moved outside the app leaves the clipboard.
    A toast names it where nothing else says it went (its disk ejected, dragged to another app, erased by Empty Trash);
    Move to Trash and Delete have their own toast, and a copied item leaves without one.
    Replaced any change to one cut item cancelling the whole cut.
  - **A paste that moves anything uses the list up** (2026-11-20): what it pasted, copied items too, comes off, and only what it didn't get to stays.
    The items gathered are one job.
    A list of copied items only stays, to be pasted again, as after Finder's Copy.
  - **A folder and an item inside it are never both on the list**: adding the folder takes the item off, and adding an item inside a listed folder is refused, naming the folder.
  - **A list built with Add and replaced by ⌘C or ⌘X can be put back once**, from the toast and then the clipboard list's footer, until the next Copy or Cut or a quit.
    It is in neither the menus nor the palette, as no one looks for it once the moment has passed;
    a list never added to is replaced without it.
  - **Two items of one name are settled when the second is put on, never at the paste**: Keep Both, Use This One or Don't Add, asked once for all an Add brings.
    Names compare as most Macs' disks compare them, whatever their case and however an accented letter is stored.
    Conflicts with what is already in the folder pasted into stay in the paste's review.
  - **An item switched in the open list stays on its row**, with its new mark, and the list is in its parts again the next time it opens, so a second click doesn't switch another item.
  - Show Clipboard has no key to begin with (⌃⌘V until 2026-12-04, the owner): the toolbar's button opens the list, and Settings → Shortcuts can give it one.
- **Paste as File saves the image or text on the system's clipboard as a new file** (⇧⌘V) in the folder on screen, named "Pasted Image.png" or "Pasted Text.txt" and opened for naming;
  Undo moves it to the Trash.
  It is the only command that reads the system's clipboard.
  - **Not ⌥⌘V**, Finder's Move Item Here: pressed after ⌘C out of habit, it would write whatever the system's clipboard held.
  - **Plain text wins over an image**, as a copy from a document carries a picture of it too, unless the text is only an address (a browser's Copy Image) or only white space.
  - **An image keeps the bytes it was copied as** (PNG, JPEG, HEIC, GIF), the first in the clipboard's order;
    one copied only as TIFF is written as PNG.
    Text is written as plain UTF-8.
    No settings: forcing PNG makes photos several times larger, and forcing JPEG blurs screenshots' text and drops transparency.
  - **Nothing is asked first**, as the file is new and can be undone, except before writing what a password manager marked as private (`org.nspasteboard.ConcealedType`): Cancel is the default there.
    Files copied in another app are refused with a toast, never written as their icon or name.
  - **A folder's right-click menu writes into that folder** (the owner, 2026-12-02): "Paste Image as File into Folder" (or Text) sits under its Paste into Folder, for one folder of the list, a tree row or a favorite, and is left out where Paste into Folder is (search results, the Trash, an alias or a package).
    ⇧⌘V still writes into the folder on screen whatever is selected, as ⌘V pastes there: a folder is often selected only because the arrow keys passed it, and the key would put the file where it can't be seen.
    So the folder's item shows no key.
    In a folder no pane shows, the file has no row to be named in: the window stays where it is, and a toast says where the file went ("Saved “Pasted Image.png” in “Photos”"), with Show to open the folder with the file selected.
    Not chosen: going into the folder to name the file there, which leaves the folder you were in, as Paste into Folder never does;
    asking the name first, as New Folder does for a folder's menu, which adds a step to a quick drop.
    In a folder a pane shows, the file is named in its row as before, or selected in the other pane.
- **Copy Contents puts the image or text of one file on the system's clipboard** (⇧⌘C), to paste in another app, leaving the app's own clipboard alone.
  It only reads, so it runs in search results, in the Trash and while a file operation runs.
  One file only;
  no settings.
  - **The menus name what it would copy by the file's kind** ("Copy Image", "Copy Text");
    a name that doesn't say (no extension, an unknown kind, or `.key`, `.crt` and `.cer`, which name either) shows "Copy Contents" and the file is read for an image, then for text.
    A kind that is neither is left out of the right-click menu.
  - **An image goes on as its own bytes**, with a PNG copy for any format but PNG and JPEG, as many apps read only PNG;
    the file's address never goes on.
    **Text is read as UTF-8, or UTF-16 with its byte-order mark**, anything else refused rather than guessed;
    SVG is copied as its markup, RTF with its styles, a link as what it points to.
    Up to 10 MB of text and 100 MB of image.
  - **Before copying a name that usually holds a password or a key** (`.env`, `.netrc`, `.npmrc`, `*.pem`, `*.key`, private SSH keys, but not their `.pub`) it asks, Cancel the default, and marks the text as private so clipboard history apps leave it out.
    A link is asked about for its own name or for the name of what it points to;
    a name whose extension says image never is.

## Share and Convert Images

- **Share… shows the system's share popover for the selected items, as Finder's does** (`NSSharingServicePicker`), with everything in it as macOS chooses.
  A submenu of services, as Finder showed before macOS 13, would need a deprecated call.
  It runs in search results and while a file operation runs;
  not for items in the Trash, nor from the right-click menus of the tree, the favorites or the list's background, as in Finder.
  No key until one is set.
- **Convert Images makes new image files from the selected ones, in another format or at another size.**
  A sheet chooses the format (JPEG, HEIC, PNG, TIFF, AVIF), the quality, the size, and whether to keep the metadata, with removing the location apart;
  it runs as a file operation.
  No key until one is set;
  the sheet remembers the last choices.
  - **A selection is never converted in part.**
    It is offered only when every selected item is an image the system can read (not SVG or PDF), judged by the name so the menus stay instant;
    a file that can't be read once converting starts is listed with the failures.
  - **Nothing is replaced.**
    Each new file goes beside its original under the same name with the new extension, numbered when taken;
    the originals are never touched or offered to the Trash, and one Undo moves the new files to the Trash.
  - **Or into another folder** (the owner, 2026-12-03, replacing "a choice of where the files go was turned down for now"): a **Location** row under Metadata, two radio buttons, **Beside the originals** (picked each time the sheet opens) and **In another folder** with **Choose…** beside it, and under it, on a line of its own starting where the choice's title does, the folder chosen last, its name in italics with no icon (the whole path in its tooltip, dimmed while the images go beside the originals; the owner, 2026-12-03, so a long name has room) (the owner, 2026-12-03: a checkbox "Save to another folder" under a "Folder" label read as a contradiction and never said where the images go when it was off). Choose… is there whichever is picked, and a folder chosen with it is saved into. With no folder chosen yet there is no line for its name, and picking In another folder opens the folder panel, at the other pane's folder where one shows, else the first picture's; Cancel stays beside the originals. The note at the bottom says what the new images are named, not where they go: the choices say that (the owner, 2026-12-03). The folder is remembered, the choice isn't, so files never go to a folder chosen weeks ago unseen. A folder chosen is looked at off the main thread, Convert waiting: one gone or on a disk not connected, one that can't be written and one in the Trash are said, Convert dimmed, and the operation refuses such a folder before anything starts. Every new image goes into it, a name taken numbered, pictures of several folders too; Undo takes them to the Trash.
  - **No image is ever made larger**, as enlarging can't add detail: a size above an image's own is grayed or becomes the image's, with a note;
    of several images, those already inside a Fit Within or a proportional box keep their size and are converted only;
    and an exact size any image is smaller than grays Convert, as converting only the others would be a partial conversion.
    A picture comes out exactly the size worked out for it.
    Proportional, a custom size is a box each image fits inside in its own shape;
    not proportional, every image becomes exactly that size, and the sheet warns when their shapes differ.
  - **Without the metadata, none of it is written in any format** (the camera's, the location, the caption data, a PNG's text, the XMP), only what the picture needs to show as it did (its orientation and color profile).
    With it, a resized image keeps all that one at its size keeps.
    **Removing the location takes it out everywhere**: the GPS position and the place names, from the caption data and the XMP alike, with the places only the XMP names and a position a camera wrote under a name of its own (any XMP field outside EXIF's whose name starts with "gps" or holds "latitude" or "longitude").
  - **Converting to the same format at Actual Size is allowed**, for another quality or without the metadata.
  - **What the picture is stays**: the color profile, CMYK or gray, 16-bit depth for PNG and TIFF, an HDR gain map for HEIC, JPEG and AVIF.
    JPEG gets a white background where the image was transparent, and an animation or several pages give the first frame;
    the sheet says each.
  - **Only the system's ImageIO, with no library added**: it reads WebP and JPEG XL but writes neither;
    WebP through libwebp was put off.
    Stop while a picture is encoded writes nothing of it.

## Tags

- **Tags… puts any tag in use on the items, or takes it off** (the owner, 2026-11-26, from the mocks on the canvas "File Trail tags").
  A popover at the first selected item, or at the Info panel's Tags row when it is clicked there: a filter, the tags as a checklist (✓ on every item, – on some with how many), and Remove All Tags.
  A click, or Return on the tag the filter or the arrows highlight, writes at once, by the color row's rule: a tag on every item comes off them all, otherwise it goes on those without it, in its color.
  There is no Done: Esc or a click outside closes it.
  One's own tags are listed first by name, then the seven colors under the names macOS gives them, in the color row's order.
  A tag is its name, case aside, whatever its color on each item.
  Replaced: Finder's token field, where a tag on only some of the items can't be seen or taken off, and a Tags submenu, one tag a visit.
  - **The tags listed are those in use**: on the selected items, and those Spotlight knows on this Mac (`_kMDItemUserTags`, with their colors; about 180 ms for ten thousand tagged items the first time, under 10 after, on an M-series Mac), asked again each time the popover opens.
    Finder keeps its own list of tags where no other app can read it dependably, so a tag on no item, or only on a disk Spotlight doesn't index, isn't listed until an item selected has it.
  - **Tags aren't made, renamed or recolored here** (the owner: applying and showing them only).
    A name typed that no tag has finds nothing.
  - Offered for the items of a folder or of search results, not the Trash's: File ▸ Tags…, under the colors in the right-click menu, and the palette;
    no key until one is set, as Finder has none.
- **A change of tags is undone as any change of files is** (the owner, 2026-11-26).
  A color chosen from the row is one Undo, and so is everything chosen while Tags… is open, however it was opened (the File menu, the right-click menu, the palette or the Info panel's Tags row), as for the permissions popover;
  it is named "Tags of “a.txt”" or "Tags of 3 Items", and the Undo History says what went on and came off ("a.txt: +Red, −Work").
  Undo puts back each item's tags as they were, in their order and with their colors, where the item still has the ones it was left with;
  one whose tags were changed since, in Finder say, is left as it is, and said.
  A change of tags is a file operation, so it waits its turn as every other does: while another runs, the colors and Tags… are left out of the menus, File ▸ Tags… is off, and Tags… asked for from the Info panel says an operation is running, as Permissions does.
  Replaced tags written at once whatever else ran, with no Undo: a write outside the write slot would have put the Undo history out of the order things happened.
- **The File menu has the row of tag colors**, before Tags…, as Finder's has (2026-11-26).
  Its checks are read as the menu opens, for up to 1,000 items as the right-click menu's are.
- **The Info panel has a Tags row** (the owner, 2026-11-26): in General, after Size, for one item and for several (it was after Modified for one item until General gathered the rows every item has, the same day).
  Each tag is a chip with its dot;
  one on only some of the items is dashed and says how many have it.
  Every tag shows, on as many lines as they take (the owner, 2026-11-26: the panel shows all there is, nothing cut short).
  With none it reads "Add Tags…", or "None" for a disk or what is in the Trash.
  A click opens Tags… from the row.
  The tags are read while the panel shows the items, for up to 1,000 of them, and read again when this window changes them or the folder changes;
  the home folder's Desktop, Documents and Downloads aren't read (macOS would ask, as for their dots).
- **Tag keys put one's own tags on with a key** (the owner, 2026-11-29, `docs/plans/quick-filters.md`): five rows of the shortcut table, Tag Key 1 to 5, each a tag and a key, as Tab View 1 to 5 are places that point at what the user chose.
  Culling pictures is a key a picture, and it serves any folder.
  **Five, not nine** (the owner, 2026-11-30): a tag saved for a sixth to ninth, or a key, is ignored when read, with nothing moved over, as the version that had nine was never public.
  Replaced: nine tag keys, Tag Key 1 to 9 (2026-11-29 to 2026-11-30).
  - **The tag keys start with Finder's first five colors on ⌥1 to ⌥5, and Remove All Tags with ⌥0** (the owner, 2026-12-03: culling with them needed a visit to Settings first, which few find): Red, Orange, Yellow, Green and Blue, in Finder's order of its colors.
    A default is the color's own tag, named as macOS names it where it is used (the Mac's language, a color renamed in Finder's settings), so ⌥1 puts on the tag Finder's red is, "Rot" on a Mac in German, never a second tag "Red" beside it; Settings saves only the slots whose tag is not their default, so the others follow the language when it changes.
    Only what was never set: a slot whose tag someone chose keeps it; one set to None stays empty, its default never coming back (`tagKeysCleared`, as preferences are written whole and an empty slot could otherwise not be told from one never chosen); a key someone gave another command stays that command's.
    Replaced: every tag key empty at first, no tag and no key, as Finder has no tag keys (the owner, 2026-11-29).
  - **They are set in Settings → Shortcuts → Tags only** (the owner, 2026-11-29: setting them from the main window is unexpected): each row a tag picker and the usual key recorder, and a note over them.
    Tags… and Remove All Tags are rows of that group too, before the tag keys (the owner, 2026-12-03: what tags items is found in one place); the command palette lists them under Tags with the tag keys.
    Replaced: both under Files, as the File menu has them.
    The picker lists the tags Spotlight knows on this Mac and the seven colors, as Tags… lists them.
    Tags… and the filter bar's Tags show each tag's key on its row, and no line about Settings (the owner, 2026-11-29: help text there made the menus large and odd).
  - **A key needs ⌥, ⌃ or ⌘** (`ShortcutCommandDefinition.optionIsEnough`): a letter or a digit on its own is refused while recording, saying why, as typing it filters the list.
    ⌥ and a letter is enough for a tag key, where every other command needs ⌘ or ⌃: nothing types ⌥ and a letter into the list, and only the viewer's ⌥← and ⌥→ had ⌥ without ⌘.
  - **Each tag key has a key of the viewer's too** (the owner, 2026-11-30): Tag Key 1 in Viewer to Tag Key 5 in Viewer, and Remove All Tags in Viewer, each a command of the table, so culling in the viewer can be a letter a picture.
    - **They are on their command's row under Tags, as a second line of keys** (the owner, 2026-12-03: with the app's keys under Tags and the viewer's under Viewer, a tag key given only a viewer key looked as if the app had none): "App" before the row's keys and "Viewer" before the viewer's, in the page's fixed columns of keys ([windows-and-panes.md](windows-and-panes.md), "Settings → Shortcuts has fixed columns"); one ↺ restores both.
      The tag is the slot's, chosen once by the row's picker, so the two keys never disagree.
      Replaced: rows of their own under Viewer, "Tag Key 1 (Green) in Viewer", dimmed while the slot had no tag (2026-11-30 to 2026-12-03).
    - Its keys are the Viewer group's: a letter or a digit on its own, with ⇧ or not, which is the viewer's only while it has the keyboard, so the list still filters by it, or a key with ⌘, ⌥ or ⌃.
      A letter the viewer uses already (Z, J, H, E, I, C, S, ⇧S, L, F, R, ⇧R) is another command's, named, and moved only on Reassign; what the Tags rows refuse beyond a letter (Space, the arrows ↑ and ↓, Return, macOS's and the fixed keys) the viewer's rows refuse too.
      Text being edited in the viewer and the find bar type the letter.
    - It acts as the slot's own key does, on what the Viewer view's commands act on (the selection, however many items show, 2026-12-05; in Compare the candidate and in Survey the active picture, 2026-12-04; the file shown before): adding its tag, one Undo, Show Next File After a Tag Key, and the filters' rule for what they come to hide.
      Outside the viewer it does nothing: a letter types the filter, and a key with ⌥ is kept by the window, as every command's key is.
    - No key to begin with, as the tag keys have none.
    - The command palette doesn't list them: its Add Tag entries and Remove All Tags act in the Viewer already, and only the key differs.
  - **A key adds its tag, and never takes it off** (the owner, 2026-11-30: a key that took the tag off an item that had it was unpredictable): it goes on the items without it, in its color, and those that have it keep it; Remove All Tags, or Tags…, takes it off.
    Replaced: toggling by the color row's rule, its tag coming off when every item had it.
    A tag is its name, case aside, as in Tags….
    Each press is one Undo, named as the colors' are, and waits its turn behind a running operation, which is said;
    a press while this window's last tag key is still being written waits behind it rather than being refused.
    A key held down tags once a press.
    It acts on the selection in every view, the Viewer too, however many items show, Compare's two too (the owner, 2026-12-05; before, in Compare on the candidate, which the next picture replaced, and in Survey on the active picture, 2026-12-04; before that, on the file a viewer showed, never the selection under it); text being edited in the viewer keeps ⌥ and a letter, which type there.
    With nothing to act on, or no tag, it beeps.
  - **"Show Next File After a Tag Key"** is the viewer's, in its ⋯ menu, off at first (the owner, 2026-11-29: it belongs to the viewer, not Settings, and a list keeps its selection): on, the Viewer view selects and shows the next item at once, a folder too, as ← and → step (2026-12-06; before, the next file), as the list shows them after the filter bar's choices, after a key that tagged one file; the setting keeps its name.
    An item the key makes the filter bar hide is left, and the next one selected (the one before it at the end of the list), whatever the setting: the item would otherwise stay selected unseen.
  - **Remove All Tags** (File ▸ Remove All Tags, beside Tags…) takes every tag off what a tag key would act on, the same way: one Undo, in the Viewer what its commands act on, and the next item after it where the viewer's setting says so (the owner, 2026-11-29). Its key is ⌥0 to begin with, beside the tag keys' ⌥1 to ⌥5 (2026-12-03).
  - **A tag key keeps its tag's name and color.**
    A tag lives on the files that have it, and Finder's list of tags can't be read dependably, so a tag no item on this Mac has any more (renamed or removed in Finder) is still one a key may put on: its row says "Not in use", and its key puts it on in the color saved (the owner, 2026-11-29, an exception to "Tags aren't made here" for this case).
  - **The tags show their keys**: each tag's row in Tags… and in the filter bar's Tags, and each color of the File menu's row in its tooltip.
    The command palette lists each tag key that has a tag by it, "Add Tag: Green", as it lists tab views by name, dimmed where Tags… is.

## Sidecars

- **Sidecars go with their pictures while folded** (the owner, 2026-11-30, with "Sidecar files show as files, or fold into their pictures" in [views.md](views.md)).
  While the pane shows the Previews view with its sidecars folded, a picture copied, moved (Move To, a paste, a drag within the app, Copy and Move to Other Pane, New Folder with Selection), duplicated, compressed, put on the clipboard, moved to the Trash or deleted takes its sidecars with it, in the same operation, so one Undo puts them all back.
  The paths of every write go through one place (`WindowWriteActions.withSidecars`), where the first pane that shows their folder decides, whether it folds or not: the active pane, where the command came from, then the other, then other windows', each window's active pane first; a drag within the app asks the pane it came from, whichever window it is dropped on (and so does a drag out of it, below), so a window showing the folder in another view neither drops a dragged picture's sidecars nor adds any; search results in the active pane decide alone by their own choice: folded, they carry their pictures' sidecars whatever folders they are in, as files none ([views.md](views.md): "Search results fold their sidecars with a choice of their own", 2026-12-04, which replaced "search results carry none") (the owner, 2026-12-01: "only if side cars are collapsed with the file there"; replaced the first pane that folds deciding, so a List beside a Preview Grid of one folder carried the Grid's sidecars).
  A sidecar given on its own is acted on alone, and while sidecars show as files nothing is carried, as before.
  Preview Grid and Preview Rows each go by their own choice: with Grid folded and Rows showing files, only Grid carries (the owner, 2026-12-01: "otherwise, we treat them as different files").
  **Only from Previews folded** (the owner, 2026-11-30, as only the Previews view folds them): a pane that shows the folder in the Icons view, the List or the Compact List shows the sidecars as files and carries none, whatever its choice, so a drop from the Icons view takes what was dragged and no more.
  Replaced: carrying them from any view of a pane that folds them (2026-11-30, the same day).
  - **The clipboard's commands carry them as Copy and Cut do** (the owner, 2026-12-01: Add to Copied Items took the picture alone): Add to Copied and Add to Cut Items, Remove from Clipboard and Copy Instead of Moving take a picture's sidecars with it, a shared one only while no other picture of its on the clipboard keeps it as it was.
    A shared sidecar is to be moved only while every picture of its is, and to be copied otherwise (below, "Each picture keeps a sidecar it shares"): Cut of the JPEG alone puts `IMG_0138.xmp` on to be copied, Add to Cut Items of the RAW then moves it, and Remove from Clipboard or Copy Instead of Moving of either copies it again.
    The clipboard's list in the toolbar shows sidecars as items, and its buttons act on the row they are on.
  - **Sidecars are taken once, when the items are taken from the pane** (the owner, 2026-12-01: "check all file operations"): a paste of the clipboard, which holds them, the paste review's Try Again and its run without the items it leaves out, and a drop from another app (Finder) take the items they name, so a sidecar taken off the clipboard or left out stays out, and a Finder drag of a picture doesn't pick up the sidecars a pane folds into it; a drag from another window of the app carries, as a drag from this one.
    Save as Template takes the file chosen alone: New File lists each file in the Templates folder as one.
    Replaced: every copy or move adding the sidecars of the pictures it was given, again on a paste, a retry and a drop from Finder.
  - **Each picture keeps a sidecar it shares** (the owner, 2026-12-04: deleting a JPEG made from a RAW must never take the RAW's XMP, and moving or renaming one of them shouldn't either; "yes, do it").
    A sidecar named after both a RAW and its JPEG (`IMG_0138.xmp`) goes to the Trash only with the last of them, so the one left keeps it.
    Where only some of its pictures are moved (Move To, a drag, a paste of what was cut, Move to Other Pane, New Folder with Selection) or renamed (in place or by the Rename sheet), each one that goes takes a copy of it, under its new name where renamed, and the sidecar stays with the one left; all of them going, it goes with them.
    The copy is made in the same operation, so one Undo takes it away (to the Trash) and puts the rest back, and Redo makes it again; the report counts it among the files.
    A copy is only where its picture went (2026-12-04, after a review): New Folder with Selection copies a sidecar in only once a picture of it has gone in, and a rename's copy, made first, is taken away again (it is its source's twin, made by this write) when none of the pictures it was made for was renamed, the rename failing or stopped; the report says it wasn't made.
    A move becomes a copy of that sidecar and a move of everything else; none is copied into its own folder, where the picture it would go with stays too.
    A rename makes the copies first, never over an item: a name a copy would take that another item has refuses an inline rename, as a sidecar's does, and in the Rename sheet numbers or holds the picture as a sidecar's own name would; one taken since the sheet looked is left out and said.
    A new name that leaves the sidecar's as it is (only the picture's extension changed, or only its case on a disk that ignores case, where the sidecar still matches) copies nothing; a Cut of one of them pasted into its own folder does nothing, as such a paste does, and copies no sidecar beside itself; a Try Again of a move that copied one copies it again rather than moving it.
    The clipboard settles a shared sidecar's intent from the pane that shows its folder, as every carry does: changed in the clipboard's list once no pane shows that folder (Remove from Clipboard, Copy Instead of Moving), it keeps the intent it had, so cutting a RAW and its JPEG, going elsewhere and taking the RAW off still moves the sidecar; keeping each sidecar's pictures on the clipboard would settle it there too, at the cost of a field on every item kept and saved.
    On a disk without a Trash, a rename that makes a copy can't be undone, as New Folder there can't: Undo would have to delete the copy for good. Move Items Here still moves every item on the clipboard, a sidecar to be copied among them, as it says.
    The cost: two copies of one set of edits, which can drift apart if both pictures are edited later. Lightroom and Bridge write a stem-named XMP for the RAW and keep a JPEG's edits inside it, so a copy beside a JPEG is mostly ignored; the alternative, the sidecar always following the RAW, needed a rule for which picture is the RAW and fails for a pair such as HEIC and JPEG.
    Replaced: a shared sidecar going with either picture when moved (the one left lost it), and left behind when a RAW alone was renamed (the RAW lost it).
  - **A rename takes the sidecars to the picture's new name, in their own form**: `IMG_0138.xmp` to `Trip.xmp`, `IMG_0138.ARW.xmp` to `Trip.ARW.xmp`, the sidecar's extension as it was spelled; picture and sidecars are one rename of several items, one step of Undo.
    A name a sidecar would take that another item has refuses the whole rename, as a rename of one item is refused ("An item named “Trip.xmp” already exists."), and nothing is renamed.
    The Rename sheet's renames take their pictures' sidecars the same way, under the sheet's own rule for a name taken.
    **The sheet lists each picture's sidecars under it** (the owner, 2026-12-01, of three ways shown: "Rows under each picture"; the sheet listed the pictures alone, so nothing said the sidecars would go), set in by 12 points with no glyph, each with the name it takes and the part that changes marked as on its picture's row.
    Their names are asked for with the picture's: a sidecar's new name that another item has numbers the picture and its sidecars alike, skips it or holds the rename, as the picture's own name would, and the picture's row says it was a sidecar's ("A sidecar’s new name is taken: a number is added").
    A sidecar a RAW and its JPEG share, both renamed to one name for it, is listed once, under the last of them.
    Its name is asked for with both: where its new name is taken, the two are numbered together, so it takes their one new name, or both are skipped or held with it, as one picture with its sidecar would be; numbering only the picture that lists it had the other renamed without it and the sidecar left behind, said to be for names that differed.
    Where they part on it (a picture of it outside the sheet or left as it is, or two new names for it), it is listed under each picture renamed with the name that picture takes, the last the sidecar itself where none keeps it, and each copy says who keeps the sidecar ("A copy: “IMG_0138.JPG” keeps the sidecar"); a copy's name is asked for with its picture's, and is taken by anything in the folder now, as copies are made first.
    Replaced (2026-12-04): such a sidecar left as it was, saying "Left as it is: its pictures get different names", which left it with neither picture.
  - **The report counts files, the sidecars among them** (the owner, 2026-11-30): 12 pictures and their 12 sidecars are "“IMG_0138.ARW” and 23 more", whether they went by a drag, Move To or a paste from the clipboard, which holds them all.
    Replaced: the sidecars counted apart ("and 11 more, with their 12 sidecars"), which a paste couldn't do, as the clipboard doesn't keep which of its items were carried.
  - Duplicate names the copies as it names any copy: `IMG_0138 copy.ARW` and `IMG_0138 copy.xmp` still match, a darktable sidecar's copy (`IMG_0138.ARW copy.xmp`) doesn't, and shows as an item.
  - **A drag out of the app (to Finder, the Dock's Trash, any app) carries them too** (the owner, 2026-12-04, after a review): the sidecars folded into the pictures dragged go on the drag's pasteboard after them, unseen beside the drag's picture, from the pane the drag comes from, as a drag within the app takes them.
    Only those that go wholly with the pictures: a sidecar a picture left behind shares stays off the pasteboard, as another app can only move or copy what it is given and can't copy one in place of a move, so the picture left keeps it (the same rule as Move to Trash). A copy to Finder of a JPEG alone then has no copy of the sidecar it shares with its RAW.
    Dropped on another window of the app, the drag is still the app's own: its items are the pictures, and the sidecars come from the pane it came from as before, so none is taken twice and a shared one is copied.
    Replaced: a drag to another app carrying the picture alone (2026-11-30), which left a picture's edits behind when it was dragged to Finder or the Trash.

## Aliases and symbolic links

- **An alias is Finder's;
  a symbolic link is called one** (the owner, 2026-11-21).
  Make Alias (⌃⌘A, Finder's key) makes Finder's alias, which finds its original again after it is moved or renamed and which other apps understand.
  Symbolic links are still shown and followed, and are called what they are: "Symbolic Link" in the Kind column and Get Info, "Symlink" on the tree's badge, "symbolic link" in the paste review.
  - **Opening an alias, or looking at what is in it, reaches the original;
    everything else acts on the alias itself**, as in Finder.
    Open, Open With, Edit in, the viewer, Quick Look, Copy Contents and Open in New Tab, New Window or Other Pane go to the original, and the viewer saves into the original.
    Rename, Duplicate, Copy, Cut, Move, Compress, Move to Trash, Get Info and dragging act on the alias.
    An alias of a folder opens in File Trail.
  - **An alias also holds where its original is from the alias, as Finder's does, and File Trail never writes an alias again** (the owner, 2026-11-27).
    The system looks there first: an alias copied or moved with its original leads to the copy beside it, and one copied or moved alone leads to its original, or to an unrelated item of the original's name that is beside it, as Finder's does.
    Finder writes an alias again when it opens one that was found another way than it holds, so it leads to that copy for good;
    File Trail only looks an alias up, so once the copy is gone it leads to the original again.
    The system holds this only when the alias's file is there as it is asked, so `Links.writeAlias` makes the file empty first.
  - **An alias whose original is in the Trash leads to it there**, where Finder says its original can't be found (the owner, 2026-11-27).
    The system's lookup finds it there, and it is still there to be put back: opening the alias opens it in the Trash, Show Original and Get Info's Original show it there, and the alias isn't marked as broken.
    Put back, under any name, the alias leads to it again; once the Trash is emptied, the alias is broken, as in Finder.
  - **An alias is shown as Finder shows it**: its own size, tags and dates;
    the icon of its original's kind with the arrow macOS puts on a symbolic link (`IconSamples.aliasLink`), which is Finder's alias arrow at every size, so an alias of a file shows its type's icon and never a thumbnail, and an alias of a folder a plain folder with none of its original's tag color;
    an app's, a disk's or a special folder's alias shows that item's picture.
    An alias of a folder is listed with the folders and opens as one, but nothing is pasted, made or rooted in it, and it isn't offered as a favorite: it is a file.
    The Previews view shows the original, as Finder's gallery does;
    the Icons view and the lists keep its icon.
  - Where an alias leads is looked up away from the main thread, without mounting a disk or asking for a password, for the aliases of a listing and again for what is selected, so the menus offer what fits;
    opening one looks it up again.
    An original that can't be found says so in an alert.
    An original is named as its disk spells it (`Links.original` ends with `realpath`), and the URL the system resolves an alias to is read only through `DiskPath(urlSpelling:)` (see "Byte-exact path comparison" in must-stay.md).
  - **Show Original selects the original in its folder and scrolls to it** (File ▸ Show Original, and the right-click menu of one alias or link).
    In the folder on screen nothing moves and nothing is added to Back;
    elsewhere the original's folder opens as a step of Back.
    A filter that hides it is cleared;
    a hidden original with hidden files off opens its folder and says it is hidden;
    an alias of a disk opens the disk.
    Get Info's Original row does the same when clicked.
    Show Original has no default key, as Finder's ⌘R is Refresh here.
  - **Make Alias goes where Duplicate goes**: beside each item, never in the Trash, and for search results only from one folder at a time.
    It is named as Finder names one ("Report.pdf alias", then "Report.pdf alias 2").
    One Undo moves what one Make Alias made to the Trash.
  - Left out for now: Fix Alias…, dropping items onto an alias of a folder, and making an alias by dragging with ⌥⌘.
