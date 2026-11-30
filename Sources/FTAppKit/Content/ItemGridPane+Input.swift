// The Icons and Compact List views' presses, right-clicks and marquee selection, and the rename field as those
// views place it
import AppKit
import FTFileSystem
import FTFoundation

extension ItemGridPane {
    // MARK: Who has the keyboard

    /// Every primary press on an item or on empty space gives the keyboard to the view. A rename
    /// going on ends: leaving its field commits it.
    func giveKeyboard() {
        guard let window = collection.window else { return }
        if window.firstResponder !== collection { window.makeFirstResponder(collection) }
    }

    // MARK: Pointer

    func handleMouseDown(_ event: NSEvent) {
        guard host != nil else { return }
        let point = collection.convert(event.locationInWindow, from: nil)
        // An item being renamed takes presses everywhere on it, for its field: they do nothing else.
        if renamingItemContains(point) { return }
        giveKeyboard()
        // ⌃-click is a right click.
        if event.modifierFlags.contains(.control) {
            if let menu = collection.menu(for: event) { NSMenu.popUpContextMenu(menu, with: event, for: collection) }
            return
        }
        if let index = itemIndex(at: point) {
            pressItem(at: index, event: event)
        } else {
            pressEmptySpace(event: event, at: point)
        }
    }

    /// Pointer down on an item selects it when it is not selected or ⌘ or ⇧ is held, and the click that follows narrows
    /// a selection of several to it, so pressing a selected item can still start a drag of the whole selection.
    private func pressItem(at index: Int, event: NSEvent) {
        guard let host else { return }
        let entry = entries[index]
        let key = keys[index]
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let held = ContentSelection.Modifiers(
            meta: flags.contains(.command), shift: flags.contains(.shift), control: flags.contains(.control))
        if event.clickCount < 2 { host.clickBegan() }
        let selected = host.selection.paths.contains { DiskPath($0) == key }
        if let next = host.selection.afterPress(
            entryPaths: host.entryPaths, path: entry.path, selected: selected, modifiers: held)
        {
            host.selectionChanged(next)
        }
        // Follow the pointer until the button goes up: a drag is not a click.
        let start = event.locationInWindow
        var dragged = false
        while let window = collection.window,
            let next = PointerTracker.next(in: window, matching: [.leftMouseUp, .leftMouseDragged])
        {
            if next.type == .leftMouseDragged {
                let here = next.locationInWindow
                if !dragged, hypot(here.x - start.x, here.y - start.y) >= DragSelection.threshold {
                    dragged = true
                    let carried =
                        host.selection.paths.contains { DiskPath($0) == key } ? selectedEntries : [entry]
                    if host.dragHooks.beginDrag?(carried, next, collection) == true { return }
                }
                continue
            }
            if dragged { return }
            let upPoint = collection.convert(next.locationInWindow, from: nil)
            guard itemIndex(at: upPoint) == index else { return }
            clicked(
                entry: entry, key: key, clickCount: event.clickCount, modifiers: held,
                option: next.modifierFlags.contains(.option) || flags.contains(.option))
            return
        }
    }

    /// The click that completes a press on an item.
    private func clicked(
        entry: DirectoryEntry, key: DiskPath, clickCount: Int, modifiers held: ContentSelection.Modifiers,
        option: Bool
    ) {
        guard let host else { return }
        // Only the second click: a double-click acts once, and a third click is just a click.
        if clickCount == 2 {
            // ⌘-double-click on a folder opens it in a new tab; ⌥ makes the other choice of Settings once.
            host.doubleClicked(entry, newTab: held.meta, option: option)
            return
        }
        let selected = host.selection.paths.contains { DiskPath($0) == key }
        if ContentSelection.isNarrowingClick(
            button: 0, detail: clickCount, modifiers: held, selectedCount: host.selection.paths.count,
            isSelected: selected)
        {
            host.narrowSelection(to: entry)
        }
    }

    /// The menu for a right-click: on an item, which keeps the selection when it is selected and otherwise selects it
    /// alone first; or on the empty space, which clears the selection. The view gets the keyboard either
    /// way.
    func menu(forEventAt point: NSPoint) -> NSMenu? {
        guard let host, !renamingItemContains(point) else { return nil }
        giveKeyboard()
        if let index = itemIndex(at: point) {
            let key = keys[index]
            if !host.selection.paths.contains(where: { DiskPath($0) == key }) {
                host.selectionChanged(.single(entries[index].path))
            }
            return host.contextMenu(for: selectedEntries)
        }
        host.selectionChanged(.empty)
        return host.contextMenu(for: nil)
    }

