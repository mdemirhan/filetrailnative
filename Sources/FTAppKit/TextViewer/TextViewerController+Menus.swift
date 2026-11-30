// The right-click menu of the file a pane shows
import AppKit

extension TextViewerController {
    /// A right-click on what the viewer shows: the window's items for the file (`fileMenu`), after `own`, the items of
    /// the view clicked: the text's editing items, a PDF's for its selection. `point`, in the window, says which
    /// picture Compare's is for, the candidate on the right or the select. With no file, or one that went, `own` alone.
    func fileContextMenu(adding own: NSMenu? = nil, at point: NSPoint? = nil) -> NSMenu? {
        guard let path, gone == nil else { return own }
        return fileMenu(pictureFile(at: point) ?? path, own)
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
