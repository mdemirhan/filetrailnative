// Several selected items shown together in the viewer, the lead among them
import AppKit
import FTFileSystem
import FTFoundation

extension TextViewerController {
    /// Several selected items show together, in place of one file.
    var showsSeveral: Bool { pictures.showsSeveral }

    /// The lead among several items shown together: the item the bar names and the keyboard is on.
    var severalLead: String? { pictures.showsSeveral ? pictures.leadPath : nil }

    /// Shows the items of `state` together (`entries`, its page, in its order), its lead the one the bar names, "and N
    /// more…" after them where more are selected (the owner, 2026-12-05): the file shown alone before goes, and no file
    /// is read in its place. Edits not saved of the file shown are the window's to ask about first.
    func showSeveral(_ state: SeveralState, entries: [ViewerPictures.SeveralEntry]) {
        let begins = !pictures.showsSeveral
        let hadKeyboard = hasKeyboard
        if pictures.isComparing { pictures.endCompare() }
        compareWhenShown = nil
        if begins { beginSeveral(lead: state.leadPath) }
        several = state
        leadSeveral(state.leadPath)
        // The lead moved on the same page: the items stay where they are, the ring going to the lead.
        let samePage =
            !begins && (pictures.moreShown?.count ?? 0) == state.more
            && pictures.pathsShown.elementsEqual(entries.map(\.path), by: samePath)
        if samePage {
            pictures.leadAmongShown(state.leadPath)
        } else {
            // The room under each place for its caption, before the places are laid out (`lookSeveral` sets it again).
            let (captions, place) = placeCaptions()
            pictures.stage.captionBelow = PlaceOverlay.captionHeight(captions, place: place)
            pictures.showSeveral(entries, lead: state.leadPath, more: state.more, slides: !begins)
        }
        lookSeveral()
        updateFilmstripShown()
        refreshChrome()
        if hadKeyboard || begins && view.window?.firstResponder === view.window { keyboardToSeveral() }
    }

    /// The items shown together go, for one file alone or none: the window shows it next.
    func leaveSeveral() {
        guard pictures.showsSeveral else { return }
        let hadKeyboard = hasKeyboard
        several = nil
        pictures.endSeveral()
        updateFilmstripShown()
        if hadKeyboard, let window = view.window { window.makeFirstResponder(keyboardView) }
    }

    /// Each place's caption, stars, tags and, on the lead, its ring; the ✕ takes out the item it is on.
    func lookSeveral() {
        guard pictures.showsSeveral else { return }
        let (captions, place) = placeCaptions()
        pictures.stage.captionBelow = PlaceOverlay.captionHeight(captions, place: place)
        let lead = pictures.leadPath
        func look(of path: String, slot: PictureSlot?) -> PlaceOverlay.Look {
            let tags = tagsOf(path)
            var look = PlaceOverlay.Look()
            look.captions = captions
            look.captionPlace = place
            look.name = NodePath.basename(path)
            look.details = PreviewCaptionText.details(
                exposure: slot?.header?.facts.exposure, sizeBytes: listedSize(path), pages: nil)
            look.rating = slot?.header?.rating
            look.tags = tags.colors
            look.isLead = lead.map { samePath($0, path) } ?? false
            look.cannotShow = slot?.cannotDraw ?? false
            look.lightText = pictureBackground.wantsLightText
            return look
        }
        for slot in pictures.severalPictures {
            guard let path = slot.path else { continue }
            slot.panel.overlay.look = look(of: path, slot: slot)
            slot.panel.overlay.onTakeOut = { [weak self] in self?.takeOutOfSeveral(path) }
            slot.panel.placeOverlay()
        }
        for tile in pictures.tilesShown {
            let path = tile.path
            tile.overlay.look = look(of: path, slot: nil)
            tile.overlay.onTakeOut = { [weak self] in self?.takeOutOfSeveral(path) }
        }
        pictures.moreShown?.lightText = pictureBackground.wantsLightText
    }

    /// ⌫, or a place's ✕: the lead, or `path`, leaves the selection, nothing done to its file.
    func takeOutOfSeveral(_ path: String? = nil) {
        guard pictures.showsSeveral, let taken = path ?? pictures.leadPath else { return NSSound.beep() }
        onSeveralTakeOut(taken)
    }

    /// The keyboard goes to the lead, a picture's own view where it is one, so the keys reach it; the file shown alone
    /// before, hidden, would lose it to the window.
    func keyboardToSeveral() {
        guard let window = view.window, window.firstResponder !== keyboardView else { return }
        window.makeFirstResponder(keyboardView)
    }

    /// The keys of several items shown together: ← and → move the lead across them and their pages, ↑ and ↓ a row, ⌫
    /// takes the lead out of the selection, Return does nothing (as over a picture shown alone); false for any other
    /// key. ⇧→ and ⇧← (Extend Selection) and Esc go on as everywhere in the Viewer.
    func severalKey(_ event: NSEvent) -> Bool {
        guard pictures.showsSeveral, let several else { return false }
        let flags = event.modifierFlags.intersection([.command, .option, .shift, .control])
        // Space and ⇧Space page a picture shown alone; pictures shown together move by a drag only, as the page keys
        // don't move them either.
        if event.keyCode == 49, flags.isSubset(of: .shift) {
            NSSound.beep()
            return true
        }
        // Plain keys only: ⇧ and an arrow extend the selection, ⇧⌫ and ⇧Return aren't these.
        guard flags.isEmpty else { return false }
        let next: String?
        switch event.keyCode {
        case 123: next = several.lead(by: -1)
        case 124: next = several.lead(by: 1)
        case 125: next = several.lead(down: true, rows: pictures.stage.rows)
        case 126: next = several.lead(down: false, rows: pictures.stage.rows)
        case 51:
            takeOutOfSeveral()
            return true
        case 36, 76:
            return true
        default:
            return false
        }
        guard let next else {
            NSSound.beep()
            return true
        }
        onSeveralLead(next)
        return true
    }
}
