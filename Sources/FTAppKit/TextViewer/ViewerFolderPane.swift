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
    /// The details of items changed (their tags): the strip draws them again.
    var onDetailsChange: () -> Void = {}
    /// The files of the folder changed on disk, though their entries didn't (an edit): their pictures are made again.
    var onFilesChange: (Set<DiskPath>?) -> Void = { _ in }

    init(viewer: TextViewerController) {
        self.viewer = viewer
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// A view of its own holding the viewer's: each view has one controller, so the viewer is told when it appears
    /// and goes as any child is (its bars given back in full screen as it goes).
    override func loadView() {
        let container = NSView()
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

    func refresh(paths: Set<DiskPath>?) { onDetailsChange() }

    func reloadRows(paths: Set<DiskPath>) { onDetailsChange() }

    func syncSelection() { onChange(false) }

    func filesChanged(paths: Set<DiskPath>?) { onFilesChange(paths) }

    func clipboardMarksChanged() {}

    var itemsBackground: PictureBackground { viewer.shownBodyIsPicture ? viewer.pictureBackground : .window }
}
