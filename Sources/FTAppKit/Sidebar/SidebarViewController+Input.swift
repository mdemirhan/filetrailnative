import AppKit
import FTFoundation

extension SidebarViewController {
    // MARK: Pointer

    func sidebarList(_ list: SidebarListView, pointerDown state: SidebarRowState, event: NSEvent) {
        model.setSubview(state.subview)
        // A heading is never selected, nor a long folder's "N more"; either stays under the pointer as what it opens
        // or shows comes in below it.
        if state.item.id.isHeading || state.item.id.isMore {
            keepUnderPointer(state, in: list)
            return
        }
        let meta = event.modifierFlags.contains(.command)
        let isCurrent = state.selection != .none
        if meta, isCurrent {
            model.markPressed(nil)
            return
        }
        // ⌘-click on a folder that is not on screen opens it in a new tab and selects nothing.
        if meta, state.item.path != nil { return }
        model.markPressed(state.item.id)
        keepUnderPointer(state, in: list)
    }

    /// A row pressed in the tree stays under the pointer as the tree changes around it. One pressed in the separate
    /// Favorites list holds nothing in the tree, which keeps the room it has until the pointer comes and goes.
    private func keepUnderPointer(_ state: SidebarRowState, in list: SidebarListView) {
        guard list === tree else { return }
        if !holdInPlace(state.item.id) { clickedRow = nil }
    }

    /// Holds the tree's row `id` where it is on screen, as a click on it does, until the next click, a scroll by hand
    /// or the pointer leaving. False when the row isn't in the tree.
    @discardableResult
    func holdInPlace(_ id: TreeItemID) -> Bool {
        guard let offset = tree.offsetInView(ofItem: id) else { return false }
        // A "N more" gives way to the folders it stands for, the first of them where it was: that row is held.
        if case .more(let parent, let first) = id, let children = model.nodes[parent]?.childPaths,
            children.indices.contains(first)
        {
            clickedRow = (.filesystem(children[first]), offset)
        } else {
            clickedRow = (id, offset)
        }
        drawnScrollTop = tree.scrollTop
        // The click lays the tree out again around this row: room kept for the last one is made again as needed, and
        // the label over the tree keeps the height it has now.
        clearSlack()
        heldFoldersHeader = foldersHeaderShown ? (Double(foldersHeaderHeightNow), Double(view.bounds.height)) : nil
        return true
    }

    func sidebarList(_ list: SidebarListView, pointerInside: Bool) {
        guard list === tree else { return }
        pointerOnTree = pointerInside
        guard !pointerInside else { return }
        // Room above the rows closes; the space after the last row stays, as closing it would scroll every row.
        letGoOfClickedRow(keepingTheEnd: true)
    }

    /// A scroll by hand lets go of the clicked row, even one that went nowhere (the tree already at its end).
    func sidebarListScrolledByHand(_ list: SidebarListView) {
        guard list === tree else { return }
        clickedRow = nil
    }

    /// The tree scrolled, by a wheel, a trackpad's momentum, its scroll bar or a jump to a row: not as the tree laid
    /// itself out. The clicked row is let go, and the room left for it shrinks only by what has scrolled out of view,
    /// so the rows move exactly as far as the scroll does.
    func sidebarListScrolled(_ list: SidebarListView) {
        guard list === tree, !layingOutTree, let drawn = drawnScrollTop, abs(tree.scrollTop - drawn) > 0.5 else {
            return
        }
        clickedRow = nil
        fitSlackToScroll()
    }

    /// The room above the rows that has scrolled out of view, and the room after the last row that the tree no longer
    /// needs to stay where it is scrolled, go, without moving a row on screen.
    func fitSlackToScroll() {
        let wasLayingOut = layingOutTree
        layingOutTree = true
        defer { layingOutTree = wasLayingOut }
        let top = tree.scrollTop
        let cut = max(0, min(slack.top, top))
        // Where the rows end, the room after the last one aside, and how much room the place scrolled to still needs.
        // At the top of the tree, none: there it doesn't scroll.
        let rowsEnd = tree.contentHeight - slack.bottom
        let needed = top - cut > 0.5 ? max(0, top - cut + tree.visibleHeight - rowsEnd) : 0
        let bottom = min(slack.bottom, needed)
        if cut > 0 || bottom != slack.bottom {
            slack = (slack.top - cut, bottom)
            tree.apply(treeRows(model.treePresentation))
            // Only when room above went: otherwise where it is scrolled stays, a bounce at the top included.
            if cut > 0 { tree.scrollTop = top - cut }
        }
        drawnScrollTop = tree.scrollTop
    }

