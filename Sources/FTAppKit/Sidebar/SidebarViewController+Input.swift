import AppKit
import FTFoundation

extension SidebarViewController {
    // MARK: Pointer

    func sidebarList(_ list: SidebarListView, pointerDown state: SidebarRowState, event: NSEvent) {
        model.setSubview(state.subview)
        // A press in the tree: it keeps its shape until the pointer or the keyboard leaves it, and the row pressed,
        // under the pointer, isn't scrolled to, even one the tree's foot cuts.
        if list === tree {
            holdTidy()
            pressedRow = (state.item.id, givenWay(state.item.id))
        }
        // A heading is never selected, nor a long folder's "N more".
        if state.item.id.isHeading || state.item.id.isMore { return }
        if list === tree { lastRevealed = state.item.id }
        let meta = event.modifierFlags.contains(.command)
        let isCurrent = state.selection != .none
        if meta, isCurrent {
            model.markPressed(nil)
            return
        }
        // ⌘-click on a folder that is not on screen opens it in a new tab and selects nothing.
        if meta, state.item.path != nil { return }
        // The second press of a double-click opens nothing (its click only opens or closes the branch): the first
        // has selected the row, and a mark now would stay with no folder opening to take it away.
        guard event.clickCount <= 1 else { return }
        model.markPressed(state.item.id)
    }

    /// The row that takes the place of the tree's row `id` once pressed: a "N more" gives way to the first of its
    /// folders, any other row stays itself.
    private func givenWay(_ id: TreeItemID) -> TreeItemID {
        guard case .more(let parent, let first) = id, let children = model.nodes[parent]?.childPaths,
            children.indices.contains(first)
        else { return id }
        return .filesystem(children[first])
    }

    /// A click or a key in the tree: it keeps the shape it has, its rows only added to by what the clicks and keys open,
    /// until the pointer or the keyboard leaves it (`tidyTree`). The label over it keeps its height meanwhile, as it
    /// narrows when the tree grows, which would move every row.
    func holdTidy() {
        guard !model.holdsTidy else { return }
        model.holdTidy()
        heldFoldersHeader = foldersHeaderShown ? (Double(foldersHeaderHeightNow), Double(view.bounds.height)) : nil
    }

