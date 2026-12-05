// The right-click menu of the file a pane shows
import AppKit
import FTFoundation

extension TextViewerController {
    /// A right-click on what the viewer shows: the window's items for the file (`fileMenu`), after `own`, the items of
    /// the view clicked: the text's editing items, a PDF's for its selection. `point`, in the window, says which
    /// picture Compare's is for, the candidate on the right or the select; with several shown, the item clicked, which
    /// leads first. The window's items act on the selection, as a list's right-click on a selected item. With no file,
    /// or one that went, `own` alone.
    func fileContextMenu(adding own: NSMenu? = nil, at point: NSPoint? = nil) -> NSMenu? {
        guard let path, gone == nil else { return own }
        if showsSeveral {
            // The turns over a picture's place only: a document's or a folder's has none to turn.
            func turns(_ item: String) -> NSMenu? {
                let isPicture = pictures.severalPictures.contains { $0.path.map { samePath($0, item) } ?? false }
                return isPicture ? turnItems(adding: own) : own
            }
            if let point, let clicked = pictures.path(atWindowPoint: point), !samePath(clicked, path) {
                onSeveralLead(clicked)
                return fileMenu(clicked, turns(clicked))
            }
            return fileMenu(path, turns(path))
        }
        let file = pictureFile(at: point) ?? path
        return fileMenu(file, turnItems(adding: compareItems(for: file, adding: own)))
    }

    /// Over a picture, the turns, R and ⇧R, with their keys: the list's menu under them has none.
    private func turnItems(adding own: NSMenu?) -> NSMenu? {
        guard showsPicture else { return own }
        let menu = own ?? NSMenu()
        if !menu.items.isEmpty { menu.addItem(.separator()) }
        for command in [ShortcutCommandID.viewerRotateLeft, .viewerRotateRight] {
            menu.addItem(commandItem(command))
        }
        return menu
    }

    /// A picture tool's item, with its key: a right-click menu takes keys only while it is open, so the item can have
    /// the key itself.
    private func commandItem(_ command: ShortcutCommandID) -> NSMenuItem {
        let item = ClosureMenuItem(title: ShortcutCommands.definition(command).label) { [weak self] in
            self?.runPictureCommand(command)
        }
        if let key = keyLabel(command), let equivalent = MenuKeyEquivalent.fromLabel(key) {
            item.keyEquivalent = equivalent.key
            item.keyEquivalentModifierMask = equivalent.modifiers
        }
        // Dimmed where it wouldn't act (Make Select with no picture after the candidate), whether or not the menu
        // enables its items itself.
        item.available = { [weak self] in self?.pictureCommandApplies(command) ?? false }
        item.isEnabled = pictureCommandApplies(command)
        return item
    }

    /// In Compare, a right-click's own items gain Compare's moves: Make Select on the candidate, and Swap on either
    /// picture, with their keys, above the file's.
    private func compareItems(for file: String, adding own: NSMenu?) -> NSMenu? {
        guard isComparing, let candidate = comparePath else { return own }
        let menu = own ?? NSMenu()
        if !menu.items.isEmpty { menu.addItem(.separator()) }
        var commands: [ShortcutCommandID] = [.viewerSwapCompare]
        if samePath(file, candidate) { commands.insert(.viewerMakeSelect, at: 0) }
        for command in commands { menu.addItem(commandItem(command)) }
        return menu
    }

    /// Quick Look's preview and the player make menus of their own: a right-click there, on `view`, has the file's in
    /// their place. Nil for a right-click anywhere else.
    func fileMenuInPlaceOfTheirs(at view: NSView) -> NSMenu? {
        makesItsOwnMenu(at: view) ? fileContextMenu() : nil
    }

    /// Whether `view` is in Quick Look's preview or the player, which make menus of their own.
    func makesItsOwnMenu(at view: NSView) -> Bool {
        ([quickLook, mediaViewIfMade] as [NSView?]).contains { part in
            part.map { !$0.isHidden && view.isDescendant(of: $0) } == true
        }
    }

    /// Compare's candidate, for a point of the window over its picture.
    private func pictureFile(at point: NSPoint?) -> String? {
        guard let point, let candidate = comparePath else { return nil }
        let panel = pictures.candidate.panel
        return panel.bounds.contains(panel.convert(point, from: nil)) ? candidate : nil
    }
}