    /// Whether a point of the collection is on the item being renamed.
    func renamingItemContains(_ point: NSPoint) -> Bool {
        guard let path = renamingPath, let index = indexByPath[path],
            let item = collection.item(at: IndexPath(item: index, section: 0))
        else { return false }
        return item.view.frame.contains(point)
    }

    // MARK: Empty space and the marquee

    /// A press on empty space clears the selection (unless ⇧ or ⌘ is held) and starts a marquee.
    private func pressEmptySpace(event: NSEvent, at point: NSPoint) {
        guard let host else { return }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let meta = flags.contains(.command)
        let shift = flags.contains(.shift)
        if !meta, !shift { host.selectionChanged(.empty) }
        runMarquee(from: event, at: point, meta: meta, shift: shift)
    }

    /// The measured sizes of the items on screen, added to those measured earlier in the drag.
    private func measureVisible(into sizes: inout [DiskPath: DragSelectionSize]) {
        forEachVisibleIndex { item, index in
            if let size = (item as? GridItemView)?.measuredSize { sizes[keys[index]] = size }
        }
    }

    /// Drag-to-select: the box follows the pointer, the selection follows the box, and the view
    /// scrolls while the pointer is past one of its edges.
    private func runMarquee(from event: NSEvent, at start: NSPoint, meta: Bool, shift: Bool) {
        guard let host, let window = collection.window else { return }
        let mode = DragSelection.mode(meta: meta, shift: shift)
        let startPaths = mode == .replace ? [] : host.selection.paths
        // A replaced selection has no lead until the drag ends, so the view does not scroll to reveal one meanwhile.
        let startLead = mode == .replace ? nil : host.selection.leadPath
        let paths = host.entryPaths
        let startWindow = event.locationInWindow
        var pointer = startWindow
        var dragging = false
        // The items the box touched last, each by its path's bytes.
        var shownHits: [DiskPath] = []
        var shownPaths = startPaths
        var hits: [DragSelectionHit] = []
        var sizes: [DiskPath: DragSelectionSize] = [:]
        var end = (x: 0.0, y: 0.0)

        func leadFor(_ picked: [String]) -> String? {
            guard let startLead else { return nil }
            let lead = DiskPath(startLead)
            return picked.contains { DiskPath($0) == lead } ? startLead : nil
        }

        func update() {
            let visible = collection.visibleRect
            let here = collection.convert(pointer, from: nil)
            // The box ends at the pointer, kept within the part of the view on screen.
            let inArea = NSPoint(
                x: min(max(here.x, visible.minX), visible.maxX), y: min(max(here.y, visible.minY), visible.maxY))
            let box = DragSelection.box(
                from: (Double(start.x), Double(start.y)), to: (Double(inArea.x), Double(inArea.y)))
            marquee.show(NSRect(x: box.left, y: box.top, width: box.right - box.left, height: box.bottom - box.top))
            collection.addSubview(marquee, positioned: .above, relativeTo: nil)
            end = (Double(inArea.x), Double(inArea.y))
            measureVisible(into: &sizes)
            hits = marqueeHits(box: box, sizes: sizes)
            let touched = hits.map { DiskPath($0.path) }
            if touched == shownHits { return }
            shownHits = touched
            shownPaths = DragSelection.combine(startPaths: startPaths, hitPaths: hits.map(\.path), mode: mode)
            host.selectionChanged(.marquee(entryPaths: paths, picked: shownPaths, lead: leadFor(shownPaths)))
        }

        func autoScroll() {
            let visible = collection.visibleRect
            let here = collection.convert(pointer, from: nil)
            let overshootX =
                here.x < visible.minX ? Double(here.x - visible.minX) : max(0, Double(here.x - visible.maxX))
            let overshootY =
                here.y < visible.minY ? Double(here.y - visible.minY) : max(0, Double(here.y - visible.maxY))
            let before = scrollPosition
            scrollPosition = (
                top: before.top + DragSelection.autoScrollStep(overshoot: overshootY),
                left: before.left + DragSelection.autoScrollStep(overshoot: overshootX)
            )
            if scrollPosition != before { update() }
        }

        defer { marquee.hide() }
        while true {
            let next = PointerTracker.next(
                in: window, matching: [.leftMouseUp, .leftMouseDragged, .scrollWheel],
                until: Date(timeIntervalSinceNow: 1.0 / 60.0))
            if let next {
                // The wheel moves the list under a pointer that stays: the box follows.
                if next.type == .scrollWheel {
                    if scroll.wheelScrollsSideways {
                        scroll.scrollWheel(with: next)
                    } else {
                        let (top, left) = (scrollPosition.top, scrollPosition.left)
                        scrollPosition = (top: top + next.wheelOffset.top, left: left + next.wheelOffset.left)
                    }
                    if dragging { update() }
                    continue
                }
                pointer = next.locationInWindow
                if next.type == .leftMouseUp { break }
                if !dragging {
                    guard hypot(pointer.x - startWindow.x, pointer.y - startWindow.y) >= DragSelection.threshold
                    else { continue }
                    dragging = true
                }
                update()
            } else if dragging {
                autoScroll()
            }
        }
        // The selection's lead, which the arrow keys move from: the touched item nearest the pointer, or the last item
        // selected when the box touches none.
        if !dragging || shownPaths.isEmpty || leadFor(shownPaths) != nil { return }
        let lead = DragSelection.nearestLead(hits: hits, pointer: end, shownPaths: shownPaths)
        host.selectionChanged(.marquee(entryPaths: paths, picked: shownPaths, lead: lead))
    }

