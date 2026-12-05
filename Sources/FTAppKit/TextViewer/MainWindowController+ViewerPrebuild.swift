// The active pane's viewer is made at a quiet moment, so even its first Viewer view only takes it up
import AppKit
import CoreGraphics
import FTFoundation

extension MainWindowController {
    /// How long the window waits after asking before it makes the active pane's viewer, and between looks for a quiet
    /// moment (`prebuildDelay`, a test's shorter).
    static let viewerPrebuildDelay: Duration = .seconds(1)
    /// No key, click, scroll or move of the pointer for this long is a quiet moment.
    static let viewerPrebuildQuiet: TimeInterval = 0.5
    /// After this many looks without a quiet moment the window stops waiting: the viewer is made on the first Space.
    static let viewerPrebuildTries = 30

    /// No input in the whole session for `viewerPrebuildQuiet`, the pointer moving too, and no mouse button held (a
    /// drag paused, a hold on a picture).
    static func userIsIdle() -> Bool {
        let anyInput = CGEventType(rawValue: ~0) ?? .null
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
        return idle >= viewerPrebuildQuiet && NSEvent.pressedMouseButtons == 0
    }

    /// The active pane, where Space opens the Viewer view, has its viewer made at the next quiet moment if it has none
    /// yet (`buildViewerPane`), so its first Viewer view comes up as fast as the next ones: asked as the window comes to
    /// the front and as another pane becomes the active one. The other pane has one made once it is active (or when its
    /// Viewer view first comes up), not before: a pane never worked in costs nothing. A viewer used once is kept for the
    /// pane's life; one made ahead and never used is let go when its tab goes behind another (`letGoOfUnusedViewers`).
    /// Nothing is made for a window that isn't the key one (a test's, unless it asks). Asked again, the wait begins again,
    /// for the pane active now.
    func prebuildViewerSoon() {
        cancelViewerPrebuild()
        guard makesViewersAhead, keptViewerPane(of: activePane) == nil else { return }
        viewerPrebuild = Task { [weak self] in
            var tries = 0
            while tries < Self.viewerPrebuildTries {
                guard let delay = self?.prebuildDelay else { return }
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled, let self else { return }
                switch self.prebuildAViewerIfQuiet() {
                case .done: tries = Self.viewerPrebuildTries
                case .notQuiet: tries += 1
                }
            }
            guard !Task.isCancelled else { return }
            self?.viewerPrebuild = nil
        }
    }

    /// The window makes its active pane's viewer ahead: the key window, the one being worked in, unless a test says.
    private var makesViewersAhead: Bool {
        prebuildsViewers ?? Self.prebuildsViewersByDefault ?? (window?.isKeyWindow == true)
    }

    /// No viewer made ahead from now on, until it is asked for again: the window left or closed, its tab behind another.
    func cancelViewerPrebuild() {
        viewerPrebuild?.cancel()
        viewerPrebuild = nil
    }

    private enum PrebuildStep { case done, notQuiet }

    /// The active pane's viewer made now if the moment is quiet: the window on screen; no input for a while and no
    /// mouse button held; the main thread not tracking a scroll, a drag or a menu; the pane's folder read; no sheet,
    /// dialog or rename open; no Viewer view coming up. The main thread is held for one viewer's making, about 70 ms.
    private func prebuildAViewerIfQuiet() -> PrebuildStep {
        guard makesViewersAhead else { return .done }
        let next = activePane
        guard keptViewerPane(of: next) == nil, next.viewer == nil else { return .done }
        guard userIsIdle(), RunLoop.current.currentMode == nil || RunLoop.current.currentMode == .default,
            !next.content.isReadingFolder, next.content.inlineRename == nil, !isDialogOpen,
            window?.attachedSheet == nil, !panes.contains(where: { $0.viewerOpening != nil })
        else { return .notQuiet }
        prebuildViewer(for: next)
        return .done
    }

    /// Makes `pane`'s viewer now, laid out at the size it will have in the pane, out of sight.
    func prebuildViewer(for pane: BrowserPane) {
        guard keptViewerPane(of: pane) == nil, pane.viewer == nil, panes.contains(where: { $0 === pane }) else {
            return
        }
        let folderPane = buildViewerPane(for: pane)
        folderPane.view.frame = pane.content.container.bounds
        folderPane.view.layoutSubtreeIfNeeded()
        // A main-thread hold of its own in a timed run, told apart from the step it falls in.
        StallLog.mark("viewer made ahead")
    }

    /// The tab went behind another: the viewers made ahead for its panes and never used go (the pane's own, used once,
    /// stay), and so does the wait for one, so a tab not on screen holds no viewer it hasn't used. Coming to the front
    /// again, it has one made at the next quiet moment.
    func letGoOfUnusedViewers() {
        cancelViewerPrebuild()
        for pane in panes {
            guard let kept = pane.keptViewer, !kept.takenUp, pane.viewer == nil else { continue }
            pane.keptViewer = nil
        }
    }
}
