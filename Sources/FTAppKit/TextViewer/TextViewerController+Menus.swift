// The right-click menu of the file a pane shows
import AppKit
import FTFoundation

extension TextViewerController {
    /// A right-click on what the viewer shows: the window's items for the file (`fileMenu`), after `own`, the items of
    /// the view clicked: the text's editing items, a PDF's for its selection. `point`, in the window, says which
    /// picture Compare's is for, the candidate on the right or the select; in Survey, the picture clicked, which becomes
    /// the active one first, as a right-click in the list selects its item. With no file, or one that went, `own`
    /// alone.
    func fileContextMenu(adding own: NSMenu? = nil, at point: NSPoint? = nil) -> NSMenu? {
        guard let path, gone == nil else { return own }
        if isSurveying {
            if let point,
                let index = pictures.surveyShown.firstIndex(where: { slot in
                    slot.panel.bounds.contains(slot.panel.convert(point, from: nil))
                })
            {
                activateSurvey(index)
            }
            guard let active = surveyActivePath else { return own }
            return fileMenu(active, own)
        }
        let file = pictureFile(at: point) ?? path
        return fileMenu(file, compareItems(for: file, adding: own))
    }

    /// In Compare, a right-click's own items gain Compare's moves: Make Select on the candidate, and Swap on either
    /// picture, with their keys, above the file's.
    private func compareItems(for file: String, adding own: NSMenu?) -> NSMenu? {
        guard isComparing, let candidate = comparePath else { return own }
        let menu = own ?? NSMenu()
        if !menu.items.isEmpty { menu.addItem(.separator()) }
        var commands: [ShortcutCommandID] = [.viewerSwapCompare]
        if samePath(file, candidate) { commands.insert(.viewerMakeSelect, at: 0) }
        for command in commands {
            let item = ClosureMenuItem(title: ShortcutCommands.definition(command).label) { [weak self] in
                self?.runPictureCommand(command)
            }
            // A right-click menu takes keys only while it is open: the item can have the key itself.
            if let key = keyLabel(command), let equivalent = MenuKeyEquivalent.fromLabel(key) {
                item.keyEquivalent = equivalent.key
                item.keyEquivalentModifierMask = equivalent.modifiers
            }
            menu.addItem(item)
        }
        return menu
    }

    /// Quick Look's preview and the player make menus of their own: a right-click there, on `view`, has the file's in
    /// their place. Nil for a right-click anywhere else.
    func fileMenuInPlaceOfTheirs(at view: NSView) -> NSMenu? {
        let theirs = [quickLook, mediaView].contains { !$0.isHidden && view.isDescendant(of: $0) }
        return theirs ? fileContextMenu() : nil
    }

    /// Compare's candidate, for a point of the window over its picture.
    private func pictureFile(at point: NSPoint?) -> String? {
        guard let point, let candidate = comparePath else { return nil }
        let panel = pictures.candidate.panel
        return panel.bounds.contains(panel.convert(point, from: nil)) ? candidate : nil
    }
}