    /// The clicked row no longer needs to stay where it is: the room left above the rows for it goes, the rows sliding
    /// into it rather than jumping, and the space after the last row too unless `keepingTheEnd` (the pointer left the
    /// tree: it stays until the next click or scroll).
    /// `animated` false: at once, as for a tab put away.
    func letGoOfClickedRow(keepingTheEnd: Bool = false, animated: Bool = true) {
        clickedRow = nil
        // The label over the tree keeps its height while the pointer only left: the tree doesn't move for that. It
        // follows the tree again once nothing needs it (`refresh`).
        if !keepingTheEnd { heldFoldersHeader = nil }
        guard keepingTheEnd ? hasRoomAbove : hasSlack else { return }
        clearSlack(keepingTheEnd: keepingTheEnd)
        guard animated, view.window != nil, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            refresh()
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.22
            context.allowsImplicitAnimation = true
            refresh()
        }
    }

    func sidebarListPressCancelled(_ list: SidebarListView) {
        model.markPressed(nil)
    }

    func sidebarList(_ list: SidebarListView, click state: SidebarRowState, event: NSEvent, clickCount: Int) {
        model.setSubview(state.subview)
        let item = state.item
        if item.id.isHeading {
            // A click on the Favorites or Locations heading opens or closes it; the folder on screen stays. The second
            // click of a double-click does not undo the first.
            if clickCount <= 1 { toggleHeading(item.id) }
            return
        }
        // "N more" shows the folders it stands for.
        if item.id.isMore {
            if clickCount <= 1 { model.showMore(item.id) }
            return
        }
        let meta = event.modifierFlags.contains(.command)
        let isCurrent = state.selection != .none
        if meta, isCurrent {
            model.clearSelection()
            return
        }
        if meta, let path = item.path {
            openInNewTab(path)
            return
        }
        // ⌥-click opens the folder in the tab's other pane, and the pane the tree drives stays as it is.
        if event.modifierFlags.contains(.option), let path = item.path, let openInOtherPane {
            if clickCount <= 1 { openInOtherPane(path) }
            return
        }
        // A click opens the folder at once; the second click of a double-click only opens or closes its branch.
        guard clickCount <= 1 else { return }
        activate(state, expandFirst: model.singleClickExpand)
    }

    func sidebarList(_ list: SidebarListView, doubleClick state: SidebarRowState) {
        model.setSubview(state.subview)
        let item = state.item
        // Its clicks have already opened or closed a heading. With single-click expand on, the first click has already
        // opened or closed the branch.
        guard !item.id.isHeading, !model.singleClickExpand, item.kind == .filesystem, item.canExpand,
            let path = item.path
        else { return }
        model.toggleByHand(path)
    }

    /// Opens the row's folder; a folder of the tree toggles first when asked to.
    private func activate(_ state: SidebarRowState, expandFirst: Bool) {
        let item = state.item
        guard let path = item.path else { return }
        if expandFirst, item.kind == .filesystem, item.canExpand { model.toggleByHand(path) }
        model.selectItem(item.id, byClick: true)
    }

    private func toggleHeading(_ id: TreeItemID) {
        if id == .favoritesRoot { model.toggleFavorites() } else { model.toggleLocations() }
    }

    func sidebarList(_ list: SidebarListView, pressEmptySpaceIn subview: SidebarSubview) {
        model.setSubview(subview)
        model.clearSelection()
    }

    func sidebarList(_ list: SidebarListView, toggle state: SidebarRowState) {
        model.setSubview(state.subview)
        keepUnderPointer(state, in: list)
        let item = state.item
        if item.id.isHeading {
            toggleHeading(item.id)
        } else if item.kind == .filesystem, let path = item.path {
            model.toggleByHand(path)
        }
    }

    func sidebarList(_ list: SidebarListView, eject state: SidebarRowState) {
        guard let path = state.item.path, !state.ejecting else { return }
        eject(path)
    }

    func sidebarList(_ list: SidebarListView, showMore state: SidebarRowState) {
        model.setSubview(state.subview)
        model.showMore(state.item.id)
    }

    func sidebarList(_ list: SidebarListView, openTrail state: SidebarRowState) {
        guard let path = state.item.path else { return }
        model.setSubview(state.subview)
        keepUnderPointer(state, in: list)
        model.openTrail(of: path)
    }

    func sidebarList(_ list: SidebarListView, focusChanged focused: Bool) {
        if focused {
            setFocused(true)
        } else {
            // Focus moving to the other list of the sidebar is not focus lost.
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated { self?.recheckFocus() }
            }
        }
    }

    func recheckFocus() {
        let responder = view.window?.firstResponder as? NSView
        setFocused(responder?.isDescendant(of: view) == true)
    }

    private func setFocused(_ focused: Bool) {
        guard isFocused != focused else { return }
        isFocused = focused
        if !focused { model.clearTypeahead() }
        refresh()
        selectionChanged()
    }

    // MARK: Context menus

    func sidebarList(_ list: SidebarListView, menuFor state: SidebarRowState, event: NSEvent) -> NSMenu? {
        // Headings have no context menu.
        if state.item.id.isHeading { return nil }
        let kind: SidebarMenuTarget.Kind =
            state.item.kind == .favorite || state.item.kind == .location ? .favorite : .treeFolder
        guard let provider = contextMenuProvider,
            let menu = provider(SidebarContextMenuRequest(item: state.item, subview: state.subview, kind: kind))
        else { return nil }
        model.setSubview(state.subview)
        if let path = state.item.path {
            // The menu acts on this row, but the selection stays on the folder being shown: the row is ringed while the
            // menu is open.
            model.menuTarget = SidebarMenuTarget(path: path, subview: state.subview, kind: kind)
            observeEnd(of: menu)
        }
        return menu
    }

    private func observeEnd(of menu: NSMenu) {
        let box = ObserverBox()
        box.token = NotificationCenter.default.addObserver(
            forName: NSMenu.didEndTrackingNotification, object: menu, queue: .main
        ) { [weak self, box] _ in
            MainActor.assumeIsolated { self?.model.menuTarget = nil }
            if let token = box.token { NotificationCenter.default.removeObserver(token) }
        }
    }

    // MARK: Keys

    func sidebarList(_ list: SidebarListView, keyDown event: NSEvent) -> Bool {
        // The keyboard keeps the selection in view, not a clicked row in place. The room left for the click stays:
        // keys tidy nothing, so they need none of their own, and it shrinks as the selection scrolls it away.
        clickedRow = nil
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        let plain = flags.subtracting(.shift).isEmpty
        let key = TreeKey.from(event)
        switch key {
        case .arrow(let direction):
            guard plain else { break }
            model.clearTypeahead()
            if model.handle(direction) { return true }
            return true
        case .tab:
            guard flags.subtracting(.shift).isEmpty else { break }
            focusContent()
            return true
        case .returnKey:
            if flags == .option, let path = currentRowState()?.item.path, let openInOtherPane {
                model.clearTypeahead()
                openInOtherPane(path)
                return true
            }
            guard flags.isEmpty else { break }
            model.clearTypeahead()
            return model.openSelected() || true
        case .space:
            guard flags.isEmpty else { break }
            // On "N more", Space does what → does: shows its folders and goes on to the first, so the keyboard isn't
            // left on a row that is gone.
            if let selected = model.selected, selected.isMore {
                model.clearTypeahead()
                return model.perform(.showMore(selected), isArrowStep: true) || true
            }
            if let state = currentRowState() { sidebarList(list, click: state, event: event, clickCount: 1) }
            return true
        case .escape, .other:
            break
        }
        if let moved = pageMove(for: event) { return moved }
        // A key that has a command (?, or one chosen in Settings) goes on to the window's table; Quick Look's is matched
        // only with the list focused (`quickLook`).
        if let pressed = Shortcuts.fromKeyboardEvent(ContentKeyboard.shortcutEvent(event)),
            let command = ShortcutCommands.resolve(preferences().shortcutOverrides).command(pressed: pressed),
            command != .quickLookSelection
        {
            return false
        }
        // Typing selects the first row whose name starts with it.
        if flags.intersection([.command, .control, .option]).isEmpty, !event.modifierFlags.contains(.function),
            let characters = event.characters, Typeahead.isCharacterKey(characters)
        {
            model.type(characters)
            return true
        }
        return false
    }

    /// The row the keyboard is on, as a state to click.
    private func currentRowState() -> SidebarRowState? {
        guard let id = model.selected else { return nil }
        for list in [tree, sections] {
            if let index = list.index(ofItem: id), case .item(let state)? = list.row(at: index) { return state }
        }
        return nil
    }

    /// Page Up/Down and Ctrl+U/Ctrl+D (or what Settings gives them): a page or half a page of rows. With ⇧ too, when ⇧
    /// and the key are not a command's keys of their own: the tree has one selection, so it
    /// moves as without ⇧.
    private func pageMove(for event: NSEvent) -> Bool? {
        guard let shortcut = Shortcuts.fromKeyboardEvent(ContentKeyboard.shortcutEvent(event)) else { return nil }
        let resolved = ShortcutCommands.resolve(preferences().shortcutOverrides)
        guard
            let command = resolved.command(pressed: shortcut)
                ?? Shortcuts.withoutShift(shortcut).flatMap({ resolved.commandByShortcut[$0] })
        else { return nil }
        let forward: Bool
        let size: SidebarKeyboard.PageSize
        switch command {
        case .pageUp: (forward, size) = (false, .full)
        case .pageDown: (forward, size) = (true, .full)
        case .halfPageUp: (forward, size) = (false, .half)
        case .halfPageDown: (forward, size) = (true, .half)
        default: return nil
        }
        return movePage(forward: forward, size: size)
    }

    /// The selection moves a page; the sidebar scrolls only if the target would be outside, by the
    /// distance between the old and new row tops.
    func movePage(forward: Bool, size: SidebarKeyboard.PageSize) -> Bool {
        model.clearTypeahead()
        let list = outlineList(for: model.subview)
        let lines = SidebarKeyboard.pageStepLines(
            viewportHeight: Double(list.scroll.contentView.bounds.height), rowHeight: layout.rowHeight, size: size)
        guard let target = SidebarKeyboard.pageTarget(forward: forward, lines: lines, model.keyContext) else {
            return false
        }
        if let from = model.selected.flatMap({ list.index(ofItem: $0) }), let to = list.index(ofItem: target) {
            let fromRect = list.frame(ofRow: from)
            let toRect = list.frame(ofRow: to)
            let visible = list.scroll.contentView.bounds
            if toRect.minY < visible.minY || toRect.maxY > visible.maxY {
                list.scrollTop += Double(toRect.minY - fromRect.minY)
            }
        }
        // A page of rows is a step of the keyboard, as an arrow's: it folds nothing.
        model.perform(.select(target, subview: nil), isArrowStep: true)
        return true
    }

    func outlineList(for subview: SidebarSubview) -> SidebarListView {
        if model.placement == .separate, subview == .favorites, !sections.isHidden { return sections }
        return tree
    }

    // MARK: Putting the favorites in order

    func sidebarList(_ list: SidebarListView, favoriteDragStarted path: String) {
        draggedFavorite = path
        dropTarget = nil
        // The press that began the drag opens nothing.
        model.markPressed(nil)
        refresh()
    }

    func sidebarList(
        _ list: SidebarListView, favoriteDragOver target: (path: String, position: Favorites.DropPosition)?
    ) {
        let changed =
            dropTarget.map { DiskPath($0.path) } != target.map { DiskPath($0.path) }
            || dropTarget?.position != target?.position
        guard changed else { return }
        dropTarget = target
        refresh()
    }

    func sidebarList(_ list: SidebarListView, favoriteDropped path: String) {
        defer {
            draggedFavorite = nil
            dropTarget = nil
            refresh()
        }
        guard let target = dropTarget else { return }
        model.reorder(moved: path, target: target.path, position: target.position)
    }

    func sidebarListFavoriteDragEnded(_ list: SidebarListView) {
        guard draggedFavorite != nil || dropTarget != nil else { return }
        draggedFavorite = nil
        dropTarget = nil
        refresh()
    }
}

private final class ObserverBox: @unchecked Sendable {
    var token: (any NSObjectProtocol)?
}

/// A key press as the sidebar reads it.
enum TreeKey {
    case arrow(SidebarKeyboard.Key)
    case tab, returnKey, space, escape, other

    static func from(_ event: NSEvent) -> TreeKey {
        switch event.keyCode {
        case 126: .arrow(.up)
        case 125: .arrow(.down)
        case 123: .arrow(.left)
        case 124: .arrow(.right)
        case 115: .arrow(.home)
        case 119: .arrow(.end)
        case 48: .tab
        case 36, 76: .returnKey
        case 49: .space
        case 53: .escape
        default: .other
        }
    }
}