    // MARK: Keys

    func handleKeyDown(_ event: NSEvent) -> Bool {
        keyboard?.keyDown(event) ?? false
    }

    // MARK: Rename

    func positionRenameField() {
        guard let field = renameField, let path = renamingPath, let index = indexByPath[path] else { return }
        let placement = renamePlacement(at: index)
        if field.placement != placement { field.place(placement) }
        field.repositionError()
    }

    /// Shows the field of the rename the pane is told of, or takes it away when the rename is over or its item left the
    /// list. It lives in the collection, not in an item, so scrolling the item away neither loses what was typed nor
    /// the keyboard.
    func syncRename() {
        guard let host else { return }
        guard let state = host.inlineRename, let index = indexByPath[state.key] else {
            endRenameField()
            keepInView(.ask)
            return
        }
        let entry = entries[index]
        if renamingPath != state.key || renameField == nil {
            endRenameField()
            let field = InlineRenameField(
                name: entry.name, fileExtension: entry.fileExtension, isFolder: entry.isDirectoryLike,
                draftKey: state.sessionID, font: renameFont(), theme: host.theme, wrapsLines: true)
            field.alignment = renameAlignment
            field.onSubmit = { [weak self] name in self?.host?.renameSubmitted(name) }
            field.onCancel = { [weak self] in self?.host?.renameCancelled() }
            renameField = field
            renamingPath = state.key
            // The item takes its renaming look (and the Compact List item its column's width) before the field goes
            // over it.
            collection.collectionViewLayout?.invalidateLayout()
            placeItems()
            refreshItem(at: index)
            collection.addSubview(field, positioned: .above, relativeTo: nil)
            field.place(renamePlacement(at: index))
            keepInView(.ask)
            field.beginEditing()
        } else {
            positionRenameField()
        }
        if let field = renameField, field.error != state.error || state.refusalCount != lastRefusalCount {
            // A refused name brings the item back into view.
            keepInView(.ask)
            lastRefusalCount = state.refusalCount
            field.showRefusal(state.error, count: state.refusalCount)
        }
    }

    func endRenameField() {
        guard let field = renameField else { return }
        let hadKeyboard = field.currentEditor() != nil
        let path = renamingPath
        field.close()
        field.removeFromWindow()
        renameField = nil
        renamingPath = nil
        lastRefusalCount = 0
        collection.collectionViewLayout?.invalidateLayout()
        if let path, let index = indexByPath[path] { refreshItem(at: index) }
        // The keyboard goes back to the view, not to nobody.
        if hadKeyboard { collection.window?.makeFirstResponder(collection) }
    }

    func refreshItem(at index: Int) {
        guard entries.indices.contains(index), let item = visibleItem(at: index) else { return }
        refreshLook(of: item, at: index)
    }
}

// MARK: Keyboard layout

extension ItemGridPane {
    /// Scrolls along one axis by `delta` points, stopping at either end; whether it scrolled.
    func scrollAlong(vertical: Bool, by delta: Double) -> Bool {
        placeItems()
        let clip = scroll.contentView
        let document = collection.frame.size
        let viewport = vertical ? clip.bounds.height : clip.bounds.width
        let size = vertical ? document.height : document.width
        let offset = vertical ? clip.bounds.origin.y : clip.bounds.origin.x
        guard
            let next = PagedScroll.nextOffset(
                viewportSize: Double(viewport), scrollSize: Double(size), currentOffset: Double(offset), delta: delta)
        else { return false }
        clip.scroll(
            to: vertical
                ? NSPoint(x: clip.bounds.origin.x, y: next) : NSPoint(x: next, y: clip.bounds.origin.y))
        scroll.reflectScrolledClipView(clip)
        return true
    }
}