    /// The tree tidies what clicks in it left waiting: it folds and shortens as the moves made say. The selected row
    /// stays where it is on screen, as far as the tree can scroll for it; `animated`, the rest slide into place.
    func tidyTree(animated: Bool = true) {
        let kept = model.selected
        guard model.releaseTidy() else { return }
        heldFoldersHeader = nil
        refresh(
            keeping: kept,
            animated: animated && view.window != nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    /// The pointer came over one of the sidebar's lists, or left it. Off both, the tree tidies, once whatever holds the
    /// pointer (a drag, a menu) has let it go (`whenPointerIsFree`): a drag's pointer leaving the tree doesn't fold it
    /// under the drag, and a pointer back on the tree by then keeps it waiting.
    func sidebarList(_ list: SidebarListView, pointerInside: Bool) {
        guard !pointerInside, model.waitsToTidy else { return }
        whenPointerIsFree { [weak self] in
            guard let self, self.model.waitsToTidy else { return }
            if [self.tree, self.sections].contains(where: { !$0.isHidden && $0.isPointerInside }) { return }
            // The filter's bar is part of the tree: the pointer on it, going to Fuzzy or Contains, hasn't left.
            if !self.filterBar.isHidden, self.filterBar.isPointerInside { return }
            self.tidyTree()
        }
    }

    func sidebarListPressCancelled(_ list: SidebarListView) {
        model.markPressed(nil)
    }

    func sidebarList(_ list: SidebarListView, click state: SidebarRowState, event: NSEvent, clickCount: Int) {
        model.setSubview(state.subview)
        let item = state.item
        if list === tree, model.isFiltering {
            clickInFilter(state, event: event, clickCount: clickCount)
            return
        }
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
            // The press showed the row selected: it isn't, the pane the tree drives stays as it is.
            model.markPressed(nil)
            if clickCount <= 1 { openInOtherPane(path) }
            return
        }
        // A click opens the folder at once; the second click of a double-click only opens or closes its branch.
        guard clickCount <= 1 else { return }
        activate(state, expandFirst: model.singleClickExpand)
    }

    func sidebarList(_ list: SidebarListView, doubleClick state: SidebarRowState) {
        // The filtered tree opens and closes no branch: its rows are the filter's.
        if list === tree, model.isFiltering { return }
        model.setSubview(state.subview)
        let item = state.item
        // Its clicks have already opened or closed a heading. With single-click expand on, the first click has already
        // opened or closed the branch.
        guard !item.id.isHeading, !model.singleClickExpand, item.kind == .filesystem, item.canExpand,
            let path = item.path
        else { return }
        model.toggleByHand(path)
    }

    /// A click on a row of the filtered tree: its folder opens, and the filter stays while the pointer is on the tree
    /// (`SidebarModel.clickInFilter`). A heading opens nothing; ⌘-click and ⌥-click do what they do elsewhere.
    private func clickInFilter(_ state: SidebarRowState, event: NSEvent, clickCount: Int) {
        let item = state.item
        guard !item.id.isHeading, !item.id.isMore, clickCount <= 1 else { return }
        if event.modifierFlags.contains(.command), let path = item.path {
            openInNewTab(path)
            return
        }
        if event.modifierFlags.contains(.option), let path = item.path, let openInOtherPane {
            // The keyboard's row stays the filter's: the press that showed this one selected is taken back.
            model.markPressed(nil)
            openInOtherPane(path)
            return
        }
        model.clickInFilter(item.id)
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
        // The filtered tree is mostly empty space: a press there keeps the folder on screen, and the filter.
        if list === tree, model.isFiltering { return }
        model.clearSelection()
    }

    func sidebarList(_ list: SidebarListView, toggle state: SidebarRowState) {
        // The filtered tree's chevrons say which rows have rows kept under them; they open and close nothing.
        if list === tree, model.isFiltering { return }
        model.setSubview(state.subview)
        // A chevron pressed in the tree holds its shape as a click on a row does: the branch it opens comes in below
        // it, the label over the tree keeping its height.
        if list === tree { holdTidy() }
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
        if list === tree { holdTidy() }
        model.showMore(state.item.id)
    }

    func sidebarList(_ list: SidebarListView, openTrail state: SidebarRowState) {
        guard let path = state.item.path else { return }
        model.setSubview(state.subview)
        if list === tree { holdTidy() }
        model.openTrail(of: path, byClick: true)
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
        if !focused {
            model.clearTypeahead()
            // The keyboard left the sidebar: the filter ends, and the tree tidies below as it does.
            model.endFilter()
        }
        // The keyboard left the sidebar: the tree tidies what clicks in it left waiting, and the long folders a filter
        // listed whole.
        if !focused, model.waitsToTidy {
            tidyTree()
        } else {
            refresh()
        }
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
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        let plain = flags.subtracting(.shift).isEmpty
        let key = TreeKey.from(event)
        if list === tree, model.isFiltering, let taken = filterKeyDown(event, key: key, flags: flags) { return taken }
        switch key {
        case .arrow(let direction):
            guard plain else { break }
            if list === tree { holdTidy() }
            model.clearTypeahead()
            if model.handle(direction) { return true }
            return true
        case .tab:
            guard flags.subtracting(.shift).isEmpty else { break }
            focusContent()
            return true
        case .returnKey:
            if list === tree, flags == .option || flags.isEmpty { holdTidy() }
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
            if list === tree { holdTidy() }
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
        // Typing filters the tree; in the separate Favorites list it selects the first row whose name starts with it.
        if flags.intersection([.command, .control, .option]).isEmpty, !event.modifierFlags.contains(.function),
            let characters = event.characters, Typeahead.isCharacterKey(characters),
            !characters.unicodeScalars.contains(where: { $0.properties.generalCategory == .control })
        {
            if list === tree { holdTidy() }
            model.type(characters)
            return true
        }
        return false
    }

    /// A key while the tree is filtered: nil for one the filter leaves to the tree's other keys (Tab, the window's
    /// commands, the text typed). The arrows move among the rows shown and open nothing, → and Return go to the row
    /// and end the filter, Space opens its folder and keeps the filter, ⇧Space types a space, ⌫ and ⌥⌫ take a letter or
    /// a word back, Esc ends the filter. Each is a key in the tree, which waits to tidy.
    private func filterKeyDown(_ event: NSEvent, key: TreeKey, flags: NSEvent.ModifierFlags) -> Bool? {
        switch key {
        case .arrow(let direction):
            guard flags.subtracting(.shift).isEmpty else { return nil }
            holdTidy()
            return model.moveInFilter(direction)
        case .returnKey:
            // ⌥Return opens the row in the other pane; with no row of the filter shown, nothing.
            if flags == .option {
                if let path = model.shownFilterSelection?.path, let openInOtherPane { openInOtherPane(path) }
                return true
            }
            guard flags.isEmpty else { return nil }
            holdTidy()
            return model.goToFilterSelection()
        case .space:
            // ⇧Space types a space: no command can have it (Settings → Shortcuts wants ⌘ or ⌃ with a typing key).
            if flags == .shift {
                holdTidy()
                model.typeInFilter(" ")
                return true
            }
            guard flags.isEmpty else { return nil }
            holdTidy()
            return model.openFilterSelection()
        case .escape:
            guard flags.isEmpty else { return nil }
            model.endFilter()
            return true
        case .tab:
            return nil
        case .other:
            // ⌫ and ⌥⌫ (51).
            if event.keyCode == 51, flags.isEmpty || flags == .option {
                holdTidy()
                model.eraseInFilter(word: flags == .option)
                return true
            }
            return nil
        }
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
        if list === tree { holdTidy() }
        let lines = SidebarKeyboard.pageStepLines(
            viewportHeight: Double(list.scroll.contentView.bounds.height), rowHeight: layout.rowHeight, size: size)
        if list === tree, model.isFiltering {
            model.pageInFilter(forward: forward, lines: lines)
            return true
        }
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
