import AppKit
import FTFoundation

/// The content pane's rows: the search header in search mode or the Trash's bar, and the list. The
/// path bar row is the pane's too, but lies in the workspace's status cell, which runs under the Info panel as well.
final class ContentPaneView: NSView {
    /// The search results' header; nil outside search mode.
    var searchHeader: NSView? {
        didSet {
            oldValue?.removeFromSuperview()
            if let searchHeader { addSubview(searchHeader) }
            needsLayout = true
        }
    }
    var searchHeaderHeight = 0.0
    /// The Trash's bar; nil anywhere else, and while search results show.
    var trashHeader: TrashHeaderView? {
        didSet {
            guard trashHeader !== oldValue else { return }
            oldValue?.removeFromSuperview()
            if let trashHeader { addSubview(trashHeader) }
            needsLayout = true
        }
    }
    var list: NSView? {
        didSet {
            oldValue?.removeFromSuperview()
            // Under the viewer, which covers it.
            if let list { addSubview(list, positioned: .below, relativeTo: viewer) }
            needsLayout = true
        }
    }
    /// A file shown in place of the pane's folder (the viewer): it covers the headers and the list, which stay as they
    /// were under it.
    var viewer: NSView? {
        didSet {
            guard viewer !== oldValue else { return }
            oldValue?.removeFromSuperview()
            if let viewer { addSubview(viewer) }
            needsLayout = true
        }
    }
    let pathBarRow = PathBarRowView()

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityIdentifier("contentPane")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    /// Told when the pane is put in a window or taken out of one, to follow the window's focus.
    var onMovedToWindow: ((NSWindow?) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onMovedToWindow?(window)
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let width = bounds.width
        var y = 0.0
        if let searchHeader {
            searchHeader.frame = NSRect(x: 0, y: 0, width: width, height: searchHeaderHeight)
            y = searchHeaderHeight
        }
        if let trashHeader {
            trashHeader.frame = NSRect(x: 0, y: y, width: width, height: TrashHeaderView.height)
            y += TrashHeaderView.height
        }
        list?.frame = NSRect(x: 0, y: y, width: width, height: max(0, bounds.height - y))
        let covered = viewer != nil
        for view in [searchHeader, trashHeader, list] { view?.isHidden = covered }
        viewer?.frame = NSRect(x: 0, y: 0, width: width, height: bounds.height)
    }
}
