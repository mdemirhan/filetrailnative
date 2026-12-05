// The Viewer view: the folder's items shown as the selection's lead file large, over a filmstrip of them
import AppKit
import FTFileSystem
import FTFoundation

/// The pane's view of the folder in the Viewer view, as the List and Icons are views of it: the viewer of the file the
/// selection leads with, its filmstrip the folder's items as the list shows them. It holds nothing of its own: the
/// items, their order, the filters and the selection are the content pane's, as in any view, and the window shows in
/// the viewer what they say (`MainWindowController.viewerSelectionChanged`).
@MainActor
final class ViewerFolderPane: NSViewController, FolderPane {
    weak var host: (any ContentPaneHost)?
    let viewer: TextViewerController
    /// The items or the selection changed: the window shows what they say now. `itemsChanged`: the list itself.
    var onChange: (_ itemsChanged: Bool) -> Void = { _ in }
    /// The details of items changed (their tags, or a drag over them): the strip draws them again; nil for any item.
    var onDetailsChange: (Set<DiskPath>?) -> Void = { _ in }
    /// The files at these paths (nil: any) may have changed on disk though their entries did not, as a change on disk
    /// named them: the filmstrip checks its previews of them against the files, the old ones shown meanwhile. The
    /// pictures shown aren't read again for it: a file another app touched without changing it (its tags, its other
    /// attributes, a write of File Trail's own heard again) would cost a picture made again and drawn again for nothing.
    var onFilesChange: (Set<DiskPath>?) -> Void = { _ in }
    /// The files at these paths changed on disk, by their date or size (another app saved or turned them): their
    /// pictures are made again.
    var onPicturesChange: (Set<DiskPath>) -> Void = { _ in }
    /// The folder files dragged over the Viewer view at a point (the window's coordinates) would go into: one in the
    /// strip, or the one whose card shows; nil for the folder shown.
    var dropFolder: (NSPoint) -> DirectoryEntry? = { _ in nil }

    init(viewer: TextViewerController) {
        self.viewer = viewer
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// A view of its own holding the viewer's: each view has one controller, so the viewer is told when it appears
    /// and goes as any child is (its bars given back in full screen as it goes).
    override func loadView() {
        let container = ViewerDropView()
        container.dropFolder = { [weak self] point in self?.dropFolder(point) }
        container.hooks = { [weak self] in self?.host?.dragHooks }
        addChild(viewer)
        viewer.view.frame = container.bounds
        viewer.view.autoresizingMask = [.width, .height]
        container.addSubview(viewer.view)
        view = container
    }

    // MARK: FolderPane

    var focusView: NSView { viewer.keyboardView }

    var hasKeyboard: Bool { viewer.hasKeyboard }

    func reload(scrollToTop: Bool) { onChange(true) }

    func refresh(paths: Set<DiskPath>?) { onDetailsChange(paths) }

    func reloadRows(paths: Set<DiskPath>) { onDetailsChange(paths) }

    func syncSelection() { onChange(false) }

    func filesChanged(paths: Set<DiskPath>?) { onFilesChange(paths) }

    /// The files at `paths` changed on disk, by their date or size: their pictures are made again.
    func picturesChanged(paths: Set<DiskPath>) { onPicturesChange(paths) }

    func clipboardMarksChanged() {}

    /// The pane's own words ("No items match", an empty folder) are written over the viewer: its "No Files Here" goes
    /// meanwhile, so the two aren't drawn one over the other.
    func showPaneState(_ shown: Bool) { viewer.messageGivenWay = shown }

    var itemsBackground: PictureBackground { viewer.shownBodyIsPicture ? viewer.pictureBackground : .window }
}

/// The Viewer view's own view, holding the viewer's: files dragged onto it go into the folder shown, or into a folder
/// under the pointer, one in the strip or the one whose card shows (the owner, 2026-12-04), as a drop on a list goes
/// into the folder on screen or into a folder's row. The pane's drag hooks decide, copy or move, as for a list.
final class ViewerDropView: NSView {
    var dropFolder: (NSPoint) -> DirectoryEntry? = { _ in nil }
    var hooks: () -> ContentDragHooks? = { nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { dragOver(sender) }

    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation { dragOver(sender) }

    override func wantsPeriodicDraggingUpdates() -> Bool { true }

    private func dragOver(_ info: any NSDraggingInfo) -> NSDragOperation {
        hooks()?.dragUpdated?(info, dropFolder(info.draggingLocation)) ?? []
    }

    override func draggingExited(_ sender: (any NSDraggingInfo)?) {
        hooks()?.dragExited?()
    }

    override func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool { true }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        defer { hooks()?.dragExited?() }
        return hooks()?.performDrop?(sender, dropFolder(sender.draggingLocation)) ?? false
    }
}

/// A pane's Viewer view kept for its next one (`MainWindowController.makeViewerPane`): taken up again only by the window
/// that made it, whose commands its viewer is wired to.
@MainActor
struct KeptViewer {
    let pane: ViewerFolderPane
    weak var owner: MainWindowController?
    /// A Viewer view has taken it up: made ahead and never used, it goes when its tab goes behind another
    /// (`MainWindowController.letGoOfUnusedViewers`).
    var takenUp = false
}
